# Steal a Superhero Pet

This repository builds a local Roblox place with a spawn platform and working server and client bootstraps. The [production brief](reference-analysis/build/README.md) describes the game to build on it. The [reference analysis](reference-analysis/README.md) indexes the recordings and timestamped evidence.

## Run the starter

From the repository root with Aftman installed, run

```sh
aftman install
wally install
selene src
rojo build default.project.json -o SuperheroPets.rbxlx
```

Open `SuperheroPets.rbxlx` in Roblox Studio and press **Play**. The character should land on `Workspace.DevelopmentSpawn`. In the server Explorer, `ReplicatedStorage.Shared` gets the boolean attribute `ServerReady`. In the client Explorer, `Players/<your player>/PlayerScripts/Client` gets `ClientReady` once both sides have started.

For live edits, run `rojo serve code.project.json` and connect the Studio Rojo plugin to `localhost:34874` in the intended place. The code project syncs scripts and packages while preserving the authored world and GUI. The full build imports that same code project and adds the development spawn and an empty `ServerStorage.PetTemplates` folder.

The pinned tools are Rojo 7.6.1, Wally 0.3.2 and Selene 0.28.0. A matching Rokit pin supports machines where Rokit supplies the Rojo executable. With npm available, `npm run build`, `npm run serve`, `npm run lint` and `npm run sourcemap` wrap the CLI commands. VS Code tasks cover package installation, serving, building and linting.

## Runtime layout

| Source | Studio destination | Responsibility |
| --- | --- | --- |
| [Server entry point](src/server/init.server.luau) | `ServerScriptService.Server` | Register managers in startup order. Progression, saves and grants belong here. |
| [Client entry point](src/client/init.client.luau) | `StarterPlayer.StarterPlayerScripts.Client` | Register controllers for local input, interface and presentation. |
| [Shared modules](src/shared) | `ReplicatedStorage.Shared` | Lifecycle, public contracts and the vendored NetRay transport by Asta. |
| [First-load source](src/replicatedFirst) | `ReplicatedFirst` | Reserved for early loading presentation. The starter uses Roblox's loading screen. |
| [Wally packages](wally.toml) | `ReplicatedStorage.Packages` | React and ReactRoblox 17.2.1 with locked transitive dependencies. |

Add a manager or controller to its entry point in dependency order, before the final readiness component. The shared bootstrap runs every `Init(context)` before the first `Start()`. The server publishes readiness as replicated state, so a late-joining client can read it immediately. Put new public message definitions under `src/shared/Net` and validate player requests on the server.

## Studio and collaboration tools

- The [snapshot plugin and local receiver](service/README.md) export the authored hierarchy for inspection. The receiver test runs with `go -C service test ./...`.
- [Agent Bridge](tools/agent_bridge/README.md) coordinates file and Studio reservations when people or agents share a checkout. Its local test suite runs with `python -m unittest discover -s tools/agent_bridge -p test_bridge.py`.
- The Windows [Studio MCP configuration](.mcp.json) uses the adapter shipped with Studio. The [agent instructions](AGENTS.md) describe how to resolve questions about the reference game.

Git tracks the design notes, evidence images, source, tool configuration and Wally lockfile. The four original recording files stay local in the repository root. Wally and Rojo regenerate their package and place outputs.
