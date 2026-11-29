"""S13 COPY of tools/niagara/ability_lib/pack_ability_lib.py (package 4). Only change: each pass's checks also
record its own first/peak/last frame (log only). Run:
    uv run --with numpy --with pillow python -B D:/Roblox/SuperheroPets/ability/S13/niagara/pack_s13.py \\
        --take D:/Roblox/SuperheroPets/ability/S13/niagara/takes/t01 --out D:/Roblox/SuperheroPets/ability/S13/niagara/sheets
Review composites land in <out>/review (copy them to S13/niagara/review).

Original notes follow.
Pack ability library captures into Roblox flipbook sheets, check them and write review composites.

    uv run --with numpy --with pillow python -B tools/niagara/ability_lib/pack_ability_lib.py \\
        --take D:/Roblox/SuperheroPets/ability/p4-niagara/takes/t02 [--take <later take> ...] \\
        --out D:/Roblox/SuperheroPets/ability/p4-niagara/sheets

Later --take arguments override earlier ones per system. Per system and pass the packer downsamples the
supersampled frames (premultiplied box filter), packs cells left-to-right, top-to-bottom (volume: 8x8 of 128 px;
hero: 4x4 of 256 px, a second sheet for frames 16-31; strip: one image), and checks that every declared pass is
visible, that nothing is cut off at the cell border and that the frames actually change. Review composites put
the first, brightest and last cells over a dark floor, grass and snow with Roblox blending (dark pass alpha
blended, emissive and core passes added) and write <out>/review/<Library>_<Effect>.png. The manifest
(<out>/manifest.json) records the Niagara asset path, engine, seed, capture settings and every sheet's digest.
"""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

GRIDS = {"volume": (8, 128), "hero": (4, 256)}
BACKGROUNDS = {"dark floor": (0.165, 0.176, 0.2), "grass": (0.37, 0.62, 0.23), "snow": (0.91, 0.93, 0.95)}
# Review tints: a sample species palette (Haildrum coral body, navy dark) and a neutral floor tint.
TINTS = {"emissive": (1.0, 0.62, 0.5), "core": (1.0, 1.0, 1.0), "dark": (0.42, 0.4, 0.38)}
OVERVIEW = {}
# Directional bakes that would get a travel-up copy for VelocityParallel. Empty: the private Play probe
# (2026-11-29, arrow texture) showed VelocityParallel at Rotation 0 already lays the texture +U along the velocity,
# facing the camera about that axis with V mirrored, so the ordinary sheets play as streaks.
STREAK = set()


def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def load_frame(path, cell):
    """Straight-alpha sRGB PNG -> premultiplied box downsample -> straight float RGBA (sRGB rgb, linear a)."""
    rgba = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float64) / 255.0
    size = rgba.shape[0]
    if size != cell:
        f = size // cell
        lin = srgb_to_linear(rgba[..., :3]) * rgba[..., 3:4]
        stack = np.concatenate([lin, rgba[..., 3:4]], axis=2)
        stack = stack.reshape(cell, f, cell, f, 4).mean(axis=(1, 3))
        a = stack[..., 3:4]
        rgb = np.where(a > 1e-5, stack[..., :3] / np.maximum(a, 1e-5), 0)
        rgba = np.concatenate([linear_to_srgb(rgb), a], axis=2)
    return rgba


def load_strip(path, size):
    img = Image.open(path).convert("RGBA")
    if img.size != tuple(size):
        # premultiplied resize
        arr = np.asarray(img, dtype=np.float64) / 255.0
        lin = srgb_to_linear(arr[..., :3]) * arr[..., 3:4]
        pm = np.concatenate([lin, arr[..., 3:4]], axis=2)
        fx, fy = arr.shape[1] // size[0], arr.shape[0] // size[1]
        pm = pm.reshape(size[1], fy, size[0], fx, 4).mean(axis=(1, 3))
        a = pm[..., 3:4]
        rgb = np.where(a > 1e-5, pm[..., :3] / np.maximum(a, 1e-5), 0)
        return np.concatenate([linear_to_srgb(rgb), a], axis=2)
    return np.asarray(img, dtype=np.float64) / 255.0


def to_image(rgba):
    return Image.fromarray(np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8), "RGBA")


def edge_alpha(frame):
    border = np.concatenate([frame[0, :, 3], frame[-1, :, 3], frame[:, 0, 3], frame[:, -1, 3]])
    return float(border.max())


def composite(bg, layers):
    """layers: [(pass, rgba)] in draw order. Roblox: LightEmission 0 alpha blends, 1 adds."""
    out = np.ones(layers[0][1].shape[:2] + (3,)) * np.array(bg)
    out = srgb_to_linear(out)
    for name, rgba in layers:
        tint = np.array(TINTS[name])
        rgb = srgb_to_linear(rgba[..., :3]) * srgb_to_linear(tint)
        a = rgba[..., 3:4]
        if name == "dark":
            out = out * (1 - a) + rgb * a
        else:
            out = out + rgb * a
    return linear_to_srgb(out)


def pack_system(key, row, take, out_dir):
    library, effect = key.split("/")
    src = take / library / effect
    ss = row["_ss"]
    entry = {"system": row["system"], "engine": row["_engine"], "version": row["_version"], "seed": row["seed"],
             "take": str(take), "duration": row["duration"], "layout": row["layout"], "frames": row["frames"],
             "view": row["view"], "pivot": row.get("pivot"), "view_width": row.get("view_width", 200.0),
             "loop": row.get("loop"), "use": row.get("use"),
             "emitters": row["emitters"], "capture": {"ortho": row["capture"]["ortho"], "ss": ss,
                                                      "rendered": row["capture"]["size"], "tick": row["_tick"]},
             "passes": {}, "checks": {}}
    frames = {}
    passes = row["passes"]
    if row["layout"] == "strip":
        size = row["capture"]["size"][0] // ss, row["capture"]["size"][1] // ss
        for p in passes + ["beauty"]:
            frames[p] = [load_strip(sorted((src / p).glob("frame_*.png"))[i], size) for i in range(row["frames"])]
    else:
        grid, cell = GRIDS[row["layout"]]
        for p in passes + ["beauty"]:
            files = sorted((src / p).glob("frame_*.png"))
            if len(files) != row["frames"]:
                raise RuntimeError(f"{key}/{p}: {len(files)} frames, expected {row['frames']}")
            frames[p] = [load_frame(f, cell) for f in files]
    # Checks
    beauty_alpha = [float(f[..., 3].sum()) for f in frames["beauty"]]
    peak = int(np.argmax(beauty_alpha))
    first = next((i for i, v in enumerate(beauty_alpha) if v > 4.0), 0)
    last = max((i for i, v in enumerate(beauty_alpha) if v > 4.0), default=len(beauty_alpha) - 1)
    entry["checks"]["first_peak_last"] = [first, peak, last]
    for p in passes:
        coverage = [float((f[..., 3] > 0.5).sum()) for f in frames[p]]
        visible = [float((f[..., 3] > 0.1).sum()) for f in frames[p]]
        pass_alpha = [float(f[..., 3].sum()) for f in frames[p]]
        lit = [i for i, v in enumerate(pass_alpha) if v > 4.0] or [0]
        entry["checks"][p] = {
            "first_peak_last": [lit[0], int(np.argmax(pass_alpha)), lit[-1]],
            "max_opaque_px": int(max(coverage)),
            "max_visible_px": int(max(visible)),
            "max_edge_alpha": round(max(edge_alpha(f) for f in frames[p]), 3) if row["layout"] != "strip" else None,
            "distinct_frames": int(len({hashlib.sha1(np.round(f * 64).astype(np.uint8).tobytes()).hexdigest() for f in frames[p]})),
        }
        if max(visible) < 16:
            raise RuntimeError(f"{key}: pass {p} is empty")
    # Sheets
    for p in passes:
        if row["layout"] == "strip":
            # Roblox Beams run the texture's V axis from Attachment0 to Attachment1 (checked in private Play
            # 2026-11-29), so strips are stored turned a quarter: 256 px across the beam, 1024 px along it.
            names = []
            for i, f in enumerate(frames[p]):
                name = f"{library}_{effect}_{p}" + (f"_{i + 1}" if len(frames[p]) > 1 else "") + ".png"
                to_image(f).rotate(90, expand=True).save(out_dir / name, optimize=True)
                names.append(name)
            sheets = names
            entry["passes"][p] = {"files": sheets, "size": list(frames[p][0].shape[:2]), "frames": len(sheets),
                                  "orientation": "beam axis along V (image vertical)"}
        else:
            grid, cell = GRIDS[row["layout"]]
            per = grid * grid
            sheets = []
            for s in range(0, row["frames"], per):
                sheet = np.zeros((grid * cell, grid * cell, 4))
                for i, f in enumerate(frames[p][s:s + per]):
                    r, c = divmod(i, grid)
                    sheet[r * cell:(r + 1) * cell, c * cell:(c + 1) * cell] = f
                name = f"{library}_{effect}_{p}" + (f"_{s // per + 1}" if row["frames"] > per else "") + ".png"
                to_image(sheet).save(out_dir / name, optimize=True)
                sheets.append(name)
            entry["passes"][p] = {"files": sheets, "grid": grid, "cellSize": cell, "frames": row["frames"],
                                  "framesPerSheet": per, "lifetime": row["duration"]}
        entry["passes"][p]["sha256"] = [hashlib.sha256((out_dir / n).read_bytes()).hexdigest() for n in sheets]
    if key in STREAK and row["layout"] in GRIDS:
        # VelocityParallel particles put the texture's top on the velocity, so a streak copy turns every cell a
        # quarter counter-clockwise: the baked travel direction (+U) becomes up (-V).
        grid, cell = GRIDS[row["layout"]]
        per = grid * grid
        entry["streak"] = {}
        for p in passes:
            sheet = np.zeros((grid * cell, grid * cell, 4))
            for i, f in enumerate(frames[p][:per]):
                r, c = divmod(i, grid)
                sheet[r * cell:(r + 1) * cell, c * cell:(c + 1) * cell] = np.rot90(f, 1)
            name = f"{library}_{effect}_{p}_up.png"
            to_image(sheet).save(out_dir / name, optimize=True)
            entry["streak"][p] = {"files": [name], "grid": grid, "cellSize": cell, "frames": min(per, row["frames"]),
                                  "framesPerSheet": per, "lifetime": row["duration"],
                                  "sha256": [hashlib.sha256((out_dir / name).read_bytes()).hexdigest()]}
    review(key, entry, frames, passes, first, peak, last, out_dir)
    return entry


def review(key, entry, frames, passes, first, peak, last, out_dir):
    library, effect = key.split("/")
    order = [p for p in ("dark", "emissive", "core") if p in passes]
    picks = [first, peak, last]
    tile = frames["beauty"][0].shape[1], frames["beauty"][0].shape[0]
    scale = max(1, 192 // tile[1])
    tw, th = tile[0] * scale, tile[1] * scale
    cols = len(picks) * len(BACKGROUNDS)
    rows = 1 + len(order)
    sheet = Image.new("RGB", (cols * tw, rows * th + 22 * rows), (24, 24, 28))
    draw = ImageDraw.Draw(sheet)
    for r in range(rows):
        y = r * (th + 22)
        label = "combined (Roblox blend, sample tint)" if r == 0 else f"{order[r - 1]} pass only"
        draw.text((4, y + 4), f"{key}  {label}", fill=(230, 230, 230))
        for b, (bg_name, bg) in enumerate(BACKGROUNDS.items()):
            for j, idx in enumerate(picks):
                layers = [(p, frames[p][idx]) for p in order] if r == 0 else [(order[r - 1], frames[order[r - 1]][idx])]
                img = composite(bg, layers)
                im = Image.fromarray(np.clip(np.round(img * 255), 0, 255).astype(np.uint8), "RGB")
                im = im.resize((tw, th), Image.NEAREST)
                x = (b * len(picks) + j) * tw
                sheet.paste(im, (x, y + 22))
                if r == 0:
                    draw.text((x + 4, y + 26), f"{bg_name} {['first', 'peak', 'last'][j]} #{idx}", fill=(255, 255, 255))
    tiles = []
    for bg_name, idx in (("grass", first), ("grass", peak), ("grass", last), ("dark floor", peak), ("snow", peak)):
        img = composite(BACKGROUNDS[bg_name], [(p, frames[p][idx]) for p in order])
        tiles.append(Image.fromarray(np.clip(np.round(img * 255), 0, 255).astype(np.uint8), "RGB").resize((160, 160 * tile[1] // tile[0])))
    OVERVIEW[key] = tiles
    path = out_dir / "review" / f"{library}_{effect}.png"
    path.parent.mkdir(exist_ok=True)
    sheet.save(path)
    entry["review"] = str(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--take", action="append", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--only", help="S13 addition: comma list of systems to (re)pack; others keep their manifest entry")
    args = parser.parse_args()
    only = set(args.only.split(",")) if args.only else None
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    chosen = {}
    for take in map(Path, args.take):
        results = json.loads((take / "results.json").read_text(encoding="utf-8"))
        for key, row in results["systems"].items():
            if only and key not in only:
                continue
            if row["status"] != "captured":
                print("skip", key, row["status"])
                continue
            row["_ss"], row["_engine"], row["_version"], row["_tick"] = results["ss"], results["engine"], results["version"], results["tick"]
            chosen[key] = (take, row)
    manifest_path = out_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {"systems": {}}
    for key, (take, row) in sorted(chosen.items()):
        try:
            entry = pack_system(key, row, take, out_dir)
        except RuntimeError as error:
            print("FAIL", key, error)
            manifest["systems"].pop(key, None)
            continue
        manifest["systems"][key] = entry
        print(key, entry["checks"])
    manifest_path.write_text(json.dumps(manifest, indent=1), encoding="utf-8")
    for library in sorted({k.split("/")[0] for k in OVERVIEW}):
        keys = [k for k in sorted(OVERVIEW) if k.startswith(library + "/")]
        rows = [(k, OVERVIEW[k]) for k in keys]
        width = 150 + 5 * 160
        height = sum(t[0].size[1] + 4 for _, t in rows) + 24
        sheet = Image.new("RGB", (width, height), (24, 24, 28))
        draw = ImageDraw.Draw(sheet)
        draw.text((4, 4), f"{library}: first / peak / last on grass, peak on dark floor, peak on snow (sample tint)", fill=(230, 230, 230))
        y = 24
        for k, tiles in rows:
            draw.text((4, y + 4), k.split("/")[1], fill=(230, 230, 230))
            for i, t in enumerate(tiles):
                sheet.paste(t, (150 + i * 160, y))
            y += tiles[0].size[1] + 4
        sheet.save(out_dir / "review" / f"_{library}_overview.png")


if __name__ == "__main__":
    main()
