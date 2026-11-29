"""Bake the tutorial guidance textures: route chevron tile, target arrow and objective check.

Run with Pillow:  uv run --with pillow python tools/bake_tutorial_art.py
Writes PNGs to world/art/Tutorial/. Upload with  node tools/upload_tutorial_art.js

Reference (Fresh 00:49-01:07, 02:02): the route is one flat strip from the avatar's feet to the
target, yellow chevrons with a black outline over a dark translucent band; the target carries a
chunky yellow block arrow with a black outline; a completed objective shows a green check with a
dark outline at the right end of its bar. Shapes are drawn here, not traced.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "world/art/Tutorial"
SS = 4  # supersample

YELLOW = (255, 214, 38, 255)
YELLOW_HI = (255, 236, 120, 255)
INK = (18, 16, 24, 255)
LIME = (110, 232, 92, 255)
LIME_HI = (182, 255, 150, 255)


def downsample(img, size):
    return img.resize(size, Image.LANCZOS)


def route_chevron():
    """Beam tile. Image x runs along the beam (Attachment0 -> Attachment1), y across its width.

    The chevron points toward +x so the strip reads as marching toward the target. The tile is
    256 long x 256 wide; the Beam uses TextureLength = 0.75 x Width so one chevron repeats every
    three-quarters of the strip's width, as in Fresh 01:06.0.
    """
    w = h = 256 * SS
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Dark translucent band across the whole width with soft edges (reference: darker ground band).
    band = Image.new("L", (w, h), 0)
    ImageDraw.Draw(band).rectangle([0, int(h * 0.06), w, int(h * 0.94)], fill=96)
    band = band.filter(ImageFilter.GaussianBlur(h * 0.03))
    img.paste((10, 22, 14, 255), (0, 0), band)
    # Chevron ">" centred, arms thick.
    cx, cy = w * 0.52, h * 0.5
    span, depth, thick = h * 0.36, w * 0.30, h * 0.20

    def chevron(offset, grow):
        t = thick + grow
        tip = (cx + depth / 2 + offset[0], cy + offset[1])
        top = (cx - depth / 2 + offset[0], cy - span + offset[1])
        bot = (cx - depth / 2 + offset[0], cy + span + offset[1])
        # Polygon: outer edge then inner edge offset back by t along x.
        return [
            (top[0] - grow * 0.6, top[1] - grow),
            (tip[0] + grow, tip[1]),
            (bot[0] - grow * 0.6, bot[1] + grow),
            (bot[0] - t, bot[1] + grow),
            (tip[0] - t + grow * 0.2, tip[1]),
            (top[0] - t, top[1] - grow),
        ]

    d = ImageDraw.Draw(img)
    # Drop shadow, outline, fill, highlight.
    shadow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(shadow).polygon(chevron((w * 0.025, h * 0.03), h * 0.035), fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(h * 0.012))
    img.paste((0, 0, 0, 255), (0, 0), shadow)
    d.polygon(chevron((0, 0), h * 0.035), fill=INK)
    d.polygon(chevron((0, 0), 0), fill=YELLOW)
    d.polygon(chevron((-w * 0.012, -h * 0.012), -h * 0.12), fill=YELLOW_HI)
    return downsample(img, (256, 256))


def target_arrow():
    """Down-pointing block arrow (shaft + head), yellow with a black outline and inner highlight."""
    s = 256 * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def arrow(g):
        sw, shaft_top, head_top, head_w, tip = s * 0.17, s * 0.10, s * 0.50, s * 0.36, s * 0.90
        c = s / 2
        return [
            (c - sw - g, shaft_top - g),
            (c + sw + g, shaft_top - g),
            (c + sw + g, head_top - g * 0.4),
            (c + head_w + g * 1.5, head_top - g * 0.4),
            (c, tip + g * 1.6),
            (c - head_w - g * 1.5, head_top - g * 0.4),
            (c - sw - g, head_top - g * 0.4),
        ]

    shadow = Image.new("L", (s, s), 0)
    ImageDraw.Draw(shadow).polygon([(x + s * 0.02, y + s * 0.03) for x, y in arrow(s * 0.05)], fill=130)
    img.paste((0, 0, 0, 255), (0, 0), shadow.filter(ImageFilter.GaussianBlur(s * 0.015)))
    d.polygon(arrow(s * 0.05), fill=INK)
    d.polygon(arrow(0), fill=YELLOW)
    # Highlight on the shaft's left side.
    c = s / 2
    d.polygon([(c - s * 0.12, s * 0.14), (c - s * 0.04, s * 0.14), (c - s * 0.04, s * 0.48), (c - s * 0.12, s * 0.48)],
              fill=YELLOW_HI)
    return downsample(img, (256, 256))


def objective_check():
    """Chunky check mark, lime with dark outline (Fresh 01:00.8)."""
    s = 256 * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [(s * 0.12, s * 0.52), (s * 0.40, s * 0.80), (s * 0.90, s * 0.20)]
    d.line(pts, fill=INK, width=int(s * 0.27), joint="curve")
    for p in (pts[0], pts[2]):
        r = s * 0.135
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=INK)
    d.line(pts, fill=LIME, width=int(s * 0.16), joint="curve")
    for p in (pts[0], pts[2]):
        r = s * 0.08
        d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=LIME)
    d.line([(s * 0.16, s * 0.50), (s * 0.40, s * 0.73)], fill=LIME_HI, width=int(s * 0.05))
    return downsample(img, (256, 256))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in (("RouteChevron", route_chevron), ("TargetArrow", target_arrow), ("ObjectiveCheck", objective_check)):
        path = OUT / f"{name}.png"
        fn().save(path)
        print(path)


if __name__ == "__main__":
    main()
