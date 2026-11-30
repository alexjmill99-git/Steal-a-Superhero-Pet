"""Automatic stage verdicts for the pet pipeline: PASS, DEVIATION or FAIL, as JSON.

python tools/pet_forge/batch/gate.py sheet --id S13 --manifest <kit manifest.json>
python tools/pet_forge/batch/gate.py mesh  --id S13 --qa <silhouette-qa.json> --limbs <limb-check.json>
python tools/pet_forge/batch/gate.py rig   --id S13 --convert <convert-report.json> --deform <deform.json> [--deform ...]
python tools/pet_forge/batch/gate.py checkout --id S13     (after writing any rig or mapping to the checkout)

Encodes the rulings the coordinator used to give by message (29 Nov 2026 template pilots):

  sheet  FAIL   no `agent_pick`, or `limb_check.matches_card` is not true (owner rule: strict
                limb counts; see README#limb-check)
  mesh   FAIL   back IoU < 0.85, a required view missing, a face at the rump, or the clay limb
                count not matching the card
         DEVIATION  front or profile IoU < 0.85, or aspect error above the QA tolerance
                (proceed and record the numbers and cause for the owner's review)
  rig    FAIL   surface changed, a side check failing, rest error > 1e-5 studs, more than 26
                bones+sockets, a pose with missing bones, p99 stretch > 1.7 or > 2% of edges
                past +-50% at any extreme or cast pose
         DEVIATION  unweighted vertices, or flipped triangles above 0.5% at a pose
  checkout FAIL a *Rig mapping in code.project.json that is not a text .rbxmx, a mapped .rbxmx
                that is not valid XML or writes WorldPivotData as anything but
                OptionalCoordinateFrame, or `rojo build default.project.json` failing. These
                broke every agent's private build twice in the template pilot.

PASS and DEVIATION exit 0 (carry on, no coordinator round trip). FAIL exits 2: stop spending,
mark the pet fail_needs_owner, and tell the coordinator. `--owner-override "<owner's exact
words>"` turns a FAIL into a DEVIATION and records the quote; use it only when the owner said
so directly. Each verdict is appended to D:/Roblox/SuperheroPets/pet-forge/<ID>/gates.json and
written to the status ledger (status.py).

The mesh limb file is written by the worker after counting by eye (README#limb-check):
  {"matches_card": true, "rump_face": false, "counts": {"top": {...}, "underside": {...}, ...},
   "foot_slice": {"height_frac": 0.06, "toe_groups": 4}}
"""
import argparse, json, re, subprocess, sys, tempfile
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import status  # noqa: E402

GATE_IOU, P99_MAX, EDGES_MAX, REST_MAX, BONES_MAX, FLIP_SHARE = 0.85, 1.7, 2.0, 1e-5, 26, 0.005
WORK = Path("D:/Roblox/SuperheroPets/pet-forge")
REPO = Path(__file__).resolve().parents[3]


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def sheet(a):
    fails, devs, nums = [], [], {}
    m = read(a.manifest)
    if not m.get("agent_pick"):
        fails.append("no agent_pick recorded in the kit manifest")
    lc = m.get("limb_check")
    if not isinstance(lc, dict):
        fails.append("no limb_check in the kit manifest (count limbs per view before any paid mesh)")
    elif lc.get("matches_card") is not True:
        fails.append("limb_check.matches_card is not true")
    sel = m.get("selection") or {}
    if sel:
        nums["excess"] = sel.get("excess")
        if sel.get("excess"):
            devs.append(f"sheet past the check_views gates (excess {sel.get('excess')}); selected under best-of-four")
    return fails, devs, nums


def mesh(a):
    fails, devs, nums = [], [], {}
    q = read(a.qa)
    for v in ("front", "left", "back", "right"):
        r = q.get(v)
        if not r or "iou" not in r:
            fails.append(f"{v} view missing from silhouette QA ({(r or {}).get('failures')})")
            continue
        nums[v] = r["iou"]
        if v == "back":
            if r["iou"] < GATE_IOU:
                fails.append(f"back IoU {r['iou']:.3f} < {GATE_IOU}")
        elif r["iou"] < GATE_IOU:
            devs.append(f"{v} IoU {r['iou']:.3f} < {GATE_IOU}")
        if "aspect error above tolerance" in r.get("failures", []):
            devs.append(f"{v} aspect error {r.get('aspect_error')}")
    if not a.limbs or not Path(a.limbs).exists():
        fails.append("no clay limb check file (count limbs in clay and the foot slice; README#limb-check)")
    else:
        lc = read(a.limbs)
        if lc.get("rump_face") is not False:
            fails.append("rump_face is not recorded as false")
        if lc.get("matches_card") is not True:
            fails.append("clay limb count does not match the card")
        nums["limbs"] = lc.get("counts")
    return fails, devs, nums


def rig(a):
    fails, devs, nums = [], [], {}
    c = read(a.convert)
    if c.get("surface_unchanged") is not True:
        fails.append("approved surface changed")
    bad = [s["bone"] for s in c.get("side_checks", []) if not s.get("ok")]
    if bad:
        fails.append(f"side checks failing: {bad}")
    rest = float(c.get("rest_error_studs", 1))
    nums["rest_error_studs"] = rest
    if rest > REST_MAX:
        fails.append(f"rest error {rest:g} > {REST_MAX:g} studs")
    nb = len(c.get("mesh", {}).get("bones", []))
    nums["bones_and_sockets"] = nb
    if nb > BONES_MAX:
        fails.append(f"{nb} bones+sockets > {BONES_MAX}")
    if c.get("unweighted_vertices"):
        devs.append(f"{c['unweighted_vertices']} unweighted vertices (fell back to Body)")
    worst = None
    for path in a.deform or []:
        d = read(path)
        for p in d.get("poses", []):
            tag = f"{Path(path).name}:{p['name']}"
            if p.get("missing_bones"):
                fails.append(f"{tag} missing bones {p['missing_bones']}")
            if p["stretch_p99"] > P99_MAX or p["edges_beyond_50pct"] > EDGES_MAX:
                fails.append(f"{tag} p99 {p['stretch_p99']} / {p['edges_beyond_50pct']}% over {P99_MAX} / {EDGES_MAX}%")
            if p.get("tris") and p.get("flipped_tris", 0) > FLIP_SHARE * p["tris"]:
                devs.append(f"{tag} {p['flipped_tris']} flipped triangles")
            score = max(p["stretch_p99"] / P99_MAX, p["edges_beyond_50pct"] / EDGES_MAX)
            if worst is None or score > worst[0]:
                worst = (score, tag, p["stretch_p99"], p["edges_beyond_50pct"])
    if not a.deform:
        fails.append("no deform_check report given")
    if worst:
        nums["worst_pose"] = {"pose": worst[1], "p99": worst[2], "edges_pct": worst[3]}
    return fails, devs, nums


def checkout(a):
    fails, devs, nums = [], [], {}
    project = json.loads((REPO / "code.project.json").read_text(encoding="utf-8"))
    maps = []

    def walk(node, name=""):
        if isinstance(node, dict):
            if "$path" in node:
                maps.append((name, node["$path"]))
            for k, v in node.items():
                if not k.startswith("$"):
                    walk(v, k)
    walk(project)
    rigs = [(n, p) for n, p in maps if n.endswith("Rig")]
    nums["rig_mappings"] = len(rigs)
    for n, p in rigs:
        f = REPO / p
        if not p.endswith(".rbxmx"):
            fails.append(f"{n} maps {p}: rigs must be text .rbxmx")
            continue
        if not f.exists():
            fails.append(f"{n} maps missing file {p}")
            continue
        text = f.read_text(encoding="utf-8")
        try:
            ET.fromstring(text)
        except ET.ParseError as e:
            fails.append(f"{p} is not valid XML ({e})")
            continue
        bad = re.findall(r'<(\w+) name="WorldPivotData"', text)
        if any(t != "OptionalCoordinateFrame" for t in bad):
            fails.append(f"{p} writes WorldPivotData as {sorted(set(bad))}; use OptionalCoordinateFrame")
    with tempfile.TemporaryDirectory() as tmp:
        r = subprocess.run(["rojo", "build", "default.project.json", "-o", str(Path(tmp) / "check.rbxl")],
                           cwd=REPO, capture_output=True, text=True)
    if r.returncode:
        fails.append("rojo build default.project.json failed: " + (r.stderr or r.stdout).strip()[-400:])
    return fails, devs, nums


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("stage", choices=("sheet", "mesh", "rig", "checkout"))
    ap.add_argument("--id", required=True)
    ap.add_argument("--manifest")
    ap.add_argument("--qa")
    ap.add_argument("--limbs")
    ap.add_argument("--convert")
    ap.add_argument("--deform", action="append")
    ap.add_argument("--owner-override", help="the owner's exact words, only when the owner said so directly")
    ap.add_argument("--no-ledger", action="store_true", help="print only; do not write gates.json or the status ledger")
    a = ap.parse_args()
    need = {"sheet": ["manifest"], "mesh": ["qa"], "rig": ["convert"], "checkout": []}[a.stage]
    for k in need:
        if not getattr(a, k):
            ap.error(f"{a.stage} needs --{k}")
    fails, devs, nums = {"sheet": sheet, "mesh": mesh, "rig": rig, "checkout": checkout}[a.stage](a)
    verdict = "FAIL" if fails else ("DEVIATION" if devs else "PASS")
    if fails and a.owner_override:
        devs = [f"owner override of: {f}" for f in fails] + devs
        fails, verdict = [], "DEVIATION"
    out = {"id": a.id, "stage": a.stage, "verdict": verdict, "fails": fails, "deviations": devs, "numbers": nums,
           "owner_override": a.owner_override, "at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%MZ")}
    print(json.dumps(out, indent=1, ensure_ascii=False))
    if not a.no_ledger:
        log = WORK / a.id / "gates.json"
        log.parent.mkdir(parents=True, exist_ok=True)
        hist = json.loads(log.read_text(encoding="utf-8")) if log.exists() else []
        log.write_text(json.dumps(hist + [out], indent=1, ensure_ascii=False), encoding="utf-8")
        fields = {"last_gate": {"stage": a.stage, "verdict": verdict, "at": out["at"]}}
        if verdict == "FAIL":
            fields.update(state="fail_needs_owner", open=f"{a.stage} FAIL: {'; '.join(fails)}")
        for d in devs:
            status.update(a.id, open=f"{a.stage} deviation: {d}")
        status.update(a.id, **fields)
    sys.exit(2 if verdict == "FAIL" else 0)


if __name__ == "__main__":
    main()
