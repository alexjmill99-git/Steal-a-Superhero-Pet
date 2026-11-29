"""Bake the three seamless daylight cubemap faces used by World 1."""

import math
from pathlib import Path
import shutil
import struct
import zlib

from build_review_world import ROOT


def sky_color(elevation, daylight=False):
    stops = ((-1, (156, 181, 186)), (-0.15, (177, 209, 214)), (0, (157, 202, 214)),
             (0.23, (119, 186, 209)), (0.58, (87, 164, 205)), (1, (62, 138, 192)))
    if daylight:
        # Scene-referred sky colors compensate for the daylight tonemap. Match
        # the near-horizontal camera angles seen in all four reference biomes.
        stops = ((-1, (156,181,186)), (-0.15, (184,212,219)), (0, (184,214,224)),
                 (0.23, (153,200,220)), (0.58, (124,178,216)), (1, (96,157,203)))
    for (a, lower), (b, upper) in zip(stops, stops[1:]):
        if elevation <= b:
            t = (elevation-a)/(b-a)
            return tuple(round(x+(y-x)*t) for x, y in zip(lower, upper))
    return stops[-1][1]


def chunk(kind, data):
    return struct.pack(">I", len(data))+kind+data+struct.pack(">I", zlib.crc32(kind+data))


def bake():
    scratch = Path("D:/Roblox/SuperheroPets/ref/blender-world")
    scratch.mkdir(parents=True, exist_ok=True)
    art = ROOT / "world/art/textures"
    art.mkdir(parents=True, exist_ok=True)
    side = 512
    for name in ("SkyHorizon", "SkyZenith", "SkyNadir", "DaylightHorizon", "DaylightZenith"):
        face = "Horizon" if name.endswith("Horizon") else ("Zenith" if name.endswith("Zenith") else "Nadir")
        raw = bytearray()
        for row in range(side):
            raw.append(0)
            v = 1-2*row/(side-1)
            for col in range(side):
                u = 2*col/(side-1)-1
                height = v if face == "Horizon" else (1 if face == "Zenith" else -1)
                raw.extend(sky_color(height/math.sqrt(1+v*v+u*u), name.startswith("Daylight")))
        out = scratch / (name+".png")
        header = struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)
        out.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR", header)+chunk(b"IDAT", zlib.compress(raw, 9))+chunk(b"IEND", b""))
        shutil.copyfile(out, art / out.name)


if __name__ == "__main__":
    bake()
