"""Pack original RGBA frames or recover them from matched black/white PNG renders."""

import argparse
from pathlib import Path
import re
from tempfile import NamedTemporaryFile

import numpy as np
from PIL import Image


def frame_paths(directory):
    """Index files by trailing frame number, e.g. take_0012.png."""
    frames = {}
    for path in directory.glob("*.png"):
        match = re.search(r"(\d+)$", path.stem)
        if not match:
            raise ValueError(f"Expected a frame number before .png in {path.name}")
        number = int(match[1])
        if number in frames:
            raise ValueError(f"Duplicate frame {number} in {directory}")
        frames[number] = path
    if not frames:
        raise ValueError(f"No numbered PNGs in {directory}")
    return frames


def decode_srgb(value):
    return np.where(value <= 0.04045, value / 12.92, ((value + 0.055) / 1.055) ** 2.4)


def encode_srgb(value):
    return np.where(value <= 0.0031308, value * 12.92, 1.055 * value ** (1 / 2.4) - 0.055)


def load_matte(path):
    with Image.open(path) as image:
        rgba = image.convert("RGBA")
        if rgba.getchannel("A").getextrema() != (255, 255):
            raise ValueError(f"Matte pass must be flattened onto an opaque background: {path}")
        return np.asarray(rgba, dtype=np.float32)[:, :, :3] / 255


def recover(black_path, white_path, space):
    black = load_matte(black_path)
    white = load_matte(white_path)
    if black.shape != white.shape:
        raise ValueError(f"Mismatched capture dimensions for {black_path.name} and {white_path.name}")
    if space == "linear":
        black, white = decode_srgb(black), decode_srgb(white)
    # Source-over gives B = alpha * color, W = B + (1 - alpha).
    alpha = np.clip(1 - np.median(white - black, axis=2, keepdims=True), 0, 1)
    color = np.divide(black, alpha, out=np.zeros_like(black), where=alpha > 0)
    color = np.clip(color, 0, 1)
    if space == "linear":
        color = encode_srgb(color)
    rgba = np.concatenate([color, alpha], axis=2)
    return Image.fromarray(np.rint(rgba * 255).astype(np.uint8))


def bake(args):
    primary = frame_paths(args.rgba or args.black)
    white = frame_paths(args.white) if args.white else {}
    start = min(primary) if args.first is None else args.first
    count = args.grid ** 2
    atlas = None
    for index, number in enumerate(range(start, start + count)):
        if number not in primary or (args.white and number not in white):
            raise ValueError(f"Missing frame {number} in the selected capture range")
        if args.rgba:
            with Image.open(primary[number]) as image:
                if "A" not in image.getbands() and "transparency" not in image.info:
                    raise ValueError(f"RGBA input needs an alpha channel: {primary[number]}")
                frame = image.convert("RGBA")
        else:
            frame = recover(primary[number], white[number], args.matte_space)
        if atlas is None:
            cell = frame.width
        if frame.size != (cell, cell):
            raise ValueError(f"Frame {number} must match the fixed square cell of {cell}px")
        if atlas is None:
            atlas = Image.new("RGBA", (cell * args.grid, cell * args.grid))
        row, col = divmod(index, args.grid)
        atlas.paste(frame, (col * cell, row * cell))

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=args.output.parent, delete=False) as staging:
        staged = Path(staging.name)
    try:
        atlas.save(staged, format="PNG")
        staged.replace(args.output)
    finally:
        staged.unlink(missing_ok=True)
    print(f"{args.output} | {atlas.width}px | {count} frames | source {start} through {start + count - 1}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--rgba", type=Path, help="Numbered straight-alpha PNGs")
    source.add_argument("--black", type=Path, help="Numbered RGB frames rendered on black")
    parser.add_argument("--white", type=Path, help="Corresponding frames rendered on white")
    parser.add_argument("--matte-space", choices=["linear", "srgb"], default="linear",
                        help="Space in which the source renderer composited the sRGB PNG passes")
    parser.add_argument("--grid", type=int, choices=[2, 4, 8], default=4)
    parser.add_argument("--first", type=int, help="First source frame number (default: lowest)")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if bool(args.black) != bool(args.white):
        parser.error("--black and --white must be supplied together")
    if args.output.suffix.lower() != ".png":
        parser.error("--output must name a PNG")
    if args.output.resolve().parent in {p.resolve() for p in (args.rgba, args.black, args.white) if p}:
        parser.error("Write the atlas outside the source frame directories")
    try:
        bake(args)
    except (ValueError, OSError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
