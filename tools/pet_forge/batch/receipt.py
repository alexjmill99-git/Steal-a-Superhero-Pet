"""Tripo paid-call receipts: one ledger per pet, tools/pet_forge/species/<ID>-receipts.json.

python tools/pet_forge/batch/receipt.py mesh <ID> [--key K] [--views DIR] [--quote 100]   S2 entry, logged BEFORE submit
python tools/pet_forge/batch/receipt.py add  <ID> '<json>' | @entry.json                   any other paid call
python tools/pet_forge/batch/receipt.py set  <ID> <idempotency_key | #index> '<json>' | @f   merge result fields
python tools/pet_forge/batch/receipt.py show <ID>

`mesh` records the kit's slot-to-file mapping (Tripo's profile slots are swapped: right.png goes to the
`left` slot, left.png to `right`), each file's sha256 and the muzzle direction the slot needs, the S2
settings and the kit manifest's limb_check, and refuses if the limb check is missing or false. Look at
both profiles before submitting: `right.png` must show the muzzle pointing left.
Every write recomputes `spent` (sum of `charge`) and warns past the budget cap (standing 130 per pet).
Fields: stage, intent, idempotency_key, task_id, quote, charge, status, logged_before_submit (added on add).
"""
import argparse, hashlib, json, sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pf  # noqa: E402

MESH_SETTINGS = {"family": "smart_mesh", "model_version": "Nexus-v2.0-20260801", "quad": True, "face_limit": 5000, "texture": False}
SLOTS = [("front", "front.png", "toward the viewer"), ("left", "right.png", "muzzle points left"),
         ("back", "back.png", "away from the viewer"), ("right", "left.png", "muzzle points right")]


def now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def path(pid):
    return pf.SPECIES / f"{pid}-receipts.json"


def load(pid, batch=None):
    p = path(pid)
    if p.exists():
        return json.loads(p.read_text(encoding="utf-8"))
    name = None
    for src in (pf.SPECIES / f"{pid}.json", pf.settings_path(pid)):
        if src.exists():
            name = json.loads(src.read_text(encoding="utf-8")).get("name"); break
    return {"id": pid, "name": name, "ledger": f"Tripo paid calls{', batch ' + batch if batch else ''}",
            "budget": {"cap": 130, "mesh": 100, "texture": 10, "rig": 20,
                       "rule": "standing 130 credits per pet, once (AGENTS.md; pet-batch-pipeline.md)"},
            "spent": 0, "tripo": []}


def save(pid, d):
    d["spent"] = sum(e.get("charge") or 0 for e in d["tripo"])
    path(pid).write_text(json.dumps(d, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    cap = d.get("budget", {}).get("cap")
    warn = f"  OVER CAP {cap}" if cap and d["spent"] > cap else ""
    print(f"RECEIPT {pid} entries {len(d['tripo'])} spent {d['spent']}{warn}")


def entry_arg(s):
    return json.loads(Path(s[1:]).read_text(encoding="utf-8") if s.startswith("@") else s)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=("mesh", "add", "set", "show"))
    ap.add_argument("id")
    ap.add_argument("rest", nargs="*")
    ap.add_argument("--key", help="idempotency key (mesh; default <ID>-<batch>-mesh-<n>)")
    ap.add_argument("--views", help="kit views folder (default pet-forge/<ID>/kit/views)")
    ap.add_argument("--quote", type=int, default=100)
    ap.add_argument("--batch")
    ap.add_argument("--note", default="")
    a = ap.parse_args()
    pid = a.id
    d = load(pid, a.batch)
    if a.cmd == "show":
        print(f"{pid} {d.get('name')} spent {d['spent']} / cap {d.get('budget', {}).get('cap')}")
        for i, e in enumerate(d["tripo"]):
            print(f"  #{i} {e.get('stage', '?'):10} {e.get('idempotency_key', '-'):28} task {e.get('task_id', '-')} "
                  f"quote {e.get('quote')} charge {e.get('charge')} {e.get('status', '')}")
        return
    if a.cmd == "mesh":
        views = Path(a.views) if a.views else pf.WORK / pid / "kit" / "views"
        man = views.parent / "manifest.json"
        lc = json.loads(man.read_text(encoding="utf-8")).get("limb_check") if man.exists() else None
        if not lc or lc.get("matches_card") is not True:
            sys.exit(f"FAIL {pid}: kit manifest limb_check missing or not matches_card ({man}); count limbs first (README#limb-check)")
        n = sum(1 for e in d["tripo"] if e.get("intent") == "multiview_to_model") + 1
        key = a.key or f"{pid}-{a.batch or 'batch'}-mesh-{n}"
        slots = [{"slot": s, "file": f, "muzzle": m, "sha256": hashlib.sha256((views / f).read_bytes()).hexdigest()} for s, f, m in SLOTS]
        e = {"stage": "S2 mesh", "intent": "multiview_to_model", "idempotency_key": key, "settings": MESH_SETTINGS,
             "kit": views.as_posix(), "limb_check": lc, "slots": slots, "quote": a.quote, "charge": 0,
             "status": "logged, not yet submitted", "logged_before_submit": now()}
        if a.note: e["note"] = a.note
        d["tripo"].append(e)
        for s in slots: print(f"  slot {s['slot']:5} <- {s['file']:9} ({s['muzzle']}) {s['sha256'][:12]}")
        print(f"  key {key}; check right.png's muzzle points LEFT before submitting")
    elif a.cmd == "add":
        e = entry_arg(a.rest[0]); e.setdefault("logged_before_submit", now()); d["tripo"].append(e)
    elif a.cmd == "set":
        ref, e = a.rest[0], entry_arg(a.rest[1])
        rows = [d["tripo"][int(ref[1:])]] if ref.startswith("#") else [x for x in d["tripo"] if x.get("idempotency_key") == ref]
        if not rows:
            sys.exit(f"FAIL {pid}: no receipt {ref}")
        rows[-1].update(e)
    save(pid, d)


if __name__ == "__main__":
    main()
