"""Shared pet status ledger for parallel pet workers and their coordinator.

python tools/pet_forge/batch/status.py set S17 --stage S6 --credits 130 --state ready_for_review --note "..."
python tools/pet_forge/batch/status.py show [--json]

One JSON file outside the checkout (D:/Roblox/SuperheroPets/pet-forge/status.json, or
$PET_STATUS_FILE) holds one row per pet: template, stage, state, credits, last gate verdict,
open items and a short history. Workers update their own row at each stage instead of
messaging the coordinator. The coordinator reads `show` and is messaged only on an
exception (FAIL, an owner decision, a shared-file change). gate.py writes its verdicts here.

States: working, blocked, fail_needs_owner, ready_for_review, approved, integrated.
"""
import argparse, json, os, sys, time
from datetime import datetime, timezone
from pathlib import Path

LEDGER = Path(os.environ.get("PET_STATUS_FILE", "D:/Roblox/SuperheroPets/pet-forge/status.json"))
STATES = {"working", "blocked", "fail_needs_owner", "ready_for_review", "approved", "integrated"}


class Lock:
    """Cross-process lock on <ledger>.lock (create-exclusive, stale after 30 s)."""

    def __init__(self, path):
        self.path = Path(str(path) + ".lock")

    def __enter__(self):
        deadline = time.time() + 20
        while True:
            try:
                fd = os.open(self.path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(fd, str(os.getpid()).encode()); os.close(fd)
                return self
            except FileExistsError:
                try:
                    if time.time() - self.path.stat().st_mtime > 30:
                        self.path.unlink(missing_ok=True); continue
                except FileNotFoundError:
                    continue
                if time.time() > deadline:
                    raise TimeoutError(f"status ledger locked: {self.path}")
                time.sleep(0.1)

    def __exit__(self, *exc):
        self.path.unlink(missing_ok=True)


def load():
    if LEDGER.exists():
        return json.loads(LEDGER.read_text(encoding="utf-8"))
    return {"note": "Pet status ledger (tools/pet_forge/batch/status.py). One row per pet.", "pets": {}}


def save(data):
    LEDGER.parent.mkdir(parents=True, exist_ok=True)
    tmp = LEDGER.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=1, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, LEDGER)


def update(pet, **fields):
    """Merge fields into a pet's row and append a history line. Used by gate.py too."""
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%MZ")
    with Lock(LEDGER):
        data = load()
        row = data["pets"].setdefault(pet, {"history": []})
        change = {k: v for k, v in fields.items() if v is not None}
        if "state" in change and change["state"] not in STATES:
            raise ValueError(f"state must be one of {sorted(STATES)}")
        if "open" in change:
            row.setdefault("open", [])
            if change["open"] not in row["open"]:
                row["open"].append(change.pop("open"))
            else:
                change.pop("open")
        row.update(change)
        row["updated"] = now
        row["history"] = (row.get("history", []) + [f"{now} " + ", ".join(f"{k}={v}" for k, v in change.items())])[-30:]
        save(data)
        return row


def show(as_json=False):
    data = load()
    if as_json:
        print(json.dumps(data, indent=1, ensure_ascii=False)); return
    cols = ("pet", "template", "stage", "state", "credits", "gate", "updated")
    rows = [(p, r.get("template", ""), r.get("stage", ""), r.get("state", ""), str(r.get("credits", "")),
             (r.get("last_gate") or {}).get("verdict", ""), r.get("updated", "")) for p, r in sorted(data["pets"].items())]
    w = [max(len(c), *(len(x[i]) for x in rows)) if rows else len(c) for i, c in enumerate(cols)]
    print("  ".join(c.ljust(w[i]) for i, c in enumerate(cols)))
    for x in rows:
        print("  ".join(v.ljust(w[i]) for i, v in enumerate(x)))
    for p, r in sorted(data["pets"].items()):
        for o in r.get("open", []):
            print(f"  open {p}: {o}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("set")
    s.add_argument("pet")
    for k in ("template", "stage", "state", "worker", "note", "open"):
        s.add_argument("--" + k)
    s.add_argument("--credits", type=int)
    sh = sub.add_parser("show")
    sh.add_argument("--json", action="store_true")
    a = ap.parse_args()
    if a.cmd == "set":
        row = update(a.pet, template=a.template, stage=a.stage, state=a.state, worker=a.worker,
                     note=a.note, open=a.open, credits=a.credits)
        print(json.dumps({a.pet: row}, indent=1, ensure_ascii=False))
    else:
        show(a.json)
    sys.exit(0)
