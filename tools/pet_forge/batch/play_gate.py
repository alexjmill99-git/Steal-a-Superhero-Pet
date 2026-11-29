"""Autonomous S7 Play gate for one pet (batch pipeline, autonomous mode).

python tools/pet_forge/batch/play_gate.py settings/<ID>.json \
    --move <record.json> <probe.json> \
    --recovery <record.json> <probe.json> \
    [--casts <record.json> <probe.json> ...] \
    --out D:/Roblox/SuperheroPets/pet-forge/<ID>/play/play-gate.json

<record.json> is the final ServerStorage "BatchRecord" attribute of a play_record.luau phase;
<probe.json> is the play_probe.luau StringValue from the Client for the same phase. Repeat
--casts for each casts run. The batch gate covers the model and its animation only (owner
decision, 29 November 2026): ability results are owned by the ability overhaul, so the casts
phase is optional and its check is reported as information, never as a failure. Checks, with
limits from the settings "gate" block or defaults:

  errors       no server or client error messages and no recorder error in any phase
  markers      every phase finished and its probe saw it start and end
  follow       move: follower present in >= presence of samples from idle to stop, and its
               horizontal distance to the avatar never exceeds follow_max (PetController snaps
               a follower that falls 18 studs behind)
  bones        every body-plan bone the rig has is present; each moves at least bone_min_deg
               (range of its Transform angle) between idle and stop, except static_bones
  recovery     after "healed" the follower is back and at least recovery_moving of its
               bones move
  casts        (information only) which cast slots released with an impact on a target
  portraits    PetHolo returns art for the 4:5 card and the 2:3 tall card at those aspects
  world_ui     every BillboardGui/SurfaceGui on the follower has a finite MaxDistance and a
               BillboardGui has no pixel offsets in Size

Writes one JSON with every check and prints "PLAY_GATE <ID> PASS|FAIL". Exit code 0 on PASS,
1 on FAIL, 2 on bad input.
"""
import argparse
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULTS = {
    "follow_max": 18.0,
    "presence": 0.95,
    "bone_min_deg": 2.0,
    "static_bones": [],
    "recovery_moving": 0.5,
    "aspect_tol": 0.03,
    "ignore_errors": [],
}


def load(path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        sys.exit(f"play_gate: cannot read {path}: {e}")


def marker(rec, name):
    for m in rec.get("markers", []):
        if m.get("name") == name:
            return m["t"]
    return None


def windows(rec, probe):
    """Per-marker windows: the probe's own summary, or computed from raw samples."""
    if "windows" in probe:
        return probe["windows"]
    marks, out = rec.get("markers", []), []
    for a, b in zip(marks, marks[1:]):
        w = {"from": a["name"], "to": b["name"], "n": 0, "present": 0, "ranges": {}}
        lo, hi = {}, {}
        for smp in probe.get("samples", []):
            if a["t"] <= smp["t"] <= b["t"]:
                w["n"] += 1
                if "dist" in smp:
                    w["present"] += 1
                    w["maxDist"] = max(w.get("maxDist", 0), smp["dist"])
                    bones = smp.get("bones") or {}
                    for name, v in (bones.items() if isinstance(bones, dict) else []):
                        lo[name], hi[name] = min(lo.get(name, v), v), max(hi.get(name, v), v)
        w["ranges"] = {n: round(hi[n] - lo[n], 2) for n in lo}
        out.append(w)
    return out


def span(ws, start, end):
    """Combine the consecutive windows from marker `start` to marker `end`."""
    names = [w["from"] for w in ws]
    if start not in names:
        return None
    picked = []
    for w in ws[names.index(start):]:
        picked.append(w)
        if w["to"] == end:
            break
    else:
        return None
    ranges = {}
    for w in picked:
        for n, r in (w.get("ranges") or {}).items() if isinstance(w.get("ranges"), dict) else []:
            ranges[n] = max(ranges.get(n, 0.0), r)  # a lower bound on the range over the span
    dists = [w["maxDist"] for w in picked if w.get("maxDist") is not None]
    return {"n": sum(w["n"] for w in picked), "present": sum(w["present"] for w in picked),
            "maxDist": max(dists) if dists else None, "ranges": ranges}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("settings")
    ap.add_argument("--move", nargs=2, required=True)
    ap.add_argument("--recovery", nargs=2, required=True)
    ap.add_argument("--casts", nargs=2, action="append", default=[])
    ap.add_argument("--out")
    a = ap.parse_args()

    settings_path = Path(a.settings)
    if not settings_path.is_absolute() and not settings_path.exists():
        settings_path = HERE / settings_path
    S = load(settings_path)
    G = {**DEFAULTS, **S.get("gate", {})}
    plan = load(HERE / S["bodyplan"])
    ignore = [re.compile(p) for p in G["ignore_errors"]]

    phases = {"move": [a.move], "recovery": [a.recovery], "casts": a.casts}
    data = {k: [(load(r), load(p)) for r, p in v] for k, v in phases.items()}
    checks = []

    def add(name, ok, value=None, limit=None, detail=None, gating=True):
        checks.append({"name": name, "pass": bool(ok), "gating": gating, "value": value, "limit": limit, "detail": detail})

    # errors and markers
    errors, unfinished = [], []
    for phase, runs in data.items():
        for i, (rec, probe) in enumerate(runs):
            tag = f"{phase}[{i}]"
            if rec.get("species") != S["id"] or probe.get("species") != S["id"]:
                unfinished.append(f"{tag}: species {rec.get('species')}/{probe.get('species')} is not {S['id']}")
            if rec.get("error"):
                errors.append(f"{tag} recorder: {rec['error']}")
            for side, src in (("server", rec), ("client", probe)):
                for msg in src.get("errors", []):
                    if not any(p.search(msg) for p in ignore):
                        errors.append(f"{tag} {side}: {msg}")
            if not rec.get("done") or marker(rec, "end") is None:
                unfinished.append(f"{tag}: recorder did not finish")
            if not probe.get("done") or not probe.get("started") or probe.get("timedOut"):
                unfinished.append(f"{tag}: probe started={probe.get('started')} timedOut={probe.get('timedOut')}")
    add("errors", not errors, len(errors), 0, errors[:10])
    add("markers", not unfinished, len(unfinished), 0, unfinished)

    # follow distance and presence, move phase
    rec, probe = data["move"][0]
    mv = span(windows(rec, probe), "idle", "stop")
    if mv is None:
        mv = {"n": 0, "present": 0, "maxDist": None, "ranges": {}}
    presence = mv["present"] / mv["n"] if mv["n"] else 0.0
    add("follow_presence", mv["n"] > 0 and presence >= G["presence"], round(presence, 3), G["presence"],
        f"{mv['present']}/{mv['n']} samples between idle and stop")
    add("follow_distance", mv["maxDist"] is not None and mv["maxDist"] <= G["follow_max"], mv["maxDist"], G["follow_max"])

    # bone motion, move phase
    ranges = mv["ranges"]
    bones_seen = probe.get("bones") or {}
    rig_bones = set(bones_seen if isinstance(bones_seen, dict) else [])
    required = [n for n, b in plan["bones"].items() if not b.get("optional")]
    optional = [n for n, b in plan["bones"].items() if b.get("optional")]
    missing = [n for n in required if n not in rig_bones]
    add("bones_present", not missing, sorted(rig_bones), required, {"missing": missing})
    expected = [n for n in required + optional if n in rig_bones and n not in G["static_bones"]]
    still = {n: ranges.get(n, 0.0) for n in expected if ranges.get(n, 0.0) < G["bone_min_deg"]}
    add("bones_move", bool(expected) and not still, ranges, G["bone_min_deg"], {"still": still})

    # recovery
    rec, probe = data["recovery"][0]
    rv = span(windows(rec, probe), "healed", "end") or {"n": 0, "present": 0, "ranges": {}}
    moving = [n for n in expected if rv["ranges"].get(n, 0.0) >= G["bone_min_deg"]]
    frac = len(moving) / len(expected) if expected else 0.0
    add("recovery_returns", rv["present"] > 0, rv["present"], ">0 samples with the follower after healed")
    add("recovery_moves", frac >= G["recovery_moving"], round(frac, 3), G["recovery_moving"], rv["ranges"])

    # casts
    slots = list(range(1, len(S.get("casts", [])) + 1))
    best = {}
    for rec, _ in data["casts"]:
        for c in rec.get("casts", []):
            ok = (c.get("released") is not None and c.get("impact") is not None and c.get("target") is not None
                  and (c.get("accepted") is None or c["released"] >= c["accepted"]))
            if ok or c["slot"] not in best:
                best[c["slot"]] = {**c, "ok": ok}
    bad = {s: best.get(s, "never released") for s in slots if not (best.get(s) or {}).get("ok")}
    if data["casts"]:
        add("casts", slots and not bad, sorted(s for s in slots if s not in bad), slots,
            {"not_released": bad, "names": S.get("casts", [])}, gating=False)

    # portraits and world UI, from the first probe that audited them
    probes = [p for runs in data.values() for _, p in runs]
    portraits = next((p["portraits"] for p in probes if p.get("portraits")), None)
    p_ok, p_why = portraits is not None and "error" not in portraits, []
    for key in ("card", "tall"):
        r = (portraits or {}).get(key) or {}
        if not r.get("uri") or r.get("aspect") is None or abs(r["aspect"] - r["want"]) > G["aspect_tol"] * r["want"]:
            p_ok = False
            p_why.append(f"{key}: {r}")
    add("portraits", p_ok, portraits, "4:5 card and 2:3 tall card with art", p_why or None)

    ui = next((p["ui"] for p in probes if "ui" in p), None)
    if isinstance(ui, dict):  # probe summary: {count, failed}
        count, bad_ui = ui.get("count", 0), ui.get("failed") or []
    else:  # older probes: one row per gui
        count, bad_ui = len(ui or []), [r for r in (ui or []) if not r.get("ok")]
    add("world_ui", ui is not None and not bad_ui, count, "finite MaxDistance, stud-sized Billboard",
        bad_ui or ("follower has no world UI" if ui is not None and not count else None))

    passed = all(c["pass"] for c in checks if c["gating"])
    result = {"id": S["id"], "name": S.get("name"), "pass": passed,
              "failed": [c["name"] for c in checks if c["gating"] and not c["pass"]],
              "info": [c["name"] for c in checks if not c["gating"] and not c["pass"]],
              "limits": G, "checks": checks}
    text = json.dumps(result, indent=1)
    if a.out:
        Path(a.out).parent.mkdir(parents=True, exist_ok=True)
        Path(a.out).write_text(text, encoding="utf-8")
    else:
        print(text)
    note = ("" if passed else " " + ",".join(result["failed"])) + (" (info: " + ",".join(result["info"]) + ")" if result["info"] else "")
    print(f"PLAY_GATE {S['id']} {'PASS' if passed else 'FAIL'}" + note)
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
