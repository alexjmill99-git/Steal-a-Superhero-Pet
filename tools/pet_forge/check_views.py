# /// script
# requires-python = ">=3.10"
# dependencies = ["Pillow", "numpy"]
# ///
"""Check one attempt: uv run --script check_views.py PATH/TO/attempts/1.

The attempt's manifest supplies size_studs [W,H,L] and a boolean symmetric.
For a multipart creature, expected_large_components can specify the number of
separate visible silhouettes per view. Unlisted views expect one.
Run on an attempt only. The caller promotes a kit after visual review.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps


VIEWS = ("front", "left", "back", "right")
SIDE = 1024


def components(mask):
    """Label eight-connected horizontal pixel runs without an extra dependency."""
    labels = []
    runs = []

    def root(label):
        while labels[label] != label:
            labels[label] = labels[labels[label]]
            label = labels[label]
        return label

    previous = []
    for y, row in enumerate(mask):
        edges = np.flatnonzero(np.diff(row, prepend=False, append=False))
        current = []
        first = 0
        for start, stop in edges.reshape(-1, 2):
            label = len(labels)
            labels.append(label)
            while first < len(previous) and previous[first][1] < start:
                first += 1
            for prev_start, _, prev_label in previous[first:]:
                if prev_start > stop:
                    break
                labels[root(prev_label)] = label
            current.append((start, stop, label))
            runs.append((y, start, stop, label))
        previous = current

    areas = {}
    for _, start, stop, label in runs:
        group = root(label)
        areas[group] = areas.get(group, 0) + int(stop - start)
    kept = {group for group, area in areas.items() if area >= mask.size * 0.0005}
    clean = np.zeros_like(mask)
    for y, start, stop, label in runs:
        if root(label) in kept:
            clean[y, start:stop] = True
    return clean, sorted((areas[g] for g in kept), reverse=True)


def measure(view, path):
    mask, areas = components(np.any(np.asarray(view) < 245, axis=2))
    ys, xs = np.nonzero(mask)
    alpha = Image.fromarray(mask.astype("uint8") * 255)
    silhouette = Image.new("RGBA", view.size, "black")
    silhouette.putalpha(alpha)
    silhouette.save(path)
    if not areas:
        return mask, {"area_px": 0, "component_areas_px": []}
    left, top, right, bottom = map(int, (xs.min(), ys.min(), xs.max(), ys.max()))
    area = sum(areas)
    return mask, {
        "bbox_inclusive": [left, top, right, bottom],
        "ground_px": bottom, "height_px": bottom - top + 1, "width_px": right - left + 1,
        "margin_px": min(left, top, SIDE - 1 - right, SIDE - 1 - bottom),
        "area_px": area, "component_areas_px": areas,
        "large_components": sum(a > area * 0.02 for a in areas),
    }


def rgb(image):
    rgba = image.convert("RGBA")
    canvas = Image.new("RGB", image.size, "white")
    canvas.paste(rgba, mask=rgba.getchannel("A"))
    return canvas


def check(folder):
    manifest_path = folder / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8-sig"))
    if folder.parent.name != "attempts" or manifest.get("status") in {"accepted", "passed"}:
        raise ValueError("Check an unpromoted numbered attempt.")
    symmetric = manifest["symmetric"]
    if type(symmetric) is not bool:
        raise ValueError("Set symmetric to true or false after inspecting the species.")
    width, height, length = manifest["size_studs"]
    if min(width, height, length) <= 0:
        raise ValueError("Expected positive design dimensions.")
    counts = manifest.get("expected_large_components", {})
    if not isinstance(counts, dict):
        raise ValueError("expected_large_components must be an object keyed by view name.")
    for name, count in counts.items():
        if name not in (*VIEWS, "three-quarter"):
            raise ValueError(f"Unknown view in expected_large_components: {name!r}")
        if type(count) is not int or count < 1:
            raise ValueError(f"Expected a positive integer component count for {name}.")
    out = folder / "views"
    out.mkdir(exist_ok=True)
    with Image.open(folder / "sheet-raw.png") as source:
        sheet = rgb(source)
    metrics, masks, failures = {}, {}, []
    for i, name in enumerate(VIEWS):
        a = round(i * sheet.width / 4)
        b = round((i + 1) * sheet.width / 4)
        cell = sheet.crop((a, 0, b, sheet.height))
        # Letterbox non-square generator cells uniformly to preserve physical ratios.
        view = ImageOps.pad(cell, (SIDE, SIDE), Image.Resampling.LANCZOS, color="white")
        masks[name], metrics[name] = measure(view, out / f"{name}-mask.png")
        # Keep the untreated raw sheet. Deliver its measured foreground on exact white.
        cleaned = np.asarray(view).copy()
        cleaned[~masks[name]] = 255
        Image.fromarray(cleaned).save(out / f"{name}.png")
        m = metrics[name]
        if m["area_px"]:
            x0, y0, x1, y1 = m["bbox_inclusive"]
            scale = min(SIDE / cell.width, SIDE / cell.height)
            w, h = round(cell.width * scale), round(cell.height * scale)
            dx, dy = (SIDE - w) // 2, (SIDE - h) // 2
            m["source_margin_fraction"] = min((x0-dx)/w, (y0-dy)/h,
                                               (dx+w-1-x1)/w, (dy+h-1-y1)/h)
            if m["source_margin_fraction"] < 0.08 - 1 / min(cell.size):
                failures.append(f"{name}: source cell lacks 8% clearance")
    quarter = out / "three-quarter.png"
    if quarter.exists():
        with Image.open(quarter) as source:
            if source.size != (SIDE, SIDE):
                failures.append("three-quarter: expected 1024 square")
            _, metrics["three-quarter"] = measure(rgb(source), out / "three-quarter-mask.png")
    for name, m in metrics.items():
        if not m["area_px"]:
            failures.append(f"{name}: empty")
            continue
        if m["margin_px"] < 0.04 * SIDE:
            failures.append(f"{name}: within 4% of edge")
        expected = counts.get(name, 1)
        if m["large_components"] != expected:
            failures.append(f"{name}: {m['large_components']} large components, expected {expected}")

    comparison = {}
    if all(metrics[n]["area_px"] for n in VIEWS):
        heights = [metrics[n]["height_px"] for n in VIEWS]
        grounds = [metrics[n]["ground_px"] for n in VIEWS]
        widths = [metrics[n]["width_px"] for n in VIEWS]

        def spread(values):
            return max(values) / min(values) - 1

        comparison = {
            "height_spread": spread(heights), "ground_spread": (max(grounds) - min(grounds)) / SIDE,
            "front_back_width_spread": spread(widths[::2]), "side_length_spread": spread(widths[1::2]),
        }
        for key, limit in zip(tuple(comparison), (0.03, 0.01, 0.04, 0.04)):
            if comparison[key] > limit + 1e-10:
                failures.append(key)
        left, mirrored = masks["left"], np.fliplr(masks["right"])
        comparison["mirror_iou_raw"] = np.count_nonzero(left & mirrored) / np.count_nonzero(left | mirrored)
        lx0, _, lx1, ly1 = metrics["left"]["bbox_inclusive"]
        rx0, _, rx1, ry1 = metrics["right"]["bbox_inclusive"]
        # Align horizontal centers and lowest points without rescaling either profile.
        dx = round((lx0 + lx1 + rx0 + rx1) / 2 - (SIDE - 1))
        dy = ly1 - ry1
        aligned = np.roll(mirrored, (dy, dx), axis=(0, 1))
        comparison["mirror_iou"] = np.count_nonzero(left & aligned) / np.count_nonzero(left | aligned)
        comparison["mirror_alignment_px"] = [dx, dy]
        if symmetric and comparison["mirror_iou"] < 0.88:
            failures.append("mirror_iou")
        ratio_errors = {}
        for i, name in enumerate(VIEWS):
            expected = width if i % 2 == 0 else length
            ratio_errors[name] = (widths[i] / heights[i]) / (expected / height) - 1
        for end in ("front", "back"):
            for side in ("left", "right"):
                ratio_errors[f"{end}/{side}"] = (metrics[end]["width_px"] / metrics[side]["width_px"]) / (width / length) - 1
        comparison["design_ratio_relative_errors"] = ratio_errors
        if max(map(abs, ratio_errors.values())) > 0.10 + 1e-10:
            failures.append("design proportions exceed 10%")
    manifest["checker"] = {
        "source_px": list(sheet.size), "views": metrics, "comparison": comparison,
        "passed": not failures, "failures": failures,
    }
    temporary = manifest_path.with_suffix(".json.new")
    temporary.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    temporary.replace(manifest_path)
    return manifest["checker"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("attempt", type=Path)
    result = check(parser.parse_args().attempt)
    print(json.dumps(result, ensure_ascii=False))
    raise SystemExit(0 if result["passed"] else 1)
