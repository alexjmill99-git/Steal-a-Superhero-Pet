"""Draw the card signature-ability layers for the 27 species recast on 28 November.

Each card shows its signature ability as a separate layer above the scenic art (PetCardAbility.luau):
the charge stage at levels 1-4 and the full stage at level 5, over the whole 4:5 card, at a resting
transparency that falls from 0.50 to 0.08 with level. The art that layer sits on is whatever the card
shows in game: the PaidShopArt painting for L01-L18 and F01, the PaidEditionArt print for edition
species, else the baked holo front. Each layer here is drawn in card space against that art, so the
power sits on the anatomy that casts it: the mace in Macewing's talons, the psi rings on Melonmind's melon.

House look, sized for the ~90 px inventory tile (one card unit is about 0.09 px there): one bold hero
silhouette per stage, a dark 16-unit contour, the saturated palette colour, a lit rim, a white-hot core
and a soft glow in the palette colour. Hero shapes span roughly a quarter to a third of the card width.
Keep shapes inside x 80-920 (the 2:3 pack crop) and the main shape inside y 190-1010 (name and footer).

    uv run --with pillow --with numpy python tools/draw_recast_card_abilities.py OUT_DIR [IDS...]

Writes OUT_DIR/<ID>-charge.png and OUT_DIR/<ID>-full.png (496 x 624, the ability cell at 4x) and
OUT_DIR/effects-map.json, whose {"card": [charge, full]} entries bake_pet_card_abilities.py --effects
places as finished card layers. With no IDs it draws every species with a recipe.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

UNITS = (1000, 1250)  # card space
SS = 2  # supersampling
W, H = UNITS[0] * SS, UNITS[1] * SS
OUTPUT = (496, 624)  # 4 x the 124 x 156 ability cell
INK = "15121F"


def hexc(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), alpha


# -- masks and painting -------------------------------------------------------------------------

def blank() -> Image.Image:
    return Image.new("L", (W, H), 0)


def polygon(points) -> Image.Image:
    mask = blank()
    ImageDraw.Draw(mask).polygon([(x * SS, y * SS) for x, y in points], fill=255)
    return mask


def union(*masks: Image.Image) -> Image.Image:
    out = blank()
    for mask in masks:
        out = ImageChops.lighter(out, mask)
    return out


def minus(a: Image.Image, b: Image.Image) -> Image.Image:
    return ImageChops.subtract(a, b)


def intersect(a: Image.Image, b: Image.Image) -> Image.Image:
    return ImageChops.darker(a, b)


def grow(mask: Image.Image, px: float) -> Image.Image:
    return mask.filter(ImageFilter.GaussianBlur(px * SS * 0.5)).point(lambda v: 255 if v > 10 else 0)


def shrink(mask: Image.Image, px: float) -> Image.Image:
    return ImageChops.invert(grow(ImageChops.invert(mask), px))


def shift(mask: Image.Image, dx: float, dy: float) -> Image.Image:
    return ImageChops.offset(mask, round(dx * SS), round(dy * SS))


def paint(canvas: Image.Image, mask: Image.Image, color) -> None:
    solid = Image.new("RGBA", canvas.size, color[:3] + (255,))
    alpha = mask if len(color) < 4 or color[3] == 255 else mask.point(lambda v: v * color[3] // 255)
    solid.putalpha(alpha)
    canvas.alpha_composite(solid)


def glow(canvas: Image.Image, mask: Image.Image, color, radius: float, strength: float = 0.8) -> None:
    soft = mask.filter(ImageFilter.GaussianBlur(radius * SS)).point(lambda v: min(255, int(v * strength * 1.6)))
    paint(canvas, soft, color)


def hero(canvas, mask, base, shade, light, halo=None, outline=16.0, rim=11.0, halo_radius=26.0, halo_strength=0.75):
    """Glow in the palette colour, dark contour, flat base, shaded lower-right and lit upper-left rims."""
    contour = grow(mask, outline)
    if halo:
        glow(canvas, contour, hexc(halo), halo_radius, halo_strength)
    paint(canvas, contour, hexc(INK))
    paint(canvas, mask, hexc(base))
    paint(canvas, minus(mask, shift(mask, -rim, -rim)), hexc(shade))
    paint(canvas, minus(mask, shift(mask, rim * 0.8, rim * 0.8)), hexc(light))


def hot(canvas, mask, halo="FFFFFF", radius=14.0):
    """White-hot core with a tight glow."""
    glow(canvas, mask, hexc(halo), radius, 0.9)
    paint(canvas, mask, hexc("FFFFFF"))


def accent(canvas, mask, color="FFFFFF", outline=9.0):
    paint(canvas, grow(mask, outline), hexc(INK))
    paint(canvas, mask, hexc(color))


# -- geometry ------------------------------------------------------------------------------------

def place(points, cx, cy, scale=1.0, angle=0.0, flip=False, sy=None):
    """Map local points (unit box, y down) into card space: optional mirror, scale, rotate, move."""
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    sy = scale if sy is None else sy
    out = []
    for x, y in points:
        x = -x if flip else x
        x, y = x * scale, y * sy
        out.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return out


def ellipse_points(cx, cy, rx, ry, angle=0.0, steps=120, a0=0.0, a1=360.0):
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    pts = []
    for i in range(steps + 1 if a1 - a0 < 360 else steps):
        t = math.radians(a0 + (a1 - a0) * i / steps)
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return pts


def ellipse(cx, cy, rx, ry=None, angle=0.0):
    return polygon(ellipse_points(cx, cy, rx, rx if ry is None else ry, angle))


def ring(cx, cy, rx, ry, width, angle=0.0):
    return minus(ellipse(cx, cy, rx, ry, angle), ellipse(cx, cy, max(1, rx - width), max(1, ry - width * ry / rx), angle))


def star(cx, cy, outer, inner, points=5, rotation=-90.0):
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        t = math.radians(rotation + 180 * i / points)
        pts.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return polygon(pts)


def sparkle(cx, cy, r, thin=0.2, rotation=-90.0):
    return star(cx, cy, r, r * thin, 4, rotation)


def stroke(points, width, cap=True):
    """A polyline of varying width; width is a number or a function of t in [0, 1]."""
    n = len(points)
    fn = width if callable(width) else (lambda t: width)
    left, right = [], []
    for i, (x, y) in enumerate(points):
        a = points[max(0, i - 1)]
        b = points[min(n - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1
        nx, ny = -dy / length, dx / length
        w = fn(i / (n - 1)) / 2
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    mask = polygon(left + right[::-1])
    if cap:
        for i in (0, n - 1):
            w = fn(i / (n - 1)) / 2
            if w > 1:
                mask = union(mask, ellipse(points[i][0], points[i][1], w, w))
    return mask


def bezier(p0, p1, p2, p3, steps=60):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def arc(cx, cy, r, a0, a1, squash=1.0, angle=0.0, steps=90):
    return ellipse_points(cx, cy, r, r * squash, angle, steps, a0, a1)


def crescent(cx, cy, r, width, start, end, squash=1.0, power=0.8):
    """A sweeping band that is widest in the middle and tapers to points (a swing arc)."""
    steps = 90
    outer, inner = [], []
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(start + (end - start) * t)
        w = width * math.sin(math.pi * t) ** power
        outer.append((cx + r * math.cos(a), cy + r * math.sin(a) * squash))
        inner.append((cx + (r - w) * math.cos(a), cy + (r - w) * math.sin(a) * squash))
    return polygon(outer + inner[::-1])


def taper(a, b):
    return lambda t: a + (b - a) * t


def swell(peak, floor=0.0):
    return lambda t: floor + (peak - floor) * math.sin(math.pi * min(1, max(0, t))) ** 0.7


def lerp(p, q, t):
    return p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t


def twinkles(canvas, spots, color="FFFFFF"):
    for x, y, r in spots:
        accent(canvas, sparkle(x, y, r), color, outline=6)


# -- hero shapes ---------------------------------------------------------------------------------

def mace(canvas, grip, head, r, gold=("F6B21C", "9A5A0C", "FFE58A"), halo="FFC23A", core=True):
    """A flanged gold mace from a grip point to a head of radius r, with a white-hot head."""
    ang = math.atan2(head[1] - grip[1], head[0] - grip[0])
    haft = stroke([lerp(grip, head, t / 10) for t in range(11)], r * 0.36)
    hero(canvas, haft, "B9C2D2", "56607A", "F4F7FF", outline=13, rim=6)
    wrap = stroke([lerp(grip, head, t / 10) for t in range(0, 4)], r * 0.46)
    hero(canvas, wrap, "7B3F22", "3F1E10", "B66E46", outline=13, rim=5)
    flanges = blank()
    for k in range(6):
        t = ang + math.radians(60 * k)
        tip = (head[0] + math.cos(t) * r * 1.5, head[1] + math.sin(t) * r * 1.5)
        a = (head[0] + math.cos(t + 0.5) * r * 0.8, head[1] + math.sin(t + 0.5) * r * 0.8)
        b = (head[0] + math.cos(t - 0.5) * r * 0.8, head[1] + math.sin(t - 0.5) * r * 0.8)
        flanges = union(flanges, polygon([a, tip, b]))
    body = union(flanges, ellipse(head[0], head[1], r, r))
    hero(canvas, body, gold[0], gold[1], gold[2], halo=halo, outline=17, rim=12, halo_radius=30)
    paint(canvas, ring(head[0], head[1], r * 0.72, r * 0.72, r * 0.16), hexc(gold[1]))
    if core:
        hot(canvas, ellipse(head[0], head[1], r * 0.42, r * 0.42), "FFF3B0", 16)
    paint(canvas, ellipse(head[0] - r * 0.5, head[1] - r * 0.52, r * 0.2, r * 0.11, -35), hexc("FFFFFF"))


def shell_disc(canvas, cx, cy, r, tilt, halo="FFD15A", spin=True):
    """Shellsling's shell as a thrown shield: a domed amber disc seen at an angle, star-white rim."""
    ry = r * 0.6
    body = ellipse(cx, cy, r, ry, tilt)
    hero(canvas, body, "D98A26", "8A4B14", "FFC968", halo=halo, outline=17, rim=12, halo_radius=30)
    # rim light: the bright star-white band on the leading edge
    rim = ring(cx, cy, r, ry, r * 0.15, tilt)
    paint(canvas, rim, hexc("FFF4DA"))
    paint(canvas, intersect(rim, shift(body, r * 0.25, r * 0.25)), hexc("FFFFFF"))
    # scute ring and a few bold seams
    paint(canvas, ring(cx, cy, r * 0.66, ry * 0.66, r * 0.07, tilt), hexc("5A3010"))
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    for k in range(6):
        t = math.radians(30 + 60 * k)
        p = [(r * f * math.cos(t), ry * f * math.sin(t)) for f in (0.66, 0.86)]
        seam = stroke([(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in p], r * 0.07, cap=False)
        paint(canvas, seam, hexc("5A3010"))
    emblem = star(cx, cy, r * 0.4, r * 0.17, 5, -90 + tilt)
    hot(canvas, emblem, "FFE7A0", 12)
    paint(canvas, ellipse(cx - r * 0.45, cy - ry * 0.5, r * 0.18, ry * 0.09, tilt - 18), hexc("FFFFFF"))
    if spin:
        for a0, a1 in ((200, 250), (20, 70)):
            band = crescent(cx, cy, r * 1.22, r * 0.12, a0 + tilt, a1 + tilt, squash=0.62)
            accent(canvas, band, "FFF4DA", outline=7)


def ring_burst(canvas, cx, cy, r, color, core="FFFFFF", spikes=8):
    glow(canvas, ellipse(cx, cy, r, r), hexc(color), r * 0.35, 0.6)
    band = ring(cx, cy, r, r, r * 0.28)
    hero(canvas, band, core, color, "FFFFFF", outline=12, rim=4)
    for k in range(spikes):
        a = math.radians(22.5 + 360 / spikes * k)
        length = r * (0.55 if k % 2 else 0.9)
        p0 = (cx + math.cos(a) * r * 1.15, cy + math.sin(a) * r * 1.15)
        p1 = (p0[0] + math.cos(a) * length, p0[1] + math.sin(a) * length)
        spike = stroke([lerp(p0, p1, t / 8) for t in range(9)], taper(r * 0.22, 2), cap=False)
        accent(canvas, spike, core, outline=8)


def psi_arcs(canvas, cx, cy, radii, a0, a1, squash, width, fill="FF4FAE", deep="A3166A", light="FFC2E3", halo="5CF0FF"):
    """Concentric thought rings: bold pink bands with a white-hot inner line and a cyan halo."""
    for k, r in enumerate(radii):
        pts = arc(cx, cy, r, a0, a1, squash)
        band = stroke(pts, swell(width, width * 0.55))
        hero(canvas, band, fill, deep, light, halo=halo, outline=14, rim=7, halo_radius=22, halo_strength=0.8)
        inner = stroke(arc(cx, cy, r, a0 + 8, a1 - 8, squash), swell(width * 0.36, 2))
        paint(canvas, inner, hexc("FFFFFF"))


def hexagon_points(cx, cy, r, rotation=0.0):
    return [(cx + r * math.cos(math.radians(rotation + 60 * k)), cy + r * math.sin(math.radians(rotation + 60 * k))) for k in range(6)]


def hex_lines(mask, cell, canvas, color, width=7.0):
    """Paint a honeycomb of cell-radius hexagons, clipped inside mask (a force-field pane)."""
    lines = blank()
    draw = ImageDraw.Draw(lines)
    dx, dy = cell * 1.5, cell * math.sqrt(3)
    for i in range(-1, int(UNITS[0] / dx) + 2):
        for j in range(-1, int(UNITS[1] / dy) + 2):
            cx, cy = i * dx, j * dy + (dy / 2 if i % 2 else 0)
            pts = [(x * SS, y * SS) for x, y in hexagon_points(cx, cy, cell)]
            draw.line(pts + [pts[0]], fill=255, width=round(width * SS))
    paint(canvas, intersect(lines, shrink(mask, 4)), hexc(color))


def surfboard(cx, cy, length, width, angle):
    pts = []
    for i in range(41):
        x = -1 + 2 * i / 40
        y = width / 2 * (math.sqrt(max(0.0, 1 - x * x)) if x < 0.2 else math.sqrt(0.96) * (1 - (x - 0.2) / 0.8) ** 0.75)
        pts.append((x * length / 2, -y))
    pts += [(x, -y) for x, y in pts[::-1]]
    return polygon(place(pts, cx, cy, 1.0, angle))


def tentacle(canvas, base, tip, bend, width, curl=1.0, colors=("2F55D8", "15297A", "7D97FF"), sucker="FFC94D"):
    """A tapered tentacle from base to a curled tip, with gold suckers along one edge."""
    c1 = lerp(base, tip, 0.35)
    c1 = (c1[0] + bend[0], c1[1] + bend[1])
    c2 = lerp(base, tip, 0.75)
    c2 = (c2[0] + bend[0] * 0.6, c2[1] + bend[1] * 0.6)
    pts = bezier(base, c1, c2, tip, 70)
    ang = math.atan2(tip[1] - c2[1], tip[0] - c2[0])
    r = width * 0.55
    centre = (tip[0] + math.cos(ang + curl * math.pi / 2) * r, tip[1] + math.sin(ang + curl * math.pi / 2) * r)
    for k in range(1, 18):
        a = ang - curl * math.pi / 2 + curl * k * math.radians(14)
        pts.append((centre[0] + math.cos(a) * r * (1 - k / 30), centre[1] + math.sin(a) * r * (1 - k / 30)))
    body = stroke(pts, lambda t: width * (1 - t) ** 0.8 + 8)
    hero(canvas, body, colors[0], colors[1], colors[2], halo=None, outline=15, rim=10)
    for k in range(4, 60, 9):
        x, y = pts[k]
        w = width * (1 - k / len(pts)) ** 0.8
        ax, ay = pts[k + 1][0] - x, pts[k + 1][1] - y
        n = math.hypot(ax, ay) or 1
        nx, ny = -ay / n * curl, ax / n * curl
        paint(canvas, ellipse(x + nx * w * 0.22, y + ny * w * 0.22, w * 0.16, w * 0.16), hexc(sucker))


def arrow(canvas, tail, tip, width, head="FF2E3E", fletch="FF2E3E", shaft="F4F1EA"):
    ang = math.atan2(tip[1] - tail[1], tip[0] - tail[0])
    ca, sa = math.cos(ang), math.sin(ang)
    neck = (tip[0] - ca * width * 2.6, tip[1] - sa * width * 2.6)
    hero(canvas, stroke([lerp(tail, neck, t / 8) for t in range(9)], width * 0.55), shaft, "9C968C", "FFFFFF", outline=13, rim=5)
    nx, ny = -sa, ca
    tri = polygon([tip, (neck[0] + nx * width * 1.3, neck[1] + ny * width * 1.3), (neck[0] - ca * width * 0.4, neck[1] - sa * width * 0.4),
                   (neck[0] - nx * width * 1.3, neck[1] - ny * width * 1.3)])
    hero(canvas, tri, head, "8E0E1A", "FF9AA2", halo="FF5A4A", outline=15, rim=8)
    for side in (1, -1):
        base = (tail[0] + ca * width * 0.4, tail[1] + sa * width * 0.4)
        vane = polygon([base, (base[0] + ca * width * 2.4, base[1] + sa * width * 2.4),
                        (base[0] + ca * width * 1.2 + nx * side * width * 1.1, base[1] + sa * width * 1.2 + ny * side * width * 1.1),
                        (base[0] - ca * width * 0.6 + nx * side * width * 1.2, base[1] - sa * width * 0.6 + ny * side * width * 1.2)])
        hero(canvas, vane, fletch, "8E0E1A", "FF9AA2", outline=12, rim=5)


def burst(canvas, cx, cy, r, points, fill, deep, light, halo, rotation=-90.0, inner=0.55):
    shape = star(cx, cy, r, r * inner, points, rotation)
    hero(canvas, shape, fill, deep, light, halo=halo, outline=15, rim=9)
    hot(canvas, star(cx, cy, r * 0.55, r * 0.3, points, rotation), light, 16)


def die(canvas, cx, cy, size, angle, pips, face="FFFFFF", pip="15121F", rim="E8132B"):
    half = size / 2
    corner = size * 0.18
    pts = []
    for qx, qy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        ccx, ccy = qx * (half - corner), qy * (half - corner)
        for k in range(7):
            a = math.radians(a0 + 15 * k)
            pts.append((ccx + math.cos(a) * corner, ccy + math.sin(a) * corner))
    body = polygon(place(pts, cx, cy, 1.0, angle))
    hero(canvas, body, face, "B8B3C8", "FFFFFF", halo=rim, outline=15, rim=8, halo_radius=20)
    spots = {1: [(0, 0)], 2: [(-1, -1), (1, 1)], 3: [(-1, -1), (0, 0), (1, 1)], 4: [(-1, -1), (1, -1), (-1, 1), (1, 1)],
             5: [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)], 6: [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)]}[pips]
    for x, y in place([(x * size * 0.27, y * size * 0.27) for x, y in spots], cx, cy, 1.0, angle):
        paint(canvas, ellipse(x, y, size * (0.13 if pips == 1 else 0.09)), hexc(rim if pips == 1 else pip))


def roulette(canvas, cx, cy, r, spin=0.0):
    hero(canvas, ellipse(cx, cy, r), "E0A63A", "8A5A12", "FFE29A", halo="FFC24A", outline=16, rim=9)
    for k in range(12):
        wedge = polygon([(cx, cy)] + arc(cx, cy, r * 0.8, spin + 30 * k, spin + 30 * (k + 1), steps=12))
        paint(canvas, wedge, hexc("E01B2F" if k % 2 == 0 else "1C1820"))
    paint(canvas, ring(cx, cy, r * 0.8, r * 0.8, r * 0.05), hexc("FFE29A"))
    for k in range(12):
        a = math.radians(spin + 30 * k)
        spoke = [(cx + math.cos(a) * r * 0.36, cy + math.sin(a) * r * 0.36), (cx + math.cos(a) * r * 0.8, cy + math.sin(a) * r * 0.8)]
        paint(canvas, stroke(spoke, r * 0.03, cap=False), hexc("FFE29A"))
    hero(canvas, ellipse(cx, cy, r * 0.36), "E0A63A", "8A5A12", "FFE29A", outline=8, rim=5)
    hot(canvas, ellipse(cx, cy, r * 0.16), "FFE29A", 10)
    ball = math.radians(spin + 300)
    accent(canvas, ellipse(cx + math.cos(ball) * r * 0.66, cy + math.sin(ball) * r * 0.66, r * 0.09), "FFFFFF", outline=6)
    pointer = polygon([(cx, cy - r * 0.78), (cx - r * 0.16, cy - r * 1.18), (cx + r * 0.16, cy - r * 1.18)])
    hero(canvas, pointer, "FFFFFF", "B8B3C8", "FFFFFF", outline=10, rim=4)


def spiral_path(cx, cy, r, turns=2.5, start=0.0, squash=1.0, steps=160):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(start) + 2 * math.pi * turns * t
        rr = r * (0.08 + 0.92 * t)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a) * squash))
    return pts


def bolt(points, width):
    """A lightning bolt: a zigzag polyline that tapers from width to a third of it."""
    return stroke(points, taper(width, width * 0.35), cap=False)


def zigzag(p0, p1, kinks=5, amp=40.0, seed=0):
    out = [p0]
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    length = math.hypot(dx, dy) or 1
    nx, ny = -dy / length, dx / length
    for k in range(1, kinks):
        t = k / kinks
        side = (1 if (k + seed) % 2 else -1) * amp * (0.6 + 0.4 * ((k * 7 + seed) % 3) / 2)
        out.append((p0[0] + dx * t + nx * side, p0[1] + dy * t + ny * side))
    out.append(p1)
    return out


def lightning(canvas, p0, p1, width, kinks=5, amp=40.0, seed=0):
    path = zigzag(p0, p1, kinks, amp, seed)
    mask = bolt(path, width)
    glow(canvas, mask, hexc("7FD4FF"), 22, 1.0)
    paint(canvas, grow(mask, 9), hexc(INK))
    paint(canvas, mask, hexc("BFEAFF"))
    paint(canvas, bolt(path, width * 0.5), hexc("FFFFFF"))


def shape(local, cx, cy, s, angle=0.0, flip=False):
    return polygon(place(local, cx, cy, s, angle, flip))


# Moonphase's own pose seen head-on: wide wings lifting at the tips, cephalic lobes below.
MANTA = [(0, -0.12), (0.22, -0.1), (0.5, -0.2), (0.78, -0.38), (1.0, -0.62), (0.9, -0.3), (0.7, -0.05), (0.42, 0.1),
         (0.2, 0.22), (0.12, 0.36), (0.04, 0.26), (-0.04, 0.26), (-0.12, 0.36), (-0.2, 0.22), (-0.42, 0.1), (-0.7, -0.05),
         (-0.9, -0.3), (-1.0, -0.62), (-0.78, -0.38), (-0.5, -0.2), (-0.22, -0.1)]

DRAGON = [(-1.0, 0.0), (-0.9, -0.35), (-0.3, -0.52), (0.55, -0.34), (0.95, -0.2), (0.88, -0.02), (0.1, 0.04), (0.8, 0.26),
          (0.72, 0.42), (-0.2, 0.42), (-0.9, 0.55)]
DRAGON_HORNS = [[(-0.35, -0.46), (-1.35, -0.95), (-0.65, -0.38)], [(-0.62, -0.4), (-1.5, -0.55), (-0.85, -0.26)]]
DRAGON_MANE = [[(-0.95, -0.2), (-1.35, -0.1), (-0.98, 0.05)], [(-0.95, 0.12), (-1.4, 0.3), (-0.95, 0.32)],
               [(-0.9, 0.38), (-1.3, 0.62), (-0.82, 0.52)]]

TREX = [(-1.0, -0.2), (-0.5, -0.5), (0.1, -0.46), (0.85, -0.3), (1.0, -0.12), (0.9, 0.0), (-0.25, 0.05), (0.75, 0.3),
        (0.62, 0.46), (-0.3, 0.42), (-0.95, 0.58)]

RHINO = [(-1.0, -0.3), (-0.8, -0.68), (-0.65, -0.36), (-0.1, -0.4), (0.22, -0.38), (0.3, -0.64), (0.42, -0.34),
         (0.55, -0.27), (0.86, -0.95), (0.98, -0.12), (1.02, 0.16), (0.8, 0.34), (0.2, 0.46), (-0.9, 0.56)]

FLAME = [(0, -1.0), (0.18, -0.55), (0.34, -0.72), (0.38, -0.3), (0.5, -0.05), (0.5, 0.25), (0.35, 0.5), (0, 0.6),
         (-0.35, 0.5), (-0.5, 0.25), (-0.5, -0.05), (-0.36, -0.42), (-0.25, -0.64), (-0.12, -0.45)]

PHOENIX_BODY = [(0.45, -0.42), (0.3, -0.18), (0.18, 0.1), (-0.05, 0.36), (-0.2, 0.3), (-0.12, 0.05), (0.1, -0.25), (0.3, -0.5)]
PHOENIX_WING_BACK = [(-0.02, -0.06), (-0.3, -0.5), (-0.78, -0.98), (-0.92, -0.72), (-0.72, -0.62), (-0.88, -0.42),
                     (-0.62, -0.32), (-0.74, -0.12), (-0.3, 0.06)]
PHOENIX_WING_FRONT = [(0.16, -0.06), (0.36, -0.56), (0.82, -0.98), (0.98, -0.72), (0.76, -0.6), (0.92, -0.42),
                      (0.64, -0.3), (0.74, -0.1), (0.3, 0.06)]

SHARD = [(0, -1), (0.42, -0.35), (0.3, 0.6), (0, 1), (-0.36, 0.4), (-0.4, -0.45)]


def ghost_manta(canvas, cx, cy, s, angle=0.0, ripple=True):
    """An intangible after-image of the manta: silver, see-through, with a bold glowing contour."""
    body = shape(MANTA, cx, cy, s, angle)
    if ripple:
        for k, (y, x0, x1) in enumerate(((0.05, 0.55, 1.05), (0.22, 0.4, 0.9), (-0.12, 0.85, 1.2))):
            for side in (-1, 1):
                streak = stroke(place([(side * x0, y), (side * x1, y + 0.02)], cx, cy, s, angle), taper(14, 4) if side > 0 else taper(4, 14))
                accent(canvas, streak, "DDEBFF", outline=6)
    glow(canvas, body, hexc("A9CBFF"), 28, 1.0)
    paint(canvas, grow(body, 16), hexc(INK))
    paint(canvas, grow(body, 8), hexc("CFE3FF"))
    paint(canvas, body, hexc("EEF5FF", 150))
    inner = shape([(x * 0.6, y * 0.6 - 0.02) for x, y in MANTA], cx, cy, s, angle)
    paint(canvas, minus(grow(inner, 6), inner), hexc("FFFFFF"))
    for x, y in place([(-0.1, 0.12), (0.1, 0.12)], cx, cy, s, angle):
        hot(canvas, ellipse(x, y, s * 0.045), "BFD9FF", 8)


def dragon_head(canvas, cx, cy, s, flip=False, colors=("8CFFCB", "0C7A52", "E8FFF4"), halo="9DFFD2"):
    head = shape(DRAGON, cx, cy, s, 0, flip)
    horns = union(*[shape(h, cx, cy, s, 0, flip) for h in DRAGON_HORNS])
    mane = union(*[shape(m, cx, cy, s, 0, flip) for m in DRAGON_MANE])
    hero(canvas, union(horns, mane), "FFD45A", "8A5A0A", "FFF4C2", halo=halo, outline=14, rim=7)
    hero(canvas, head, *colors, halo=halo, outline=17, rim=12, halo_radius=30)
    teeth = blank()
    for k in range(5):
        x0 = 0.18 + 0.14 * k
        teeth = union(teeth, shape([(x0, 0.0), (x0 + 0.07, 0.0), (x0 + 0.035, 0.14)], cx, cy, s, 0, flip))
        teeth = union(teeth, shape([(x0 + 0.02, 0.3 - 0.02 * k), (x0 + 0.09, 0.28 - 0.02 * k), (x0 + 0.055, 0.16 - 0.02 * k)], cx, cy, s, 0, flip))
    paint(canvas, teeth, hexc("FFFFFF"))
    whisker = stroke(place(bezier((0.86, -0.12), (0.5, 0.25), (0.0, 0.55), (-0.7, 0.75), 40), cx, cy, s, 0, flip), taper(26, 4))
    hero(canvas, whisker, "E8FFF4", "0C7A52", "FFFFFF", outline=10, rim=4)
    eye = shape([(-0.12, -0.26), (0.08, -0.32), (0.12, -0.22), (-0.06, -0.18)], cx, cy, s, 0, flip)
    hot(canvas, eye, "FFFFFF", 10)


def beast_head(canvas, local, cx, cy, s, eye, teeth_from=None, colors=("A6FFC2", "1E7A44", "F0FFF4"), halo="C8FFD8"):
    head = shape(local, cx, cy, s, 0, False)
    hero(canvas, head, *colors, halo=halo, outline=17, rim=12, halo_radius=30)
    if teeth_from:
        teeth = blank()
        x0, x1, y_up, y_low = teeth_from
        n = 5
        for k in range(n):
            x = x0 + (x1 - x0) * k / n
            teeth = union(teeth, shape([(x, y_up), (x + 0.09, y_up), (x + 0.045, y_up + 0.15)], cx, cy, s))
            teeth = union(teeth, shape([(x + 0.03, y_low), (x + 0.12, y_low - 0.01), (x + 0.075, y_low - 0.15)], cx, cy, s))
        paint(canvas, teeth, hexc("FFFFFF"))
    ex, ey = place([eye], cx, cy, s)[0]
    hot(canvas, ellipse(ex, ey, s * 0.09, s * 0.06), "FFFFFF", 10)
    brow = stroke(place([(eye[0] - 0.14, eye[1] - 0.14), (eye[0] + 0.16, eye[1] - 0.06)], cx, cy, s), s * 0.07)
    paint(canvas, brow, hexc(INK))


def anger_vein(canvas, cx, cy, R, fill="FF2A3A", deep="8E0010", light="FFB8BE", halo="FF5A5A"):
    """The cross-popping vein mark: four curved L-brackets whose rounded corners point at the centre,
    leaving a plus-shaped gap between them."""
    g = R * 0.2
    pieces, cores = [], []
    for k in range(4):
        a = math.radians(90 * k)
        ca, sa = math.cos(a), math.sin(a)
        rot = lambda x, y: (cx + x * ca - y * sa, cy + x * sa + y * ca)
        pts = [rot(x, y) for x, y in bezier((g, R), (g, g * 0.9), (g * 0.9, g), (R, g), 40)]
        pieces.append(stroke(pts, R * 0.3))
        cores.append(stroke(pts[6:-6], R * 0.1, cap=False))
    mask = union(*pieces)
    hero(canvas, mask, fill, deep, light, halo=halo, outline=16, rim=9)
    paint(canvas, union(*cores), hexc("FFFFFF"))


def heal_plus(canvas, cx, cy, r):
    a, b = r, r * 0.36
    plus = polygon([(cx - b, cy - a), (cx + b, cy - a), (cx + b, cy - b), (cx + a, cy - b), (cx + a, cy + b), (cx + b, cy + b),
                    (cx + b, cy + a), (cx - b, cy + a), (cx - b, cy + b), (cx - a, cy + b), (cx - a, cy - b), (cx - b, cy - b)])
    hero(canvas, plus, "FF5FA2", "A01C55", "FFD0E4", halo="7DFFB0", outline=17, rim=11, halo_radius=30)
    hot(canvas, polygon([(cx - b * 0.4, cy - a * 0.7), (cx + b * 0.4, cy - a * 0.7), (cx + b * 0.4, cy + a * 0.7), (cx - b * 0.4, cy + a * 0.7)]), "FFD0E4", 10)


def leaf(canvas, cx, cy, size, angle):
    pts = [(-1, 0), (-0.4, -0.45), (0.3, -0.42), (1, 0), (0.3, 0.42), (-0.4, 0.45)]
    hero(canvas, shape(pts, cx, cy, size, angle), "6BFF8E", "17803A", "D8FFE2", outline=10, rim=5)


def axo_head(canvas, base, head, r):
    neck = stroke(bezier(base, (base[0], base[1] - 120), (head[0], head[1] + 160), head, 40), taper(r * 0.85, r * 0.6))
    hero(canvas, neck, "FFB3C7", "C9587A", "FFE4EC", halo="FF8CC0", outline=15, rim=9)
    for side in (-1, 1):
        for k, (ang, ln) in enumerate(((-35, 1.25), (0, 1.35), (35, 1.2))):
            a = math.radians((180 if side < 0 else 0) + side * ang)
            p0 = (head[0] + math.cos(a) * r * 0.75, head[1] + math.sin(a) * r * 0.6)
            p1 = (head[0] + math.cos(a) * r * (0.75 + ln * 0.6), head[1] + math.sin(a) * r * (0.6 + ln * 0.5) - r * 0.25)
            frill = stroke(bezier(p0, lerp(p0, p1, 0.33), lerp(p0, p1, 0.66), p1, 12), taper(r * 0.32, 4))
            hero(canvas, frill, "FF4F9A", "A3155A", "FFC0DC", outline=10, rim=4)
    face = ellipse(head[0], head[1], r, r * 0.82)
    hero(canvas, face, "FFB3C7", "C9587A", "FFE4EC", halo="FF8CC0", outline=15, rim=9)
    for side in (-1, 1):
        paint(canvas, ellipse(head[0] + side * r * 0.42, head[1] - r * 0.1, r * 0.13, r * 0.15), hexc(INK))
        paint(canvas, ellipse(head[0] + side * r * 0.38, head[1] - r * 0.16, r * 0.05, r * 0.05), hexc("FFFFFF"))
    paint(canvas, stroke(arc(head[0], head[1] + r * 0.12, r * 0.38, 20, 160, 0.7), r * 0.08), hexc(INK))


def bell_hammer(canvas, grip, head, size):
    ang = math.degrees(math.atan2(head[1] - grip[1], head[0] - grip[0]))
    hero(canvas, stroke([lerp(grip, head, t / 10) for t in range(11)], size * 0.2), "6E4A2E", "3A2414", "A87850", outline=13, rim=5)
    wrap = stroke([lerp(grip, head, t / 10) for t in range(0, 4)], size * 0.26)
    hero(canvas, wrap, "D08A3A", "7A4314", "FFD08A", outline=12, rim=5)
    block = [(-0.55, -0.32), (0.25, -0.32), (0.42, -0.5), (0.62, -0.56), (0.62, 0.56), (0.42, 0.5), (0.25, 0.32), (-0.55, 0.32)]
    body = shape(block, head[0], head[1], size, ang + 90)
    hero(canvas, body, "D8913E", "7A4314", "FFDA9A", halo="7FD4FF", outline=17, rim=12, halo_radius=28)
    for f in (-0.2, 0.15):
        band = shape([(f - 0.04, -0.33), (f + 0.04, -0.33), (f + 0.04, 0.33), (f - 0.04, 0.33)], head[0], head[1], size, ang + 90)
        paint(canvas, band, hexc("7A4314"))
    rim = shape([(0.55, -0.56), (0.66, -0.56), (0.66, 0.56), (0.55, 0.56)], head[0], head[1], size, ang + 90)
    hot(canvas, rim, "BFEAFF", 12)


def drone(canvas, cx, cy, s, angle=0.0):
    """A quad drone seen from above: steel body with a russet stripe, blurred rotors, a jet-blue eye."""
    for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        p = place([(sx * 0.62, sy * 0.4)], cx, cy, s, angle)[0]
        hero(canvas, stroke([(cx, cy), p], s * 0.14), "9AA5B8", "3E4658", "E6ECF5", outline=11, rim=4)
        disc = ellipse(p[0], p[1], s * 0.32, s * 0.13, angle)
        paint(canvas, grow(disc, 9), hexc(INK))
        paint(canvas, disc, hexc("EAF4FF", 190))
        paint(canvas, ring(p[0], p[1], s * 0.32, s * 0.13, s * 0.05, angle), hexc("FFFFFF"))
        paint(canvas, ellipse(p[0], p[1], s * 0.06, s * 0.06), hexc("3E4658"))
    body = shape([(-0.42, -0.2), (0.26, -0.24), (0.52, 0), (0.26, 0.24), (-0.42, 0.2), (-0.54, 0)], cx, cy, s, angle)
    hero(canvas, body, "9AA5B8", "3E4658", "E6ECF5", halo="FFFFFF", outline=16, rim=9, halo_radius=22, halo_strength=0.6)
    paint(canvas, intersect(body, shape([(-0.3, -0.3), (-0.12, -0.3), (-0.12, 0.3), (-0.3, 0.3)], cx, cy, s, angle)), hexc("C2552A"))
    ex, ey = place([(0.3, 0)], cx, cy, s, angle)[0]
    hot(canvas, ellipse(ex, ey, s * 0.11, s * 0.11), "38B6FF", 16)
    paint(canvas, ellipse(ex, ey, s * 0.065, s * 0.065), hexc("38B6FF"))


def jet_flame(canvas, nozzle, length, angle, width):
    """A thruster cone from nozzle, pointing along angle (degrees, screen space)."""
    s = length / 1.6
    d = (math.cos(math.radians(angle)), math.sin(math.radians(angle)))
    centre = (nozzle[0] + d[0] * 0.6 * s, nozzle[1] + d[1] * 0.6 * s)
    flame = polygon(place(FLAME, centre[0], centre[1], width, angle + 90, sy=s))
    hero(canvas, flame, "38B6FF", "0B4C9A", "BFEAFF", halo="BFEAFF", outline=15, rim=8)
    core = polygon(place([(x * 0.5, y * 0.55 + 0.25) for x, y in FLAME], centre[0], centre[1], width, angle + 90, sy=s))
    hot(canvas, core, "BFEAFF", 12)


def hypno_spiral(canvas, cx, cy, r, turns=2.6, start=0.0):
    disc = ellipse(cx, cy, r * 1.08, r * 1.08)
    hero(canvas, disc, "2A0A4A", "12031F", "5A2A8A", halo="B866FF", outline=15, rim=6, halo_radius=30)
    band = stroke(spiral_path(cx, cy, r, turns, start), taper(r * 0.1, r * 0.3))
    paint(canvas, band, hexc("B35CFF"))
    paint(canvas, stroke(spiral_path(cx, cy, r * 0.98, turns, start), taper(r * 0.03, r * 0.1)), hexc("F2DFFF"))
    hot(canvas, ellipse(cx, cy, r * 0.13, r * 0.13), "E3C7FF", 12)


def mote_stream(canvas, path, width_from, width_to, color=("FF8A1E", "A33A00", "FFD28A"), halo="FFA040"):
    band = stroke(path, taper(width_from, width_to))
    hero(canvas, band, *color, halo=halo, outline=13, rim=7)
    paint(canvas, stroke(path[4:-2], taper(width_from * 0.3, width_to * 0.35), cap=False), hexc("FFFFFF"))
    for k in range(6, len(path) - 4, 9):
        x, y = path[k]
        w = width_from + (width_to - width_from) * k / len(path)
        for side in (-1, 1):
            a = path[k + 1]
            n = math.hypot(a[0] - x, a[1] - y) or 1
            nx, ny = -(a[1] - y) / n, (a[0] - x) / n
            p = (x + nx * side * (w * 0.9 + 18), y + ny * side * (w * 0.9 + 18))
            accent(canvas, ellipse(p[0], p[1], 12 + (k % 3) * 3), "FFC46A", outline=6)


def life_orb(canvas, path, r):
    """A stolen mote of life: a blood-orange orb with a comet tail along path (tail first, orb at the end)."""
    tail = stroke(path, taper(6, r * 1.5))
    glow(canvas, tail, hexc("FFA040"), 20, 0.9)
    hero(canvas, tail, "FF8A1E", "A33A00", "FFD28A", outline=12, rim=6)
    paint(canvas, stroke(path[10:], taper(2, r * 0.5), cap=False), hexc("FFE2B0"))
    x, y = path[-1]
    hero(canvas, ellipse(x, y, r, r), "FF7A14", "9A2E00", "FFD28A", halo="FFA040", outline=16, rim=10, halo_radius=28)
    hot(canvas, ellipse(x - r * 0.12, y - r * 0.12, r * 0.45, r * 0.45), "FFD28A", 12)


def life_drop(canvas, spot, size, mouth):
    """A drop of stolen life rising from below, and a dotted stream of motes from it into the mouth."""
    path = bezier(spot, (spot[0], spot[1] - 160), (mouth[0] + (spot[0] - mouth[0]) * 0.4, mouth[1] + 90), mouth, 9)
    for k in range(2, 8):
        x, y = path[k]
        accent(canvas, ellipse(x, y, 26 - k * 2), "FFB14A", outline=8)
        paint(canvas, ellipse(x - 4, y - 4, 8 - k * 0.5), hexc("FFFFFF"))
    pts = [(math.sin(t) * math.sin(t / 2) * 0.62, -math.cos(t)) for t in [2 * math.pi * k / 80 for k in range(80)]]
    drop = shape(pts, spot[0], spot[1], size * 0.5)
    hero(canvas, drop, "FF6A14", "9A1E00", "FFC27A", halo="FFA040", outline=16, rim=10, halo_radius=28)
    hot(canvas, ellipse(spot[0] - size * 0.08, spot[1] + size * 0.08, size * 0.11, size * 0.14), "FFC27A", 10)


def emblem(canvas, cx, cy, size):
    pts = [(-0.6, -0.55), (0.6, -0.55), (0.75, -0.2), (0, 0.75), (-0.75, -0.2)]
    shield = shape(pts, cx, cy, size)
    hero(canvas, shield, "E8202E", "7A0A14", "FF8A92", halo="FFC531", outline=15, rim=9)
    paint(canvas, minus(shield, shape([(x * 0.78, y * 0.78 - 0.04) for x, y in pts], cx, cy, size)), hexc("FFC531"))
    hot(canvas, star(cx, cy - size * 0.08, size * 0.34, size * 0.14, 5), "FFE48A", 10)


def heat_beam(canvas, p0, p1, width):
    beam = stroke([lerp(p0, p1, t / 10) for t in range(11)], taper(width * 0.5, width))
    glow(canvas, beam, hexc("FF3A1A"), 22, 1.0)
    paint(canvas, grow(beam, 12), hexc(INK))
    paint(canvas, beam, hexc("FF3A1A"))
    paint(canvas, stroke([lerp(p0, p1, t / 10) for t in range(11)], taper(width * 0.18, width * 0.42)), hexc("FFE7C2"))


def dashed_arc(canvas, cx, cy, rx, ry, a0, a1, dashes, width, color="F2E6FF"):
    span = (a1 - a0) / dashes
    for k in range(dashes):
        pts = ellipse_points(cx, cy, rx, ry, 0, 10, a0 + span * k, a0 + span * (k + 0.55))
        accent(canvas, stroke(pts, width), color, outline=8)


def slash(canvas, p0, p1, width, bend=0.0, fill="F2F6FF", edge=None, halo="9CC8FF"):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    n = math.hypot(dx, dy) or 1
    mid = ((p0[0] + p1[0]) / 2 - dy / n * bend, (p0[1] + p1[1]) / 2 + dx / n * bend)
    pts = bezier(p0, lerp(p0, mid, 0.66), lerp(p1, mid, 0.66), p1, 50)
    mask = stroke(pts, swell(width, 2), cap=False)
    glow(canvas, mask, hexc(halo), 18, 0.9)
    paint(canvas, grow(mask, 13 if edge else 11), hexc(INK))
    if edge:
        paint(canvas, grow(mask, 6), hexc(edge))
    paint(canvas, mask, hexc(fill))
    paint(canvas, stroke(pts[8:-8], swell(width * 0.35, 1), cap=False), hexc("FFFFFF"))


def ember_egg(canvas, cx, cy, r):
    fl = shape(FLAME, cx, cy - r * 1.05, r * 1.25)
    hero(canvas, fl, "FF7A1A", "B3260A", "FFD25A", halo="FFB020", outline=15, rim=9)
    egg = polygon([(cx + r * 0.78 * math.sin(t) * (1 - 0.18 * math.cos(t)), cy - r * math.cos(t)) for t in [2 * math.pi * k / 80 for k in range(80)]])
    hero(canvas, egg, "FFB43A", "B3460A", "FFF0B0", halo="FF9A2A", outline=16, rim=10)
    crack = stroke([(cx - r * 0.7, cy - r * 0.1), (cx - r * 0.35, cy - r * 0.3), (cx - r * 0.05, cy + r * 0.0), (cx + r * 0.3, cy - r * 0.32), (cx + r * 0.72, cy - r * 0.08)], r * 0.12, cap=False)
    hot(canvas, crack, "FFD25A", 14)
    hot(canvas, shape([(x * 0.45, y * 0.5) for x, y in FLAME], cx, cy - r * 1.0, r * 1.1), "FFE48A", 10)


def phoenix(canvas, cx, cy, s):
    fire = ("FF7A1A", "B3260A", "FFD25A")
    for tail_end, w in (((-0.55, 1.05), 0.22), ((0.0, 1.12), 0.26), ((0.32, 0.98), 0.2)):
        pts = place(bezier((-0.08, 0.3), (-0.05, 0.6), (tail_end[0] * 0.6, tail_end[1] * 0.8), tail_end, 30), cx, cy, s)
        hero(canvas, stroke(pts, taper(w * s, 6)), "FFB020", "B3260A", "FFE48A", halo="FFB020", outline=12, rim=6)
    for wing in (PHOENIX_WING_BACK, PHOENIX_WING_FRONT):
        hero(canvas, shape(wing, cx, cy, s), *fire, halo="FFB020", outline=16, rim=11, halo_radius=30)
    body = shape(PHOENIX_BODY, cx, cy, s)
    hero(canvas, body, *fire, outline=14, rim=8)
    hx, hy = place([(0.4, -0.5)], cx, cy, s)[0]
    hero(canvas, ellipse(hx, hy, s * 0.12, s * 0.11), *fire, outline=13, rim=6)
    beak = shape([(0.48, -0.53), (0.66, -0.47), (0.48, -0.44)], cx, cy, s)
    hero(canvas, beak, "FFE48A", "B37A0A", "FFFFFF", outline=10, rim=4)
    crest = union(*[shape([(0.34 + 0.05 * k, -0.6), (0.2 + 0.06 * k, -0.85 + 0.05 * k), (0.4 + 0.05 * k, -0.62)], cx, cy, s) for k in range(3)])
    hero(canvas, crest, "FFD25A", "B3260A", "FFFFFF", outline=10, rim=4)
    hot(canvas, shape([(x * 0.55 + 0.1, y * 0.55 - 0.08) for x, y in PHOENIX_BODY], cx, cy, s), "FFE48A", 14)
    ex, ey = place([(0.43, -0.53)], cx, cy, s)[0]
    paint(canvas, ellipse(ex, ey, s * 0.025), hexc(INK))


def mallet(canvas, head, length, angle, handle_len):
    a = math.radians(angle)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    grip = (head[0] + nx * handle_len, head[1] + ny * handle_len)
    hero(canvas, stroke([lerp(head, grip, t / 8) for t in range(9)], length * 0.13), "FFD23A", "B07A0A", "FFF2B0", outline=13, rim=5)
    h = length * 0.56
    body = polygon([(head[0] + ux * length * sx / 2 + nx * h * sy / 2, head[1] + uy * length * sx / 2 + ny * h * sy / 2)
                    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    hero(canvas, body, "FFFFFF", "C9C2D6", "FFFFFF", halo="FF4A3A", outline=17, rim=10, halo_radius=26)
    for f in (-0.3, 0.0, 0.3):
        stripe = [(head[0] + ux * length * (f + sx * 0.07) + nx * h * sy / 2, head[1] + uy * length * (f + sx * 0.07) + ny * h * sy / 2)
                  for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        paint(canvas, intersect(polygon(stripe), body), hexc("E8202E"))
    for end in (-1, 1):
        cx, cy = head[0] + ux * length * end / 2, head[1] + uy * length * end / 2
        cap = ellipse(cx, cy, length * 0.08, h * 0.58, angle)
        hero(canvas, cap, "FFD23A", "B07A0A", "FFF2B0", outline=12, rim=5)
    paint(canvas, stroke([(head[0] - ux * length * 0.38 - nx * h * 0.3, head[1] - uy * length * 0.38 - ny * h * 0.3),
                          (head[0] + ux * length * 0.38 - nx * h * 0.3, head[1] + uy * length * 0.38 - ny * h * 0.3)], h * 0.1), hexc("FFFFFF"))


def chrome_paw(canvas, cx, cy, s, angle=0.0):
    parts = [ellipse(*place([(0, 0.12)], cx, cy, s, angle)[0], s * 0.46, s * 0.42, angle)]
    for fx, fy in ((-0.36, -0.42), (-0.12, -0.56), (0.12, -0.56), (0.36, -0.42)):
        x, y = place([(fx, fy)], cx, cy, s, angle)[0]
        parts.append(ellipse(x, y, s * 0.13, s * 0.25, angle + fx * 30))
    tx, ty = place([(-0.56, 0.1)], cx, cy, s, angle)[0]
    parts.append(ellipse(tx, ty, s * 0.12, s * 0.22, angle - 35))
    cuff = shape([(-0.36, 0.45), (0.36, 0.45), (0.4, 0.82), (-0.4, 0.82)], cx, cy, s, angle)
    paw = union(*parts)
    hero(canvas, cuff, "9AA6BA", "4A5468", "F2F6FF", halo="FF9AC8", outline=15, rim=8)
    hero(canvas, paw, "C9D2E0", "56607A", "FFFFFF", halo="FF9AC8", outline=17, rim=13, halo_radius=30)
    # chrome: a dark horizon band with a bright line under it, like polished steel reflecting the sky
    band = shape([(-0.9, -0.02), (0.9, -0.1), (0.9, 0.06), (-0.9, 0.14)], cx, cy, s, angle)
    paint(canvas, intersect(shrink(paw, 6), band), hexc("3E4658"))
    under = shape([(-0.9, 0.15), (0.9, 0.07), (0.9, 0.11), (-0.9, 0.19)], cx, cy, s, angle)
    paint(canvas, intersect(shrink(paw, 6), under), hexc("FFFFFF"))
    top = shape([(-0.9, -0.9), (0.9, -0.9), (0.9, -0.1), (-0.9, -0.02)], cx, cy, s, angle)
    paint(canvas, intersect(shrink(paw, 12), top), hexc("DCE6F5", 150))
    for fy in (0.36,):
        seam = stroke(place([(-0.36, fy), (0.36, fy + 0.02)], cx, cy, s, angle), s * 0.035, cap=False)
        paint(canvas, intersect(seam, paw), hexc("56607A"))
    paint(canvas, intersect(stroke(place([(-0.25, -0.05), (0.05, 0.35)], cx, cy, s, angle), s * 0.07), paw), hexc("FFFFFF"))
    gx, gy = place([(0.2, -0.05)], cx, cy, s, angle)[0]
    hot(canvas, sparkle(gx, gy, s * 0.2), "FFC2DD", 10)


def mirror_shard(canvas, cx, cy, w, h, angle):
    local = [(x * w, y * h) for x, y in SHARD]
    pane = polygon(place(local, cx, cy, 1.0, angle))
    hero(canvas, pane, "CFE2F5", "5F7BA0", "FFFFFF", halo="8FD8FF", outline=17, rim=11, halo_radius=28)
    inner = polygon(place([(x * 0.72, y * 0.78) for x, y in local], cx, cy, 1.0, angle))
    paint(canvas, inner, hexc("9DC6EE"))
    for off, wd in ((-0.25, 0.16), (0.12, 0.08)):
        glare = stroke(place([(-w * 0.6, h * (off + 0.5)), (w * 0.6, h * (off - 0.3))], cx, cy, 1.0, angle), h * wd, cap=False)
        paint(canvas, intersect(glare, inner), hexc("FFFFFF"))
    hot(canvas, sparkle(*place([(w * 0.18, -h * 0.55)], cx, cy, 1.0, angle)[0], w * 0.32), "BFEAFF", 10)


def coin(canvas, cx, cy, r, tilt=0.0, squash=0.82):
    face = ellipse(cx, cy, r, r * squash, tilt)
    edge = ellipse(cx + r * 0.08, cy + r * 0.1, r, r * squash, tilt)
    hero(canvas, union(face, edge), "C98A0A", "6E4300", "FFD86A", halo="FFE070", outline=18, rim=8, halo_radius=28)
    hero(canvas, face, "FFC627", "A86A00", "FFF4B0", outline=4, rim=9)
    paint(canvas, ring(cx, cy, r * 0.78, r * 0.78 * squash, r * 0.08, tilt), hexc("A86A00"))
    crown = [(-0.42, 0.25), (-0.5, -0.25), (-0.22, 0.0), (0, -0.38), (0.22, 0.0), (0.5, -0.25), (0.42, 0.25)]
    hot(canvas, shape([(x, y * squash) for x, y in crown], cx, cy, r * 0.8, tilt), "FFF4B0", 8)


def gold_bar(canvas, cx, cy, w, h):
    bar = polygon([(cx - w / 2, cy + h / 2), (cx - w * 0.36, cy - h / 2), (cx + w * 0.36, cy - h / 2), (cx + w / 2, cy + h / 2)])
    hero(canvas, bar, "FFC627", "8A5600", "FFF4B0", halo="FFE070", outline=17, rim=10)
    paint(canvas, polygon([(cx - w * 0.34, cy - h * 0.42), (cx + w * 0.34, cy - h * 0.42), (cx + w * 0.3, cy - h * 0.2), (cx - w * 0.3, cy - h * 0.2)]), hexc("FFF4B0"))


# -- recipes: each draws (charge, full) RGBA card layers in card space ---------------

def comet(cx, cy, r, width, start, end, squash=1.0):
    """A swing trail on a circle: a point at the tail, widest just behind the head end."""
    steps = 90
    outer, inner = [], []
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(start + (end - start) * t)
        w = width * (t ** 0.9) * (1 - max(0.0, t - 0.9) * 4)
        outer.append((cx + r * math.cos(a), cy + r * math.sin(a) * squash))
        inner.append((cx + (r - w) * math.cos(a), cy + (r - w) * math.sin(a) * squash))
    return polygon(outer + inner[::-1])


def light_trail(canvas, path, width, color="FFE7A6", halo="FFC94D", core_width=None):
    """A bright light streak: wide halo, thin contour, pale fill and a white core."""
    band = stroke(path, width)
    glow(canvas, band, hexc(halo), 18, 0.9)
    paint(canvas, grow(band, 8), hexc(INK))
    paint(canvas, band, hexc(color))
    core = stroke(path[2:-2], core_width or (lambda t: (width(t) if callable(width) else width) * 0.42), cap=False)
    paint(canvas, core, hexc("FFFFFF"))


def S30():
    """Macewing, edition art: the gold talons grip at about (520, 1060), between the footer labels.

    The mace is held there, head up and right over the open purple sky, trailing gold swing arcs
    around the grip back towards the left."""
    grip = (522, 1092)
    charge = Image.new("RGBA", (W, H))
    band = comet(grip[0], grip[1], 300, 84, 212, 318, squash=0.95)
    hero(charge, band, "FFC531", "A8640E", "FFF0B0", halo="FFB21C", outline=14, rim=8)
    hot(charge, comet(grip[0], grip[1], 288, 30, 226, 314, squash=0.95), "FFF1B8", 10)
    mace(charge, grip, (762, 905), 86)
    twinkles(charge, ((880, 760, 24), (330, 860, 20)))

    full = Image.new("RGBA", (W, H))
    for r, w, a0, a1, fill in ((345, 100, 202, 318, "FFC531"), (240, 70, 220, 316, "FFE07A")):
        band = comet(grip[0], grip[1], r, w, a0, a1, squash=0.95)
        hero(full, band, fill, "A8640E", "FFF4C8", halo="FFB21C", outline=14, rim=8)
        hot(full, comet(grip[0], grip[1], r - 12, w * 0.36, a0 + 14, a1 - 4, squash=0.95), "FFF1B8", 10)
    head = (768, 888)
    mace(full, grip, head, 98)
    for k in range(9):
        a = math.radians(-170 + 30 * k)
        p0 = (head[0] + math.cos(a) * 172, head[1] + math.sin(a) * 172)
        p1 = (head[0] + math.cos(a) * 228, head[1] + math.sin(a) * 228)
        if 80 < p1[0] < 925 and 560 < p1[1] < 1040:
            accent(full, stroke([p0, lerp(p0, p1, 0.5), p1], taper(22, 3), cap=False), "FFF4C8", outline=7)
    twinkles(full, ((290, 760, 24), (900, 660, 22), (640, 600, 18)))
    return charge, full


def S12():
    """Shellsling, holo art: turtle faces left, front flipper about (200, 660), open water below y 700."""
    charge = Image.new("RGBA", (W, H))
    light_trail(charge, bezier((212, 690), (230, 770), (290, 805), (345, 815)), taper(12, 46))
    shell_disc(charge, 425, 830, 142, -10)
    twinkles(charge, ((605, 755, 22), (250, 905, 18)))

    full = Image.new("RGBA", (W, H))
    path1 = bezier((212, 690), (165, 750), (145, 830), (165, 900))
    path2 = bezier((165, 900), (220, 950), (320, 915), (410, 866))
    light_trail(full, path1, taper(12, 44))
    light_trail(full, path2, taper(44, 66))
    ring_burst(full, 165, 900, 56, "FFC94D")
    shell_disc(full, 545, 838, 156, 8)
    twinkles(full, ((740, 740, 24), (330, 770, 18), (720, 950, 18)))
    return charge, full


def L12():
    """Melonmind, painted art: beluga faces right, melon (forehead) about (615, 400), eye below it.

    The rings stay below y 255 so they never sit under the card title."""
    cx, cy = 612, 420
    charge = Image.new("RGBA", (W, H))
    glow(charge, ellipse(cx, cy - 20, 90, 70), hexc("5CF0FF"), 26, 0.6)
    psi_arcs(charge, cx, cy, (118, 200), -162, -10, 0.66, 42)
    hot(charge, ellipse(cx, cy - 18, 50, 36), "FF9AD0", 22)
    twinkles(charge, ((830, 290, 22), (400, 300, 18)), "FFE2F2")

    full = Image.new("RGBA", (W, H))
    glow(full, ellipse(cx, cy - 20, 130, 96), hexc("5CF0FF"), 30, 0.7)
    glow(full, ellipse(cx, cy - 20, 90, 66), hexc("FF7AC0"), 24, 0.8)
    psi_arcs(full, cx, cy, (110, 190, 270), -164, -6, 0.6, 46)
    hot(full, ellipse(cx, cy - 18, 58, 42), "FFB2DA", 26)
    for k in range(6):
        a = math.radians(-160 + 30 * k)
        p0 = (cx + math.cos(a) * 64, cy - 18 + math.sin(a) * 46)
        p1 = (cx + math.cos(a) * 96, cy - 18 + math.sin(a) * 70)
        paint(full, stroke([p0, p1], taper(14, 4)), hexc("FFFFFF"))
    twinkles(full, ((880, 330, 24), (360, 300, 20), (900, 500, 16)), "FFE2F2")
    return charge, full


def S06():
    """Fennecho, holo art: fennec faces left, ears (130-450, 350-530), face (190-330, 520-640), sky above."""
    green = dict(fill="3DFF7A", deep="0F7A34", light="CFFFDC", halo="9DFFC0")
    ear = (300, 420)
    charge = Image.new("RGBA", (W, H))
    psi_arcs(charge, ear[0], ear[1], (115, 195), -150, -30, 0.82, 40, **green)
    hot(charge, ellipse(ear[0], ear[1] - 10, 36, 30), "9DFFC0", 18)
    twinkles(charge, ((560, 330, 22), (110, 330, 18)), "E6FFEE")

    full = Image.new("RGBA", (W, H))
    psi_arcs(full, ear[0], ear[1], (105, 180, 255), -156, -24, 0.82, 44, **green)
    hot(full, ellipse(ear[0], ear[1] - 10, 44, 36), "9DFFC0", 22)
    cx, cy, r = 735, 330, 92
    glow(full, ellipse(cx, cy, r, r), hexc("3DFF7A"), 24, 0.6)
    hero(full, ring(cx, cy, r, r, 30), "3DFF7A", "0F7A34", "CFFFDC", outline=13, rim=6)
    for k in range(4):
        a = math.radians(90 * k)
        p0 = (cx + math.cos(a) * r * 0.55, cy + math.sin(a) * r * 0.55)
        p1 = (cx + math.cos(a) * r * 1.35, cy + math.sin(a) * r * 1.35)
        hero(full, stroke([p0, p1], 26), "3DFF7A", "0F7A34", "CFFFDC", outline=12, rim=5)
    hot(full, ellipse(cx, cy, 26, 26), "FF5A3D", 16)
    twinkles(full, ((560, 230, 18), (880, 470, 18)), "E6FFEE")
    return charge, full


def S17():
    """Breakwater, holo art: walrus faces right, head about (580-800, 390-600). Force fields as glass."""
    glass = ("9FEDEA", "2F9AA8", "F2FFFD")
    charge = Image.new("RGBA", (W, H))
    wall = stroke(arc(500, 600, 380, -52, 38, 1.0), swell(96, 54))
    hero(charge, wall, *glass, halo="BFFAFF", outline=15, rim=10)
    hex_lines(wall, 40, charge, "3FB0BE", 8)
    paint(charge, stroke(arc(500, 600, 366, -44, 30, 1.0), swell(20, 4), cap=False), hexc("FFFFFF"))
    for y in (470, 640):
        hot(charge, sparkle(865, y, 34), "BFFAFF", 10)

    full = Image.new("RGBA", (W, H))
    dome = stroke(arc(500, 900, 420, 196, 344, 1.5), swell(110, 64))
    hero(full, dome, *glass, halo="BFFAFF", outline=16, rim=11)
    hex_lines(dome, 42, full, "3FB0BE", 8)
    paint(full, stroke(arc(500, 900, 404, 206, 334, 1.5), swell(24, 4), cap=False), hexc("FFFFFF"))
    for x, y, r in ((228, 470, 30), (778, 420, 34), (500, 285, 28)):
        hot(full, sparkle(x, y, r), "BFFAFF", 10)
    for x, y, r in ((120, 820, 18), (880, 760, 20)):
        accent(full, polygon(hexagon_points(x, y, r, 0)), "D8FFFC", outline=7)
    return charge, full


def S24():
    """Starglide, holo art: puffin flies right, body (300-850, 420-850), feet about (350, 700). Board beneath."""
    charge = Image.new("RGBA", (W, H))
    trail = stroke(bezier((85, 850), (130, 830), (170, 815), (215, 805)), taper(12, 76))
    glow(charge, trail, hexc("A070FF"), 20, 1.0)
    hero(charge, trail, "B58CFF", "5A2AB8", "F0E6FF", outline=11, rim=6)
    board = surfboard(450, 772, 540, 116, -6)
    hero(charge, board, "C9D0E2", "5E6888", "FFFFFF", halo="B58CFF", outline=17, rim=11)
    paint(charge, intersect(board, stroke([(190, 800), (720, 744)], 26, cap=False)), hexc("8A4DFF"))
    hot(charge, intersect(board, stroke([(260, 764), (560, 734)], 14)), "FFFFFF", 8)
    twinkles(charge, ((140, 700, 24), (300, 900, 18), (720, 880, 16)), "F0E6FF")

    full = Image.new("RGBA", (W, H))
    path = bezier((110, 1000), (100, 900), (130, 830), (215, 806))
    ribbon_mask = stroke(path, taper(14, 104))
    glow(full, ribbon_mask, hexc("A070FF"), 26, 1.0)
    hero(full, ribbon_mask, "B58CFF", "5A2AB8", "F0E6FF", outline=13, rim=8)
    paint(full, stroke(path[10:], taper(4, 34), cap=False), hexc("FFFFFF"))
    board = surfboard(460, 772, 580, 124, -6)
    hero(full, board, "C9D0E2", "5E6888", "FFFFFF", halo="B58CFF", outline=17, rim=11)
    paint(full, intersect(board, stroke([(180, 802), (750, 742)], 28, cap=False)), hexc("8A4DFF"))
    hot(full, intersect(board, stroke([(260, 764), (590, 732)], 16)), "FFFFFF", 8)
    for x, y, r in ((160, 650, 34), (250, 940, 24), (90, 820, 20), (780, 900, 22), (380, 900, 18)):
        accent(full, star(x, y, r, r * 0.45, 5), "FFF2A8", outline=7)
    return charge, full


def kraken_eye(canvas, cx, cy, w, h, ring_scale=1.0):
    """A dark summoning ring on the water with a white-hot rim, and a kraken eye glaring out of it."""
    rx, ry = w * 0.95 * ring_scale, h * 0.62 * ring_scale
    hole = ellipse(cx, cy + h * 0.18, rx, ry)
    glow(canvas, hole, hexc("7FE0FF"), 26, 0.9)
    paint(canvas, grow(hole, 16), hexc(INK))
    paint(canvas, grow(hole, 9), hexc("FFFFFF"))
    paint(canvas, hole, hexc("0B1640"))
    paint(canvas, ring(cx, cy + h * 0.18, rx * 0.8, ry * 0.8, 10), hexc("1F2F7A"))
    lid = polygon([(cx + w / 2 * math.cos(t), cy - h / 2 * math.sin(t) * (1.0 if math.sin(t) > 0 else 0.7))
                   for t in [2 * math.pi * k / 90 for k in range(90)]])
    hero(canvas, grow(lid, 20), "3A2A78", "1A1040", "7A64D8", outline=16, rim=8)
    hero(canvas, lid, "FFD23A", "C8780A", "FFF4B0", halo="FFC94D", outline=10, rim=8, halo_radius=22)
    paint(canvas, ring(cx, cy - h * 0.05, h * 0.42, h * 0.42, h * 0.08), hexc("E09A10"))
    pupil = polygon([(cx, cy - h * 0.46), (cx + w * 0.07, cy - h * 0.05), (cx, cy + h * 0.34), (cx - w * 0.07, cy - h * 0.05)])
    paint(canvas, pupil, hexc("0A0812"))
    hot(canvas, ellipse(cx - w * 0.16, cy - h * 0.2, w * 0.06, h * 0.08), "FFF4B0", 8)


def thick_tentacle(canvas, base, tip, bend, width, curl):
    tentacle(canvas, base, tip, bend, width, curl=curl, colors=("4B3FD1", "231A78", "A99CFF"), sucker="FFC6D6")


def S27():
    """Deepcall, holo art: humpback faces left, body (110-790, 520-830), open water below y 830.

    One dominant shape: a kraken eye glaring out of a dark summoning ring with a white-hot rim;
    at level 5 two thick tentacles rise from the ring on either side of the whale."""
    charge = Image.new("RGBA", (W, H))
    kraken_eye(charge, 520, 900, 270, 150)
    twinkles(charge, ((760, 860, 20), (290, 860, 18)), "DFF6FF")

    full = Image.new("RGBA", (W, H))
    glow(full, ellipse(500, 935, 420, 90), hexc("7FE0FF"), 30, 0.6)
    thick_tentacle(full, (210, 975), (110, 560), (-70, -30), 120, 1.0)
    thick_tentacle(full, (800, 975), (880, 520), (90, -50), 126, -1.0)
    kraken_eye(full, 505, 895, 320, 170, ring_scale=1.08)
    return charge, full


def S34():
    """Bowhorn, edition art: hooded head (570-870, 330-800), horns rising from (600, 300), ruins to the left."""
    charge = Image.new("RGBA", (W, H))
    arrow(charge, (600, 318), (175, 330), 42)
    hot(charge, sparkle(150, 330, 50), "FF8A7A", 12)
    twinkles(charge, ((330, 230, 18), (420, 450, 16)))

    full = Image.new("RGBA", (W, H))
    for k, y in enumerate((300, 360, 420)):
        paint(full, stroke([(700, y + 30), (450, y + 4)], taper(4, 18 - k * 3)), hexc("FFFFFF", 200))
    arrow(full, (640, 370), (310, 338), 46)
    burst(full, 205, 335, 128, 9, "FF3B2E", "8E0E1A", "FFF2C2", "FF7A3D")
    for x, y, r in ((390, 240, 22), (110, 520, 20), (330, 520, 18)):
        accent(full, sparkle(x, y, r), "FFE3B0", outline=6)
    return charge, full


def S35():
    """Luckdial, holo art: ibex faces right, horns about (430-780, 280-420). The dial spins between them."""
    charge = Image.new("RGBA", (W, H))
    roulette(charge, 600, 318, 118, spin=8)
    twinkles(charge, ((790, 240, 22), (420, 250, 18)), "FFE29A")

    full = Image.new("RGBA", (W, H))
    for k in range(10):
        a = math.radians(-90 + 36 * k)
        p0 = (600 + math.cos(a) * 160, 330 + math.sin(a) * 160)
        p1 = (600 + math.cos(a) * 215, 330 + math.sin(a) * 215)
        if p1[1] > 180:
            accent(full, stroke([p0, p1], taper(24, 4), cap=False), "FFE29A", outline=7)
    roulette(full, 600, 330, 136, spin=-14)
    die(full, 250, 470, 120, -18, 6)
    die(full, 840, 600, 104, 22, 1)
    twinkles(full, ((360, 330, 20), (820, 420, 18), (170, 640, 16)), "FFE29A")
    return charge, full


def S39():
    """Jadestance, edition art: heron faces right, beak to (900, 330), chest eye (420, 510); open marsh at right."""
    jade = ("62F2B4", "0B7A52", "E0FFF0")
    charge = Image.new("RGBA", (W, H))
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        p0 = (760 + math.cos(a) * 125, 640 + math.sin(a) * 125)
        p1 = (760 + math.cos(a) * (175 if k % 2 else 205), 640 + math.sin(a) * (175 if k % 2 else 205))
        hero(charge, stroke([p0, p1], taper(30, 4), cap=False), *jade, outline=11, rim=4)
    orb = ellipse(760, 640, 112, 112)
    hero(charge, orb, *jade, halo="9DFFD2", outline=17, rim=13, halo_radius=30)
    paint(charge, intersect(stroke(spiral_path(760, 640, 92, 1.4, 200), taper(8, 22)), orb), hexc("E0FFF0"))
    hot(charge, ellipse(760, 640, 40, 40), "9DFFD2", 16)
    twinkles(charge, ((620, 470, 18), (900, 800, 18)), "E0FFF0")

    full = Image.new("RGBA", (W, H))
    coil = stroke(bezier((470, 640), (560, 860), (640, 900), (640, 720), 60), taper(40, 86))
    hero(full, coil, *jade, halo="9DFFD2", outline=15, rim=10)
    dragon_head(full, 705, 640, 205)
    twinkles(full, ((920, 860, 20), (560, 480, 18), (900, 470, 16)), "E0FFF0")
    return charge, full


def S40():
    """Shifttail, edition art: mongoose head (580-950, 300-600), armoured paw (480-760, 680-900); beast forms."""
    spirit = ("A6FFC2", "1E7A44", "F0FFF4")
    charge = Image.new("RGBA", (W, H))
    for k, y in enumerate((800, 860, 920)):
        paint(charge, stroke([(80, y), (190, y - 6)], taper(4, 16)), hexc("E8FFF0", 220))
    beast_head(charge, RHINO, 330, 870, 165, (-0.05, -0.12), colors=spirit)
    twinkles(charge, ((520, 760, 18), (140, 720, 16)), "F0FFF4")

    full = Image.new("RGBA", (W, H))
    for k in range(3):
        band = stroke(arc(560, 720, 70 + 55 * k, -40, 40, 1.0), swell(26 - 4 * k, 6))
        accent(full, band, "E8FFF0", outline=8)
    beast_head(full, TREX, 300, 720, 245, (-0.15, -0.25), teeth_from=(0.0, 0.7, 0.0, 0.36), colors=spirit)
    twinkles(full, ((120, 470, 18), (560, 930, 18)), "F0FFF4")
    return charge, full


def S41():
    """Moonphase, holo art: manta (100-870, 400-760), face low-left (330-560, 580-760); sky and cliffs above."""
    charge = Image.new("RGBA", (W, H))
    ghost_manta(charge, 500, 420, 262)
    twinkles(charge, ((180, 470, 18), (840, 470, 16)), "EEF5FF")

    full = Image.new("RGBA", (W, H))
    moon = ellipse(500, 382, 118, 118)
    hero(full, moon, "F4F7FF", "9AA9C8", "FFFFFF", halo="CFE3FF", outline=15, rim=10, halo_radius=34)
    for x, y, r in ((460, 344, 22), (550, 414, 16), (440, 426, 12)):
        paint(full, ellipse(x, y, r, r), hexc("C9D4EA"))
    ghost_manta(full, 500, 444, 300)
    twinkles(full, ((150, 520, 20), (860, 520, 18), (820, 300, 14)), "EEF5FF")
    return charge, full


def S44():
    """Zenith, edition art: loon head (600-800, 330-520), red eye (705, 420), beak up-right, white chest below."""
    charge = Image.new("RGBA", (W, H))
    heat_beam(charge, (712, 426), (850, 650), 70)
    burst(charge, 850, 655, 92, 9, "FF5A1A", "8E1A0A", "FFF2C2", "FF7A3D")
    hot(charge, ellipse(706, 421, 30, 24), "FF8A6A", 14)

    full = Image.new("RGBA", (W, H))
    heat_beam(full, (712, 426), (840, 650), 92)
    burst(full, 838, 662, 118, 10, "FF5A1A", "8E1A0A", "FFF2C2", "FF7A3D")
    hot(full, ellipse(706, 421, 34, 28), "FF8A6A", 16)
    emblem(full, 690, 870, 150)
    twinkles(full, ((560, 330, 18), (520, 760, 16)), "FFE48A")
    return charge, full


def S46():
    """Mendgill, holo art: axolotl head (380-760, 450-720), frills to y 430, tail left, open sky above."""
    charge = Image.new("RGBA", (W, H))
    heal_plus(charge, 220, 370, 96)
    for x, y, a in ((340, 280, -30), (110, 470, 40), (330, 470, 20)):
        leaf(charge, x, y, 40, a)
    twinkles(charge, ((420, 330, 18),), "FFE4EC")

    full = Image.new("RGBA", (W, H))
    for base, head, r in (((470, 520), (240, 330), 62), ((690, 520), (800, 320), 62), ((580, 500), (520, 270), 66)):
        axo_head(full, base, head, r)
    heal_plus(full, 120, 600, 52)
    for x, y, a in ((900, 520, 30), (380, 420, -20)):
        leaf(full, x, y, 36, a)
    return charge, full


def rage_vein(canvas, points, width):
    path = []
    for a, b in zip(points, points[1:]):
        path += [lerp(a, b, t / 6) for t in range(6)]
    path.append(points[-1])
    mask = stroke(path, taper(width, width * 0.35))
    glow(canvas, mask, hexc("B84DFF"), 16, 1.0)
    paint(canvas, grow(mask, 7), hexc("2A0A3A"))
    paint(canvas, mask, hexc("C77DFF"))
    paint(canvas, stroke(path, taper(width * 0.4, 2)), hexc("F6E6FF"))


def rage_aura(canvas, contour, depth):
    """A swollen, darker-red silhouette: a thick dark-red band pushed out along the body's contour."""
    inner, outer = [], []
    n = len(contour)
    for i, (x, y) in enumerate(contour):
        a, b = contour[max(0, i - 1)], contour[min(n - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1
        nx, ny = dy / length, -dx / length
        t = i / (n - 1)
        d = depth * (0.35 + 0.65 * math.sin(math.pi * t)) * (1 + 0.12 * math.sin(t * 40))
        inner.append((x, y))
        outer.append((x + nx * d, y + ny * d))
    band = polygon(outer + inner[::-1])
    glow(canvas, band, hexc("FF2A3A"), 30, 1.0)
    paint(canvas, grow(band, 12), hexc("2A0008"))
    paint(canvas, band, hexc("8E0010"))
    edge = minus(band, shift(band, 0, 18))
    paint(canvas, edge, hexc("FF3A48"))


def steam(canvas, nostril, direction, length, width):
    """Red steam blasting from a nostril: a tapered jet that billows into overlapping puffs."""
    a = math.radians(direction)
    ux, uy = math.cos(a), math.sin(a)
    end = (nostril[0] + ux * length, nostril[1] + uy * length)
    jet = stroke([lerp(nostril, end, t / 10) for t in range(11)], taper(width * 0.3, width))
    puffs = []
    for k, f in enumerate((0.55, 0.78, 1.0)):
        c = lerp(nostril, end, f)
        side = (-uy * width * 0.35 * (1 if k % 2 else -1), ux * width * 0.35 * (1 if k % 2 else -1))
        puffs.append(ellipse(c[0] + side[0], c[1] + side[1], width * (0.45 + 0.2 * k), width * (0.38 + 0.16 * k)))
    mask = union(jet, *puffs)
    glow(canvas, mask, hexc("FF3A48"), 20, 0.9)
    paint(canvas, grow(mask, 11), hexc("3A0008"))
    paint(canvas, mask, hexc("FF5A66"))
    paint(canvas, shrink(mask, 12), hexc("FFC2C8"))
    paint(canvas, shrink(mask, 22), hexc("FFFFFF"))


def S49():
    """Wrathjaw, holo art: hippo faces right, head (680-900, 470-690), nostrils about (870, 510),
    body (180-700, 470-850), back line rising from (220, 560) to (450, 470), feet at y 880.

    Rage nobody can mistake for healing: glowing purple veins across the hide, red steam from the
    nostrils, and at level 5 a swollen darker-red silhouette along the back and a ground-crack star.
    No cross shapes."""
    veins_a = [[(260, 650), (330, 610), (380, 640), (450, 590)], [(330, 610), (350, 540)],
               [(500, 690), (560, 640), (610, 660), (660, 610)], [(560, 640), (580, 560)]]
    veins_b = veins_a + [[(250, 760), (320, 730), (360, 770)], [(430, 720), (480, 760), (540, 740)],
                         [(700, 560), (740, 600), (720, 650)], [(400, 520), (460, 500)]]
    charge = Image.new("RGBA", (W, H))
    for v in veins_a:
        rage_vein(charge, v, 28)
    steam(charge, (868, 505), -80, 190, 70)

    full = Image.new("RGBA", (W, H))
    glow(full, ellipse(470, 650, 330, 220), hexc("C8102E"), 40, 0.4)
    rage_aura(full, bezier((150, 720), (160, 430), (560, 380), (735, 465), 70), 64)
    for v in veins_b:
        rage_vein(full, v, 32)
    steam(full, (868, 505), -82, 230, 84)
    steam(full, (840, 512), -112, 160, 56)
    burst(full, 790, 880, 124, 10, "FF3B2E", "6E0A3A", "FFF2C2", "B84DFF", inner=0.5)
    for a in (150, 200, 330, 20):
        r = math.radians(a)
        crack = stroke([(790 + math.cos(r) * 110, 880 + math.sin(r) * 40), (790 + math.cos(r) * 230, 880 + math.sin(r) * 80)],
                       taper(18, 4), cap=False)
        paint(full, grow(crack, 6), hexc(INK))
        paint(full, crack, hexc("FFB0A0"))
    return charge, full


def crawling_lightning(canvas, cx, cy, r, count, seed, width=16):
    for k in range(count):
        a0 = math.radians(seed * 37 + k * (360 / count))
        p0 = (cx + math.cos(a0) * r * 0.55, cy + math.sin(a0) * r * 0.32)
        p1 = (cx + math.cos(a0 + 0.9) * r * 1.05, cy + math.sin(a0 + 0.9) * r * 0.62)
        lightning(canvas, p0, p1, width, 3, r * 0.1, seed + k)


def raised_bell_hammer(canvas, head, length, height, grip, tilt=0.0):
    """A bronze hammer seen side-on with its head horizontal: a flat striking face at one end, a bell
    mouth flaring at the other, banded, with the haft running down to the grip."""
    hero(canvas, stroke([lerp(head, grip, t / 8) for t in range(9)], height * 0.3), "8A5A34", "3A2414", "C89868", outline=14, rim=6)
    wrap = stroke([lerp(head, grip, t / 8) for t in range(5, 9)], height * 0.32)
    hero(canvas, wrap, "D08A3A", "7A4314", "FFD08A", outline=12, rim=5)
    hero(canvas, ellipse(grip[0], grip[1], height * 0.22, height * 0.22), "D8913E", "7A4314", "FFDA9A", outline=12, rim=5)
    L, h = length, height
    block = [(-0.5 * L, -0.5 * h), (0.2 * L, -0.5 * h), (0.34 * L, -0.66 * h), (0.5 * L, -0.95 * h),
             (0.5 * L, 0.95 * h), (0.34 * L, 0.66 * h), (0.2 * L, 0.5 * h), (-0.5 * L, 0.5 * h)]
    body = polygon(place(block, head[0], head[1], 1.0, tilt))
    hero(canvas, body, "EE9C3A", "7A4314", "FFE3A8", halo="7FD4FF", outline=18, rim=13, halo_radius=32)
    for f in (-0.32, -0.02):
        band = polygon(place([(f * L - 0.035 * L, -0.5 * h), (f * L + 0.035 * L, -0.5 * h), (f * L + 0.035 * L, 0.5 * h), (f * L - 0.035 * L, 0.5 * h)],
                             head[0], head[1], 1.0, tilt))
        paint(canvas, band, hexc("7A4314"))
    face = polygon(place([(-0.5 * L, -0.5 * h), (-0.44 * L, -0.5 * h), (-0.44 * L, 0.5 * h), (-0.5 * L, 0.5 * h)], head[0], head[1], 1.0, tilt))
    paint(canvas, face, hexc("FFE2B0"))
    mouth = polygon(place([(0.44 * L, -0.86 * h), (0.5 * L, -0.95 * h), (0.5 * L, 0.95 * h), (0.44 * L, 0.86 * h)], head[0], head[1], 1.0, tilt))
    hot(canvas, mouth, "BFEAFF", 12)


def S50():
    """Sevenbell, edition art: elk head (480-880, 380-700) raised to the right, antler bases about
    (560-650, 380-440), antlers and bells spreading above.

    The bell-headed bronze hammer is raised between the antlers, its haft gripped at the antler base:
    head horizontal, 28-30% of the card wide, lightning crawling over it."""
    charge = Image.new("RGBA", (W, H))
    raised_bell_hammer(charge, (600, 345), 280, 128, (614, 545), -6)
    crawling_lightning(charge, 600, 338, 190, 3, 1, 16)

    full = Image.new("RGBA", (W, H))
    raised_bell_hammer(full, (600, 342), 300, 138, (614, 550), -6)
    crawling_lightning(full, 600, 335, 210, 5, 2, 20)
    lightning(full, (420, 360), (250, 470), 26, 4, 22, 5)
    lightning(full, (780, 330), (900, 440), 24, 4, 20, 6)
    return charge, full


def S51():
    """Crownfang, edition art: cobra head (280-720, 300-620), mouth (420-620, 420-600); open court at right."""
    charge = Image.new("RGBA", (W, H))
    hypno_spiral(charge, 805, 640, 112, 2.4, 30)
    twinkles(charge, ((700, 480, 18), (900, 820, 16)), "E3C7FF")

    full = Image.new("RGBA", (W, H))
    for k, r in enumerate((215, 270)):
        band = ring(780, 650, r, r, 22 - 6 * k)
        hero(full, intersect(band, minus(ellipse(780, 650, 400, 400), ellipse(560, 650, 150, 400))), "B35CFF", "4A137A", "F2DFFF",
             halo="B866FF", outline=10, rim=4)
    hypno_spiral(full, 780, 650, 150, 2.8, 60)
    return charge, full


def S53():
    """Clearbell, holo art: moon jelly bell (170-800, 230-560), tentacles (230-800, 560-950). Invisibility."""
    def sting(canvas, x, y, r, rotation):
        shape_mask = star(x, y, r, r * 0.24, 4, rotation)
        hero(canvas, shape_mask, "D25CFF", "5A1080", "F2D6FF", halo="E3A8FF", outline=16, rim=9, halo_radius=30)
        hot(canvas, star(x, y, r * 0.42, r * 0.14, 4, rotation), "F2D6FF", 12)

    charge = Image.new("RGBA", (W, H))
    dashed_arc(charge, 485, 410, 368, 238, 192, 348, 8, 30, "F2E6FF")
    sting(charge, 770, 880, 108, -90)
    twinkles(charge, ((640, 820, 16),), "F2E6FF")

    full = Image.new("RGBA", (W, H))
    dashed_arc(full, 485, 560, 450, 420, 186, 354, 11, 32, "F2E6FF")
    dashed_arc(full, 485, 560, 380, 330, 200, 340, 8, 22, "E3C7FF")
    sting(full, 770, 870, 124, -90)
    sting(full, 220, 830, 86, -45)
    twinkles(full, ((600, 930, 16), (370, 900, 14)), "F2E6FF")
    return charge, full


def S58():
    """Dronecrown, holo art: red kite flies right, body (330-750, 420-800), back about (450, 480); sky above."""
    charge = Image.new("RGBA", (W, H))
    jet_flame(charge, (420, 505), 270, 178, 120)
    drone(charge, 760, 300, 185, -8)
    twinkles(charge, ((560, 250, 16),), "BFEAFF")

    full = Image.new("RGBA", (W, H))
    jet_flame(full, (420, 505), 330, 178, 140)
    for p0, p1 in (((770, 360), (700, 560)), ((830, 830), (720, 760)), ((240, 360), (300, 470))):
        beam = stroke([p0, p1], taper(18, 8))
        glow(full, beam, hexc("FF3A3A"), 14, 1.0)
        paint(full, grow(beam, 6), hexc(INK))
        paint(full, beam, hexc("FFD0D0"))
    for (x, y, s, a) in ((770, 285, 180, -8), (225, 295, 150, 6), (835, 890, 150, -14)):
        drone(full, x, y, s, a)
    return charge, full


def L02():
    """Rapierfin, painted art: sailfish head (550-800, 230-450), bill to the top right; open dusk at right."""
    charge = Image.new("RGBA", (W, H))
    band = crescent(560, 640, 360, 74, -42, 62)
    glow(charge, band, hexc("9CC8FF"), 22, 0.9)
    hero(charge, band, "EEF4FF", "6F86B0", "FFFFFF", outline=13, rim=7)
    hot(charge, crescent(560, 640, 348, 24, -36, 56), "D8E8FF", 10)
    hot(charge, sparkle(862, 236, 62), "D8E8FF", 12)

    full = Image.new("RGBA", (W, H))
    for p0, p1, bend in (((90, 640), (910, 470), 30), ((110, 930), (900, 640), -30), ((170, 470), (860, 990), 24), ((520, 1000), (900, 330), -20)):
        slash(full, p0, p1, 46, bend)
    hot(full, sparkle(862, 236, 72), "D8E8FF", 12)
    twinkles(full, ((300, 560, 18), (720, 880, 16)), "EEF4FF")
    return charge, full


def L05():
    """Duskfang, painted art: hooded flying fox, mouth (480-580, 520-600), wings across; orange life motes."""
    mouth = (540, 588)
    charge = Image.new("RGBA", (W, H))
    life_drop(charge, (770, 850), 150, mouth)
    glow(charge, ellipse(mouth[0], mouth[1], 90, 76), hexc("FFA040"), 24, 0.7)
    hot(charge, ellipse(mouth[0], mouth[1], 40, 32), "FFC46A", 18)

    full = Image.new("RGBA", (W, H))
    for spot, size in (((790, 860), 160), ((230, 880), 140), ((860, 450), 104)):
        life_drop(full, spot, size, mouth)
    glow(full, ellipse(mouth[0], mouth[1], 120, 100), hexc("FFA040"), 30, 0.8)
    hot(full, ellipse(mouth[0], mouth[1], 60, 46), "FFC46A", 26)
    return charge, full


def L08():
    """Dawnpyre, painted art: white rooster, head (500-750, 100-380), tail feathers left (50-400, 500-900)."""
    charge = Image.new("RGBA", (W, H))
    ember_egg(charge, 205, 760, 92)
    twinkles(charge, ((330, 640, 18), (110, 900, 16)), "FFE48A")

    full = Image.new("RGBA", (W, H))
    phoenix(full, 270, 660, 270)
    twinkles(full, ((520, 960, 18), (90, 420, 16)), "FFE48A")
    return charge, full


def L09():
    """Bigtop, painted art: armoured seal, head (260-700, 150-460), sword hand at right; ice castle at left."""
    charge = Image.new("RGBA", (W, H))
    mallet(charge, (205, 360), 240, -28, 260)
    twinkles(charge, ((110, 560, 18), (330, 230, 16)), "FFF2B0")

    full = Image.new("RGBA", (W, H))
    burst(full, 190, 650, 118, 12, "FFD23A", "B0300A", "FFFFFF", "FF4A3A", inner=0.62)
    mallet(full, (215, 380), 270, -34, 280)
    for x, y, r in ((380, 560, 30), (90, 400, 24), (330, 780, 22)):
        accent(full, star(x, y, r, r * 0.45, 5), "FFD23A", outline=8)
    return charge, full


def L10():
    """Steelcoat, painted art: marmot wizard, head (300-650, 150-520), raised paw (620-780, 400-560) at right."""
    charge = Image.new("RGBA", (W, H))
    chrome_paw(charge, 770, 470, 215, 12)
    twinkles(charge, ((600, 330, 16), (900, 700, 16)), "FFE0EE")

    full = Image.new("RGBA", (W, H))
    for k, r in enumerate((215, 270)):
        band = stroke(arc(770, 470, r, -110, 110, 1.0), swell(24 - 6 * k, 6))
        accent(full, band, "E6EBF5", outline=9)
    chrome_paw(full, 770, 470, 245, 12)
    for x, y, a in ((590, 300, 20), (600, 700, -15), (900, 760, 35)):
        accent(full, shape([(-1, -0.5), (1, -0.6), (0.8, 0.6), (-0.9, 0.5)], x, y, 24, a), "C9D2E0", outline=8)
    return charge, full


def mirror_pane(canvas, cx, cy, w, h, angle, owl=False):
    """A large mirror shard: bright silver rim, cold-blue core, dark outline, glare and an optional owl reflection."""
    local = [(x * w, y * h) for x, y in SHARD]
    pane = polygon(place(local, cx, cy, 1.0, angle))
    glow(canvas, pane, hexc("BFEAFF"), 28, 0.9)
    paint(canvas, grow(pane, 18), hexc(INK))
    paint(canvas, pane, hexc("F4F8FF"))
    core = polygon(place([(x * 0.74, y * 0.8) for x, y in local], cx, cy, 1.0, angle))
    paint(canvas, core, hexc("3E8EE8"))
    lower = intersect(core, polygon(place([(-w, 0.05 * h), (w, -0.25 * h), (w, h), (-w, h)], cx, cy, 1.0, angle)))
    paint(canvas, lower, hexc("7CC4FF"))
    paint(canvas, minus(pane, shift(pane, -10, -10)), hexc("A9B9D0"))
    if owl:
        ox, oy = place([(0, -0.08 * h)], cx, cy, 1.0, angle)[0]
        r = w * 0.36
        head = union(ellipse(ox, oy, r, r * 0.9),
                     polygon([(ox - r * 0.85, oy - r * 0.55), (ox - r * 0.55, oy - r * 1.2), (ox - r * 0.3, oy - r * 0.7)]),
                     polygon([(ox + r * 0.85, oy - r * 0.55), (ox + r * 0.55, oy - r * 1.2), (ox + r * 0.3, oy - r * 0.7)]))
        paint(canvas, intersect(head, core), hexc("E6F4FF"))
        for side in (-1, 1):
            paint(canvas, ellipse(ox + side * r * 0.38, oy - r * 0.05, r * 0.28, r * 0.28), hexc("FFD23A"))
            paint(canvas, ellipse(ox + side * r * 0.38, oy - r * 0.05, r * 0.13, r * 0.13), hexc("0A0812"))
        paint(canvas, polygon([(ox - r * 0.12, oy + r * 0.25), (ox + r * 0.12, oy + r * 0.25), (ox, oy + r * 0.5)]), hexc("2A3A5A"))
    for off, wd in ((-0.32, 0.12), (0.02, 0.06)):
        glare = stroke(place([(-w * 0.7, h * (off + 0.55)), (w * 0.7, h * (off - 0.25))], cx, cy, 1.0, angle), h * wd, cap=False)
        paint(canvas, intersect(glare, core), hexc("FFFFFF", 225))
    hot(canvas, sparkle(*place([(w * 0.2, -h * 0.6)], cx, cy, 1.0, angle)[0], w * 0.34), "BFEAFF", 10)


def L13():
    """Silverglass, painted art: snowy owl, head (330-620, 230-500), wings spread, body to y 1000.

    Two (level 5: three) large mirror shards flank the owl; the biggest carries the owl's reflection."""
    charge = Image.new("RGBA", (W, H))
    mirror_pane(charge, 800, 760, 190, 300, 10, owl=True)
    mirror_pane(charge, 190, 800, 140, 230, -12)

    full = Image.new("RGBA", (W, H))
    mirror_pane(full, 190, 780, 160, 260, -14)
    mirror_pane(full, 815, 740, 205, 320, 10, owl=True)
    mirror_pane(full, 845, 380, 105, 165, 24)
    crack = stroke([(110, 960), (300, 900), (380, 975), (560, 915), (700, 985), (880, 940)], 14, cap=False)
    paint(full, grow(crack, 6), hexc(INK))
    hot(full, crack, "BFEAFF", 10)
    return charge, full


def L18():
    """Goldchirr, painted art: gold cicada, head (400-650, 400-600), wings (50-950, 280-700), legs to y 1100."""
    charge = Image.new("RGBA", (W, H))
    coin(charge, 215, 860, 108, 14)
    twinkles(charge, ((360, 760, 20), (120, 720, 16)), "FFFFFF")

    full = Image.new("RGBA", (W, H))
    for x, y, r, t in ((190, 870, 104, 14), (330, 730, 70, -20), (120, 690, 54, 30)):
        coin(full, x, y, r, t)
    for x, y in ((735, 935), (865, 935), (800, 868)):
        gold_bar(full, x, y, 150, 66)
    twinkles(full, ((800, 780, 24), (420, 880, 18), (640, 840, 16)), "FFFFFF")
    return charge, full


def F01():
    """Razorlynx, painted art: lynx head (420-850, 100-550), energy orb (180-380, 600-780), orange gi
    and legs across the lower card.

    Three bold silver slashes with a crimson edge and a dark outline across the lower card;
    level 5 crosses them into an X."""
    def claw(canvas, p0, p1, width, bend):
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        n = math.hypot(dx, dy) or 1
        mid = ((p0[0] + p1[0]) / 2 - dy / n * bend, (p0[1] + p1[1]) / 2 + dx / n * bend)
        pts = bezier(p0, lerp(p0, mid, 0.66), lerp(p1, mid, 0.66), p1, 50)
        mask = stroke(pts, swell(width, 3), cap=False)
        glow(canvas, mask, hexc("FF2A3A"), 20, 0.9)
        paint(canvas, grow(mask, 18), hexc(INK))
        paint(canvas, grow(mask, 10), hexc("D80A28"))
        paint(canvas, mask, hexc("E6ECF5"))
        paint(canvas, intersect(mask, shift(mask, 0, -width * 0.3)), hexc("AEB8C8"))
        paint(canvas, stroke(pts[6:-6], swell(width * 0.34, 1), cap=False), hexc("FFFFFF"))

    down = [((830 - k * 95, 640 + k * 10), (420 - k * 95, 985 - k * 5)) for k in range(3)]
    across = [((170 + k * 95, 640 + k * 10), (580 + k * 95, 985 - k * 5)) for k in range(3)]
    charge = Image.new("RGBA", (W, H))
    for p0, p1 in down:
        claw(charge, p0, p1, 58, 28)

    full = Image.new("RGBA", (W, H))
    for p0, p1 in across:
        claw(full, p0, p1, 58, -28)
    for p0, p1 in down:
        claw(full, p0, p1, 66, 28)
    twinkles(full, ((560, 600, 20), (130, 600, 16)), "FFE0E4")
    return charge, full


RECIPES = {
    "S06": S06, "S12": S12, "S17": S17, "S24": S24, "S27": S27, "S30": S30, "S34": S34, "S35": S35, "S39": S39,
    "S40": S40, "S41": S41, "S44": S44, "S46": S46, "S49": S49, "S50": S50, "S51": S51, "S53": S53, "S58": S58,
    "L02": L02, "L05": L05, "L08": L08, "L09": L09, "L10": L10, "L12": L12, "L13": L13, "L18": L18, "F01": F01,
}


def finish(layer: Image.Image) -> Image.Image:
    premultiplied = layer.convert("RGBa").resize(OUTPUT, Image.Resampling.LANCZOS)
    return premultiplied.convert("RGBA")


def main() -> None:
    out = Path(sys.argv[1])
    ids = sys.argv[2:] or sorted(RECIPES)
    out.mkdir(parents=True, exist_ok=True)
    mapping_path = out / "effects-map.json"
    mapping = json.loads(mapping_path.read_text(encoding="utf-8")) if mapping_path.exists() else {}
    for pet_id in ids:
        charge, full = RECIPES[pet_id]()
        paths = []
        for stage, layer in (("charge", charge), ("full", full)):
            path = out / f"{pet_id}-{stage}.png"
            finish(layer).save(path)
            paths.append(str(path.resolve()))
        mapping[pet_id] = {"card": paths}
        print(pet_id, *paths)
    mapping = dict(sorted(mapping.items(), key=lambda kv: ("SLF".index(kv[0][0]), int(kv[0][1:]))))
    mapping_path.write_text(json.dumps(mapping, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
