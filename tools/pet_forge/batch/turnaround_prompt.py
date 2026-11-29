"""Per-pet four-view kit prompt and kit attempt folder (batch pipeline F0 / stage S0).

Port of the Codex `pet-turnaround-prompt` skill, with the per-pet text moved into the
settings file's "kit" block so every pet in a batch gets the same structure, the same
reference order and the same fixed layout and style paragraphs.

New attempt from the settings (writes D:/Roblox/SuperheroPets/pet-forge/<ID>/kit/attempts/<n>/):
  python tools/pet_forge/batch/turnaround_prompt.py new settings/<ID>.json
Retry: a fresh generation from the same references, base prompt plus measured fixes (default):
  python tools/pet_forge/batch/turnaround_prompt.py retry settings/<ID>.json <attempt n>
Correction that edits the previous sheet instead (kept for reference; it drifted the style):
  python tools/pet_forge/batch/turnaround_prompt.py correct settings/<ID>.json <attempt n>
Batch prompt index for the image step (one line per pet: prompt file + ordered references):
  python tools/pet_forge/batch/turnaround_prompt.py index <out.json> settings/S01.json ...

Each attempt folder gets:
  prompt.txt        the exact image prompt (paste verbatim; images referred to by number)
  references.json   ordered inputs: path, sha256, role. Image 1 = pack render (identity,
                    silhouette, colour), images 2-3 = construction views. A correction
                    attempt puts the previous sheet first as the image to edit.
  manifest.json     seeded for tools/pet_forge/check_views.py (size_studs, symmetric,
                    expected_large_components), plus the prompt and reference hashes
  build-handoff.txt the S2 handoff for the Tripo stage, with the slot swap stated
The image step saves its output as sheet-raw.png in that folder, then runs
  uv run --script tools/pet_forge/check_views.py <attempt dir>
Four attempts per pet; after the fourth failure the pet is FAIL, needs owner intervention.
"""
import hashlib, json, os, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
FORGE = Path(os.environ.get("PET_KIT_ROOT", "D:/Roblox/SuperheroPets/pet-forge"))  # override for dry runs
MAX_ATTEMPTS = 4

# Fixed paragraphs: identical for every pet so the generator sees one layout and one style.
LAYOUT = ("Output one wide sheet in four equal cells on a 3:1 canvas, for example 3072 × 1024. Left to right, "
          "show front, creature's left profile with {lead} pointing right, back, and creature's right profile with "
          "{lead} pointing left. Use true orthographic views of the same pose at the same scale and {baseline}, camera "
          "level with the middle of the body. The profiles are exact side elevations: the head faces straight along "
          "the body, not toward the viewer, and the two profiles are mirror images in outline. Center the four views "
          "at 12.5%, 37.5%, 62.5% and 87.5% of the sheet width and put the {lowest} on one line 88% down the sheet. "
          "Each cell is taller than it is wide, so scale the creature until its longest view fills at most three "
          "quarters of the cell width, keeping at least 12% white clearance inside each cell on every side. Front and "
          "back span the same width; both profiles span the same length. Its overall width : height : length is "
          "{size}, so draw the front and back {fw}× as wide as they are tall and the profiles {sl}× as long as they "
          "are tall. Keep {landmarks} aligned across views "
          "wherever visible. Leave white margin around {margins} in every cell.")
STYLE = ("Use matte local colors, even lighting, and a pure white background. {detail}Omit micro-studs, studs, "
         "bricks, drawn outlines, fur strands, glossy highlights, scenery, glow, particles, badges, lettering, "
         "captions, and floor shadows.")
CORRECT_HEAD = ("Edit image ONE only. Keep the four orthographic cameras, view order, 3:1 canvas, pose, and white "
                "background. Preserve the face, anatomy, markings and colors from image two. Correct only the "
                "listed issues, including view placement or scale when a correction calls for it:")
FIXES = {  # check_views.py failure -> correction sentence
    "height_spread": "Make the creature exactly the same height in all four cells.",
    "ground_spread": "Put the lowest point of the creature on the same line, 88% down, in all four cells.",
    "front_back_width_spread": "Make the front and back views exactly the same width.",
    "side_length_spread": "Make both profiles exactly the same length.",
    "mirror_iou": "Turn both profiles into exact side elevations: the head faces straight along the body, not "
                  "toward the viewer, and the two profiles are mirror images of each other in outline.",
    "design proportions exceed 10%": "Correct the measured outline proportions using the target boxes below.",
    "clearance": "Recenter the affected view in its cell. If it still needs room, scale all four views down "
                 "together, preserving the outline proportions and shared baseline.",
    "within 4% of edge": "Shrink every view uniformly so nothing comes within 12% of its cell edge.",
    "large components": "Connect every part to the body as one continuous silhouette in that view, except the "
                        "separations the design calls for.",
    "empty": "Draw the missing view.",
}


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def load(path):
    p = Path(path)
    return json.loads((p if p.is_absolute() else (HERE / p if (HERE / p).exists() else p)).read_text())


def silhouette_targets(size):
    width, height, depth = size
    # Fit the largest view within 75% of a cell and keep the shared height at 70% or less.
    scale = min(0.75 * 750 / max(width, depth), 0.70 * 1000 / height)
    return (
        "Use these silhouette boxes as relative guides on a 3000 × 1000 canvas. "
        f"All four views are {height * scale:.0f} px tall. Front and back are each {width * scale:.0f} px wide. "
        f"Each profile is {depth * scale:.0f} px wide. "
        "Scale those guides together if the output uses different pixel dimensions. "
        "The boxes are invisible. Draw no grid, dividers, frames, or guide marks."
    )


def prompt_for(S):
    k = S["kit"]
    refs = k["construction"]
    p1 = (f"Create a four-view modeling sheet of {k['identity']}. Image 1 controls its silhouette, face, markings, "
          f"and colors. Use image 2 for {refs[0]['borrow']}. Use image 3 for {refs[1]['borrow']}. "
          f"Give {S['name']} {k['identity_borrow']} from image 1.")
    detail = (k["detail"].rstrip() + " ") if k.get("detail") else ""
    paras = [p1, k["form"], k["construction_text"], k["expression"],
             LAYOUT.format(lead=k.get("lead", "nose"), baseline=k.get("baseline", "ground baseline"),
                           lowest=k.get("lowest", "feet"), landmarks=", ".join(k["landmarks"]),
                           margins=", ".join(k["margins"]),
                           size=" : ".join(f"{v:g}" for v in k["size_studs"]),
                           fw=f"{k['size_studs'][0] / k['size_studs'][1]:.2f}", sl=f"{k['size_studs'][2] / k['size_studs'][1]:.2f}"),
             silhouette_targets(k["size_studs"]),
             STYLE.format(detail=detail)]
    references = [{"image": 1, "role": "identity, silhouette, face, markings and colors (pack render)", "path": k["pack_render"]}]
    for i, r in enumerate(refs, 2):
        references.append({"image": i, "role": f"construction: {r['borrow']}", "path": r["path"]})
    return "\n\n".join(paras), references


def next_attempt(sid):
    root = FORGE / sid / "kit" / "attempts"
    root.mkdir(parents=True, exist_ok=True)
    nums = [int(p.name) for p in root.iterdir() if p.name.isdigit()]
    return root / str(max(nums, default=0) + 1)


def write_attempt(S, folder, prompt, references, kind, previous=None):
    n = int(folder.name)
    folder.mkdir(parents=True)
    missing = [r for r in references if not r.get("path") or not Path(r["path"]).exists()]
    for r in references:
        r["sha256"] = sha(r["path"]) if r not in missing else None
        if r not in missing:  # numbered copies beside the prompt, as in the Prismhorn clean run
            src = Path(r["path"])
            (folder / f"{r['image']:02d}-{src.stem.lstrip('0123456789-')}{src.suffix}").write_bytes(src.read_bytes())
    k = S["kit"]
    (folder / "prompt.txt").write_text(prompt + "\n", encoding="utf-8")
    (folder / "references.json").write_text(json.dumps(references, indent=1), encoding="utf-8")
    manifest = {
        "id": S["id"], "name": S["name"], "size_studs": k["size_studs"], "symmetric": k["symmetric"],
        "expected_large_components": k.get("expected_large_components", {}),
        "attempt": n, "kind": kind, "previous_attempt": previous, "status": "awaiting_image",
        "max_attempts": MAX_ATTEMPTS, "prompts": {"sheet": prompt}, "references": references,
        "generator": k.get("generator", "unrecorded: set to the image model and route used"),
        "slots": {"front": "front.png", "left": "right.png (muzzle points left)", "back": "back.png",
                  "right": "left.png (muzzle points right)"},
    }
    if missing:
        manifest["status"] = "blocked: missing reference " + ", ".join(f"image {r['image']}" for r in missing)
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    checks = "; ".join(k.get("anatomy_checks", []))
    (folder / "build-handoff.txt").write_text(
        f"Use $pet-forge to build {S['id']} {S['name']} from the kit in {folder.as_posix()}/ once its sheet passes "
        f"check_views.py and the owner approves the kit grid. Follow the batch pipeline "
        f"(reference-analysis/build/production/pet-batch-pipeline.md, stage S2) and settings/{S['id']}.json.\n\n"
        f"Tripo multiview slots are swapped relative to the kit names: front = front.png, left = right.png "
        f"(muzzle points left), back = back.png, right = left.png (muzzle points right). Record the mapping and "
        f"file hashes before the paid generation.\n\n"
        f"Species checks after generation: {checks or 'see prompt.txt'}. A back-view IoU below 0.85 or a face at "
        f"the rump rejects the candidate.\n\nBudget: the standing 130-credit rule per pet (100 mesh, 10 texture, "
        f"20 rig), one time per pet. A failed gate is FAIL, needs owner intervention.\n", encoding="utf-8")
    return manifest


def cmd_new(settings_path):
    S = load(settings_path)
    folder = next_attempt(S["id"])
    prompt, refs = prompt_for(S)
    m = write_attempt(S, folder, prompt, refs, "new")
    print("ATTEMPT", folder.as_posix(), m["status"])
    return folder


def cmd_correct(settings_path, n):
    S = load(settings_path)
    prev = FORGE / S["id"] / "kit" / "attempts" / str(n)
    pm = json.loads((prev / "manifest.json").read_text(encoding="utf-8"))
    failures = (pm.get("checker") or {}).get("failures") or []
    extra = pm.get("visual_failures", [])  # reviewer notes, e.g. "second face at the rump"
    assert failures or extra, "previous attempt passed; nothing to correct"
    grouped = {}  # one line per fix, naming the views it applies to
    for f in failures:
        key = next((k for k in FIXES if k in f), None)
        sentence = FIXES[key] if key else f
        grouped.setdefault(sentence, [])
        if ":" in f:
            grouped[sentence].append(f.split(":")[0])
    lines = [(", ".join(v) + ": " if v else "") + k for k, v in grouped.items()]
    if "design proportions exceed 10%" in failures:
        ratios = pm["checker"].get("comparison", {}).get("design_ratio_relative_errors", {})
        for view, error in ratios.items():
            if "/" not in view and abs(error) > 0.10:
                change = "wider" if error < 0 else "narrower"
                lines.append(f"{view}: the outline is {abs(error):.0%} too {'narrow' if error < 0 else 'wide'} "
                             f"for its height. Make it {change}, keeping the pose and height.")
    lines += extra
    prompt = "\n\n".join((CORRECT_HEAD + "\n" + "\n".join(f"- {l}" for l in lines),
                           silhouette_targets(S["kit"]["size_studs"]), STYLE.format(detail="")))
    refs = [{"image": 1, "role": "sheet to edit (previous attempt)", "path": str(prev / "sheet-raw.png")},
            {"image": 2, "role": "identity, markings and colors (pack render)", "path": S["kit"]["pack_render"]}]
    folder = next_attempt(S["id"])
    m = write_attempt(S, folder, prompt, refs, "correction", previous=int(n))
    print("ATTEMPT", folder.as_posix(), m["status"], "fixes", len(lines))
    return folder


LAYOUT_FAILURES = ("clearance", "within 4% of edge", "height_spread", "ground_spread")  # fixed by repack_sheet.py


def content_fixes(S, pm):
    """Correction lines for what repacking cannot fix, with measured direction where possible."""
    c = pm.get("checker") or {}
    failures = [f for f in c.get("failures") or [] if not any(k in f for k in LAYOUT_FAILURES)]
    errors = (c.get("comparison") or {}).get("design_ratio_relative_errors") or {}
    W, H, L = S["kit"]["size_studs"]
    lines = []
    for f in failures:
        if "design proportions" in f and errors:
            fb = (errors.get("front", 0) + errors.get("back", 0)) / 2
            lr = (errors.get("left", 0) + errors.get("right", 0)) / 2
            if abs(fb) > 0.08:
                lines.append(f"The front and back views came out {abs(fb) * 100:.0f}% too {'narrow' if fb < 0 else 'wide'} "
                             f"for their height; make them {W / H:.2f}× as wide as tall ({W:g} : {H:g}).")
            if abs(lr) > 0.08:
                lines.append(f"The profiles came out {abs(lr) * 100:.0f}% too {'short' if lr < 0 else 'long'} for their "
                             f"height; make them {L / H:.2f}× as long as tall ({L:g} : {H:g}).")
            continue
        key = next((k for k in FIXES if k in f), None)
        sentence = FIXES[key].format(size=" × ".join(f"{v:g}" for v in (W, H, L))) if key else f
        if sentence not in lines:
            lines.append(sentence)
    return lines + pm.get("visual_failures", [])


def cmd_retry(settings_path, n):
    """Fresh generation from the original references, base prompt plus measured corrections.
    Preferred over `correct`: editing the previous sheet drifted the style in the S03 test."""
    S = load(settings_path)
    prev = FORGE / S["id"] / "kit" / "attempts" / str(n)
    pm = json.loads((prev / "manifest.json").read_text(encoding="utf-8-sig"))
    lines = content_fixes(S, pm)
    prompt, refs = prompt_for(S)
    if lines:
        prompt += ("\n\nThe previous attempt drew the design well; keep it, and fix only these points:\n"
                   + "\n".join(f"- {l}" for l in lines))
    folder = next_attempt(S["id"])
    m = write_attempt(S, folder, prompt, refs, "retry", previous=int(n))
    print("ATTEMPT", folder.as_posix(), m["status"], "fixes", len(lines))
    return folder


def cmd_index(out, paths):
    rows = []
    for p in paths:
        S = load(p)
        root = FORGE / S["id"] / "kit" / "attempts"
        latest = max((d for d in root.iterdir() if d.name.isdigit()), key=lambda d: int(d.name))
        m = json.loads((latest / "manifest.json").read_text(encoding="utf-8"))
        rows.append({"id": S["id"], "attempt": latest.as_posix(), "status": m["status"],
                     "prompt": (latest / "prompt.txt").as_posix(), "references": [r["path"] for r in m["references"]]})
    Path(out).write_text(json.dumps(rows, indent=1))
    print("INDEX", out, [(r["id"], r["status"]) for r in rows])


if __name__ == "__main__":
    c = sys.argv[1]
    if c == "new": cmd_new(sys.argv[2])
    elif c == "correct": cmd_correct(sys.argv[2], sys.argv[3])
    elif c == "retry": cmd_retry(sys.argv[2], sys.argv[3])
    elif c == "index": cmd_index(sys.argv[2], sys.argv[3:])
    else: raise SystemExit(__doc__)
