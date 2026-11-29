"""Pack a cosmetic Niagara take into Roblox textures, card art and developer product icons.

uv run --with pillow python tools/niagara/pack_cosmetics.py <take dir> <out dir>

Outputs (all PNG, straight alpha):
  body_<aura>.png    1024² 8x8 OneShot flipbook (64 frames, 128 px cells): the aura's motif lick
  ring_<aura>.png    1024² 8x8 OneShot flipbook: the ground ring seen from above
  fx_<name>.png      1024² 8x8 OneShot flipbooks, white for tinting: glow, sparkle, smoke, wisp, bolt, shard, bubble
  trail_<trail>.png  1024x256 ribbon strip, U along the trail (Trail.Texture, TextureMode Stretch)
  strip_<name>.png   white strips for tinting: core (1024x128), glow (1024x256), comet (1024x128)
  card_<id>.png      512² card art: aura elements composited around our figure, the trail's Niagara S-curve
                     capture behind the running figure, or the tonic bottle
  icon_<name>.png    512² developer product icons
manifest.json lists every file with its source frames.
"""

import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFilter

REPO = Path(__file__).resolve().parents[2]
INK = (21, 34, 57, 255)
ICON_ATLAS = Path(r"D:\Roblox\SuperheroPets\hud-art\HUD-icons-cel.png")
ICONS = {"Rebirth": 0, "Shop": 1, "Upgrades": 2, "Cash": 6, "Health": 7, "Power": 8, "Jab": 9, "Wave": 10}
CELL = 128
PAD = 2  # transparent border inside each cell (Roblox flipbook docs: leave spacing between frames)
FX = ["glow", "sparkle", "smoke", "wisp", "bolt", "shard", "bubble"]
AURA_ACCENT = {
    "A01": "sparkle", "A02": "wisp", "A03": "shard", "A04": "sparkle", "A05": "bolt", "A06": "sparkle", "A07": "sparkle",
    "A08": "bubble", "A09": "smoke", "A10": "shard", "A11": "sparkle", "A12": "sparkle", "A13": "wisp", "A14": "sparkle",
}


def frames(folder):
    return [Image.open(f).convert("RGBA") for f in sorted(folder.glob("frame_*.png"))]


def cell(image):
    small = image.resize((CELL, CELL), Image.LANCZOS)
    alpha = small.getchannel("A")
    mask = Image.new("L", (CELL, CELL), 0)
    ImageDraw.Draw(mask).rectangle([PAD, PAD, CELL - 1 - PAD, CELL - 1 - PAD], fill=255)
    small.putalpha(Image.composite(alpha, mask, mask))
    return small


def grid8(images):
    if len(images) != 64:
        raise ValueError(f"expected 64 frames, got {len(images)}")
    sheet = Image.new("RGBA", (CELL * 8, CELL * 8), (0, 0, 0, 0))
    for i, image in enumerate(images):
        sheet.paste(cell(image), ((i % 8) * CELL, (i // 8) * CELL))
    return sheet


def edge_fade(strip, left=0, right=24):
    """Fade the strip's far (tail) end to transparent so the ribbon never ends in a hard edge."""
    alpha = strip.getchannel("A")
    width = strip.width
    ramp = Image.new("L", strip.size, 255)
    draw = ImageDraw.Draw(ramp)
    for x in range(width - right, width):
        draw.line([(x, 0), (x, strip.height)], fill=round(255 * (width - 1 - x) / right))
    for x in range(left):
        draw.line([(x, 0), (x, strip.height)], fill=round(255 * x / left))
    strip = strip.copy()
    strip.putalpha(Image.composite(alpha, Image.new("L", strip.size, 0), ramp))
    return strip


def thicken(strip, gamma=0.72):
    """Lift faint haze and strand edges (alpha ** gamma) so ribbons hold on bright grass (Play check 2026-11-28)."""
    strip = strip.copy()
    strip.putalpha(strip.getchannel("A").point(lambda a: round(255 * (a / 255) ** gamma)))
    return strip


def tint(image, rgb, gain=1.0):
    r, g, b, a = image.split()
    channels = [c.point(lambda v, k=k: min(255, round(v * k * gain / 255))) for c, k in zip((r, g, b), rgb)]
    return Image.merge("RGBA", (*channels, a))


def fade(image, amount):
    r, g, b, a = image.split()
    return Image.merge("RGBA", (r, g, b, a.point(lambda v: round(v * amount))))


def outline(layer, width):
    alpha = layer.getchannel("A").point(lambda a: 255 if a > 40 else 0)
    grown = alpha.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ink = Image.new("RGBA", layer.size, INK)
    ink.putalpha(grown)
    ink.alpha_composite(layer)
    return ink


def figure(size, running):
    """Our blocky toy figure: rounded head, torso, arms and legs, white with an ink outline."""
    scale = 4
    big = size * scale
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    white = (250, 250, 252, 255)
    shade = (214, 222, 236, 255)

    def limb(x, y, w, h, angle, color=white):
        piece = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        ImageDraw.Draw(piece).rounded_rectangle([x - w / 2, y, x + w / 2, y + h], radius=w * 0.28, fill=color)
        piece = piece.rotate(angle, center=(x, y), resample=Image.BICUBIC)
        layer.alpha_composite(piece)

    u = big / 100
    if running:
        lean = -12
        limb(44 * u, 60 * u, 11 * u, 30 * u, -38, shade)      # back leg
        limb(41 * u, 30 * u, 9 * u, 24 * u, 55, shade)        # back arm
        body = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        ImageDraw.Draw(body).rounded_rectangle([35 * u, 30 * u, 61 * u, 62 * u], radius=5 * u, fill=white)
        layer.alpha_composite(body.rotate(lean, center=(48 * u, 46 * u), resample=Image.BICUBIC))
        limb(54 * u, 60 * u, 11 * u, 30 * u, 34)              # front leg
        limb(57 * u, 32 * u, 9 * u, 24 * u, -62)              # front arm
        draw.rounded_rectangle([39 * u, 10 * u, 63 * u, 34 * u], radius=6 * u, fill=white)
    else:
        limb(42 * u, 62 * u, 11 * u, 30 * u, 0, shade)
        limb(58 * u, 62 * u, 11 * u, 30 * u, 0, shade)
        draw.rounded_rectangle([36 * u, 31 * u, 64 * u, 64 * u], radius=5 * u, fill=white)
        limb(31 * u, 33 * u, 9 * u, 28 * u, 8)
        limb(69 * u, 33 * u, 9 * u, 28 * u, -8)
        draw.rounded_rectangle([38 * u, 6 * u, 62 * u, 30 * u], radius=6 * u, fill=white)
    layer = layer.resize((size, size), Image.LANCZOS)
    return outline(layer, max(2, size // 110))


def place(canvas, image, size, cx, cy, squash=1.0):
    """Paste image scaled to size (and squashed vertically) centred on (cx, cy)."""
    piece = image.resize((round(size), max(1, round(size * squash))), Image.LANCZOS)
    canvas.alpha_composite(piece, (round(cx - piece.width / 2), round(cy - piece.height / 2)))


def aura_card(body, ring, fx, item_id, light, deep, size=512):
    """Elements from the aura's own bake arranged the way the game stacks them: ring underfoot, dark smoke
    and glow behind, licks from torso and limbs, the figure, a few licks and the accent in front."""
    card = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    s = size / 512
    cx = size / 2
    place(card, ring[26], 440 * s, cx, 452 * s, squash=0.32)
    place(card, fade(tint(fx["smoke"][22], [c * 0.45 for c in deep]), 0.6), 420 * s, cx, 250 * s)
    place(card, fade(tint(fx["glow"][30], deep), 0.8), 520 * s, cx, 250 * s)
    for index, (x, y, scale) in zip([20, 28, 36, 24, 32, 18, 40], [
        (0, 205, 330), (-78, 255, 270), (78, 255, 270), (-118, 175, 220), (118, 175, 220), (-58, 360, 220), (58, 360, 220)
    ]):
        place(card, body[index], scale * s, cx + x * s, y * s)
    person = figure(round(size * 0.62), running=False)
    card.alpha_composite(person, ((size - person.width) // 2, round(size * 0.20)))
    for index, (x, y, scale) in zip([30, 22], [(-40, 330, 170), (44, 300, 150)]):
        place(card, fade(body[index], 0.55), scale * s, cx + x * s, y * s)
    accent = fx[AURA_ACCENT[item_id]]
    for index, (x, y, scale) in zip([18, 26, 34], [(-150, 120, 90), (160, 210, 80), (-120, 330, 70)]):
        place(card, tint(accent[index], light, 1.0), scale * s, cx + x * s, y * s)
    return card


def trail_card(capture, size=512):
    card = capture.resize((size, size), Image.LANCZOS)
    person = figure(round(size * 0.58), running=True)
    card.alpha_composite(person, (round(size * 0.42), round(size * 0.12)))
    return card


def icon_tile(name, color, size=512):
    atlas = Image.open(ICON_ATLAS).convert("RGBA")
    index = ICONS[name]
    glyph = atlas.crop(((index % 4) * 256, (index // 4) * 256, (index % 4) * 256 + 256, (index // 4) * 256 + 256))
    tile = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(tile).rounded_rectangle([16, 16, size - 16, size - 16], radius=72, fill=color + (255,), outline=INK, width=14)
    glyph = glyph.resize((round(size * 0.74), round(size * 0.74)), Image.LANCZOS)
    tile.alpha_composite(glyph, ((size - glyph.width) // 2, (size - glyph.height) // 2))
    return tile


def card_icon(card, color, size=512):
    tile = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(tile).rounded_rectangle([16, 16, size - 16, size - 16], radius=72, fill=color + (255,), outline=INK, width=14)
    art = card.resize((size - 64, size - 64), Image.LANCZOS)
    tile.alpha_composite(art, (32, 32))
    return tile


def hex_rgb(value):
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def main():
    take, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import types
    sys.modules.setdefault("unreal", types.ModuleType("unreal"))
    sys.modules.setdefault("author_echowing_hit", types.ModuleType("author_echowing_hit"))
    import bake_cosmetics
    catalog = bake_cosmetics.read_catalog()
    manifest = {}

    def save(image, name, source):
        image.save(out / name, optimize=True)
        manifest[name] = {"source": source, "size": list(image.size)}

    fx = {}
    for name in FX:
        fx[name] = frames(take / "fx" / name)
        save(grid8(fx[name]), f"fx_{name}.png", f"fx/{name}")
    for name in ["core", "glow", "comet"]:
        save(thicken(edge_fade(frames(take / "strip" / name)[0])), f"strip_{name}.png", f"strip/{name}")

    for item_id, row in sorted(catalog.items()):
        deep = hex_rgb(row["deep"])
        tile_color = tuple(round(c * 0.55 + 22 * 0.45) for c in deep)
        if item_id.startswith("A"):
            body = frames(take / "body" / item_id)
            ring = frames(take / "ring" / item_id)
            save(grid8(body), f"body_{item_id}.png", f"body/{item_id}")
            save(grid8(ring), f"ring_{item_id}.png", f"ring/{item_id}")
            card = aura_card(body, ring, fx, item_id, hex_rgb(row["light"]), deep)
            save(card, f"card_{item_id}.png", f"body/{item_id} ring/{item_id} fx")
            save(card_icon(card, tile_color), f"icon_{item_id}.png", f"card_{item_id}.png")
        elif item_id.startswith("T"):
            save(thicken(edge_fade(frames(take / "trail" / item_id)[0])), f"trail_{item_id}.png", f"trail/{item_id}")
            card = trail_card(frames(take / "trailcard" / item_id)[0])
            save(card, f"card_{item_id}.png", f"trailcard/{item_id}")
            save(card_icon(card, tile_color), f"icon_{item_id}.png", f"card_{item_id}.png")
        else:
            potion = take / "potion" / item_id
            if potion.exists():
                card = frames(potion)[0].resize((512, 512), Image.LANCZOS)
                save(card, f"card_{item_id}.png", f"potion/{item_id}")
                # Tonic icons get their own prefix: icon_health is the Max Health upgrade.
                save(card_icon(card, tile_color), f"icon_tonic_{item_id}.png", f"card_{item_id}.png")
    # Product icons for the lift, permanent upgrades and rebirth skip come from the HUD icon family.
    for name, glyph, color in [
        ("lift", "Upgrades", (46, 123, 83)),
        ("cash", "Cash", (85, 213, 120)),
        ("health", "Health", (234, 89, 111)),
        ("carry", "Shop", (245, 171, 55)),
        ("crit", "Jab", (245, 196, 81)),
        ("cooldown", "Wave", (80, 174, 236)),
        ("streak", "Power", (164, 112, 237)),
        ("rebirth", "Rebirth", (49, 203, 202)),
    ]:
        save(icon_tile(glyph, color), f"icon_{name}.png", f"HUD-icons-cel:{glyph}")
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"packed {len(manifest)} files into {out}")


if __name__ == "__main__":
    main()
