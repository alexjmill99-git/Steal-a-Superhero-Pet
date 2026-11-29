# Chunk 3: Phase 2 pilot (S13 Haildrum, S50 Sevenbell, S02 Echowing)

**Gate:** all three pass the design's nine-step acceptance run at Full and Reduced Effects, and **the owner approves them**. Start only after the Phase 1 gate.

## Ticket

Use the template in [the orchestrator prompt](../../pet-ability-overhaul-orchestrator-prompt.md), section "Brief every worker completely". Give each worker:

- **One species, end to end:** server kit data, cast animation per move, hero meshes and species props, Niagara layers, ground and enemy reaction, Cast Director tiers, Play evidence, cloud integration and cleanup.
- **Bridge identity** `claude-ability-<ID>-1129`, scratch `D:\Roblox\SuperheroPets\ability\<ID>\`.
- **The full kit block**, pasted from [roster-3](../roster-3-energy-and-blasts.md): S02 is at "### S02 Echowing", S50 at "### S50 Sevenbell", S13 at "### S13 Haildrum".
- **Required reading:**
  - [foundation-interfaces.md](../foundation-interfaces.md): the "as built" sections are the APIs to use;
  - `briefs\common.md`;
  - the game-vfx and pet-ability-build skills;
  - [04-rules-and-gotchas.md](04-rules-and-gotchas.md).

## What each species has to produce

| Piece | Where it goes |
| --- | --- |
| Kit data | `src/shared/Pets/AbilityKits/<ID>.luau`, in package 2's schema: slots M1, E, F, R, Q; token; tempo; tier; beats with `finisher`; verbs; movement; `residue`; `palette`; `name`. The kit's presence is what migrates the species. |
| Hero shapes | Meshes from `MeshKit` through `VfxMeshPool` (pass `castId` and `quality`), sized to the scale table: M1 8+ (finisher 12+), F 12+, R 16+, E 24+, Q 45+. Species props (Sevenbell's hammer) are cast geometry the worker builds. |
| Niagara | Draw on the shared `AbilityLib` Impact and Energy systems through `AbilityFlipbookPlayer`. Author one or two species hero systems for E and Q. Only one Unreal editor may open a project at a time, so give each pilot a dedicated project copy (as the enemy and feedback bakes did) or run them one after another. |
| Spectacle | `CastDirector.Begin` per cast at the slot's tier. The Director already routes migrated events and skips legacy draws. |
| World | `GroundReaction` and `EnemyReaction`, driven by package 2's `CastVerb`. |
| Cast animation | One distinct performance per move, from the rig's own joints. |
| Names | S50 is re-themed, so it also applies `p7-recast\v2\patch\split\B-moves\S50.patch` with its kit. |

## Rigs and sockets

- **S02:** the kit-7 rig is in the cloud (v199). It has Head > CastOrigin (mouth), Body > WingL > WristL > WingTipL, Body > WingR > WristR > WingTipR, and Body > Chest. `Kit7Poses` holds interim cast poses; replace them for the migrated kit.
- **S13 is being rebuilt now** by `claude-pilot-bird-1129`, the bird body-plan pilot under `claude-template-pilots-coord-1129`. On 29 November it confirmed the planned HaildrumRig:
  - bones: Root > Body > NeckMid > Head (Head its own bone, for the Q blur), WingL/R > WristL/R, two legs, TailFan pivoted at the tail base (a brace on every peck), and possibly Head > Crest (to flare on the fourth beat);
  - sockets: BeakTip with CastOrigin at the same point, Feet and GroundFX on the floor between the feet, PortraitAim and Label.

  It will post the final bone list and date before integrating. Check the Bridge for that post. If HaildrumRig reaches the cloud first, author the pilot on it. Otherwise author on `AtlasPetRig` and expect a retarget.
- **S50** still uses the existing atlas body (`AtlasPetRig`), and its AntlerGrip and FrontHoofL/R sockets aren't confirmed. The worker checks the rig first. A missing socket is a request to the rebuild sessions (Bridge #1456), or a minimal attachment added with the coordinator's approval.
- **Where cast performances live.** The template pilots changed `src/shared/Pets/BodyPlanPose.luau` and `Kit7Poses.luau` in the checkout only (Bridge #1921). `Kit7Poses` now requires `BodyPlanPose`, and its species table covers only S01 and S02. Any other species errors.
  - So the two files must ship to the cloud together.
  - Before a pilot writes S02 cast performances there, ask `claude-template-pilots-coord-1129` which session integrates them, and claim the files.
  - The cloud copies are still the older ones.
- **Other species being rebuilt** by the template pilots (29 November): S04, S07, S11, S13, S17, S18, S25, S27, S28, S41, S45, S53 and S55. Each pilot authors interim cast poses marked for replacement and posts its bone list before integrating. S41 was told what its future kit needs from the rig.

## Review standards (the coordinator opens every capture)

- **Greyscale:** five peak stills read as five shapes.
- **Height:** hero height is measured against the 5-stud avatar.
- **Reference pairs:** the E peak beside `D:\Roblox\SuperheroPets\ref\fresh\25m15_0s.jpg` and the R beside `D:\Roblox\SuperheroPets\ref\c\02m36_4s.jpg`.
- **Sameness creep:** no two pets share a hero mesh, choreography and footprint.
- **Failures:** return each with the exact frame, the layer and the change needed.

## Carried into the pilot

- The Ultimate banner covers the caster, so move it lower.
- Contact lights should start at brightness 6, because 8.5–10 washes the screen.
- Slow stretches a boss's wind-up 40% with no 8 s cap; watch it in boss fights.
- `CHARGE` (Echowing's E) is visible tiers over a fixed wind-up, with no hold input.
- Audio is only an envelope today. Phase 2 needs its own audio worker.
- Package 4's `AbilityFlipbookPlayer.preload()` passes plain asset-ID strings to `PreloadAsync`, so cold sheets aren't warmed. Preloading through an ImageLabel works. Fix it, as package 4's identity, before the first pilot's cloud integration (see `p4-niagara\PROGRESS.md`, "Before Phase 2").
- At the gate, show the owner the three pets' captures beside the reference frames and their old captures, then ask the four questions in the README in one message.
