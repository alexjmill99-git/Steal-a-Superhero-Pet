# Agent Bridge

Use Agent Bridge when several people or agents share a checkout and need to reserve files or a Studio playtest. Run the commands from the repository root with Python 3.10 or later. The first command creates a local SQLite database in `.tmp/agent-bridge/`. Each checkout has its own queue.

```powershell
python tools/agent_bridge/bridge.py status
python tools/agent_bridge/bridge.py register --agent pets-editor --provider Codex --task "Check the client startup"
$claim = python tools/agent_bridge/bridge.py request --agent pets-editor --resource file:src/client --purpose "Edit the client startup" | ConvertFrom-Json
python tools/agent_bridge/bridge.py acquire --agent pets-editor --request $claim.request.id
```

Begin work once `acquire` reports `held`. Directory claims cover descendants. Use `--resource studio:control` for a Studio session, or repeat `--resource` to reserve multiple resources together. Requests for overlapping resources run in queue order. The default lease is five minutes. Renew before it expires during longer operations.

```powershell
python tools/agent_bridge/bridge.py renew --agent pets-editor --request $claim.request.id
python tools/agent_bridge/bridge.py release --agent pets-editor --request $claim.request.id
python tools/agent_bridge/bridge.py send --agent pets-editor --to all --text "Client startup is ready for a playtest."
python tools/agent_bridge/bridge.py inbox --agent pets-editor
python tools/agent_bridge/bridge.py heartbeat --agent pets-editor --status done
```

All participants use the same checkout and choose unique agent IDs. The tool records cooperative reservations. File editing and Studio playtests are separate actions. Run the isolated test suite with `python -m unittest discover -s tools/agent_bridge -p test_bridge.py`.
