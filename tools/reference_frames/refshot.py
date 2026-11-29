#!/usr/bin/env python3
"""Pull still frames, native-resolution crops and contact sheets from the reference recordings.

Run from anywhere inside the repository:

    python tools/reference_frames/refshot.py list
    python tools/reference_frames/refshot.py frame fresh 12:34.5
    python tools/reference_frames/refshot.py frame fresh 12:34.5 --crop 0.0,0.25,0.12,0.5
    python tools/reference_frames/refshot.py sheet a 02:39 02:52 --every 1 --cols 4
    python tools/reference_frames/refshot.py sample fresh 05:00 06:00 --every 2
    python tools/reference_frames/refshot.py sheets fresh --every 2          # whole recording, 2x2 sheets
    python tools/reference_frames/refshot.py pair fresh 12:34.5 path/to/studio.png --crop 0,0,0.2,1

Outputs land in D:/Roblox/SuperheroPets/ref/ unless --out is given. Set SASP_SCRATCH to use another
scratch folder; on a machine without D:/Roblox the fallback is .tmp/ in the repository. Every command
prints the written path(s), one per line, so the caller can open them.

Needs an ffmpeg executable. Lookup order: $REF_FFMPEG, PATH, the imageio-ffmpeg package,
then any imageio-ffmpeg binary already in the uv cache. If none is found, run through uv:

    uv run --with imageio-ffmpeg python tools/reference_frames/refshot.py list
"""

from __future__ import annotations

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]


def scratch_root() -> Path:
    """Project scratch folder. Kept off the repository because the checkout sits in a synced folder."""
    env = os.environ.get("SASP_SCRATCH")
    if env:
        return Path(env)
    if Path("D:/Roblox").is_dir():
        return Path("D:/Roblox/SuperheroPets")
    return REPO / ".tmp"


OUT_ROOT = scratch_root() / "ref"

# alias -> (file, label used in the analysis chapters, what it covers)
VIDEOS = {
    "a": ("BaseGameReference.mp4", "A", "Level 1 start, three expeditions, death in Frozen Peaks"),
    "b": ("GameReference2.mp4", "B", "Bench tiers 20-23 and native purchase prompts"),
    "c": ("BaseGameReference2.mp4", "C", "Manual placement, fusion and paid level"),
    "pet": ("PetReference.mp4", "Pet", "Companion follow, boss fight, fenced pen and drum (different game)"),
    "pet2": ("PetReference2.mp4", "Pet 2", "Companion target focus, circling, team slots and studded creature art"),
    "pet3": ("PetReference3.mp4", "Pet 3", "Owner-selected body, physical face and regional surface reference"),
    "fresh": ("GameReferenceFresh.mp4", "Fresh", "41-minute fresh-profile session"),
}


def find_ffmpeg() -> str:
    env = os.environ.get("REF_FFMPEG")
    if env and Path(env).exists():
        return env
    found = shutil.which("ffmpeg")
    if found:
        return found
    try:
        import imageio_ffmpeg  # type: ignore

        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:
        pass
    patterns = []
    local = os.environ.get("LOCALAPPDATA")
    if local:
        patterns.append(os.path.join(local, "uv", "cache", "archive-v0", "*", "imageio_ffmpeg", "binaries", "ffmpeg*"))
    patterns.append(os.path.expanduser("~/.cache/uv/archive-v0/*/imageio_ffmpeg/binaries/ffmpeg*"))
    for pattern in patterns:
        hits = sorted(glob.glob(pattern))
        if hits:
            return hits[-1]
    sys.exit(
        "No ffmpeg found. Set REF_FFMPEG, install ffmpeg, or run:\n"
        "  uv run --with imageio-ffmpeg python tools/reference_frames/refshot.py ..."
    )


def video_path(alias: str) -> Path:
    key = alias.lower()
    if key not in VIDEOS:
        candidate = Path(alias)
        if candidate.exists():
            return candidate.resolve()
        sys.exit(f"Unknown recording '{alias}'. Use one of: {', '.join(VIDEOS)} or a file path.")
    path = REPO / VIDEOS[key][0]
    if not path.exists():
        sys.exit(f"{path.name} is not in the repository root. The recordings are local files, not tracked by git.")
    return path


def parse_time(text: str) -> float:
    """Accept 754, 754.5, 12:34, 12:34.5 or 1:02:03."""
    parts = text.strip().split(":")
    try:
        seconds = 0.0
        for part in parts:
            seconds = seconds * 60 + float(part)
    except ValueError:
        sys.exit(f"Cannot read time '{text}'. Use seconds or mm:ss(.s).")
    return seconds


def stamp(seconds: float) -> str:
    minutes = int(seconds // 60)
    rest = seconds - minutes * 60
    text = f"{minutes:02d}m{rest:04.1f}s"
    return text.replace(".", "_")


def clock(seconds: float) -> str:
    minutes = int(seconds // 60)
    return f"{minutes:02d}:{seconds - minutes * 60:04.1f}"


def probe(ffmpeg: str, path: Path) -> tuple[float, int, int]:
    result = subprocess.run([ffmpeg, "-hide_banner", "-i", str(path)], capture_output=True, text=True)
    text = result.stderr
    duration = 0.0
    match = re.search(r"Duration: (\d+):(\d+):(\d+\.\d+)", text)
    if match:
        duration = int(match[1]) * 3600 + int(match[2]) * 60 + float(match[3])
    width = height = 0
    match = re.search(r"Video:.*?(\d{3,5})x(\d{3,5})", text)
    if match:
        width, height = int(match[1]), int(match[2])
    return duration, width, height


def crop_filter(spec: str | None, width: int, height: int) -> str | None:
    """x,y,w,h. Values <= 1 are fractions of the frame, larger values are source pixels."""
    if not spec:
        return None
    try:
        x, y, w, h = (float(v) for v in spec.split(","))
    except ValueError:
        sys.exit("--crop takes x,y,w,h (fractions of the frame, or source pixels).")
    if max(x, y, w, h) <= 1.0:
        x, w = x * width, w * width
        y, h = y * height, h * height
    x, y = max(0, int(x)), max(0, int(y))
    w = max(2, min(int(w), width - x)) // 2 * 2
    h = max(2, min(int(h), height - y)) // 2 * 2
    return f"crop={w}:{h}:{x}:{y}"


def run(ffmpeg: str, args: list[str]) -> None:
    result = subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-y", *args], capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(result.stderr.strip() or "ffmpeg failed")


def grab(ffmpeg: str, path: Path, seconds: float, out: Path, filters: list[str]) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    args = ["-ss", f"{seconds:.3f}", "-i", str(path), "-frames:v", "1", "-q:v", "2"]
    if filters:
        args += ["-vf", ",".join(filters)]
    run(ffmpeg, args + [str(out)])


def cmd_list(args: argparse.Namespace) -> None:
    ffmpeg = find_ffmpeg()
    for alias, (name, label, covers) in VIDEOS.items():
        path = REPO / name
        if not path.exists():
            print(f"{alias:6} {label:6} MISSING  {name}")
            continue
        duration, width, height = probe(ffmpeg, path)
        print(f"{alias:6} {label:6} {clock(duration):>8}  {width}x{height}  {name}  - {covers}")


def cmd_frame(args: argparse.Namespace) -> None:
    ffmpeg = find_ffmpeg()
    path = video_path(args.video)
    _, width, height = probe(ffmpeg, path)
    for text in args.times:
        seconds = parse_time(text)
        filters = []
        crop = crop_filter(args.crop, width, height)
        if crop:
            filters.append(crop)
        if args.width:
            filters.append(f"scale={args.width}:-2")
        suffix = "_crop" if crop else ""
        out = Path(args.out) if args.out and len(args.times) == 1 else OUT_ROOT / args.video / f"{stamp(seconds)}{suffix}.jpg"
        grab(ffmpeg, path, seconds, out, filters)
        print(out)


def cmd_sample(args: argparse.Namespace) -> None:
    ffmpeg = find_ffmpeg()
    path = video_path(args.video)
    duration, width, height = probe(ffmpeg, path)
    start = parse_time(args.start)
    end = min(parse_time(args.end), duration)
    folder = Path(args.out) if args.out else OUT_ROOT / args.video / f"sample_{stamp(start)}_{stamp(end)}"
    folder.mkdir(parents=True, exist_ok=True)
    filters = []
    crop = crop_filter(args.crop, width, height)
    if crop:
        filters.append(crop)
    filters.append(f"scale={args.width}:-2")
    seconds = start
    count = 0
    while seconds <= end + 1e-6:
        grab(ffmpeg, path, seconds, folder / f"{stamp(seconds)}.jpg", filters)
        seconds += args.every
        count += 1
    print(folder)
    print(f"{count} frames, {clock(start)} to {clock(end)}, every {args.every}s", file=sys.stderr)


def cmd_sheet(args: argparse.Namespace) -> None:
    """Contact sheet with the clock time printed on each tile."""
    ffmpeg = find_ffmpeg()
    path = video_path(args.video)
    duration, width, height = probe(ffmpeg, path)
    start = parse_time(args.start)
    end = min(parse_time(args.end), duration)
    times = []
    seconds = start
    while seconds <= end + 1e-6 and len(times) < 64:
        times.append(seconds)
        seconds += args.every
    cols = args.cols
    rows = -(-len(times) // cols)
    (OUT_ROOT / args.video).mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="_tiles_", dir=OUT_ROOT / args.video))
    crop = crop_filter(args.crop, width, height)
    font = "C\\:/Windows/Fonts/arialbd.ttf" if os.name == "nt" else None
    for index, seconds in enumerate(times):
        filters = [crop] if crop else []
        filters.append(f"scale={args.tile}:-2")
        label = clock(seconds).replace(":", "\\:")
        draw = f"drawtext=text='{label}':x=8:y=8:fontsize=28:fontcolor=white:box=1:boxcolor=black@0.7:boxborderw=6"
        if font:
            draw += f":fontfile='{font}'"
        tile = work / f"t{index:03d}.jpg"
        try:
            grab(ffmpeg, path, seconds, tile, filters + [draw])
        except SystemExit:
            grab(ffmpeg, path, seconds, tile, filters)
    out = Path(args.out) if args.out else OUT_ROOT / args.video / f"sheet_{stamp(start)}_{stamp(end)}.jpg"
    run(ffmpeg, ["-framerate", "1", "-i", str(work / "t%03d.jpg"), "-vf", f"tile={cols}x{rows}:padding=4", "-frames:v", "1", "-q:v", "2", str(out)])
    shutil.rmtree(work)
    print(out)


def cmd_sheets(args: argparse.Namespace) -> None:
    """Whole-recording contact sheets in one decode pass, clock time printed on every tile.

    Sheet sNNNN starts at NNNN x (cols x rows x every) seconds.
    """
    ffmpeg = find_ffmpeg()
    path = video_path(args.video)
    duration, _, _ = probe(ffmpeg, path)
    folder = Path(args.out) if args.out else scratch_root() / "sheets" / args.video
    folder.mkdir(parents=True, exist_ok=True)
    draw = "drawtext=text='%{pts\:hms}':x=8:y=8:fontsize=30:fontcolor=white:box=1:boxcolor=black@0.75:boxborderw=6"
    if os.name == "nt":
        draw += ":fontfile='C\:/Windows/Fonts/arialbd.ttf'"
    rate = f"1/{args.every:g}" if args.every >= 1 else f"{1 / args.every:g}"
    graph = f"fps={rate},scale={args.tile}:-2,{draw},tile={args.cols}x{args.rows}:padding=4"
    run(ffmpeg, ["-hwaccel", "auto", "-i", str(path), "-vf", graph, "-q:v", "3", "-start_number", "0", str(folder / "s%04d.jpg")])
    span = args.cols * args.rows * args.every
    count = len(list(folder.glob("s*.jpg")))
    print(folder)
    print(f"{count} sheets; sheet N starts at N x {span:g} s; {clock(duration)} total", file=sys.stderr)


def cmd_pair(args: argparse.Namespace) -> None:
    """Reference frame beside a Studio capture at the same height, for side-by-side review."""
    ffmpeg = find_ffmpeg()
    path = video_path(args.video)
    _, width, height = probe(ffmpeg, path)
    ours = Path(args.capture)
    if not ours.exists():
        sys.exit(f"{ours} does not exist")
    seconds = parse_time(args.time)
    (OUT_ROOT / args.video).mkdir(parents=True, exist_ok=True)
    handle, name = tempfile.mkstemp(prefix="_pair_", suffix=".jpg", dir=OUT_ROOT / args.video)
    os.close(handle)
    left = Path(name)
    filters = []
    crop = crop_filter(args.crop, width, height)
    if crop:
        filters.append(crop)
    grab(ffmpeg, path, seconds, left, filters)
    out = Path(args.out) if args.out else OUT_ROOT / "pairs" / f"{args.video}_{stamp(seconds)}_vs_{ours.stem}.jpg"
    out.parent.mkdir(parents=True, exist_ok=True)
    h = args.height
    graph = f"[0:v]scale=-2:{h}[l];[1:v]scale=-2:{h}[r];[l][r]hstack=inputs=2"
    if args.capture_crop:
        graph = f"[0:v]scale=-2:{h}[l];[1:v]crop=iw*{{w}}:ih*{{h}}:iw*{{x}}:ih*{{y}},scale=-2:{h}[r];[l][r]hstack=inputs=2"
        x, y, w, hh = (float(v) for v in args.capture_crop.split(","))
        graph = graph.format(x=x, y=y, w=w, h=hh)
    run(ffmpeg, ["-i", str(left), "-i", str(ours), "-filter_complex", graph, "-frames:v", "1", "-q:v", "2", str(out)])
    left.unlink(missing_ok=True)
    print(out)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("list", help="recordings, durations and sizes").set_defaults(func=cmd_list)

    p = sub.add_parser("frame", help="one still per time; add --crop for a native-resolution detail")
    p.add_argument("video")
    p.add_argument("times", nargs="+", help="seconds or mm:ss(.s)")
    p.add_argument("--crop", help="x,y,w,h as fractions (0-1) or source pixels")
    p.add_argument("--width", type=int, help="scale the result to this width; omit for native pixels")
    p.add_argument("--out")
    p.set_defaults(func=cmd_frame)

    p = sub.add_parser("sample", help="a folder of stills across a time range")
    p.add_argument("video")
    p.add_argument("start")
    p.add_argument("end")
    p.add_argument("--every", type=float, default=2.0)
    p.add_argument("--width", type=int, default=1716)
    p.add_argument("--crop")
    p.add_argument("--out")
    p.set_defaults(func=cmd_sample)

    p = sub.add_parser("sheet", help="one contact sheet across a time range (max 64 tiles)")
    p.add_argument("video")
    p.add_argument("start")
    p.add_argument("end")
    p.add_argument("--every", type=float, default=2.0)
    p.add_argument("--cols", type=int, default=3)
    p.add_argument("--tile", type=int, default=1144, help="tile width in pixels")
    p.add_argument("--crop")
    p.add_argument("--out")
    p.set_defaults(func=cmd_sheet)

    p = sub.add_parser("sheets", help="contact sheets for a whole recording, for a first sweep")
    p.add_argument("video")
    p.add_argument("--every", type=float, default=2.0, help="seconds between tiles")
    p.add_argument("--cols", type=int, default=2)
    p.add_argument("--rows", type=int, default=2)
    p.add_argument("--tile", type=int, default=858, help="tile width in pixels")
    p.add_argument("--out")
    p.set_defaults(func=cmd_sheets)

    p = sub.add_parser("pair", help="reference frame beside one of our captures")
    p.add_argument("video")
    p.add_argument("time")
    p.add_argument("capture", help="our screenshot (png or jpg)")
    p.add_argument("--crop", help="crop of the reference frame")
    p.add_argument("--capture-crop", help="crop of our capture, as fractions x,y,w,h")
    p.add_argument("--height", type=int, default=1080)
    p.add_argument("--out")
    p.set_defaults(func=cmd_pair)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
