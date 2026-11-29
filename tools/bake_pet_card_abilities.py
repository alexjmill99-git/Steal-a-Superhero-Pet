"""Pack separate card ability art for the 74 pets outside the starter trio.

The atlas work directory supplies the isolated stage art and attachment points.
Starter card motion uses the existing, separate Niagara cast sheets in Roblox.
--effects merges a second effects map over the work directory's map, so recast species
(tools/draw_recast_card_abilities.py) replace their stage art without editing the work directory.
An override entry may also be {"card": [charge.png, full.png]}: two finished 4:5 card layers drawn
against the art the card shows in game. Those are resized into the cell as they are; the attachment
point and the room beside it do not apply, so a hero shape keeps the size it was drawn at.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

from bake_pet_holo import CATALOG, MASTER_SIZE, portrait_layout


CELL = (124, 156)
PITCH = (128, 160)
COLS = 8
CAPACITY = 48
STARTERS = {"S01", "S02", "S03"}


def split_stages(source):
    with Image.open(source) as original:
        art = original.convert("RGBA")
    w, h = art.size
    populated = np.count_nonzero(np.asarray(art.getchannel("A"))[:, ::3] > 45, axis=1)
    mid = min(range(round(h * 0.44), round(h * 0.56)),
              key=lambda row: populated[row] + abs(row - h / 2) * 0.002)
    return art.crop((0, 0, w, mid)), art.crop((0, mid, w, h))


def fit_effect(sprite, attachment, layout, full_power):
    alpha = sprite.getchannel("A")
    bounds = alpha.point(lambda v: 255 if v >= 55 else 0).getbbox()
    if not bounds:
        raise ValueError("Missing ability art")
    left, top, right, bottom = bounds
    crop = sprite.crop((max(0, left - 3), max(0, top - 3), min(sprite.width, right + 3), min(sprite.height, bottom + 3)))
    x, y, direction, *tilt = attachment
    flies_left = direction == "L"
    if flies_left:
        crop = ImageOps.mirror(crop)
    if tilt and tilt[0]:
        angle = tilt[0] if flies_left else -tilt[0]
        crop = crop.rotate(angle, Image.Resampling.BICUBIC, expand=True)

    _, position, portrait_bounds, portrait_scale = layout
    w, h = MASTER_SIZE
    emission_x = position[0] + (x * 5.12 - portrait_bounds[0]) * portrait_scale
    emission_y = position[1] + (y * 5.12 - portrait_bounds[1]) * portrait_scale
    edge = round(w * 0.105)
    width = min(w * (0.48 if full_power else 0.31), max(w * 0.22, emission_x - edge if flies_left else w - edge - emission_x))
    height = h * (0.29 if full_power else 0.20)
    crop.thumbnail((round(width), round(height)), Image.Resampling.LANCZOS)
    pixels = np.asarray(crop.getchannel("A"))
    leading = max(1, round(crop.width * 0.13))
    origin = pixels[:, -leading:] if flies_left else pixels[:, :leading]
    lit = np.where(origin > 110)[0]
    pivot_y = np.median(lit) if lit.size else crop.height * 0.5
    put_x = round(max(edge, min(w - edge - crop.width, emission_x - crop.width if flies_left else emission_x)))
    put_y = round(max(h * 0.21, min(h * 0.81 - crop.height, emission_y - pivot_y)))
    layer = Image.new("RGBA", MASTER_SIZE)
    layer.alpha_composite(crop, (put_x, put_y))
    return ImageOps.fit(layer, CELL, Image.Resampling.LANCZOS)


def card_layer(path):
    with Image.open(path) as image:
        layer = image.convert("RGBA")
    if abs(layer.width * CELL[1] - layer.height * CELL[0]) > layer.height * 0.01:
        raise ValueError(f"{path} is {layer.size}, not a {CELL[0]}:{CELL[1]} card layer")
    return layer.convert("RGBa").resize(CELL, Image.Resampling.LANCZOS).convert("RGBA")


def bake(portraits, work, output, overrides=None):
    pets = json.loads(CATALOG.read_text(encoding="utf-8"))["pets"]
    ids = sorted(set(pets) - STARTERS, key=lambda key: ("SLF".index(key[0]), int(key[1:])))
    effects = json.loads((work / "effects-map.json").read_text(encoding="utf-8"))
    if overrides:
        replaced = json.loads(overrides.read_text(encoding="utf-8"))
        if not set(replaced) <= set(ids):
            raise ValueError(f"Unknown override ids: {sorted(set(replaced) - set(ids))}")
        effects.update(replaced)
    sockets = json.loads((work / "attach.json").read_text(encoding="utf-8"))
    charge, full = [], []
    for pet_id in ids:
        entry = effects[pet_id]
        if isinstance(entry, dict):
            charge.append(card_layer(entry["card"][0]))
            full.append(card_layer(entry["card"][1]))
            continue
        layout = portrait_layout(portraits / f"{pet_id}.png")
        first, second = split_stages(entry)
        charge.append(fit_effect(first, sockets[pet_id], layout, False))
        full.append(fit_effect(second, sockets[pet_id], layout, True))
    cells = charge + full
    for start in range(0, len(cells), CAPACITY):
        page = Image.new("RGBA", (1024, 1024))
        for index, layer in enumerate(cells[start:start + CAPACITY]):
            x = index % COLS * PITCH[0] + 2
            y = index // COLS * PITCH[1] + 2
            page.paste(layer, (x, y))
        page.save(output / f"CardAbility{start // CAPACITY + 1:02}.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("portraits", type=Path)
    parser.add_argument("work", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--effects", type=Path, help="Effects map whose entries replace the work directory's")
    args = parser.parse_args()
    bake(args.portraits, args.work, args.output, args.effects)
