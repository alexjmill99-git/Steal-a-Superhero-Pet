"""S0 kit sheets through the Codex CLI (batch pipeline stage S0; owner decision 28 Nov 2026).

python tools/pet_forge/batch/generate_sheets.py settings/S01.json settings/S02.json ... [--parallel 5] [--max-attempts 4]

Per pet, up to --max-attempts times:
  1. turnaround_prompt.py writes an attempt folder: the base prompt, or after a failure a fresh
     retry from the same references with measured fixes appended (never an edit of the old sheet).
  2. `codex exec` (headless, workspace-write, ephemeral) generates exactly one image from the
     attempt's references in order and the prompt verbatim, and saves it as sheet-raw.png.
  3. repack_sheet.py re-lays the four views (common scale, one baseline, 12% clearance) and keeps
     the untouched output as sheet-generated.png; then tools/pet_forge/check_views.py gates it.
The manifest of each attempt records codex seconds, tokens and exit code, and its score against
the gates. Best of four (owner rule, 29 Nov): up to four sheets per pet (a clean pass ends the
run early), then the lowest-scoring sheet is marked "selected" if every value is within the
GATES tolerance, the others "not selected". Only a run whose best sheet is past the tolerance,
or that has no usable sheet, is "FAIL, needs owner intervention". Nothing is promoted automatically. Pets run in parallel; attempts of one pet
run in order. Codex image generation draws on the owner's ChatGPT allowance, not on Claude or
Tripo credits. Set PET_KIT_ROOT to write attempts somewhere other than pet-forge (tests).
"""
import argparse, glob, json, os, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import turnaround_prompt as tp  # noqa: E402

CHECKER = HERE.parent / "check_views.py"
TASK = ("Generate exactly one image with your image generation tool, using the {n} attached images as {names} in "
        "that order, and the image prompt below verbatim. Save the generated image as sheet-raw.png in the current "
        "directory. Do not edit any other file and do not generate more than one image. Reply with the saved "
        "filename. If the copy fails, reply IMAGE_PATH: followed by the absolute path reported by the image tool. "
        "The batch runner will copy it.\n\nIMAGE PROMPT:\n")

IMAGE_PATH = re.compile(r"""[A-Za-z]:[/\\][^\r\n"'<>|]*?[/\\]generated_images[/\\][^\r\n"'<>|]*?\.png""", re.I)


def codex_exe():
    if os.environ.get("CODEX_EXE"):
        return os.environ["CODEX_EXE"]
    found = sorted(glob.glob(r"C:\Program Files\WindowsApps\OpenAI.Codex_*\app\resources\codex.exe"))
    if not found:  # WindowsApps refuses directory listing; ask Appx for the versioned install folder
        loc = subprocess.run(["powershell", "-NoProfile", "-Command", "(Get-AppxPackage -Name OpenAI.Codex).InstallLocation"],
                             capture_output=True, text=True).stdout.strip()
        exe = Path(loc) / "app" / "resources" / "codex.exe" if loc else None
        found = [str(exe)] if exe and exe.exists() else []
    if not found:
        raise SystemExit("codex.exe not found; set CODEX_EXE")
    return found[-1]


def manifest(folder):
    return json.loads((folder / "manifest.json").read_text(encoding="utf-8-sig"))


def save(folder, m):
    (folder / "manifest.json").write_text(json.dumps(m, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def recover_image(folder, log):
    codex_dir = Path(os.environ.get("CODEX_HOME") or (Path.home() / ".codex"))
    output_root = (codex_dir / "generated_images").resolve()
    candidates = set()
    for match in IMAGE_PATH.finditer(log):
        source = Path(match.group().replace("\\\\", "\\")).resolve()
        if source.is_relative_to(output_root) and source.is_file():
            with source.open("rb") as image_file:
                if image_file.read(8) == b"\x89PNG\r\n\x1a\n":
                    candidates.add(source)
    if len(candidates) != 1:
        return False
    shutil.copyfile(candidates.pop(), folder / "sheet-raw.png")
    return True


def generate(folder, exe):
    m = manifest(folder)
    refs = [r["path"] for r in m["references"]]
    names = ", ".join(f"Image {i}" for i in range(1, len(refs) + 1))
    prompt = (folder / "prompt.txt").read_text(encoding="utf-8")
    cmd = [exe, "exec", "-C", str(folder), "-s", "workspace-write", "--skip-git-repo-check", "--ephemeral",
           "-o", str(folder / "codex-last.txt")]
    for r in refs:
        cmd += ["-i", r]
    cmd += ["--", TASK.format(n=len(refs), names=names) + prompt]
    t0 = time.time()
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
        stdout, stderr, exit_code = p.stdout, p.stderr, p.returncode
    except subprocess.TimeoutExpired as error:
        stdout = (error.stdout or b"").decode("utf-8", errors="replace")
        stderr = (error.stderr or b"").decode("utf-8", errors="replace") + "\nCodex timed out."
        exit_code = None
    secs = round(time.time() - t0, 1)
    log = (stdout or "") + "\n--- stderr ---\n" + (stderr or "")
    (folder / "codex-log.txt").write_text(log, encoding="utf-8")
    recovery = not (folder / "sheet-raw.png").is_file() and recover_image(folder, log)
    hits = re.findall(r"tokens used[:\s]*\n?\s*([\d,]+)", log, re.I)
    tokens = int(hits[-1].replace(",", "")) if hits else None
    m = manifest(folder)
    model = re.search(r"^model: ([^\r\n]+)", log, re.M)
    effort = re.search(r"^reasoning effort: ([^\r\n]+)", log, re.M)
    m["generation"] = {"route": "codex exec", "exe": exe, "exit": exit_code, "seconds": secs, "tokens": tokens,
                       "model": model[1] if model else None, "reasoning_effort": effort[1] if effort else None,
                       "recovered_image": recovery}
    m["generator"] = "Codex CLI image_generation (model from ~/.codex/config.toml)"
    save(folder, m)
    return (folder / "sheet-raw.png").exists()


def repack(folder):
    """Layout faults are fixed locally by repack_sheet.py (run through uv for numpy and Pillow)."""
    p = subprocess.run(["uv", "run", "-q", "--with", "numpy", "--with", "pillow", "python", "-I",
                        str(HERE / "repack_sheet.py"), str(folder)], capture_output=True, text=True)
    return p.returncode == 0


def check(folder):
    p = subprocess.run(["uv", "run", "-q", "--script", str(CHECKER), str(folder)], capture_output=True, text=True)
    m = manifest(folder)
    if "checker" not in m:  # checker crashed before writing
        m["checker"] = {"passed": False, "failures": [f"checker error: {p.stderr.strip()[-300:]}"]}
        save(folder, m)
    return m["checker"]["passed"]


# Best of four (owner rule, 29 Nov 2026): every pet gets up to four sheets and the best one is
# selected, even when it misses a gate, as long as it is close to the margin. A sheet that is
# clean on every gate ends the run early. "Close" means each measured value is within the
# tolerance below; a missing view, a detached part or an unreadable sheet is never close.
GATES = {  # check_views.py limit, and the tolerance a selected sheet may reach
    "height_spread": (0.03, 0.045),
    "ground_spread": (0.01, 0.015),
    "front_back_width_spread": (0.04, 0.06),
    "side_length_spread": (0.04, 0.06),
    "proportion_error": (0.10, 0.20),  # design sizes in designs.json are approximate; the owner sees the numbers at S1
    "mirror_shortfall": (0.0, 0.06),  # mirror IoU below 0.88; 0.06 lets 0.82 through (symmetric pets only)
}
STRUCTURAL = ("no sheet-raw.png", "repack:", "large components", "empty", "checker error", "lacks 8% clearance",
              "within 4% of edge")


def score(m):
    """(excess over the gates, close enough, measured values). Lower is better; 0 is a clean pass."""
    c = m.get("checker") or {}
    failures = c.get("failures") or []
    if any(any(t in f for t in STRUCTURAL) for f in failures) or not c.get("views"):
        return float("inf"), False, {}
    comp = c.get("comparison") or {}
    errors = comp.get("design_ratio_relative_errors") or {}
    values = {k: comp.get(k, 0.0) for k in ("height_spread", "ground_spread", "front_back_width_spread", "side_length_spread")}
    values["proportion_error"] = max((abs(v) for v in errors.values()), default=0.0)
    values["mirror_shortfall"] = max(0.0, 0.88 - comp.get("mirror_iou", 1.0)) if m.get("symmetric") else 0.0
    excess = sum(max(0.0, (values[k] - lim) / (lim or 0.88)) for k, (lim, _) in GATES.items())
    close = all(values[k] <= tol + 1e-9 for k, (_, tol) in GATES.items())
    return round(excess, 4), close, {k: round(v, 4) for k, v in values.items()}


def run_pet(settings, max_attempts, exe):
    S = tp.load(settings)
    rows, best = [], None  # best = (excess, folder)
    for k in range(max_attempts):
        folder = tp.cmd_retry(settings, best[1].name) if best else tp.cmd_new(settings)
        status = manifest(folder)["status"]
        if status != "awaiting_image":
            rows.append({"attempt": folder.name, "status": status})
            break
        made = generate(folder, exe)
        packed = made and repack(folder)
        passed = packed and check(folder)
        m = manifest(folder)
        if not made:
            m["checker"] = {"passed": False, "failures": ["no sheet-raw.png produced"]}
        elif not packed:
            m["checker"] = {"passed": False, "failures": ["repack: could not find four separate views"]}
        excess, close, values = score(m)
        m["selection"] = {"excess": excess, "close_enough": close, "values": values}
        m["status"] = "candidate"
        save(folder, m)
        if excess < float("inf") and (best is None or excess < best[0]):
            best = (excess, folder)
        g = m.get("generation", {})
        rows.append({"attempt": folder.name, "excess": excess, "close_enough": close, "values": values,
                     "seconds": g.get("seconds"), "tokens": g.get("tokens"), "model": g.get("model"),
                     "reasoning_effort": g.get("reasoning_effort"), "failures": m["checker"].get("failures"),
                     "source_px": m["checker"].get("source_px")})
        print(S["id"], "attempt", folder.name, "excess", excess, "close" if close else "", g.get("seconds"), "s",
              g.get("tokens"), "tokens", flush=True)
        if passed:
            break
    # Mark the run: one selected sheet, the rest not selected.
    chosen = best[1] if best and manifest(best[1])["selection"]["close_enough"] else None
    for r in rows:
        f = tp.FORGE / S["id"] / "kit" / "attempts" / r["attempt"]
        if not (f / "manifest.json").exists():
            continue
        m = manifest(f)
        if m.get("status") != "candidate":
            continue
        if chosen is not None and f == chosen:
            m["status"] = "selected" if m["selection"]["excess"] == 0 else "selected (best of run, near the gates)"
        elif chosen is None and best and f == best[1]:
            m["status"] = "FAIL, needs owner intervention (best sheet is past the tolerance)"
        else:
            m["status"] = "not selected"
        r["status"] = m["status"]
        save(f, m)
    return S["id"], rows


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("settings", nargs="+")
    ap.add_argument("--parallel", type=int, default=5)
    ap.add_argument("--max-attempts", type=int, default=tp.MAX_ATTEMPTS)
    ap.add_argument("--report")
    a = ap.parse_args()
    exe = codex_exe()
    with ThreadPoolExecutor(max_workers=max(1, min(a.parallel, 10))) as pool:
        results = dict(pool.map(lambda s: run_pet(s, a.max_attempts, exe), a.settings))
    total = {"seconds": sum(r.get("seconds") or 0 for rows in results.values() for r in rows),
             "tokens": sum(r.get("tokens") or 0 for rows in results.values() for r in rows)}
    report = {"pets": results, "total": total}
    if a.report:
        Path(a.report).write_text(json.dumps(report, indent=1))
    print(json.dumps({pid: [(r["attempt"], r.get("status")) for r in rows] for pid, rows in results.items()}), total)
