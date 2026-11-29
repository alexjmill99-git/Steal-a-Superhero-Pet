# Steal a Superhero Pet

<p align="center">
  <img src="docs/media/key-art-guardian-battle.jpg" alt="Key art: a blocky Roblox hero and a crystal-horned creature companion fight a red guardian while a griffin swoops overhead" width="100%"><br>
  <sub>Storefront key art, generated from in-game Studio references. In-game captures follow below.</sub>
</p>

**A Roblox collection-and-combat game, built by one developer directing a team of AI agents.**

Train your hero's Power and fight through World 1's zones and guardians. Steal sealed packs from the bosses, then carry them home past the exits while they're still at risk. Open them to collect superpowered creatures that fight at your side and earn cash in your pen.

This repository is a showcase rather than a buildable checkout. It holds the game's Luau source and the tooling that generated its creatures, effects and world art. It also holds the design documents the agents worked from and **AgentBridge**, the coordination layer that let up to 19 Claude, Codex and GPT agents work on one live Roblox place at once. Some heavy binaries and capture evidence are left out; [the omissions are listed below](#what-is-not-in-this-repository).

| | |
| --- | --- |
| **Game code** | ~95,000 lines of Luau in 249 modules (server, client, shared) |
| **Tooling** | ~43,000 lines of Python plus JS and Luau. Drives Blender, Unreal Niagara, the Tripo Studio MCP, Roblox Open Cloud and Roblox Studio |
| **Design docs** | 118 Markdown documents (~20,000 lines): systems, phases, pipelines and reference analysis |
| **Agents** | 227 agent sessions in 42 hours (Claude 100 · Codex 89 · GPT 38), all through one coordination queue |
| **Live place** | 37 agent-made saves to the main cloud place (versions 164 → 233), each verified before saving |
| **Creatures** | 11 pets taken from card art to rigged, animated and integrated in one autonomous batch day |

---

## The game

<table>
  <tr>
    <td width="50%"><img src="docs/media/game-starters.jpg" alt="The three starters, Prismhorn, Springback and Echowing, beside a player avatar"></td>
    <td width="50%"><img src="docs/media/game-choose-starter.jpg" alt="Choose a starter panel listing Springback Pangolin, Echowing Bat and Prismhorn Ram"></td>
  </tr>
  <tr>
    <td><b>Starters at true scale.</b> Each creature is sized by its species, so a large animal is several times the player's height.</td>
    <td><b>First choice.</b> Three starters, each with its own superpower kit and a preview of its moves.</td>
  </tr>
  <tr>
    <td><img src="docs/media/game-echowing.jpg" alt="Echowing, a studded blue bat creature with teal wings, in Studio"></td>
    <td><img src="docs/media/game-pet-ability.jpg" alt="Haildrum's travelling fault ridges erupting across an arena during Play"></td>
  </tr>
  <tr>
    <td><b>Studded creature finish.</b> Square stud relief is baked into each pet's UV maps by body region, with smooth trim.</td>
    <td><b>Pet abilities in combat.</b> Pets cast their own kits. Each cast pairs temporary 3D geometry with baked Niagara effects.</td>
  </tr>
</table>

<img src="docs/media/game-ability-casts.jpg" alt="Three ability casts in Play: Echowing's ultimate ring, Seventh Interval and a two-ring heavy impact" width="100%">

<img src="docs/media/game-auras.jpg" alt="Four aura cosmetics on the player avatar: Cinder, Prism, Volt and Genesis Orbit" width="100%">

<table>
  <tr>
    <td width="70%"><img src="docs/media/key-art-pack-reveal.jpg" alt="Store art: three foil creature cards burst out of a sealed hero pack while a blocky avatar cheers"></td>
    <td width="30%"><img src="docs/media/icon-prismhorn.jpg" alt="Game icon: Prismhorn, a studded violet ram with crystal horns"></td>
  </tr>
  <tr>
    <td colspan="2"><b>Store art.</b> The pack-reveal thumbnail and the Prismhorn game icon, generated with an image model from in-game Studio references. The prompts are in <a href="storefront/image-prompts.md">storefront/image-prompts.md</a>.</td>
  </tr>
</table>

**The loop.** Train Power at your plot. Fight mobs, then a zone guardian, to win a sealed pack. Carry it home or risk it deeper in the world. Open packs to collect species, and equip one primary and up to four supports. Pets level up and evolve, unlocking up to five moves (MB1, E, F, R and a fifth slot), and earn in the pen while you're away. Death costs only your unbanked cargo.

---

## How it is built

```mermaid
flowchart LR
    subgraph Knowledge["Knowledge the agents share"]
        D["Design docs and<br/>reference analysis"]
        R["AGENTS.md rules"]
        S["7 project skills<br/>pet-forge, game-vfx,<br/>world-build and more"]
    end
    subgraph Agents["Agent sessions"]
        C["Claude Code<br/>Opus coordinators,<br/>Sonnet workers"]
        X["Codex CLI"]
        G["GPT sessions"]
    end
    subgraph Pipelines["Asset pipelines"]
        T["Tripo Studio MCP<br/>mesh · texture · rig"]
        B["Blender 5.2 headless<br/>QA · studs · rig convert · world art"]
        N["Unreal Niagara<br/>VFX baked to flipbooks"]
        O["Roblox Open Cloud<br/>uploads with receipts"]
    end
    AB["AgentBridge<br/>claims · private Studio copies<br/>· verified cloud turns"]
    P["Private Studio duplicates<br/>one per agent"]
    M[("Main cloud place")]

    Knowledge --> Agents
    Agents --> Pipelines
    Agents <--> AB
    AB --> P
    AB -->|"scoped, verified save"| M
    O --> M
```

### Runtime architecture

The game is a standard Rojo project. Its source lives in `src/` and syncs into the Roblox data model. One shared bootstrap drives both sides. It runs every module's `Init(context)` before any `Start()`. The server publishes readiness as replicated state, so a late-joining client can read it straight away.

```mermaid
flowchart TB
    subgraph Server["ServerScriptService.Server · authoritative"]
        direction LR
        BC[BaseColorManager] --> FR[FeedbackReceipts] --> PR[PetRoleManager] --> PC[PetCombatManager] --> CM[CommerceManager] --> RM[RuntimeManager]
        ES["EnemyService<br/>EnemyWarnings"]
        AM["AbilityMechanics<br/>footprints · combos · tempo"]
    end
    subgraph Shared["ReplicatedStorage.Shared"]
        direction LR
        BS["Bootstrap<br/>Init then Start"]
        NC["Net contracts"]
        PT["Pets: catalogs, BodyPlanCore,<br/>15 BodyPlanKinds, ability kits"]
        VX["Vfx: MeshKit,<br/>AbilityLibrary"]
    end
    subgraph Client["StarterPlayerScripts.Client · presentation"]
        direction LR
        HC["HudController<br/>React UI"]
        PCtl["PetController<br/>BodyPlanPose"]
        CD["CastDirector<br/>VfxPlayer · flipbooks"]
        EN["EnemyAnimator<br/>EnemyCastFx · plates"]
    end
    Shared --> Server
    Shared --> Client
    Server <-->|"remotes defined in Net contracts"| Client
```

- **The server owns the rules.** Damage, rewards, pens, cargo and purchases resolve on the server, and every player request is validated there. The client draws the result.
- **One cast clock.** Abilities resolve on the server's cast clock and footprint. The client's `CastDirector` schedules each cast's temporary geometry and its baked Niagara flipbooks against that clock, so what you see lands when the damage does. Attached effects look up the caster's hand or pet socket every frame. Reduced Effects keeps the readable core.
- **Body plans are data and code.** Each creature has a generated motion profile (`BodyPlanProfiles`). It also uses one of 15 motion kinds, such as hopper, arachnid, ray, serpent or cephalopod. Each kind lives in its own module under `src/shared/Pets/BodyPlanKinds/`, owned by the agent who wrote it, so parallel workers never merge motion code.
- **World-space UI has a finite range.** Every billboard and surface label is sized in studs with a fixed maximum viewing distance, and none grows as the camera backs away.
- **Shared card renderer.** One renderer draws every pet portrait as a rounded trading card (4:5 in menus, 2:3 for reveals), with foil and a separate ability layer.
- **The HUD and menus** are built with React for Roblox (`jsdotlua/react` 17.2.1 via Wally).

### Toolchain

| Layer | Tools | Role in this project |
| --- | --- | --- |
| Code | Luau, [Rojo](https://rojo.space) 7.6, Wally, Selene | Source-controlled game code and packages synced into Studio |
| Studio automation | Roblox Studio MCP behind an AgentBridge proxy | Agents edit, Play-test, capture and inspect Studio. The proxy checks each command's target |
| Creatures | [Tripo](https://www.tripo3d.ai) Studio MCP | Four-view kit to quad mesh, PBR texture, auto-rig and FBX export |
| 3D processing | Blender 5.2, headless Python | Clay renders, silhouette IoU, limb counts, stud maps, rig conversion, deformation checks and world asset families |
| Concept sheets | Codex CLI (`codex exec`) | Generates the four-view turnaround sheets in a loop with an automatic view checker |
| Effects | Unreal Engine Niagara, Python-authored | Pet, enemy and feedback effects baked to flipbook sheets and played back in Roblox |
| Assets | Roblox Open Cloud | Uploads meshes, textures and animations, and writes a receipt for each |
| Reference | ffmpeg via `tools/reference_frames/refshot.py` | Timestamped stills, crops and contact sheets from gameplay recordings |
| Coordination | AgentBridge (Python, SQLite, MCP and a Tk dashboard) | File claims, Studio turns, private duplicates and verified cloud integration |
| Capacity | `tools/studio_capacity.py` | Allows a Studio launch only when windows, free RAM and CPU allow it |

---

## The creature pipeline: from card art to Play

Every pet goes through the same gated pipeline. Agents run it end to end. The Tripo Studio MCP generates the geometry, and headless Blender checks it before any further credits are spent.

<img src="docs/media/pipeline-stormnet.jpg" alt="Stormnet the spider, step by step: card art, four-view kit, Tripo clay mesh, silhouette IoU overlay, textured studded model, rigged in Play beside the avatar" width="100%">

1. **Species card.** The design atlas defines each creature's power, anatomy and exact limb counts.
2. **Four-view kit sheet.** `generate_sheets.py` runs `codex exec` headless, repacks the views to one scale and baseline, and runs `check_views.py`. It retries with measured fixes and keeps the best of four. Then every view is checked by hand for legs, feet, wings, tails and radial parts against the card. A sheet that staggers a pair of legs into two pairs is rejected.
3. **Mesh, through the Tripo MCP.** `tripo_multiview_to_model` with `smart_mesh`, model `Nexus-v2.0` (P2), `quad: true`, `face_limit: 5000` and no texture. Tripo's profile slots are swapped relative to the kit files, so the slot mapping and file hashes are logged before every paid call.
4. **Silhouette QA in Blender.** `silhouette_qa.py` renders clay views and scores IoU against the kit. A back view below 0.85, or a face at the rump, rejects the mesh. Limbs are recounted in top and underside renders and in a foot slice below 6% of the height.
5. **Texture and studs.** `tripo_texture_model` produces a 2K texture with the lighting removed. `bake_studs.py` then adds regional square studs to the colour, normal and roughness maps.
6. **Rig.** `tripo_rig_model` auto-rigs the model. `convert_rig.py` maps Tripo's bones onto a game body-plan template and checks sides, mirroring and rest error. `deform_check.py` then measures stretch at extreme poses.
7. **Animate.** A settings file runs through `make_profiles.py` to produce the creature's idle, gait, turns, recovery and a separate performance for every cast.
8. **Play gate.** In a private Studio copy, `play_record.luau` and `play_probe.luau` sample bone angles, follower distance and world UI. `play_gate.py` then returns PASS or FAIL.
9. **Ship.** `upload_batch.js` uploads through Open Cloud, and `cloud_plan.py` writes a scoped AgentBridge cloud turn that installs the rig in the main place.

`gate.py` records a PASS, DEVIATION or FAIL for every stage. `status.py` keeps a shared ledger, so workers don't have to message the coordinator. Each pet has a standing budget of 130 Tripo credits: 100 for the mesh, 10 for the texture and 20 for the rig.

<table>
  <tr>
    <td width="55%"><img src="docs/media/rig-echowing.jpg" alt="Echowing in Tripo: clay turnaround, part segmentation, auto-rig bones, and the converted game skeleton with skin regions"></td>
    <td width="45%"><img src="docs/media/rig-poses-inkwake.jpg" alt="Inkwake the octopus in a grid of rig test poses"></td>
  </tr>
  <tr>
    <td><b>From Tripo rig to game skeleton.</b> Tripo's clay mesh, part segmentation and auto-rig, then the converted body-plan skeleton with its skin regions.</td>
    <td><b>Rig pose tests.</b> Inkwake's eight-arm rig posed in Blender to check how the skin deforms.</td>
  </tr>
</table>

**When Tripo gets the anatomy wrong.** Silhouette scores can't count limbs, so a mesh with an extra, missing or merged limb fails the limb gate. Agents then rebuild the faulty parts in Blender rather than paying for another generation, and the rebuilt mesh goes back through every gate. Inkwake's v2 body was built this way: 14,584 triangles, all eight arms counted from both the top and the underside, and no extra Tripo credits.

<img src="docs/media/blender-rebuild-inkwake.jpg" alt="Inkwake v2, rebuilt in Blender: nine clay views above nine colour views" width="100%">
<img src="docs/media/qa-silhouette-iou.jpg" alt="Silhouette IoU overlays for front, left, back and right views; red and blue show where mesh and kit disagree" width="100%">

### Batch results, 29 November 2026

Thirteen pets went through the autonomous batch, with a coordinator dispatching Sonnet workers, one per body-plan family. Eleven passed every gate and are live in the main cloud place. The other two are being remodelled in Blender. The batch spent **1,790 Tripo credits**, about 138 per pet, including approved second meshes.

<img src="docs/media/batch-roster.jpg" alt="Eight pets from the batch in Play beside the avatar: Fogglass, Haildrum, Glassbolt, Stormnet, Deepcall, Moonphase, Lodestar and Breakwater" width="100%">

---

## AgentBridge: many agents, one Roblox place

A Roblox place is a single shared document. A cloud save captures the entire Edit session, so one agent's save can publish another agent's half-finished work. Studio windows and RAM run out quickly, and two agents writing the same file will overwrite each other. [AgentBridge](tools/agent_bridge) solves these problems for Claude Code and Codex. It exposes the same tools through MCP, a CLI and a desktop dashboard, all backed by one SQLite ledger in the checkout.

- **File claims.** Claims are cooperative leases served first in, first out. They last five minutes and can be renewed, and a directory claim covers everything under it. An agent edits only once its claim is held.
- **Private duplicates.** `open_private_test` builds each agent its own snapshot place from the Rojo project graph, including files not yet committed. The agent Play-tests in a separate Studio window. Live sync is confined to that private copy.
- **Verified cloud turns.** `request_cloud_turn` names each target with its baseline, desired value and behaviour checks. The bridge runs those checks in the private copy before the request joins the queue. On the agent's turn, `integrate_cloud_change` re-reads the live place. If a target no longer matches its baseline, the turn is released before anything is applied. Otherwise the bridge applies only the scoped change, reads it back, runs the checks, saves with the request ID in the version note and releases the turn.
- **Recovery without replays.** An interrupted save is recorded as uncertain. It is reconciled against Studio's version history and never saved a second time.
- **Capacity gate.** Before any launch, `studio_capacity.py` counts Studio windows against a cap of 10 and requires 10 GB of free RAM and CPU below 90%. It closes leftover duplicates from agents that have finished.

```mermaid
sequenceDiagram
    autonumber
    participant W as Worker agent
    participant AB as AgentBridge
    participant PS as Private Studio copy
    participant MP as Main cloud place
    W->>AB: begin_task(files) → claims held
    W->>AB: open_private_test()
    AB->>PS: build snapshot from the Rojo graph and launch
    W->>PS: edit, Play-test, record
    W->>AB: request_cloud_turn(targets: baseline → desired, checks)
    AB->>PS: run edit and Play checks privately
    AB-->>W: queued (FIFO)
    W->>AB: wait_for_turn → held
    W->>AB: integrate_cloud_change
    AB->>MP: re-read baselines, release turn on any conflict
    AB->>MP: apply scoped change, read back, verify
    AB->>MP: save with the request ID in the version note
    AB-->>W: receipt (version), turn released
    W->>AB: close_private_test, finish_task
```

### Measured over 42 hours (28–29 November 2026)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/agentbridge-activity-dark.png">
  <img src="docs/media/agentbridge-activity-light.png" alt="Two charts on one timeline. Top: distinct agents active per 15 minutes, peaking at 19. Bottom: cumulative verified main-place saves, rising to 37.">
</picture>

| Measure | Result |
| --- | --- |
| Agent sessions | **227** (Claude 100 · Codex 89 · GPT 38). Up to **19** active in the same 15 minutes, median 4 while work was running |
| Workflow tasks | 181 registered, 66 of them changes to the live game. 162 finished |
| File claims | 432 requests covering 559 distinct paths, with up to 16 claims held at once |
| Collisions avoided | 72% of file claims were granted at once. **107 waited behind another agent's claim** (median wait 8 s), so these overlapping edits ran one after another instead of overwriting each other |
| Shared Studio turns | 159 requests. Median wait 5.9 s, 95th percentile about 13 min |
| Private Studio copies | 71 opened, 67 closed by their own agents (4 still open when measured) |
| Cloud integrations | 48 requests produced **37 verified saves** (place versions 164 → 233). The integration queue's median wait was 0 s (95th percentile 156 s). Median time from integration start to verified save was 63 s |
| Conflicts and halts | 1 stopped at preflight. 6 halted before the save stage and were reconciled from the ledger. No save was replayed |
| Self-healing | 145 expired leases released automatically. 30 stale queue entries cancelled and 25 claims released from idle agents, with no manual unlocking |
| Messaging overhead | 2,466 ledger events, of which **113 were messages written by agents**. Coordination ran through claims, gates and a status ledger instead of chat |

Source: AgentBridge's SQLite ledger and its `bridge_report` tool. The window runs from the first registered agent to the time of writing.

---

## How the agents are organised

- **Shared rules.** [`AGENTS.md`](AGENTS.md) holds the rules every Claude and GPT session follows: Studio capacity, private testing, cloud-turn integration, cleanup, pet construction, VFX and world UI. [`CLAUDE.md`](CLAUDE.md) imports it.
- **Skills.** Seven project skills package repeatable workflows: `pet-forge`, `game-vfx`, `pet-ability-build`, `gameplay-build`, `interface-build`, `world-build` and `reference-parity`. They are mirrored for Claude Code (`.claude/skills`) and Codex (`.agents/skills`).
- **Orchestration costs.** A canary pet runs the whole pipeline before the batch fans out. Sonnet workers each take one body-plan family in sequence, under an Opus coordinator. Workers record verdicts with `gate.py` and status with `status.py`. They message the coordinator only on a FAIL, an owner decision or a change to a shared file.
- **Reference-driven design.** Mechanics and pacing are benchmarked against timestamped analysis of recorded footage from a reference game in the same genre. The creatures, meshes, effects, world and code are original. Any behaviour not confirmed in the footage stays marked as open, and a direct decision by the owner overrides the reference.
- **Owner gates.** The owner approves art direction and every publish. An autonomous batch may integrate pets that pass every automated gate, but only with a recorded rollback for each one.

---

## Repository map

```
src/
  server/        authoritative managers: pets, combat, enemies, commerce, ability mechanics
  client/        controllers (pets, casts, enemies, HUD), React UI, feedback effects
  shared/        bootstrap, Net contracts, pet catalogs and body plans, VFX libraries
tools/
  agent_bridge/  AgentBridge (git submodule): coordination queue, MCP server, desktop
  pet_forge/     creature pipeline: kit checks, Tripo inspection, silhouette QA, studs, rig binding
  pet_forge/batch/  autonomous batch runner: sheets, gates, status ledger, Play gate, uploads
  niagara/       Unreal Niagara authoring and bake scripts for ability, enemy and feedback VFX
  avatar_cast/   player cast animations authored in Blender
  world_*.py, blender_*_assets.py   procedural world layout and Blender asset families
  reference_frames/  footage stills, crops and contact sheets
  studio_capacity.py  Studio window, RAM and CPU gate
world/           world previews, rig models (.rbxmx), asset catalogs and upload receipts
reference-analysis/  design docs, production runbooks, phase plans, pet atlas, parity notes
service/         Go receiver and Studio plugin for data-model snapshots
.agents/, .claude/  project skills for Codex and Claude Code
docs/            README media and the original developer notes
```

## What is not in this repository

This is a showcase, so some material stays local. Some design-doc links point at these files and won't resolve on GitHub.

- **Gameplay recordings** (about 9.6 GB of reference and pet footage), plus most capture evidence: Studio screenshots, Play recordings, comparison sheets and HTML review galleries. A few early reference frames remain from the first commit.
- **Generated binaries**: Roblox place files, the generated world model, FBX, GLB and Blend meshes, textures and flipbook sheets, the Unreal project content (~256 MB of Niagara assets) and the Wally packages.
- **Promotional art sources**, apart from the images in `docs/media`.
- **Credentials.** Open Cloud keys are read from the environment or a gitignored `.env.local` and are never committed. The bridge's local auth token stays in `.tmp/`.

The original developer guide, with build commands, Rojo projects and the Blender geometry budgets, is in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Credits

Built with [Claude Code](https://claude.com/claude-code), OpenAI Codex, Roblox Studio, Rojo, Blender, Unreal Engine, Tripo and Roblox Open Cloud. The UI uses React for Roblox by jsdotlua. The repository also vendors the NetRay networking library by Asta.

Shared for viewing as a portfolio piece. No open-source license is granted.
