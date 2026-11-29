"""Rasterize the remaining roster's original painted faces for Roblox decals."""

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "src/shared/Pets/AtlasBodyRecipes.luau"
ROW = re.compile(
    r'(\w\d\d) = \{ "(\w+)", [^,]+, [^,]+, [^,]+, "\w+", '
    r'"([0-9A-F]+)", "([0-9A-F]+)", "([0-9A-F]+)", "(\w+)", "(\w+)"'
)
EYE = {
    "almond": (41, 23, 10, "almond"), "arch": (38, 30, 13, "arch"),
    "bat": (42, 28, 9, "almond"), "brow": (39, 25, 12, "squared"),
    "calm": (34, 21, 11, "almond"), "cluster": (32, 26, 14, "facet"),
    "facet": (38, 31, 16, "facet"), "frog": (38, 24, 17, "arch"),
    "glint": (38, 32, 14, "arch"), "hooded": (38, 23, 12, "squared"),
    "mask": (41, 25, 13, "facet"), "oval": (34, 28, 13, "arch"),
    "owl": (47, 45, 16, "arch"), "raptor": (43, 23, 11, "almond"),
    "slit": (39, 24, 10, "facet"), "small": (29, 23, 11, "squared"),
    "smile": (36, 30, 15, "arch"),
}


def circle(x, y, rx, ry, color):
    return f'<ellipse cx="{x:g}" cy="{y:g}" rx="{rx:g}" ry="{ry:g}" fill="{color}"/>'


def path(coords, color):
    return f'<path d="{coords}" fill="{color}"/>'


def paint(pet, form, base, dark, iris, style, trim):
    eye_w, eye_h, pupil, shape = EYE[style]
    serial = int(pet[1:]) + {"S": 0, "L": 64, "F": 96}[pet[0]]
    iris, shadow, fur = f"#{iris}", f"#{dark}", f"#{base}"
    xray = style in {"slit", "raptor", "bat", "owl"}
    cream = "#EEDDC5" if form not in {"eel", "cobra", "newt", "ray"} else "#D0E1D0"
    ink = "#192536"
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">',
           f'<title>{pet} {form} {trim} face</title>']

    for sign in (-1, 1):
        x = 128 + sign * (52 + serial % 4)
        y = 100 + (serial % 7) + sign * (serial % 3 - 1) * 1.5
        w, h = eye_w + (serial % 5 - 2), eye_h + serial % 4
        out.append(f'<g transform="translate({x:g},{y:g}) scale({sign},1)">')
        if style == "owl":
            out.append(circle(1, 2, w + 4, h + 4, fur))
            out.append(circle(0, 0, w, h, shadow))
        elif style in {"mask", "cluster", "bat", "raptor"}:
            out.append(path(f"M{-w-6},{-h} Q0,{-h*1.6:g} {w+10},{-h-1} L{w+4},{h/2:g} {w-8},{h+9} {-w+4},{h+7} Z", shadow))
        if shape == "arch":
            out.append(circle(0, 1, w * 0.91, h * 0.87, ink))
            out.append(circle(0, 2, w * 0.77, h * 0.71, cream))
        elif shape == "squared":
            out.append(path(f"M{-w},{-h+4} L{w-3},{-h-2} {w+3},{h-9} {w-7},{h} {-w+7},{h} Z", ink))
            out.append(path(f"M{-w+6},{-h+9} L{w-8},{-h+5} {w-3},{h-10} {w-10},{h-5} {-w+12},{h-6} Z", cream))
        elif shape == "facet":
            out.append(path(f"M{-w},{4} L{-w*0.57:g},{-h+2} {w-5},{-h} {w},{-h*0.35:g} {w-3},{h-6} 2,{h} {-w*0.72:g},{h-8} Z", ink))
            out.append(path(f"M{-w+7},4 L{-w*0.53:g},{-h+7} {w-9},{-h+6} {w-6},{2} {w-9},{h-10} 2,{h-5} {-w*0.64:g},{h-11} Z", cream))
        else:
            out.append(path(f"M{-w},4 Q{-w/2:g},{-h:g} {w-9},{-h:g} L{w},-5 Q{w*0.8:g},{h+7} {-w*0.5:g},{h-1} Z", ink))
            out.append(path(f"M{-w+7},4 Q{-w/2:g},{-h+6} {w-10},{-h+6} L{w-6},-3 Q{w*0.69:g},{h+1} {-w*0.4:g},{h-7} Z", cream))
        out.append(circle(-1, 0, min(w * 0.58, pupil + 9), min(h * 0.70, pupil + 8), iris))
        out.append(circle(0, 0, pupil * (0.49 if xray else 1), pupil * (0.60 if style == "frog" else 1), ink))
        out.append(circle(-7, -7, 4.2 + serial % 2, 3.7, "#F8FBFF"))
        out.append(circle(6, 6, 1.8, 1.8, "#FFF8E6"))
        if style not in {"owl", "glint", "cluster", "smile"}:
            out.append(path(f"M{-w+2},{-h-4} Q{-w/4:g},{-h-13-serial%6} {w-2},{-h-9} L{w},{-h-3} Q0,{-h-8} {-w+3},{-h+1}Z", shadow))
        mark_y = h + 18 + serial % 5
        # Distinct cheek marks remain legible at binder scale beside the eyes and muzzle.
        variant = (serial + sign) % 5
        if variant == 0:
            out.append(path(f"M14,{mark_y} h27 l-13,8 h-21 Z", iris))
        elif variant == 1:
            for offset in range(3):
                out.append(circle(20 + offset * 7, mark_y + offset * 2, 2.8, 2.4, iris))
        elif variant == 2:
            out.append(path(f"M31,{mark_y-4} l8,7 -12,9 -7,-5 Z", iris))
        elif variant == 3:
            out.append(path(f"M15,{mark_y+4} Q29,{mark_y-10} 40,{mark_y+2} L37,{mark_y+7} Q28,{mark_y-4} 16,{mark_y+9} Z", iris))
        else:
            out.append(path(f"M29,{mark_y} l8,-2 -5,13 -6,2 Z", iris))
        out.append("</g>")

    if style == "cluster":
        for x in (110, 128, 146):
            out.append(circle(x, 57 + abs(x - 128) * 0.24, 6, 5, iris))
    if form not in {"crane", "bird", "raptor", "owl", "puffin", "runner", "loon", "spider", "mantis", "dragonfly", "jelly"}:
        out.append(path("M114,166 Q128,158 142,166 L139,174 Q128,184 117,174Z", shadow))
        if style in {"smile", "bat", "frog", "glint"}:
            out.append(path("M105,190 Q128,207 152,186 Q134,216 105,194Z", ink))
    if style in {"owl", "mask"}:
        out.append(path(f"M128,38 l{7+serial%5},12 -{7+serial%5},11 -{7+serial%5},-11 Z", iris))
    out.append("</svg>")
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    shapes = ROW.findall(DATA.read_text(encoding="utf-8"))
    assert len(shapes) == 64 and len({row[0] for row in shapes}) == 64
    manifest = {}
    for row in shapes:
        pet = row[0]
        svg, png = out / (pet + ".svg"), out / (pet + ".png")
        svg.write_text(paint(*row), encoding="utf-8")
        subprocess.run(["magick", "-background", "none", "-density", "144", str(svg),
                        "-resize", "256x256", "-strip", "PNG32:" + str(png)], check=True)
        manifest[pet] = {"file": png.name, "sha256": hashlib.sha256(png.read_bytes()).hexdigest()}
    assert len({file["sha256"] for file in manifest.values()}) == 64
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Rasterized {len(shapes)} custom faces in {out}")
