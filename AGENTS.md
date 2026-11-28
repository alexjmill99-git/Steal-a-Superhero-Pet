# Steal a Superhero Pet

When there is insufficient information about a feature that should follow *Steal a Superpower!*, ask the user to enter the original superhero game and record that feature. Check the footage and timestamped analysis already in this workspace first. Tell the user the exact starting state, actions and before/after values or screens that would settle the question.

Keep an unverified reference behavior marked as open. A prototype assumption may help compare designs, but it does not establish how the original works. A direct design decision from the user governs the new game. Continue work on independent features with sufficient evidence.

## Parallel Studio testing and main-place integration

These rules apply to every Claude and GPT session, including workers and resumed tasks. Agents may open their own disposable local duplicates in separate Studio windows for development and Play tests. Start from the current project, name each copy for the agent and task, and keep it under `D:\Roblox\SuperheroPets\`. Keep the intended changes reproducible from claimed source files or a scoped model or edit script so they can be applied to the current game.

Call `list_roblox_studios` before Studio work. Use AgentBridge `open_private_test` to build a snapshot of the project's mapped sources or open a prepared place in scratch. This tool opens or reuses your duplicate without a shared turn. If it reports `opening`, repeat the same call. Use the returned `studio_id` and your `bridge_agent` on private test commands. Recheck identity after reconnecting. For live sync, connect only the private copy to the returned Rojo port and edit its isolated source. Transfer the intended changes back to the claimed source files for the game.

Reserve a shared turn for main cloud changes or operations that drive the shared desktop, such as using File > Open, typing into the foreground window or clicking a discard dialog. A direct file launch, waiting for MCP discovery and commands addressed to your private copy can all proceed independently. Cancel your own launch-only queue request when using the direct path.

For every game change, the final implementation belongs in the main cloud place, **Steal a Superhero Pet** (place ID `80629123213061`). Prepare the change in advance. On your shared turn, identify the cloud session and confirm its place ID, inspect the latest affected objects and integrate only your change, preserving other agents' work. Save to the cloud place and verify the changed behavior there. Applying a whole test place over the game would discard concurrent work.

Use `request_cloud_turn` with each target's baseline, desired value and behavior check. The bridge runs those checks privately before queueing. Use `wait_for_turn` on the existing request, then `integrate_cloud_change`. The bridge rechecks the current game, applies the scoped change, verifies it in the main place, saves with the request ID in the version note and releases the turn. Use `release_cloud_turn` when abandoning a request or ending a manual pass. Inspect an uncertain save in Studio and version history before recording its outcome with `reconcile_cloud_change`. [Workflow and recovery](tools/agent_bridge/README.md#agent-workflow)

Before ending the task, including after cancellation or a blocked test, stop Play in each duplicate you opened, close its window and choose **Don't Save** or **Discard** if prompted. Verify all your duplicate windows have closed. Leave the main cloud place and other agents' windows open. Report any outstanding integration or cleanup before marking the work complete.

## Share Studio through the Agent Bridge

This game pins Agent Bridge as a private Git submodule at `tools/agent_bridge`. On a fresh clone, run `git submodule update --init --recursive` before starting either MCP server. The game checkout owns `agent-bridge.json` and its shared queue.

Run [Agent Bridge](tools/agent_bridge/README.md) from this checkout with its default `.tmp/agent-bridge` state so every Claude and GPT session shares one queue. Use AgentBridge `begin_task` at task start with a unique ID (`claude-<task>-<mmdd>` or `gpt-<task>-<mmdd>`), the files you will edit and whether the task changes the game. Read the returned handoffs. Begin edits once the file request is held. If the client has not reloaded the project MCP servers, the same workflow tools are available through `python tools/agent_bridge/bridge.py workflow`.

Request `studio:control` only when commands for the shared window are ready. Wait for `acquire` to report `held`, list sessions again, confirm the target and its mode, and check that any earlier Play session or command has finished. Use the turn for one short sequence of edits, Luau calls, Play checks, captures or input. Read-only inspection of bridge or session state is available throughout.

As soon as the sequence finishes, stop your shared Play session, remove your probes and release with a short handoff note. Release before coding, reviewing captures, waiting or switching tasks. If another session is queued, finish cleanup and requeue at the back for further commands. Cancel your queued turn if you switch to private testing or are no longer ready. Continue independent work while others use the game. Run `close_private_test` and then `finish_task`. For interrupted work, report the blocked or cancelled outcome and the remaining work.
