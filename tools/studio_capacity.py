"""Check Studio and machine capacity before opening a private test duplicate.

Run from the repository root:

    python tools/studio_capacity.py              # report and verdict
    python tools/studio_capacity.py --close-stale   # also close leftover duplicates

The verdict is OPEN (room for one more duplicate), REUSE (close a leftover
first, then open) or WAIT (at the cap or the machine is short on memory/CPU).
Exit code: 0 for OPEN, 2 for REUSE, 3 for WAIT.

A leftover is a Studio window on a bridge duplicate under
D:\\Roblox\\SuperheroPets\\agent-tests\\ whose owning bridge task has finished,
whose bridge row is closed, or that has no bridge row at all. Closing one kills
the process, which discards it without saving. Windows of owners that are still
working are never closed, only reported as quiet when the owner has not been
seen for a while. The main cloud place and windows outside agent-tests are
never touched.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DB = ROOT / ".tmp" / "agent-bridge" / "bridge.sqlite3"

# Project limits. Studio itself starts refusing or prompting past an unknown
# number of instances, and memory pressure makes launches hang in "opening".
MAX_STUDIO_WINDOWS = int(os.environ.get("STUDIO_MAX_WINDOWS", "10"))  # includes the main cloud place
MIN_FREE_GB = float(os.environ.get("STUDIO_MIN_FREE_GB", "10"))
MAX_CPU_PERCENT = int(os.environ.get("STUDIO_MAX_CPU", "90"))
QUIET_MINUTES = 45

PS = r"""
$p = Get-CimInstance Win32_Process -Filter "Name='RobloxStudioBeta.exe'" |
  Select-Object ProcessId, CommandLine, @{n='MB';e={[math]::Round($_.WorkingSetSize/1MB)}},
  @{n='Started';e={$_.CreationDate.ToString('s')}}
$os = Get-CimInstance Win32_OperatingSystem
$cpu = (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average
[pscustomobject]@{
  studios = @($p)
  free_gb = [math]::Round($os.FreePhysicalMemory/1MB, 1)
  total_gb = [math]::Round($os.TotalVisibleMemorySize/1MB, 1)
  cpu = $cpu
} | ConvertTo-Json -Depth 4 -Compress
"""

AGENT_FILE = re.compile(r"agent-tests[\\/](?P<folder>[^\\/]+)[\\/][^\\/\"]+\.rbxl", re.I)


def machine() -> dict:
    out = subprocess.run(
        ["powershell", "-NoProfile", "-NonInteractive", "-Command", PS],
        capture_output=True, text=True, check=True,
    ).stdout
    data = json.loads(out)
    studios = data.get("studios") or []
    if isinstance(studios, dict):
        studios = [studios]
    data["studios"] = studios
    return data


def bridge_rows() -> dict[str, dict]:
    if not DB.exists():
        return {}
    con = sqlite3.connect(f"file:{DB.as_posix()}?mode=ro", uri=True)
    rows = con.execute(
        "select p.agent, p.folder, p.pid, p.state, w.finished, a.last_seen, a.status "
        "from private_sessions p "
        "left join workflow_tasks w on w.agent = p.agent "
        "left join agents a on a.agent = p.agent"
    ).fetchall()
    con.close()
    result = {}
    for agent, folder, pid, state, finished, last_seen, status in rows:
        result[Path(folder).name.lower()] = dict(
            agent=agent, pid=pid, state=state, finished=finished,
            last_seen=last_seen, status=status,
        )
    return result


def classify(m: dict, rows: dict[str, dict]) -> list[dict]:
    now = time.time()
    live = {s["ProcessId"] for s in m["studios"]}
    windows = []
    for s in m["studios"]:
        cmd = s.get("CommandLine") or ""
        match = AGENT_FILE.search(cmd)
        w = dict(pid=s["ProcessId"], mb=s["MB"], started=s["Started"], kind="other", owner=None, note="")
        if match:
            folder = match.group("folder")
            row = rows.get(folder.lower())
            w["owner"] = row["agent"] if row else folder
            if row is None:
                w["kind"], w["note"] = "leftover", "no bridge row"
            elif row["finished"] or row["status"] in ("done", "cancelled", "blocked"):
                w["kind"], w["note"] = "leftover", f"owner task {row['status'] or 'finished'}"
            elif row["state"] == "closed":
                w["kind"], w["note"] = "leftover", "bridge row closed"
            elif row["pid"] and row["pid"] != w["pid"] and row["pid"] in live:
                w["kind"], w["note"] = "leftover", f"extra launch; bridge tracks {row['pid']}"
            else:
                quiet = (now - (row["last_seen"] or now)) / 60
                w["kind"] = "active"
                if quiet > QUIET_MINUTES:
                    w["note"] = f"owner quiet {quiet:.0f} min"
        elif "agent-tests" not in cmd:
            w["kind"] = "main/manual"
        windows.append(w)
    return windows


def close(pid: int) -> None:
    subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--close-stale", action="store_true", help="close leftover duplicates without saving")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    m = machine()
    windows = classify(m, bridge_rows())

    closed = []
    if args.close_stale:
        for w in windows:
            if w["kind"] == "leftover":
                close(w["pid"])
                closed.append(w)
        if closed:
            time.sleep(3)
            m = machine()
            windows = classify(m, bridge_rows())

    count = len(windows)
    leftovers = [w for w in windows if w["kind"] == "leftover"]
    short = m["free_gb"] < MIN_FREE_GB or (m["cpu"] or 0) > MAX_CPU_PERCENT
    if count < MAX_STUDIO_WINDOWS and not short:
        verdict = "OPEN"
    elif leftovers:
        verdict = "REUSE"
    else:
        verdict = "WAIT"

    report = dict(
        verdict=verdict, studio_windows=count, max_windows=MAX_STUDIO_WINDOWS,
        free_gb=m["free_gb"], total_gb=m["total_gb"], min_free_gb=MIN_FREE_GB,
        cpu=m["cpu"], max_cpu=MAX_CPU_PERCENT, windows=windows,
        closed=[w["pid"] for w in closed],
    )
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(f"Studio windows: {count}/{MAX_STUDIO_WINDOWS}   free RAM: {m['free_gb']}/{m['total_gb']} GB "
              f"(min {MIN_FREE_GB})   CPU: {m['cpu']}% (max {MAX_CPU_PERCENT})")
        for w in sorted(windows, key=lambda w: w["started"]):
            print(f"  {w['pid']:>6} {w['mb']:>5} MB  {w['kind']:<11} {w['owner'] or '':<45} {w['note']}")
        for w in closed:
            print(f"  closed {w['pid']} ({w['owner']}, {w['note']})")
        print(f"Verdict: {verdict}")
    return {"OPEN": 0, "REUSE": 2, "WAIT": 3}[verdict]


if __name__ == "__main__":
    sys.exit(main())
