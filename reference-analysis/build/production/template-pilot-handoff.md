# Handoff: thirteen body-plan templates, built by shipping one pet each

Written 29 November 2026 for the agent that takes this over. The owner's request, in their words: *"knock out these as you implement the pets so it is 2 in 1 … 1 pet of each of these templates, implemented all in parallel, with a final piece of me approving each one as the close out."*

The owner then decided three things on 29 Nov:
- **Sheets.** The agent picks the best of the four sheet attempts if it comes to that, and the owner is not involved: *"I will not be involved."*
- **Region bones.** Use them only when needed.
- **Budget.** At most 150 credits per pilot pet, which leaves room for one rig retry. A retry must be backed by extensive detail so the second rig is as good as possible.

So each of the 13 draft templates in [`bodyplans/roster.json`](../../../tools/pet_forge/batch/bodyplans/roster.json) gets one pilot pet. That pet goes through the full Prismhorn kit 7 pipeline, and its real Tripo rig becomes the measurement that turns the template from `draft` to `measured`. One run delivers a shippable pet and a reusable template. All 13 run in parallel. The owner approves each finished pet at the end, and only approved pets are integrated into the cloud place.

## Read first

- [`AGENTS.md`](../../../AGENTS.md): it governs everything. In particular, read the pet rules, the Tripo slot swap, Niagara for every ability effect, world UI distance, card portraits, parallel Studio testing and cloud integration.
- [Ten-pet batch pipeline](pet-batch-pipeline.md): stages S0–S9, the F1 template format, and the S01/S02 pilot results that the template rules came from
- [Batch tools runner checklist](../../../tools/pet_forge/batch/README.md): the exact commands
- [`quadruped.json`](../../../tools/pet_forge/batch/bodyplans/quadruped.json) and [`avian.json`](../../../tools/pet_forge/batch/bodyplans/avian.json): the two measured templates. Copy their format.
- [Pet-forge skill](../../../.agents/skills/pet-forge/SKILL.md), [Tripo runbook](tripo-pet-pipeline.md), [pet-ability-build](../../../.agents/skills/pet-ability-build/SKILL.md), [game-vfx](../../../.agents/skills/game-vfx/SKILL.md)
- [Pet ability overhaul](pet-ability-overhaul.md) and its `roster-1..5` kits, for each pilot's casts and sockets
- Species cards: [`pet-atlas/designs.json`](../pet-atlas/designs.json)

## Where things stand (29 Nov)

- **Measured:** `quadruped` (S01 only) and `avian` (S02, L05).
- **Draft:** 13 templates covering 73 pets. None of them has a JSON file yet; each exists only as a line in `roster.json`.
- **Motion:** [`BodyPlanPose.luau`](../../../src/shared/Pets/BodyPlanPose.luau) has two motion kinds. At line 232, anything not marked `avian` falls through to the four-legged walk, so a new body plan silently gets the wrong motion instead of an error.
- **Converter:** `convert_rig.py` loads `bodyplans/<topology>.json` and stops if the file is missing. It supports position rules, `segments` and `split_at_branch`. It has no region-bone rule yet. It allows at most 26 bones per mesh.
- **Rig types:** six of Tripo's eight rig topologies have never been tried: biped, aquatic, serpentine, hexapod, octopod and others.
- **Sheets:** S25, S28 and S45 have earlier attempts on `D:/Roblox/SuperheroPets/pet-forge/<ID>/kit/`, which may help. S04–S13 have native neutral-pose models in `world/art/NextTen/` that serve as design reference.
- **Sockets:** handoff #1456 lists the attach points the ability overhaul needs, for example S13 `BeakTip`, a separate `Head` and `Feet`/`GroundFX`.

## The 13 pilots

| Template | Tripo topology | Pilot pet | Why this pet | Template-specific work |
| --- | --- | --- | --- | --- |
| quadruped_jointed | quadruped | S04 Zipjack | Common, next batch, model staged | Draft and measure the rules for free on S01's existing Tripo rig (`D:/…/pet-forge/S01/tripo/k7-pass2-textured-1128/`) before S04 is rigged. Limb segments `[[Front{S},0.25],[FrontLower{S},0.5],[FrontPaw{S},1.0]]`, same for Hind. Extend the quadruped motion to drive the lower segments. |
| bird | avian | S13 Haildrum | Next batch, ability pilot in #1456 | Walking legs and a tail fan on top of the flying motion. Provide sockets `BeakTip`, a separate `Head` and `Feet`/`GroundFX`. |
| sprawler | quadruped | S07 Switchstep | Next batch | Splayed low limbs, a 4-segment tail and a new side-to-side spine-wave walk |
| hopper | quadruped | S11 Fogglass | Next batch | Folded 3-segment hind legs, small forelimbs and a new hop motion |
| insect | hexapod | S18 Glassbolt | Apprentice pool | Thorax, head, abdomen, 6 legs, optional wings, and a tripod walk |
| pinniped | quadruped | S17 Breakwater | Apprentice pool | Fore and hind flippers. Try the quadruped rig first and fall back to aquatic only with the owner. |
| swimmer | aquatic | S27 Deepcall | First aquatic | Pectorals, tail stock and fluke, a swim cycle, and the tail axis per species |
| ray | aquatic | S41 Moonphase | Floating disc | Disc fin roots plus outer thirds, a 2-bone whip tail and a fin-wave float |
| serpent | serpentine | S45 Starlace | Has sheet attempts, no hood needed | Head, 5–6 spine segments, tail and a travelling body wave |
| arachnid | octopod | S25 Stormnet | Only pet | Cephalothorax, abdomen, 8 legs and an alternating-tetrapod walk |
| cephalopod | octopod | S28 Inkwake | Only pet | Mantle plus 8 two-segment arms (18 bones), with the `others` rig as fallback |
| medusa | others | S53 Clearbell | Only pet | Bell, rim and 4 oral-arm bundles, with a pulsing float |
| primate | biped | S55 Lodestar | Only pet | Shoulder, elbow and wrist chains for a knuckle-walk on Tripo's two-legged rig |

## Organisation

**One coordinator and 13 pet workers.** Several files are shared by every template, so one agent owns them.

**The coordinator (for example `claude-template-pilots-coord-1129`)** holds the shared files and runs Phase 0. It reviews each worker's template before that worker rigs. It merges template statuses and collects the final review package.
- `src/shared/Pets/BodyPlanPose.luau`
- `src/shared/Pets/Kit7Poses.luau` (the merge)
- `tools/pet_forge/batch/convert_rig.py`
- `tools/pet_forge/batch/make_profiles.py`
- `tools/pet_forge/batch/bodyplans/roster.json`
- `src/client/controllers/PetController.luau` (the hook)
- the generated `BodyPlanProfiles` module

**Each worker (for example `claude-pilot-<template>-1129`)** owns its own files:
- `bodyplans/<template>.json`
- `settings/<ID>.json`
- the working folder `D:/Roblox/SuperheroPets/pet-forge/<ID>/`
- its own private Studio duplicate
- its own cloud turn after approval

A worker that needs a shared file changed sends the coordinator the exact change. It does not edit the file itself.

### Phase 0 (coordinator, before any worker rigs)

1. **Merge the motion code.** Port `Kit7Poses`' spring easing into `BodyPlanPose`; the owner decided this on 28 Nov. Replace the `avian`/else fallthrough with a lookup table of motion kinds that errors on an unknown kind.
2. **Add a stub for each new motion kind.** The kinds are `quadruped_jointed`, `bird`, `sprawler`, `hopper`, `hexapod`, `pinniped`, `swimmer`, `ray`, `serpent`, `octopod`, `cephalopod`, `medusa` and `primate`. Workers fill in the motion; the coordinator merges it.
3. **Add a region-bone rule to the converter.** It weights the vertices in a box to a new bone, for crests, hoods, gills, mantles and jaws. AGENTS.md wants physical expression, so a jaw that can open matters. **Owner decision (29 Nov): use region bones only when needed.** That means a part the species card, a cast or the expression rule requires to move on its own, such as S13 Haildrum's separate `Head` or a jaw that opens for a cast. Everything else stays rigid on `Head` or `Body`. For each region bone a worker adds, record the reason in the settings file.
4. **Measure quadruped_jointed on S01's existing Tripo rig** (free) and commit it as the first new template, as a worked example for the other workers.

Workers start S0 sheets and S2 meshes during Phase 0. Only S4 rigging waits for Phase 0.

### Each worker's pipeline

Follow the batch runner checklist with one pet:

1. **`begin_task`, then write `settings/<ID>.json`** from the species card, `designs.json` size, the ability-overhaul casts and the sockets in #1456.
2. **S0 sheet.** Run `generate_sheets.py`, which uses Codex on the owner's ChatGPT allowance, not Tripo credits. Up to four attempts.
3. **S1 sheet pick (agent; the owner is not involved, owner decision 29 Nov).** This replaces the owner's S1 grid and the AGENTS.md "owner's selected sheet" step for this effort.
   - **One attempt passes `check_views.py`:** use it.
   - **Several pass:** pick the one that best matches the species card and the PetReference3 target. Judge layered contours, square-stud regions, oversized proportions, visible expression construction and profile depth.
   - **None of the four passes:** do not FAIL the pet. Pick the best of the four by the lowest-severity checker failures: proportions and mirror IoU closest to the gate, then clearance last, since the repack fixes most of it.
   - **Recording the pick:** write the chosen attempt and a short ranked justification of all four into the kit `manifest.json` as `agent_pick`.
   - **What stays FAIL:** a sheet with a missing or merged view, or the wrong anatomy (for example a limb count that contradicts the card), because Tripo cannot recover from it.
4. **S2 mesh.** `tripo_multiview_to_model` with `smart_mesh`, `Nexus-v2.0-20260801`, `quad: true`, `face_limit: 5000` and `texture: false`. **Pass `right.png` as `left` and `left.png` as `right`**, and log the mapping and each image's muzzle direction first. Then run `silhouette_qa.py`. Reject on a back-view IoU below 0.85 or a face at the rump. One free Chrome Retry Selection is allowed.
5. **S4 texture, studs and rig.** 2K texture with lighting removed, FBX export, `bake_studs.py`, then `tripo_rig_model` with the template's Tripo topology.
6. **Build the template from the real rig.**
   - Run `tripo_skeleton.py` to dump the skeleton in body fractions.
   - Write `bodyplans/<template>.json` in the measured templates' format: bones, sides, position rules, sockets, motion kind with defaults, and extreme poses.
   - New templates use `L = -X`, the creature's anatomical left.
   - Send it to the coordinator for review.
   - `convert_rig.py` must print `sides ok True` with a rest error near zero.
   - If the rig fails a gate (sides, rest error, deformation, or motion that can't read in Play), go to [Rig retry](#rig-retry) before spending anything more.
7. **S5 animation, in the same pass.**
   - Fill the motion profile: idle, travel gait, swim or flight, turns both ways, Recovery and hover where relevant.
   - Per #1456, the ability overhaul authors the cast performances. Coordinate with `claude-ability-coordinator-1128` so every current cast slot still has a distinct physical performance before review.
   - Run `make_profiles.py` and `deform_check.py` at the extremes plus each cast's wind-up and follow-through.
8. **S6 private Play.**
   - Run `prepare_private.py`. Run `python tools/studio_capacity.py` and launch only on `OPEN`; follow AGENTS.md on `REUSE` or `WAIT`. Then call `open_private_test` with the pilot's one agent ID; don't start a new ID per stage.
   - Call `close_private_test` as soon as the recordings are saved, including on a FAIL or block.
   - Make the pet fully playable: roster, pen, equipped follower, 4:5 and 2:3 card portraits, pack and drop, shop, and world labels with `MaxDistance` set.
   - Its casts use Niagara with temporary geometry on the server cast clock.
   - Record the `move`, `recovery` and `casts` phases, plus a still beside the human-sized avatar.
9. **Mark the pet `ready for review` and stop.** Do not integrate yet.

## Rig retry

Each pilot gets at most one paid rig retry (20 credits), inside the 150 cap. Spend it only after this write-up exists. Save it in `D:/Roblox/SuperheroPets/pet-forge/<ID>/rig-retry.md`, have the coordinator review it, and include it in the owner's close-out package.

### 1. Diagnosis of the first rig

- **Gate and numbers.** Which gate failed, with its exact numbers: side and centroid x per sided bone, rest error, p99 stretch, edges beyond ±50% and flipped triangles per extreme pose, and the Play timestamp of the visible fault.
- **Bone map.** `tripo_skeleton.py` output, annotated per Tripo bone: what the template mapped it to, what it should have been, and why. Note wrong side, wrong chain, a merged limb, a missing segment, a bone outside the mesh or a branch at the wrong joint.
- **Cause.** A contact sheet of the weight bleed at the worst pose, naming which vertices moved with the wrong bone, and a stated root cause:
  - **Template rule error.** Fixable for free: correct the rule and rerun `convert_rig.py` on the same Tripo rig. No retry is spent.
  - **Wrong Tripo topology.**
  - **Mesh preparation.** Limbs touching the body or each other, a pose too closed for Tripo to separate, or detached parts.
  - **A Tripo skeleton limitation.**

### 2. Rule out the free fixes first

- Rule changes in `bodyplans/<template>.json`: bounds, `segments`, `split_at_branch`, leaf limits, and region bones where needed.
- Converter or weight post-processing in Blender, for example re-weighting a bleed region to the right bone.
- A free Chrome Retry Selection on a localised mesh blemish that caused the bad weights.

The retry is justified only when the write-up shows these cannot reach the gate.

### 3. Retry plan

State exactly what changes and why it should fix the diagnosed cause:
- `topology`, for example pinniped quadruped → aquatic, or cephalopod octopod → others
- `spec`, which is `tripo` unless there is a reason to change it
- the source model, which must be the unrigged mesh or textured model, with its id
- any mesh preparation done before re-importing, for example a wider limb gap or an opened pose
- a new idempotency key
- the template rule changes that go with it
- the expected numbers for each failed gate

### 4. After the retry

- Run every gate on both rigs and keep the better one. Write a side-by-side table of the same numbers and the same Play shots.
- If the retry still fails, the pet is FAIL, needs owner intervention, with both rigs, the write-up and the table ready for the owner. Spend nothing more.

## The owner's close-out (the final gate)

For each pilot the coordinator gives the owner one package:
- the finished still beside the avatar
- the Play recordings
- the deformation numbers
- credits spent
- the new template's status

The owner approves or rejects each pet on its own.

- **Approved:**
  - The worker runs `upload_batch.js` and `cloud_plan.py`, then `request_cloud_turn`, `wait_for_turn` and `integrate_cloud_change` on place `80629123213061`.
  - **The main window's Rojo is off (#1688).** Integrate from the private tree, then write the identical files to the checkout.
  - Verify in a fresh main-place Play.
  - The coordinator marks the template `measured` in `roster.json`, with the pilot's numbers.
  - Publishing the live experience happens only on the owner's explicit go.
- **Rejected animation:** back to S5 with no new Tripo spend.
- **Rejected mesh:** FAIL, needs owner intervention. No second paid generation.

Each worker closes out with `close_private_test` (Don't Save), confirms its window is gone, then calls `finish_task`.

## Budget and limits

- **Credits (owner decision, 29 Nov):** at most **150 per pilot pet**: 100 mesh, 10 texture, 20 rig, plus 20 for one rig retry. That is at most 1,950 credits for all 13. The extra 20 is only for a rig retry backed by the [Rig retry](#rig-retry) write-up; nothing else may use it. No second mesh or texture. quadruped_jointed's template measurement on S01 is free.
- **Ledger:** record every paid call (task id, idempotency key, quote, charge) in `tools/pet_forge/species/<ID>-receipts.json`.
- **Stop rule:** a pet that fails a gate is FAIL, needs owner intervention, with no further spend.
- **Pacing:** keep paid Tripo jobs within the plan's concurrency slots. Thirteen at once will queue, so stagger submissions.
- **Studio:**
  - Each worker opens its own duplicate under `D:/Roblox/SuperheroPets/`. Use the shared turn only for shared-desktop actions, for at most 3 minutes.
  - Windows launched after the 28 Nov capture fix record unfocused at 30 fps.
  - Copy capture clips out right away, because Studio deletes them.
  - If the machine struggles, the coordinator may stagger the S6 Play passes. Every other stage can run fully in parallel.
- **Scratch files:** keep them under `D:/Roblox/SuperheroPets/`, never in the checkout.

## Owner decisions (29 Nov)

1. **Sheet pick: agent only.** The agent picks the best of the four attempts (see step 3). The owner is not involved before the close-out. The S3 clay grid is replaced by the automatic IoU gate.
2. **Region bones: only when needed** (see Phase 0).
3. **Credits: 150 per pilot, including one rig retry with a full write-up.** This covers the pinniped and cephalopod fallback topologies.

The only owner touchpoints are the close-out per pet, a pet marked FAIL, and the publish go.

## Running decisions and findings (29 Nov, during the run)

Owner rulings, relayed by the coordinator:
- **S45 Starlace:** a fifth Codex sheet attempt is approved (level-camera fix only), because all four sheets drew the front and back from a raised camera.
- **S18 Glassbolt:** the owner reviewed the mesh (back IoU 0.765) and ruled it a pass, quoted: *"I reviewed this one and it's a pass."* It continues to texture and rig.
- **S28 Inkwake:** the mesh had about 14 arms against the card's 8. A diagonal-arm sheet and a second P2 mesh are approved, putting S28 at 230 credits over the 150 cap. No rig retry is included.

- **S07 Switchstep:** the owner accepted the mesh at back IoU 0.845.
- **S13 Haildrum:** the mesh grew four legs. The owner decided to regenerate from kit attempt 1, quoted: *"the first image pass was fine. Go regenerate it with the first image sheet gpt gave."* They also asked for strict limb-count checks on every image generation; that rule is now in `AGENTS.md` and `tools/pet_forge/batch/README.md#limb-check`.
- **Coordinator rulings under the brief's S2 rule:** S53 Clearbell (profiles 0.771/0.763) and S27 Deepcall (profiles 0.806/0.803) passed the back-view gate, so their profile misses are recorded deviations.

- **S45 Starlace:** the owner accepted the back IoU of 0.808 (fin angle) and the pet continues.
- **S53 Clearbell:** the owner overrode the limb mismatch and the pet continues. Its 4 oral-arm tips grow from 2 braided roots, and the rim has 12 knobs where the card says 8.
- **S13 Haildrum:** the owner chose the half-spread-wings sheet for the regeneration. S13 and S28 keep their approved second Tripo meshes, and the owner approves each paid call in that pet's own session.
- **Batch approval:** the owner approves finished pets together as one batch at the end. Each pet stays `ready for review` until then.
- **S28 Inkwake:** the owner switched it to the Blender route directly in its session (*"too complex to relay to tripo. Use blender here and match it as close as possible to the end goal style"*). Mesh 2 was cancelled and spend stays at 100. The owner sees the Blender mesh before it is painted and rigged.
- **Blender route (new rule):** on a difficult Tripo case, Claude fixes or builds the mesh in Blender instead of paying for another Tripo pass. After owner approval the mesh goes back through the pipeline (`AGENTS.md`).

Findings that change the pipeline:
- **No free retry for MCP meshes.** Meshes from `tripo_multiview_to_model` do not appear in the Tripo web workspace, so the free Chrome Retry Selection cannot reach them.
- **Check muzzle direction, not file names.** `generate_sheets.py` sometimes writes the profiles into swapped cells. The invariant is that Tripo's Left slot gets the muzzle-left image, so check each profile's direction before paying.
- **Radial limbs overlap across orthographic views.** Tripo can merge overlapping limbs into extra ones. Put radial limbs on the 45° diagonals.
- **Convert the FBX before QA.** The quad `model_url` is an FBX; convert it to GLB before `silhouette_qa.py` (`D:/Roblox/SuperheroPets/pet-forge/S18/scripts/fbx2glb.py`).
- **Fix the P2 FBX orientation.** A P2 FBX export may put the length on Blender X. Re-export with `export_orientation -y`.
- **Converter template source.** `convert_rig.py` now loads the settings `bodyplan` path, falling back to `bodyplans/<topology>.json`.
- **Converter additions:**
  - from S11: a region may supply an optional template bone, and `shells_only` weights whole mesh shells;
  - from S25: `weight_rules`, `segments_geometric`, pivot rules, `mirror_pivots` and region `boxes`.
  Both were regression-tested on S01 and give byte-identical output there.
- **Rig routing in private copies.** A species whose profile names a rig (`rig` from settings `rig.rig_name`) spawns that ReplicatedStorage rig ahead of the native and atlas bodies (`BodyPlanPose.RigFor` plus the `apply_hook.py` edit). `prepare_private.py` maps an unmapped pilot rig into the copy's `code.project.json` only.
- **Motion kinds merged:** hopper (S11), pinniped (S17), hexapod (S18), ray (S41), primate (S55) and octopod (S25).
- **Tool follow-ups after the pilots:**
  - `repack_sheet.py`: add a connected-component or smaller-gap fallback, and a muzzle-direction check per profile. S07 and S27 hit "could not find four separate views".
  - `generate_sheets.py`: treat `height_spread` caused by camera elevation as a content fix, not a layout fix (S45).

## S8 integration bundle (shared changes that must ship with the approved pets)

- **Motion code:** `src/shared/Pets/BodyPlanPose.luau`, `BodyPlanCore.luau` and the `BodyPlanKinds/` folder. `Kit7Poses.luau` now requires `BodyPlanPose`, so they ship together.
- **PetController edits** from `tools/pet_forge/batch/apply_hook.py`:
  - the BodyPlanPose route;
  - profile rig routing through `BodyPlanPose.RigFor`;
  - a pose basis for every driven bone;
  - the generic `hover.studs`, which rests at ground level in Recovery.
- **`code.project.json`:** a ReplicatedStorage mapping for each approved pet's rig.
- **Generated `BodyPlanProfiles`** for the approved pets.
- **`src/server/managers/CompanionMotion.luau`:** the follow gap grows by `BodyRadius - 5` for giant bodies (S27 whale; owner size rule).
- **`AtlasBodyRecipes` rows** for resized pets (S27, S17), which drive nameplate height, shadow and spacing.
- **`PetPassiveCatalog`:** S28's aura and trail paths, if S28 is approved.
- **S45 Starlace pack:** `StarlacePackRig` has a lead eel plus 3 echo eels, made with `make_pack_rig.py` (owner decision: a pack of 4 eels). A client `PackEcho` script inside the rig moves the members. Decide at S8 whether a PetController pack hook replaces it. The flanking and rear eels have no HoverShadow.
- **Tool follow-up, `upload_batch.js`:** it uploads convert_rig's deform-check GLB, which is in the source frame (1/6.4 scale, front +X), and Roblox's importer turns the root bone 180°. Switch it to upload the reviewed rig as a binary rbxm Model, which `apply_luau` then loads with LoadAsset (S25, verified in private Play).
- **Shared fix pending:** the v213 PetController let a NextTen native template win over the converted rig, affecting S04, S07, S11 and S13. The fix is in the checkout, and its cloud turn waits for Studio capacity.
- **Open for giants:** pen bed spacing (7 studs) and the ±4.2-stud support side slots next to a giant primary.

## Integration result (29 Nov, owner-approved batch)

Shared code in cloud place 80629123213061:
- v210: BodyPlanCore and BodyPlanKinds.
- v211: BodyPlanPose and Kit7Poses.
- v212: BodyPlanProfiles.
- v213: PetController routing, drives basis, hover and the giant pen clamp; CompanionMotion giant swim-alongside; S17/S27 atlas rows.
- v219: PetController spawns a profile's converted rig ahead of its NextTen native.

| Pet | Template | Cloud version | Credits |
| --- | --- | --- | --- |
| S04 Zipjack | quadruped_jointed | v223 | 130 |
| S07 Switchstep | sprawler | v230, rig plus catalog row | 130 |
| S11 Fogglass | hopper | v215 | 130 |
| S13 Haildrum | bird | v229 | 260 |
| S17 Breakwater | pinniped | v227 | 130 |
| S18 Glassbolt | insect | v225 | 130 |
| S25 Stormnet | arachnid | v220 | 130 |
| S27 Deepcall | swimmer | v214 | 130 |
| S41 Moonphase | ray | v228, rig plus catalog row | 130 |
| S45 Starlace | serpent | v222 | 130 |
| S55 Lodestar | primate | v217 | 130 |
| S53 Clearbell | medusa | v238, rig, medusa kind v2, profile row and catalog line | 130 |
| S28 Inkwake | cephalopod | v240, rig, profile row (hover 0) and catalog line | 100 |

Each pet was verified in a fresh main-place Play, its checkout rig `.rbxmx` and `code.project.json` mapping are written, and `rojo build default.project.json` passes. The 11 templates are now marked `measured` in `roster.json`. Rollback per pet: delete `ReplicatedStorage.<Rig>`, and the pet falls back to its old body.

- **Not in this batch:**
  - S28 Inkwake: integrated afterwards as v240 by its pilot, on the owner's go given in the pilot session (an approval relayed by the coordinator was refused by the pilot's permission check). Main-place Play: grounded (0.00 studs), 21/24 bones animate. The cephalopod template is now `measured`, so all 13 templates are measured.
  - S53 Clearbell: integrated afterwards as v238 on the owner's go, given in the coordinator session. The coordinator ran the cloud turn from the pilot's staged plan; the version note failed moderation, and the save was reconciled after inspection. Main-place Play: 17 driven bones animate, pivot 0.60 above ground. The medusa template is now `measured`.
- **Publishing:** the live experience still needs the owner's explicit go.

