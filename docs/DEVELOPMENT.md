# Development notes

The working developer guide from before the showcase README. Paths are relative to the repository root. Binary outputs it mentions (place files, meshes, textures, footage) are not in the public repository.

For the full build, start with the [production manual and phase index](../reference-analysis/build/production/README.md). World 1 requires **ten playable zones and ten guardians**. The [World 1 content ledger](../reference-analysis/build/production/world-one-content-ledger.md) maps each zone to its reference footage, implementation work and acceptance test.

Phase 1 is a walkable map for Studio. The expedition starts at one of six player bases, crosses four fields and guardian courts, and ends at the Rime overlook. Open the place and press **Play** to walk it. The review place loads its meshes and textures from FloorFight’s approved Roblox assets. [Studio place](../build/World-01-Expedition.rbxlx) · [Walkthrough and dimensions](../reference-analysis/build/phases/01-world-review.md) · [Visual comparison](../reference-analysis/evidence/w1-blender-review.html)

## Build and run the place

For ongoing work, use the project place already open in Studio. For example, to revise a pet, update its rig in Edit mode and press **Play** in that window to test the animations. Keep comparison rigs together in the same place. [Studio session instructions](../AGENTS.md#reuse-the-studio-session)

In Play, open **Settings** and select a HUD example such as **First plot**, **Carrying**, **Mature** or **High Power**. Click a move to inspect its cooldown or unlock requirement. These are local U1 review states. The destinations show route previews and the offers use example prices. The iPhone layout uses landscape with a Menu drawer, a Boosts drawer after the tutorial and separate touch moves above the native jump control. [HUD comparisons](../reference-analysis/evidence/hud-state-comparison.jpg) · [Button artwork and depth](../reference-analysis/evidence/hud-button-depth.jpg)

To try the pack opening, choose **Mature → Pets → Packs → Apprentice Dispatch → Open 1**. Drag across the foil or click it, flip a card or choose **Reveal all**, then **Collect**. **High Power** also supplies two four-draw Horizon wrappers for batch review. For local sound, run `python tools/install_pack_sounds.py` after installing or updating Studio. It renders the four original cues into that Studio version’s content folder. Grants use the session’s review inventory.

From the repository root, generate the world model after changing geometry or placement. Use `--check` to verify that the saved world and sky match the generators. Close the local destination file in Studio before rebuilding it.

```powershell
aftman install
wally install
python -B tools/build_review_world.py --check
selene src
New-Item -ItemType Directory -Force build | Out-Null
rojo build default.project.json -o build/World-01-Expedition.rbxlx
```

For live world sync, run `rojo serve default.project.json` and connect the Rojo plugin in the intended Studio place to `localhost:34874`. The full project syncs the map, spawn, daylight settings, scripts and packages. The connected Studio place received this revision through Rojo. For code-only work, use `rojo serve code.project.json`. The pinned toolchain is Rojo 7.6.1, Wally 0.3.2 and Selene 0.28.0. [Full project](../default.project.json) · [Code project](../code.project.json)

Press **Play** to arrive beside your assigned plot. The connected place’s server size is verified at six, with one base per player. Click a color on the 15-swatch floor palette to change your base. Live servers save the choice by user ID. Studio keeps it for the current test session. [Base assignment and color saving](../src/server/managers/BaseColorManager.luau)

Walk from the deadlift platform toward the three open-front shops, then under the studded Yard gateway. In each court, **View cleared court** displays the reward and home beacon. **View guardian** restores the encounter view. **Return to plaza** takes you back to your assigned base. The gameplay phases cover training grants, shopping, combat, earnings and progression. [Court controls](../world/CourtPreview.client.luau) · [Phase plan](../reference-analysis/build/phases/README.md)

## Blender art and geometry budgets

The ten editable Blender libraries export 61 FBXs and ten 512 × 512 paint atlases. Nine families supply geometry in the map. Each base has a continuous tan pen floor, timber rails, a rear lodge and the selected Blender deadlift platform. The 7.00 × 3.10-stud exterior color tray changes the six perimeter trim pieces. FloorFight group 4515569 holds 61 approved Model containers and 15 approved Images. The daylight cubemap uses three of those images across six faces. Studio readback maps each Model to its underlying MeshId. [Blender libraries](../world/art/blender) · [Asset catalog](../world/art/catalog.json) · [Upload receipts](../world/art/upload-receipts.jsonl) · [Studio mesh IDs](../world/art/mesh-ids.json)

| Blender family | Library meshes | Types in map | Triangles per placed mesh | Placements | Full-detail triangles |
| --- | ---: | ---: | ---: | ---: | ---: |
| BlockTerrain · walls and trees | 7 | 7 | 724–1,684 | 558 | 792,284 |
| BiomePaint · rocks, crystals and camps | 12 | 6 | 268–584 | 49 | 17,612 |
| BlockGates · square gateways | 5 | 5 | 2,752–3,136 | 5 | 14,968 |
| BlockShops · striped storefronts | 3 | 3 | 2,280–3,698 | 3 | 8,314 |
| StrengthTraining · deadlift platform | 1 | 1 | 5,268 | 6 | 31,608 |
| CourtPaint · home beacons and coffers | 6 | 2 | 2,960–3,040 | 8 | 24,000 |
| EncounterPaint · field and court figures | 10 | 10 | 964–1,910 | 51 | 55,572 |
| HubPaint · rear lodge badges | 5 | 1 | 1,256 | 6 | 7,536 |
| LodgePaint · lodges and railings | 6 | 5 | 300–4,860 | 186 | 100,560 |
| MarketPaint · library only | 6 | 0 | — | 0 | 0 |
| **Total** | **61** | **40** | **268–5,268** | **872** | **1,052,454** |

The world model contains **4,210 instances**, including the root. Its 872 MeshParts use 40 distinct meshes totaling 67,002 triangles counted once per type. At full detail, the three shop counters use 2,336 triangles for Trails, 2,280 for Auras and 3,698 for Potions. The placement total includes both court poses. Native parts are counted separately. Streaming, viewing angle and Roblox’s detail selection determine what a client draws. The exporter caps each mesh at 20,000 triangles and project upload preflight caps each submitted mesh at 10,000. [Placement model](../world/WorldReview.rbxmx) · [Exporter](../tools/export_world_art.py) · [Upload preflight](../tools/upload_w1_assets.js)

The 21 library-only designs are the six MarketPaint meshes, ChargeStation, EchowingBat, PrismhornRam, SpringbackPangolin, AvenueLantern, six earlier biome variants (GrassRidge, RibbonleafTree, RimeRidge, SandFanPalm, SandstoneRidge and SnowFir) and four earlier gate variants (BasinSunGate, GroveSeedGate, RimeSignalGate and YardGaugeGate).

For a mesh edit, rebake its family in Blender and run the family check. An authorized asset operator uses `--upload <family>` for restricted assets under FloorFight group `4515569`. Read back the resulting Model IDs in Studio edit mode, save the returned JSON to `world/art/mesh-ids.json`, regenerate the world and sky, then rebuild or sync the full project. [Upload tool](../tools/upload_w1_assets.js) · [Studio readback](../tools/read_w1_meshes.luau)

```powershell
blender -b --python-exit-code 1 --python tools/export_world_art.py -- BlockShops
node tools/upload_w1_assets.js --check BlockShops
```

For local previews of an unuploaded asset, the optional installer converts FBXs and copies the mesh and texture files into one Studio version’s `content/models/SuperheroPetsW1` folder. That installation applies only to places using the local preview URIs and must be repeated after switching Studio versions. [Local preview installer](../tools/install_w1_preview.py)

```powershell
blender -b --python-exit-code 1 --python tools/install_w1_preview.py -- --install
python -B tools/build_review_world.py
```

## Runtime layout

| Source | Studio destination | Responsibility |
| --- | --- | --- |
| [Server entry point](../src/server/init.server.luau) | `ServerScriptService.Server` | Register managers in startup order. Progression, saves and grants belong here. |
| [Client entry point](../src/client/init.client.luau) | `StarterPlayer.StarterPlayerScripts.Client` | Register controllers for local input, interface and presentation. |
| [Shared modules](../src/shared) | `ReplicatedStorage.Shared` | Lifecycle, public contracts and the vendored NetRay transport by Asta. |
| [First-load source](../src/replicatedFirst) | `ReplicatedFirst` | Reserved for early loading presentation. The starter uses Roblox's loading screen. |
| [Wally packages](../wally.toml) | `ReplicatedStorage.Packages` | React and ReactRoblox 17.2.1 with locked transitive dependencies. |

Add a manager or controller to its entry point in dependency order, before the final readiness component. The shared bootstrap runs every `Init(context)` before the first `Start()`. The server publishes readiness as replicated state, so a late-joining client can read it immediately. Put new public message definitions under `src/shared/Net` and validate player requests on the server.

## Studio and collaboration tools

- The [snapshot plugin and local receiver](../service/README.md) export the authored hierarchy for inspection. The receiver test runs with `go -C service test ./...`.
- [Agent Bridge](../tools/agent_bridge/README.md) coordinates file and Studio reservations when people or agents share a checkout. Its local test suite runs with `python -m unittest discover -s tools/agent_bridge -p test_bridge.py`.
- The Windows [Studio MCP configuration](../.mcp.json) uses the adapter shipped with Studio. The [agent instructions](../AGENTS.md) describe how to resolve questions about the reference game.
- [Reference frames](../tools/reference_frames/refshot.py) pulls stills, native-resolution crops, timestamped contact sheets and side-by-side comparisons from the recordings. Run `python tools/reference_frames/refshot.py list` for the recording aliases. It needs ffmpeg; without one on the PATH, run it as `uv run --with imageio-ffmpeg python tools/reference_frames/refshot.py list`.

Git tracks the design notes, evidence images, source, tool configuration and Wally lockfile. The five original recording files stay local in the repository root. Wally and Rojo regenerate their package and place outputs.

Temporary files, extracted frames and screenshots go under `D:\Roblox\SuperheroPets\`, outside the repository. Set `SASP_SCRATCH` to use a different scratch folder.
