"""Bake the 22 peelable pack fronts from illustrated scene masters, foil lettering and real Niagara cast frames."""
import argparse
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
from shutil import copyfile

import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "world/art/WorldOnePacks"
BALANCE = ROOT / "reference-analysis/build/pet-atlas/world-one-balance.json"
MANIFEST = ROOT / "world/art/PetVFX/roster-bake-manifest.json"
W, H = 640, 944
LANCZOS = Image.Resampling.LANCZOS


@dataclass(frozen=True)
class Print:
    pet: str
    accent: str
    # Printed Niagara contact: center x/y in the artwork, width in pack widths, rotation.
    contact: tuple[float, float, float, int]
    move: str = ""


PRINTS = {
    "Apprentice": Print("S01", "#ef9021", (.27, .735, .34, 18)),
    "Relay": Print("S02", "#38ddf5", (.73, .65, .32, -18)),
    "Field": Print("S04", "#bddb3d", (.27, .745, .38, -12)),
    "Warden": Print("S08", "#79b1e3", (.23, .73, .29, 18)),
    "Horizon": Print("S09", "#59d9ff", (.78, .75, .27, -8)),
    "Meridian": Print("S27", "#59e8d8", (.31, .75, .34, 15)),
    "Zenith": Print("S14", "#42d2da", (.77, .755, .23, 21)),
    "Nightwatch": Print("S41", "#9aa9ff", (.34, .74, .30, 20)),
    "Orbit": Print("S47", "#ff9253", (.25, .735, .27, -18)),
    "Crown": Print("S58", "#fcc45c", (.79, .745, .25, -21)),
    "Three Tempests": Print("L01", "#6fe3c6", (.24, .74, .29, -20)),
    "Bell Tower Court": Print("L06", "#efb751", (.76, .745, .26, -7)),
    "Polar Soundings": Print("L12", "#7adcf4", (.28, .70, .32, 11)),
    "Sunfoil Guild": Print("L14", "#ffcc49", (.32, .745, .31, -11)),
    "Weatherfront": Print("S54", "#9ad9ef", (.74, .755, .24, 22)),
    "Tideglass": Print("S46", "#f4a5e6", (.73, .73, .26, 8)),
    "Canopy Signal": Print("S34", "#78e6b5", (.71, .76, .28, 10)),
    "Night Sky": Print("S43", "#b290ff", (.28, .76, .32, 15)),
    "Crown Vault": Print("S51", "#bde750", (.22, .75, .26, 14)),
    "Mystery": Print("S13", "#f797bc", (.73, .72, .28, -18)),
    "Yard": Print("S02", "#66e7be", (.30, .71, .37, -13), "EchoFan"),
    "Guardian": Print("S03", "#b59afa", (.76, .70, .30, 12)),
}

STARTER_FRAMES = {
    "S01": ("Unstrung", 6), "S02": ("OverdriveChorus", 9), "S03": ("VaultOfFacets", 7),
}

# Give high horns, hoods and ears extra room under the title. The central illustration
# scales uniformly; the thin scenic margins extend out to the wrapper's folded edges.
FRAMING = {
    "S03": (.81, .165), "S51": (.85, .15), "S43": (.91, .10),
    "S04": (.92, .11), "S09": (.93, .085), "S13": (.95, .09),
    "S34": (.95, .065), "S47": (.96, .065),
}


def frame_master(master, pet):
    full = ImageOps.fit(master.convert("RGB"), (W, H), LANCZOS)
    if pet not in FRAMING:
        return full
    scale, drop = FRAMING[pet]
    left, top = W * (1 - scale) / 2, H * drop
    # All source coordinates stay monotone. Extend the scene at its very edges without
    # mirroring a wingtip, a whisker or a toe back into view.
    xs, ys = (0, 30, W-30, W), (0, 90, H-96, H)
    dx = (0, round(left + 30*scale), round(left + (W-30)*scale), W)
    dy = (0, round(top + 90*scale), round(top + (H-96)*scale), H)
    mesh = []
    for row in range(3):
        for col in range(3):
            x0, x1, y0, y1 = xs[col], xs[col+1], ys[row], ys[row+1]
            mesh.append(((dx[col], dy[row], dx[col+1], dy[row+1]),
                         (x0, y0, x0, y1, x1, y1, x1, y0)))
    return full.transform((W, H), Image.Transform.MESH, mesh, Image.Resampling.BICUBIC)


def signature(spec, moves, sheets):
    if spec.pet in STARTER_FRAMES:
        move, frame = STARTER_FRAMES[spec.pet]
        path = ROOT / "world/art/Starters" / ((spec.move or move) + ".png")
    else:
        row = moves[spec.pet]
        path = sheets / row["file"]
        if hashlib.sha256(path.read_bytes()).hexdigest() != row["sha256"]:
            raise ValueError(f"Niagara bake differs from the manifest: {path}")
        frame = row["peakCoverageCell"]
    with Image.open(path) as sheet:
        cell = sheet.width // 4
        x, y = frame % 4 * cell, frame // 4 * cell
        art = sheet.crop((x, y, x + cell, y + cell)).convert("RGBA")
    bounds = art.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    if not bounds:
        raise ValueError(f"Empty cast frame: {path} ({frame})")
    return art.crop(bounds)


def print_scene(master, spec, cast):
    art = frame_master(master, spec.pet)
    x, y, scale, angle = spec.contact
    width = round(W * scale)
    cast = cast.resize((width, round(width * cast.height / cast.width)), LANCZOS)
    cast = cast.rotate(angle, Image.Resampling.BICUBIC, expand=True)
    pos = (round(W * x - cast.width / 2), round(H * y - cast.height / 2))
    # The opaque illustration carries the cast silhouette. Screen the original straight-alpha
    # Niagara print into the release or wake, as light reflecting off that part of the scene.
    glow = Image.new("RGBA", art.size)
    glow.alpha_composite(cast, pos)
    emission = np.asarray(glow, dtype=np.float32) / 255
    energy = emission[:, :, :3] * np.minimum(1, emission[:, :, 3:] * 1.65)
    plate = np.asarray(art, dtype=np.float32) / 255
    return Image.fromarray(np.uint8(255 * (1 - (1 - plate) * (1 - energy)))).convert("RGBA")


def foil_title(name, accent_hex, font):
    # Build a slanted, die-cut wordmark at the bottom with a silver edge, dark extrusion and
    # two specular bands. An independent mask keeps the name sharp at inventory tile size.
    label = "  ".join(name.upper().split())
    bounds = font.getbbox(label)
    mask = Image.new("L", (bounds[2] - bounds[0] + 40, bounds[3] - bounds[1] + 6))
    ImageDraw.Draw(mask).text((20 - bounds[0], 3 - bounds[1]), label, font=font, fill=255)
    slant = .19
    mask = mask.transform(mask.size, Image.Transform.AFFINE, (1, slant, -mask.height * slant, 0, 1, 0),
                          Image.Resampling.BICUBIC)
    mask = mask.crop(mask.getbbox())
    ratio = min(533 / mask.width, 72 / mask.height)
    mask = mask.resize((round(mask.width * ratio), round(mask.height * ratio)), LANCZOS)
    w, h = mask.size
    # Extra extent avoids chopping the outline at the bounds of the text mask.
    pad = 20
    ink = Image.new("L", (w + pad * 2, h + pad * 2))
    ink.paste(mask, (pad, pad))
    title = Image.new("RGBA", ink.size)
    outer = ink.filter(ImageFilter.MaxFilter(19))
    for offset in (6, 4, 2):
        title.paste("#13192e", (-2, offset), outer)
    title.paste("#fff0c9", (0, 0), outer)
    title.paste("#182139", (0, 0), ink.filter(ImageFilter.MaxFilter(15)))
    title.paste("#f7ffff", (0, -2), ink.filter(ImageFilter.MaxFilter(5)))

    accent = np.array(ImageColor.getrgb(accent_hex))
    ys, xs = np.indices((ink.height, ink.width))
    t = (ys - pad + .028 * (xs - ink.width / 2)) / h
    tones = np.array([[255, 255, 235], .46 * accent + .54 * 255, accent, .56 * accent,
                      .81 * accent, .58 * accent + .42 * 255])
    stops = [0, .28, .47, .49, .77, 1]
    gradient = np.stack([np.interp(t, stops, tones[:, c]) for c in range(3)], axis=-1)
    # A narrow diagonal catch crosses the lettering as it would on stamped foil.
    highlight = 0.30 * np.exp(-((xs - .38 * ink.width + .65 * ys) / 15)**2)
    gradient += (255 - gradient) * highlight[..., None]
    title.paste(Image.fromarray(np.uint8(np.clip(gradient, 0, 255))), (0, 0), ink)
    return title


def wrap_print(art, seal, body_mask):
    # A restrained specular pass along the two folded edges leaves the pet's face legible.
    y, x = np.mgrid[:H, :W] / np.array([H, W])[:, None, None]
    edge = np.minimum(x, 1 - x)
    shade = 1 - 0.28 * np.exp(-edge / 0.020) + 0.18 * np.exp(-((edge - 0.028) / 0.009) ** 2)
    shade += 0.032 * np.sin(10 * x - 2 * y)
    rgb = np.asarray(art.convert("RGB")) * shade[..., None]
    body = Image.fromarray(np.uint8(np.clip(rgb, 0, 255))).convert("RGBA")
    # Mirror the actual crimp at the foot. The top seal stays a separate animated layer.
    crimp = ImageOps.flip(seal.crop((0, 0, W, 96))).resize((W, 59), LANCZOS)
    body.paste(crimp, (0, H - crimp.height))
    alpha = np.minimum(np.asarray(body.getchannel("A")), np.asarray(body_mask))
    body.putalpha(Image.fromarray(alpha))
    sealed = body.copy()
    sealed.alpha_composite(seal)
    return body, sealed

def bake(foil, sheets, font_path, output):
    balance = json.loads(BALANCE.read_text(encoding="utf-8"))
    pools = {p["key"]: {i for g in p["groups"] for i in g["ids"]} for p in balance["standardPacks"]}
    pools.update({p["name"]: {o["id"] for o in p["outcomes"]} for p in balance["exclusivePacks"]})
    # Mystery awards another wrapper; its mascot must occur in a reachable wrapper pool.
    pools["Mystery"] = set().union(*(pools[k] for k, weight in balance["mysteryWrapperPercent"].items() if weight > 0))
    pools.update(Yard={"S01", "S02", "S03"}, Guardian={"S01", "S02", "S03"})
    if pools.keys() != PRINTS.keys():
        raise ValueError("Update cover lineup to match catalog")
    (output / "covers").mkdir(parents=True, exist_ok=True)
    # Ship the still and its matching curl from the same foil bake as the sealed covers.
    for filename in ("DispatchSeal.png", "DispatchCurl.png"):
        if (foil / filename).resolve() != (output / filename).resolve():
            copyfile(foil / filename, output / filename)
    font = ImageFont.truetype(str(font_path), 112)
    moves = {r["speciesId"]: r for r in json.loads(MANIFEST.read_text())["moves"].values() if r["input"] == "Q"}
    logo = Image.open(ART / "GameLogo.png").convert("RGBA")
    logo = logo.crop(logo.getchannel("A").getbbox())
    logo.thumbnail((round(W * .89), 178), LANCZOS)
    seal = Image.open(foil / "DispatchSeal.png").convert("RGBA")
    body_mask = Image.new("L", (W, H), 255)
    body_mask.paste(Image.open(foil / "DispatchBody.png").getchannel("A").crop((0, 0, W, seal.height)))
    pages = [Image.new("RGBA", (1024, 1024)) for _ in range((len(pools) + 5) // 6)]
    columns, pitch_x, pitch_y = 5, 224, 326
    lineup = Image.new("RGB", (columns * pitch_x, ((len(pools) + columns - 1) // columns) * pitch_y), "#142032")
    for index, (key, pool) in enumerate(pools.items()):
        spec = PRINTS[key]
        if spec.pet not in pool:
            raise ValueError(f"{key} depicts a pet outside its pool")
        with Image.open(ART / "prints" / (key.lower() + ".jpg")) as master:
            art = print_scene(master, spec, signature(spec, moves, sheets))
        art.alpha_composite(logo, ((W - logo.width) // 2, seal.height - 6))
        title = foil_title(key, spec.accent, font)
        art.alpha_composite(title, ((W - title.width) // 2, H - 59 - title.height + 6))
        body, sealed = wrap_print(art, seal, body_mask)
        sealed.save(output / "covers" / (key + ".png"))
        slot = index % 6
        pages[index // 6].paste(body.resize((332, 492), LANCZOS), (slot % 3 * 336 + 2, slot // 3 * 496 + 2))
        col, row = index % columns, index // columns
        row_count = min(columns, len(pools) - row * columns)
        x = col * pitch_x + (columns - row_count) * pitch_x // 2
        thumb = sealed.resize((204, 301), LANCZOS)
        lineup.paste(thumb, (x + 10, row * pitch_y + 12), thumb)
    for i, page in enumerate(pages, 1):
        page.save(output / f"Wrappers{i}.png")
    lineup.save(output / "WorldOneLineup.jpg", quality=92)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("foil", type=Path, help="DispatchFoil directory")
    parser.add_argument("sheets", type=Path, help="Niagara pet-casts-all-sheets directory")
    parser.add_argument("--font", type=Path, default=Path("C:/Windows/Fonts/impact.ttf"))
    parser.add_argument("--output", type=Path, default=ART)
    args = parser.parse_args()
    bake(args.foil, args.sheets, args.font, args.output)
