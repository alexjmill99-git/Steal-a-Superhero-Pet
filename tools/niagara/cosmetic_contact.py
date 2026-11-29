"""Contact sheet of a cosmetic take over grass, sand and dark backgrounds.

uv run --with pillow python tools/niagara/cosmetic_contact.py <take dir> <out.jpg> [element ...]

An element is a capture folder relative to the take (body/A07, ring/A07, fx/sparkle, trail/T08, ...). With no
elements every capture folder is shown. Flipbooks show eight evenly spaced frames; strips and cards show their
single frame.
"""

from pathlib import Path
import sys

from PIL import Image, ImageDraw

BACKS = [(116, 186, 72), (226, 205, 150), (34, 46, 62)]
TILE = 160


def folders(take, names):
    if names:
        return [take / n for n in names]
    return sorted({p.parent for p in take.rglob("frame_00.png")})


def row_images(folder):
    files = sorted(folder.glob("frame_*.png"))
    if len(files) > 1:
        picks = [files[round(i * (len(files) - 1) / 7)] for i in range(8)]
    else:
        picks = files
    return [Image.open(f).convert("RGBA") for f in picks]


def main():
    take, out = Path(sys.argv[1]), Path(sys.argv[2])
    rows = []
    for folder in folders(take, sys.argv[3:]):
        images = row_images(folder)
        if not images:
            continue
        for back in BACKS:
            tiles = []
            for image in images:
                width = TILE * 3 if image.width > image.height else TILE
                height = round(width * image.height / image.width)
                tile = Image.new("RGBA", (width, max(height, 40)), back + (255,))
                tile.alpha_composite(image.resize((width, height), Image.LANCZOS), (0, 0))
                tiles.append(tile)
            line = Image.new("RGB", (sum(t.width for t in tiles) + 140, max(t.height for t in tiles)), (20, 20, 24))
            ImageDraw.Draw(line).text((6, 6), folder.relative_to(take).as_posix(), fill=(240, 240, 240))
            x = 140
            for tile in tiles:
                line.paste(tile.convert("RGB"), (x, 0))
                x += tile.width
            rows.append(line)
    sheet = Image.new("RGB", (max(r.width for r in rows), sum(r.height for r in rows)), (20, 20, 24))
    y = 0
    for line in rows:
        sheet.paste(line, (0, y))
        y += line.height
    sheet.save(out, quality=88)
    print(out, sheet.size)


if __name__ == "__main__":
    main()
