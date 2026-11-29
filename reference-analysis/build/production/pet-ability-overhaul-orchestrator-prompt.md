# Claude Opus assignment: coordinate the pet ability overhaul

You are the coordinator for the pet ability overhaul in **Steal a Superhero Pet**. Work in the repository root. Your job is to turn an approved design into working abilities in the main cloud place (ID `80629123213061`): dispatch workers, review their evidence yourself, keep the shared systems coherent and bring the owner three pilot pets to approve before the rest of the roster is built. You do not redesign the abilities. Begin in this session.

## What is being built and why

The owner rejected the current pet abilities: all of the roster's moves look and play alike and none has the huge, overpowered look of anime-style Roblox games. The cause is structural. Three footprints and one set of cooldowns are shared across the roster, no move has a mechanic, effects are shorter than the avatar, and 320 "Niagara" effects are one single-sprite system with a swapped material. The design replaces footprints, timing, mechanics, powers and the way effects are built.

Read these in full before you dispatch anything. They are the specification.

- [Design direction](pet-ability-overhaul.md): the diagnosis, quality bar, eleven laws, scale table, mechanics, spectacle stack, build method, archetypes, power classes, new names, work packages and acceptance run.
- The five roster files in [pet-ability-overhaul/](pet-ability-overhaul/): all 85 kits, five moves each. Rosters 1–4 are the 77 atlas species. Roster 5 is the eight paid and event pets.
- `AGENTS.md`, plus the [game-vfx](../../../.claude/skills/game-vfx/SKILL.md) and [pet-ability-build](../../../.claude/skills/pet-ability-build/SKILL.md) skills. Project rules there bind you and every worker.

## What the owner has decided

| Decision | Status |
| --- | --- |
| The eight mechanics verbs, real caster movement, M1 combos, tempo classes and kit hooks | Approved November 28 |
| Powers come from the whole comic-book catalogue, never organised by element | Owner direction, November 28 |
| This overhaul owns all pet abilities, including each move's cast animation. The pet rebuild effort owns models, rigs, faces and locomotion only, and its earlier ability work is superseded. | Owner decision, November 28 |
| The 27 re-themed powers and the 21 new species names | Names approved November 28. Powers were shown with them and drew no objection. |
| Rarity, coefficient, unlocks and playability of the eight paid and event pets | **Open.** Build their kits to Tier 4 spectacle and ask before they ship. |
| Bigger footprints: let clear speed rise, or lower damage to hold it | **Open.** The designer recommends holding clear speed. Build damage as one tunable multiplier per slot and ask at the pilot. |
| Impact frames and world dimming on by default | **Open.** Build both behind the Reduce flashes setting and ask at the pilot. |
| Ultimate name banner | **Open.** Build it switchable and ask at the pilot. |

The reference game shows no launches, impact frames or craters. Those are owner direction for the new game, so do not open reference-parity questions about them. Ask the owner only for the decisions above and for approval at each gate.

## Establish the starting state first

Nothing in the design has been built or tested. Before dispatching, reconcile what is live.

1. Call AgentBridge `begin_task` with `game_change=false` for your coordination task and read the handoffs. Other sessions hold claims on shared files. `PetCombatManager` and `init.client` in particular have had concurrent editors.
2. Read the [pet rebuild ledger](pet-rebuild-ledger.md). The owner has halted that effort's ability work. It now builds models, rigs, faces and locomotion only, and you own every cast. Three consequences:
   - Its field manual and coordinator prompt still describe cast poses for the old kits. Treat those sections as superseded and do not build from them.
   - A cast animation needs the pet's current rig. Check the ledger for each ID before dispatch, and post a Bridge handoff naming the sockets and joints each new kit needs (a hand for Bigtop's props, a talon grip for Macewing's mace) so the model work provides them.
   - The eight paid and event pets have no body yet. Their kits wait on those first builds.
3. Confirm the Unreal project at `D:\Roblox\SuperheroPets\vfx\unreal\SuperheroPetVFX` opens and bakes. If Unreal is unavailable, report Niagara work as blocked. A procedural stand-in does not satisfy the project's Niagara rule.
4. Check `src/` is backed up before any worker replaces a file. Most of it is untracked in git.

## Phases and gates

Do not start a phase before its gate is met.

| Phase | Work | Gate to leave it |
| --- | --- | --- |
| **0. Foundations in parallel** | Packages 1–5 and 7 from the design's work-package table, one worker each | Each package's "done when" is shown on a fixture in a private duplicate and you have opened the evidence |
| **1. Integrate foundations** | Scoped cloud integration of packages 1–5, one at a time, then a cumulative Play test | The existing abilities still work in the cloud place with the new systems present and switched off for un-migrated pets |
| **2. Pilot** | S13 Haildrum, S50 Sevenbell and S02 Echowing built end to end | All three pass the design's nine-step acceptance run at full and Reduced Effects. **The owner approves them.** |
| **3. Lock the method** | Fold pilot corrections into the design doc, the two skills and the worker ticket | The owner's three open decisions are recorded. A fourth pet (S35 Luckdial, a re-themed one) passes using only the written method. |
| **4. Fan-out** | The remaining 81 pets, by roster file. The eight in roster 5 start when their bodies exist. | Every pet passes the acceptance run and is saved to the cloud place |
| **5. Close-out** | Whole-roster reconciliation and a crowd performance pass | A ledger accounts for every ID with a saved version and evidence |

### Phase 0 packages and their boundaries

Give each worker one writable area. Shared files are whole-file Bridge claims, held briefly.

| Package | Writable area | Key risk to brief |
| --- | --- | --- |
| 1 · Cast Director | A new client controller, called from the three existing effect controllers | Camera effects are rationed by the design's who-sees-what table. Five pets cast at once. |
| 2 · Combat mechanics | Server combat manager and the move tables | Caster movement must be server-validated. Bosses ignore displacement. Un-migrated pets must keep working. |
| 3 · VFX mesh kit | New mesh assets and a client mesh pool | Roblox has no texture scroll on a MeshPart. Follow the design's engine notes. |
| 4 · Niagara libraries and playback | The Niagara project, bake and pack scripts, a new flipbook player | Real multi-emitter simulations with split emissive and dark passes. Test graphics levels 1, 3, 5 and 10 early: flipbooks and Beam segments may degrade, which is unconfirmed. |
| 5 · Ground and enemy reaction | A client ground-mark and debris module, enemy plate reactions | Enemy warnings always win over player ground art. |
| 7 · Atlas recast | The atlas data and README, `Names.luau`, cast poses and profiles, card art | 27 powers, 134 move names and 21 species names change. IDs do not. Confirm saved data is keyed by ID before renaming. |

Start package 4 with the Impact and debris library and the Energy library, because the three pilot pets need them.

### Fan-out order

Run the three starters first (S01, S03; S02 is a pilot), then the remaining Tier 1 pets, then by roster file. Give one worker one species at a time, with end-to-end ownership through Play evidence, cloud save and cleanup. Fill freed slots at once. A slow bake or a queued cloud turn for one pet should not stall the others.

## Brief every worker completely

A worker starts with an empty conversation. Fill this in before dispatch and paste the species' full kit from its roster file.

> **Worker assignment**
> Work in `{repository root}`. Build **{ID, new name, power}** end to end: server move data, cast animation, hero meshes, Niagara layers, ground and enemy reaction, Cast Director tiers. Your Bridge identity is **{claude-ability-ID-mmdd}**. Your writable files are **{species-specific paths}**. Ask the coordinator before touching **{shared files}**. Scratch goes under **{D:\Roblox\SuperheroPets\ability\ID}**.
> Read `AGENTS.md`, the game-vfx and pet-ability-build skills, `reference-analysis/build/production/pet-ability-overhaul.md` and the kit below. The kit is the design. Build what it describes. If a line cannot be built as written, say which line and why, and propose the nearest thing that keeps its hero shape, scale and mechanic.
> Niagara is mandatory for every effect layer. Each move needs a hero shape that meets its slot's minimum height, three values including a real dark layer, and the world reaction for its juice tier.
> **Kit:** {paste the species block}
> **Return:** the nine acceptance-run items with capture paths at full and Reduced Effects, measured hero heights and peak screen cover per move, the Niagara system paths and baked sheets, the cloud request and saved version, cleanup result, and anything that failed or is unverified.

## Review standards

Open every capture yourself. A worker's report is a claim until you have seen the frames.

- **Greyscale test.** Five peak stills side by side must read as five different shapes, and the pet's Q must not be mistaken for another pet's Q in the same roster file.
- **Scale.** Measure hero height against the 5-stud avatar. A move under its slot minimum fails, however good it looks.
- **Bar.** Pair each E peak with `D:\Roblox\SuperheroPets\ref\fresh\25m15_0s.jpg` and each R with `D:\Roblox\SuperheroPets\ref\c\02m36_4s.jpg`.
- **Sameness creep.** If two pets end up sharing a hero mesh, choreography and footprint, return the later one. This is the failure the whole project exists to fix.
- **Return a failure with the exact frame and layer** and the change needed. Do not accept "close".

## Rules that are easy to break

- Every game change ends in the main cloud place through a scoped `request_cloud_turn` and `integrate_cloud_change`. Never apply a whole test place over it.
- Workers test in their own private duplicates and close them without saving. Shared turns are for cloud integration only and last three minutes.
- Purchases in Studio need the owner's own click.
- Use lighter models for footage and frame sweeps. Keep design judgement and review on the main model.
- Save scratch files and captures under `D:\Roblox\SuperheroPets\`, never in the checkout.

## What this design does not cover

- **The eight paid and event pets** have kits but no bodies, no rarity and no coefficient. Their kits were written from shop artwork and planned sockets, so expect to adjust them once the models exist.
- **Model changes.** If a kit needs anatomy or a socket the model lacks, that is a request to the model rebuild, not something an ability worker builds.
- **Footprint sizes are unchecked against field sizes, enemy spacing and aggro ranges.** Package 2 measures this and reports before the pilot is tuned.
- **Audio** is specified only as an envelope (riser, release crack with sub thump, tail). Sourcing and mixing need their own worker in phase 2.
- **No fifth-slot reference footage exists.** The Q ceiling is owner direction plus the designer's judgement.

## What to report to the owner

Report at each gate, and sooner if blocked. Lead with what is verified in the cloud place and what is not. Say plainly when something failed. At the pilot gate, show the three pets' captures beside the reference frames and their own before captures, and ask the three open decisions in one message. Keep a single ledger, one row per species: executor, Bridge task, stage, evidence path, cloud request and version, open check, owner decision. You are its only writer.
