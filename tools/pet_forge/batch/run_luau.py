# /// script
# requires-python = ">=3.11"
# dependencies = ["mcp==1.30.0", "psutil==7.2.2", "filelock==3.32.7"]
# ///
"""Run a Luau file in Studio through the Agent Bridge's own Studio client and guards, and save the result
to a file, so long scripts and their output never pass through an agent's context.

uv run tools/pet_forge/batch/run_luau.py --agent <id> <file.luau> [--out <result>] [--mode Edit|Server|Client]
        [--main --turn <held studio request id>]

- Default target: the agent's own open private copy (open_private_test), any mode.
- --main: the main cloud place, only as a Play probe (Server or Client) under the agent's held
  studio:control turn, the same rule the bridge proxy applies. Edits and saves to the main place still
  go through request_cloud_turn and integrate_cloud_change.
Prints a one-line summary and the first 600 characters; the full result goes to --out.
Uses: make_cloud_args.py's rehearse.luau (private, Edit) and play-seed/play-probe files (main, Play).
"""
import argparse, asyncio, json, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "tools" / "agent_bridge"))

from bridge import STATE_DIR  # noqa: E402
from agent_bridge.store import Store, BridgeError  # noqa: E402
from agent_bridge.studio_client import authorize_target, connect  # noqa: E402
from agent_bridge.workflows import Workflow  # noqa: E402


def text_of(value):
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        for key in ("result", "output", "value", "text"):
            if isinstance(value.get(key), str):
                return value[key]
    return json.dumps(value, ensure_ascii=False)


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("file")
    ap.add_argument("--agent", required=True)
    ap.add_argument("--out")
    ap.add_argument("--mode", default="Edit", choices=("Edit", "Server", "Client"))
    ap.add_argument("--main", action="store_true")
    ap.add_argument("--turn", type=int)
    a = ap.parse_args()
    code = Path(a.file).read_text(encoding="utf-8")
    store = Store(STATE_DIR / "bridge.sqlite3", project_root=REPO)
    work = Workflow(store)
    async with connect() as studio:
        studios = await studio.list()
        if a.main:
            if not a.turn:
                raise BridgeError(400, "--main needs --turn <held studio request id>")
            target = (await studio.cloud(None, None))
        else:
            private = work.private.record(a.agent)
            if not private or private["state"] != "open":
                raise BridgeError(409, "Open your private copy with open_private_test first")
            target = next((s for s in studios if s["id"] == private["studio_id"]), None)
            if not target:
                raise BridgeError(409, "Your private copy is not running; reopen it")
        args = {"studio_id": target["id"], "datamodel_type": a.mode, "code": code}
        await authorize_target(work, studio, "execute_luau", args, a.agent, a.turn)
        raw = await studio.call("execute_luau", **args)
    out = text_of(raw)
    if a.out:
        Path(a.out).write_text(out, encoding="utf-8")
    where = "main" if a.main else "private"
    print(f"RAN {Path(a.file).name} on {where} {a.mode}: {len(out)} chars" + (f" -> {a.out}" if a.out else ""))
    print(out[:600])


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except BridgeError as e:
        print("BLOCKED", e.message)
        sys.exit(2)
