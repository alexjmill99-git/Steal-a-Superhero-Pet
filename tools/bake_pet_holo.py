"""Bake the pet card masters, Roblox texture pages, and a roster contact sheet.

Run with Pillow and NumPy. Pass the Pet-Design-Atlas portraits directory,
the four-by-three scenery sheet, and an output directory under D:/Roblox/SuperheroPets.
"""

import argparse
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "reference-analysis/build/pet-atlas/designs.json"
MASTER_SIZE = (768, 1024)
CELL_SIZE = (252, 316)
PAGE_SIZE = 1024
PAGE_COLUMNS = 4
PAGE_ROWS = 3
PAGE_CAPACITY = PAGE_COLUMNS * PAGE_ROWS
PITCH = (256, 320)
BACK_SIZE = (252, 376)
COLLECTION_METAL = {
    "Common": "#c4d6f4", "Uncommon": "#72f4ba", "Rare": "#70c9ff",
    "Epic": "#c6a0ff", "Legendary": "#ffda88", "Mythic": "#ff92be",
    "Secret": "#82ecf6", "Ancient": "#f5b994", "Celestial": "#afc2ff",
    "Sovereign": "#ffeead", "Three Tempests": "#bcefe0",
    "Bell Tower Court": "#f0a0cb", "Polar Soundings": "#a9e7ff",
    "Sunfoil Guild": "#ffcd79", "Featured": "#9fffea",
}
SCENE_SPECIES = (
    "S01 S08 S21 S32 S33 S55",                 # Ember canyon
    "S02 S31 S56",                             # Night canyon
    "S03 S07 S16 S18 S53",                     # Crystal grotto
    "S04 S13 S15 S23 S40 L07",                 # Grassland
    "S05 S11 S22 S37 S39",                     # Misty grove
    "S09 S19 S24 S29 S35 S48 L09 L10 L11 L12 L13",  # Tundra
    "S10 S20 S25 S34 S51 S54 L01",             # Thunderstorm
    "S12 S17 S27 S28 S38 S41 S44 S45 S46 S49 L02",  # Coast and currents
    "S14 S26 S30 S42 S58 L03 F01",             # Open sky and ridges
    "S06 S36 S57 L14 L15 L16 L17 L18",         # Sunlit dunes
    "S43 S47 S52",                             # Space
    "S50 L04 L05 L06 L08",                     # Bell tower court
)


def color(hex_value):
    return np.array(ImageColor.getrgb(hex_value), dtype=np.float32)


def spectrum(phase):
    stops = np.array([
        color("#c8b4ff"), color("#94dfff"), color("#8ff3d7"),
        color("#ffe7a8"), color("#f6aacd"), color("#c8b4ff"),
    ])
    band = (phase % 1) * (len(stops) - 1)
    left = band.astype(np.int32)
    mix = (band - left)[..., None]
    return stops[left] * (1 - mix) + stops[left + 1] * mix


def foil_finish(size, metal, seed, underprint=None):
    w, h = size
    x = (np.arange(w, dtype=np.float32)[None, :] + 0.5) / w
    y = (np.arange(h, dtype=np.float32)[:, None] + 0.5) / h
    rng = random.Random(seed)
    cx = 0.50 if underprint is None else rng.uniform(0.42, 0.58)
    phase = rng.random()
    diagonal = x - y * 0.88 + 0.025 * np.sin(y * 8)
    silver = color("#dae4ee") * 0.81 + metal * 0.19
    refraction = spectrum(diagonal * 3.8 + phase)
    # Wide satin reflections sit next to thin, hard specular bands.
    first = diagonal - (0.24 + 0.07 * phase)
    second = diagonal + (0.24 + 0.06 * phase)
    satin = 0.22 * np.exp(-((first + 0.025) / 0.17) ** 2)
    satin += 0.21 * np.exp(-((second - 0.026) / 0.13) ** 2)
    specular = 0.44 * np.exp(-(first / 0.049) ** 2)
    specular += 0.30 * np.exp(-(second / 0.044) ** 2)
    diffracted = 0.31 * np.exp(-((first - 0.052) / 0.047) ** 2)
    diffracted += 0.19 * np.exp(-((second + 0.045) / 0.052) ** 2)
    # An engraved repeating wave catches light where the foil is reflective.
    grooves = 29 * (y + 0.037 * np.sin(2 * np.pi * (x + y * 0.59)))
    grooves += 0.32 * np.sin(2 * np.pi * (x - cx) * 3)
    etched = np.maximum(0, np.cos(2 * np.pi * grooves)) ** 14
    brush = (1 + np.sin((x + y * 0.65) * 618)) * 0.009
    reflection = satin + specular + etched * satin * 0.47 + brush
    if underprint is None:
        base = color("#172139") + metal * 0.066
        pixels = base + silver * reflection[..., None] + refraction * diffracted[..., None]
        exposure = 0.99 - 0.54 * np.clip((y - 0.70) / 0.25, 0, 1) - 0.42 * np.clip((0.26 - y) / 0.26, 0, 1)
    else:
        # Low-opacity reflections cross the printed landscape and pet together.
        base = np.asarray(underprint.convert("RGB"), dtype=np.float32) / 255
        sheen = silver * reflection[..., None] * 0.48 + refraction * diffracted[..., None] * 0.42
        pixels = base * 255 + (1 - base) * sheen
        exposure = 1 - 0.39 * np.clip((y - 0.70) / 0.25, 0, 1) - 0.41 * np.clip((0.24 - y) / 0.24, 0, 1)
    return Image.fromarray(np.clip(pixels * exposure[..., None], 0, 255).astype(np.uint8)).convert("RGBA")


def diamond(draw, x, y, r, ink):
    draw.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=ink)


def engraving(card, seed, back=False):
    w, h = card.size
    linework = Image.new("RGBA", card.size)
    draw = ImageDraw.Draw(linework)
    rng = random.Random(seed)
    for i in range(9):
        y = rng.uniform(0.18, 0.81)
        x = rng.uniform(0.055, 0.29) if i % 2 else rng.uniform(0.71, 0.945)
        radius = rng.choice([3, 5, 6, 9])
        ink = rng.choice([(212, 230, 240, 138), (255, 226, 172, 141), (228, 214, 245, 152)])
        diamond(draw, x * w, y * h, radius, ink)
    edge = 16 if back else 39
    draw.rounded_rectangle((15, edge, w - 16, h - edge - 1), radius=35, outline=(10, 16, 29, 210), width=9)
    draw.rounded_rectangle((19, edge + 4, w - 20, h - edge - 5), radius=32, outline=(213, 226, 239, 154), width=3)
    # Stamped registration details sit inside the rarity rim drawn by the game.
    sides = (0.055, 0.945)
    for x in sides:
        direction = 1 if x < 0.5 else -1
        for y in (0.049, 0.946):
            bend = (x + 0.024 * direction, y)
            end = (x + 0.125 * direction, y)
            tone = (177, 222, 248, 146) if x < 0.5 else (254, 218, 195, 150)
            draw.line([((x - direction * 0.012) * w, (y + 0.031 * (1 if y < 0.5 else -1)) * h),
                       (bend[0] * w, bend[1] * h), (end[0] * w, end[1] * h)], fill=tone, width=3)
            diamond(draw, end[0] * w, y * h, 6, tone)
    if back:
        draw.rounded_rectangle((24, 28, w - 25, h - 29), radius=45, outline=(8, 15, 33, 190), width=15)
        draw.rounded_rectangle((29, 33, w - 30, h - 34), radius=42, outline=(204, 244, 255, 164), width=4)
        for frac in (0.115, 0.885):
            cy = h * frac
            for i, radius in enumerate((6, 13, 6)):
                diamond(draw, w * 0.5 + (i - 1) * 43, cy, radius, (217, 243, 241, 190))
    card.alpha_composite(linework)


def portrait_layout(portrait):
    source = Image.open(portrait).convert("RGBA")
    alpha = source.getchannel("A")
    bounds = alpha.point(lambda a: 255 if a > 22 else 0).getbbox()
    if not bounds or alpha.getextrema()[0] == 255:
        raise ValueError(f"Expected a transparent pet in {portrait}")
    bounds = tuple(max(0, value - 2) if i < 2 else value + 2 for i, value in enumerate(bounds))
    pet = source.crop(bounds)
    w, h = MASTER_SIZE
    # Both the binder and the centered 2:3 pack crop need the full silhouette.
    scale = min(w * 0.79 / pet.width, h * 0.58 / pet.height)
    pet = pet.resize((round(pet.width * scale), round(pet.height * scale)), Image.Resampling.LANCZOS)
    position = ((w - pet.width) // 2, round(h * 0.505 - pet.height / 2))
    return pet, position, bounds, scale


def front(portrait, scenery, collection, seed):
    pet, position, _, _ = portrait_layout(portrait)
    metal = color(COLLECTION_METAL[collection])
    card = scenery.copy()
    mask = Image.new("L", MASTER_SIZE)
    mask.paste(pet.getchannel("A"), position)
    lit_edge = mask.filter(ImageFilter.MaxFilter(5))
    shadow = mask.filter(ImageFilter.GaussianBlur(7))
    shade = Image.new("RGBA", MASTER_SIZE, (5, 10, 24, 0))
    shade.putalpha(shadow.point(lambda a: round(a * 0.78)))
    keyline = Image.new("RGBA", MASTER_SIZE, (*map(int, metal), 0))
    keyline.putalpha(lit_edge.point(lambda a: round(a * 0.39)))
    card.alpha_composite(shade, (0, 10))
    card.alpha_composite(keyline)
    card.alpha_composite(pet, position)
    card = foil_finish(MASTER_SIZE, metal, seed, underprint=card)
    engraving(card, seed)
    return card


def shared_back():
    w, h = (768, 1152)
    card = foil_finish((w, h), color("#a7fff4"), 516)
    engraving(card, 516, back=True)
    stamp = Image.new("RGBA", card.size)
    draw = ImageDraw.Draw(stamp)
    vertices = [(0.5, 0.263), (0.743, 0.358), (0.743, 0.565), (0.67, 0.652),
                (0.5, 0.747), (0.33, 0.652), (0.257, 0.565), (0.257, 0.358)]

    def shield(scale, fill, rim, rim_width):
        points = [((0.5 + (x - 0.5) * scale) * w, (0.5 + (y - 0.5) * scale) * h) for x, y in vertices]
        draw.polygon(points, fill=fill)
        draw.line(points + points[:1], fill=rim, width=rim_width, joint="curve")

    shield(1.10, (9, 20, 38, 208), (10, 19, 37, 230), 21)
    shield(1.075, None, (165, 206, 220, 225), 7)
    shield(1, (14, 34, 59, 255), (230, 251, 255, 244), 3)
    shield(0.886, (21, 50, 79, 255), (100, 173, 180, 172), 3)
    paw = Image.new("L", card.size)
    relief = ImageDraw.Draw(paw)
    for x, y, rx, ry in ((.375, .461, .035, .046), (.454, .416, .039, .051),
                         (.546, .416, .039, .051), (.625, .461, .035, .046)):
        relief.ellipse(((x - rx) * w, (y - ry) * h, (x + rx) * w, (y + ry) * h), fill=255)
    relief.rounded_rectangle((0.391 * w, 0.494 * h, 0.609 * w, 0.624 * h), radius=63, fill=255)
    raised = Image.new("RGBA", card.size, (249, 239, 215, 0))
    raised.putalpha(paw.filter(ImageFilter.MaxFilter(5)))
    stamp.alpha_composite(raised)
    foil = Image.new("RGBA", card.size)
    foil_draw = ImageDraw.Draw(foil)
    for y in range(h):
        t = y / h
        highlight = math.exp(-((t - 0.485) / 0.047) ** 2)
        second = math.exp(-((t - 0.364) / 0.054) ** 2)
        tone = np.clip(color("#9f8d73") + color("#5e7184") * highlight + color("#576373") * second, 0, 255)
        foil_draw.line((0, y, w, y), fill=tuple(map(int, tone)))
    foil.putalpha(paw)
    stamp.alpha_composite(foil)
    draw.polygon([(0.517 * w, 0.508 * h), (0.446 * w, 0.563 * h), (0.493 * w, 0.563 * h),
                  (0.479 * w, 0.610 * h), (0.555 * w, 0.549 * h), (0.509 * w, 0.549 * h)],
                 fill=(25, 51, 81))
    card.alpha_composite(stamp)
    return card


def put_cell(atlas, card, index):
    x = index % PAGE_COLUMNS * PITCH[0]
    y = index // PAGE_COLUMNS * PITCH[1]
    # Duplicate the edge texels into the two-pixel gutter for filtered sampling.
    w, h = card.size
    atlas.paste(card, (x + 2, y + 2))
    for box, dest, size in [
        ((0, 0, w, 1), (x + 2, y), (w, 2)),
        ((0, h - 1, w, h), (x + 2, y + h + 2), (w, 2)),
        ((0, 0, 1, h), (x, y + 2), (2, h)),
        ((w - 1, 0, w, h), (x + w + 2, y + 2), (2, h)),
    ]:
        atlas.paste(card.crop(box).resize(size, Image.Resampling.NEAREST), dest)


def scene_plates(path, ids):
    sheet = Image.open(path).convert("RGBA")
    w, h = sheet.size
    scenes = {}
    for index, members in enumerate(SCENE_SPECIES):
        col, row = index % 4, index // 4
        # Trim the tile seams before the centered portrait crop.
        tile = sheet.crop((col * w // 4 + 4, row * h // 3 + 4, (col + 1) * w // 4 - 4, (row + 1) * h // 3 - 4))
        plate = ImageOps.fit(tile, MASTER_SIZE, Image.Resampling.LANCZOS)
        for pet_id in members.split():
            if pet_id in scenes:
                raise ValueError(f"Multiple scenery assignments for {pet_id}")
            scenes[pet_id] = plate
    if scenes.keys() != set(ids):
        raise ValueError(f"Scenery assignments differ from the roster: {scenes.keys() ^ set(ids)}")
    return scenes


def bake(portraits, scene_atlas, output):
    pets = json.loads(CATALOG.read_text(encoding="utf-8"))["pets"]
    ids = sorted(pets, key=lambda key: ("SLF".index(key[0]), int(key[1:])))
    if {p.stem for p in portraits.glob("*.png")} != set(ids):
        raise ValueError("The portrait directory must cover the complete design catalog.")
    scenes = scene_plates(scene_atlas, ids)
    masters = output / "fronts"
    masters.mkdir(parents=True, exist_ok=True)
    back = shared_back()
    back.save(output / "CardBack.png")
    cards = []
    for index, pet_id in enumerate(ids):
        art = front(portraits / f"{pet_id}.png", scenes[pet_id], pets[pet_id]["collection"], 310 + index * 113)
        art.save(masters / f"{pet_id}.png")
        cards.append(ImageOps.fit(art, CELL_SIZE, Image.Resampling.LANCZOS))
    for start in range(0, len(cards) + 1, PAGE_CAPACITY):
        atlas = Image.new("RGBA", (PAGE_SIZE, PAGE_SIZE))
        page = cards[start:start + PAGE_CAPACITY]
        for index, card in enumerate(page):
            put_cell(atlas, card, index)
        if len(page) < PAGE_CAPACITY:
            # The taller back spans the free cell below it on the final page.
            put_cell(atlas, ImageOps.fit(back, BACK_SIZE, Image.Resampling.LANCZOS), len(page))
        atlas.save(output / f"PetHolo{start // PAGE_CAPACITY + 1:02}.png")

    columns, slot_w, slot_h = 10, 133, 173
    previews = cards + [back]
    labels = [f"{pet_id}  {pets[pet_id]['name']}" for pet_id in ids] + ["Shared pack back"]
    sheet = Image.new("RGB", (columns * slot_w, math.ceil(len(previews) / columns) * slot_h), "#0d1423")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for index, (art, label) in enumerate(zip(previews, labels, strict=True)):
        tile = art.copy()
        tile.thumbnail((111, 142), Image.Resampling.LANCZOS)
        x, y = index % columns * slot_w, index // columns * slot_h
        sheet.paste(tile, (x + (slot_w - tile.width) // 2, y + 6))
        draw.text((x + slot_w / 2, y + 154), label, anchor="mt", fill="#dae6f8", font=font)
    sheet.save(output / "Roster.jpg", quality=94)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("portraits", type=Path)
    parser.add_argument("scenery", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    bake(args.portraits, args.scenery, args.output)
