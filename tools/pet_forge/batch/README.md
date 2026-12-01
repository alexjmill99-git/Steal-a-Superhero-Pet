# Batch pet tools

Tools for the [ten-pet batch pipeline](../../../reference-analysis/build/production/pet-batch-pipeline.md). One Sonnet agent runs this checklist per batch. Working files live in `D:/Roblox/SuperheroPets/pet-forge/<ID>/`; scratch output in `D:/Roblox/SuperheroPets/`. Read JSON reports, not images, except at the owner gates.

`$B` is the Blender 5.2 executable, by default `%LOCALAPPDATA%/Programs/Blender Foundation/Blender 5.2/blender.exe`. Python tools run with `uv run -q --with numpy --with pillow python -I` (add `--with opencv-python-headless` for video sheets).

## Files

| File | Job |
| --- | --- |
| `bodyplans/<topology>.json` | F1 template: game bones and measured sides, Tripo bone mapping rules, socket rules, pose defaults, extreme test poses. `quadruped` and `avian` exist. |
| `motion-profile.schema.json` | F2 schema for each settings file's `motion` block. |
| `settings/<ID>.json` | Every per-pet decision: topology, size, stud rule, rig paths and sockets, motion profile, casts, placement. Extends `../species/<ID>.json`. |
| `generate_sheets.py` | S0 loop through the Codex CLI: attempt, `codex exec`, `check_views.py`, then corrections, four attempts, with bounded parallelism. Logs Codex seconds and tokens per attempt. Uses the owner's ChatGPT allowance. |
| `repack_sheet.py` | S0: re-lays the four generated views at one common scale, on one baseline, in equal 3072 × 1024 cells with 12% clearance; keeps the untouched output as `sheet-generated.png`. |
| `turnaround_prompt.py` | S0: per-pet kit prompt, numbered references, checker-seeded manifest and handoff from the settings `kit` block; `retry` (default) writes a fresh prompt from the original references plus measured fixes; `correct` (edit the previous sheet) is kept but drifted the style in testing. |
| `read_rig_template.py` | Dumps a game rig `.rbxmx` joint layout in the model-pivot frame. Use it to build or check a template's sides. |
| `tripo_skeleton.py` | Blender: dumps a rigged model's skeleton in game-frame fractions. Use it to write rules for a new topology. |
| `grid.py` | Owner-gate grids: `images`, `qa` (outline scores from `silhouette_qa.py`, HOLD below 0.85) and `video` (contact sheet at given times). |
| `bake_studs.py` | Regional square-stud maps from the settings `studs` block. Reproduces the 28 Nov S01/S02 maps byte for byte. |
| `convert_rig.py` | Blender: Tripo rig to Roblox skinned review rig on the approved surface, with side, mirror and rest-error checks. |
| `deform_check.py` | Blender: stretch and flipped-triangle numbers at the template's extreme poses, for any game-named rig. |
| `make_profiles.py` | Settings to the `BodyPlanProfiles` Luau module; fails if a cast has no performance or two casts share one, or if `motion.kind` has neither a module in `src/shared/Pets/BodyPlanKinds/` nor a `STUB_KINDS` entry. |
| `src/shared/Pets/BodyPlanKinds/<kind>.luau` | One motion kind per module, `function(p, state, input, add)`, using `BodyPlanCore` helpers. The worker who authors a body plan owns its module, so motion code needs no coordinator merge. |
| `gate.py` | Stage verdicts `sheet`, `mesh`, `rig`: PASS, DEVIATION (carry on, record it) or FAIL (stop, exit 2). Writes `pet-forge/<ID>/gates.json` and the status ledger. |
| `status.py` | Shared status ledger (`D:/Roblox/SuperheroPets/pet-forge/status.json`): `set <ID> --stage --state --credits --note --open`, `show`. Workers update it instead of messaging the coordinator. |
| `apply_hook.py` | Routes profiled species through `src/shared/Pets/BodyPlanPose.luau` in a copy of `PetController.luau`. |
| `prepare_private.py` | Builds the private-duplicate source root with the converted rigs, hook and profiles, and stages local content. |
| `play_camera.luau`, `play_record.luau` | Client review camera, and the server timeline per pet and phase (`move`, `recovery`, `casts`). The recorder is a module: `prepare_private.py` ships it as `ReplicatedStorage.Shared.BatchReview.PlayRecord`. It logs server errors and the cast ledger. |
| `play_probe.luau` | Client module (`Shared.BatchReview.PlayProbe`), started just before each recorder phase. It samples follower distance and bone angles, summarises them per marker window, audits world UI and the 4:5 and 2:3 portraits, and returns about 1.5 KB. |
| `play_gate.py` | Autonomous S7 gate for the model and animation: reads each phase's record and probe JSON and writes one PASS or FAIL JSON per pet. Limits come from the settings `gate` block or the defaults. Cast results, if given, are information only. |
| `studs_glb.py` | Blender: turns convert_rig's game-rig GLB into the stud-scale, -Y-facing GLB the cloud rig is built from. |
| `upload_batch.js` | S8 restricted uploads (the stud-scale rig as `RigStuds`, plus the three maps) with receipts in `../species/<ID>-batch-receipts.json`. `--dry` lists what would upload. |
| `make_cloud_args.py` | Writes a group's `request_cloud_turn` args (rigs, profile rows, catalog lines), a scoped rollback plan per pet, `rehearse.luau` and the Play-check files. At most 10 pets. |
| `rig_build.luau` | The cloud rig builder that `make_cloud_args.py` embeds: keeps the imported bones, recreates dropped sockets, adds maps, anchors and the AnimationController. |
| `write_rig_rbxmx.py` | Writes each checkout rig `.rbxmx` and its `code.project.json` mapping from the review rig plus the rehearsal, matching the cloud build. |
| `run_luau.py` | Runs a Luau file in your private copy, or as a main-place Play probe under a held turn, through the bridge's guards; the result goes to a file. |
| `main_play_check.luau` | Template for the main-place Play check: seeds each pet in turn, then reports spawn, moving bones, hover height and hidden block art per pet. |
| `cloud_plan.py` | Superseded by `make_cloud_args.py` (kept for the S8 history). |

### Stage commands

`stage.py` runs each S2–S6 step of one pet as one command, filling every path and number from the settings file, and prints a few lines (full reports go to disk). It replaces the per-pet helper scripts of b03–b05; do not write or copy helper scripts for these jobs, and add a missing capability here instead. `python tools/pet_forge/batch/stage.py -h` lists the options. It re-runs itself under `uv` when numpy is missing. `PET_FORGE_REPO=<checkout>` points it at another checkout's settings and tools.

| File | Job |
| --- | --- |
| `stage.py` | `unzip`, `glb`, `mesh`, `stray`, `init`, `settings`, `surface`, `studs`, `fix`, `rig`, `deform`, `gait`, `views`, `weights`, `gaps`, `contact` (one pet, one stage). |
| `receipt.py` | The pet's paid-call ledger `../species/<ID>-receipts.json`: `mesh` logs the S2 entry before submit (swapped slot mapping, sha256, muzzle direction, kit `limb_check`, refuses without it), `add`, `set <key or #n>`, `show`. Recomputes `spent` and warns past the cap. |
| `blender_ops.py` | Blender side of `stage.py`: clay and foot slices, surface npz, stray deletion, the free rig fixes, deform attribution, textured, weight and see-through renders, rig arrays. |
| `gait.py` | Foot heights over the travel cycle (`quadruped_jointed`, `sprawler`, `hexapod` replicas) and the recovery pose (any kind), with the quadruped_jointed key search. |
| `contact_sheet.py` | The S7 contact sheet from the saved Play phases (`stage.py contact`). |

**Free rig fixes as data.** List the fixes in `rig.fixes`, keep Tripo's file in `rig.tripo_rigged_raw`, and `stage.py rig` (or `fix`) rebuilds `rig.tripo_rigged` from them every time. Each fix asserts that the surface fingerprint is unchanged and writes `fixN-<op>-report.json` beside the output.

| `op` | Parameters | Precedent |
| --- | --- | --- |
| `mirror_limb` | `root`, `good` (the complete chain), `stub` (bones to remove), `twin` {bone: twin}, `lateral` (1 for front ±X), `prefix` | S04, S08, S14, S20 hind leg |
| `smooth` | `bones` (game names, `{S}` allowed), `iterations`, `lambda` (0.5), optional `split` {`a`, `b`, `y0`, `y1`, `sharpen`} | S08, S10, S19, S20 |
| `move_pivot` | `pairs` [[bone, toward bone]], `t` | S08, S20 shoulders |
| `shells_to_bone` | `targets` ["Wing{S}", "Wrist{S}"], `left_x_sign` (avian −1), `min_x` studs, `keep` | S24 wing shells |

Every op also takes `all_influences` (default true; S20's mirror used false, glTF's four strongest). S20's recorded chain:
`[{"op": "mirror_limb", "root": "tripo::0_Left_Limb_0", "good": ["tripo::0_Left_Limb_1", "tripo::0_Left_Limb_2", "tripo::0_Left_Limb_3"], "stub": ["bone_19"], "twin": {"bone_11": "bone_15", "bone_12": "bone_16", "bone_13": "bone_17", "bone_14": "bone_18"}, "prefix": "fix::0_MirrorY_Limb_", "all_influences": false}, {"op": "smooth", "bones": ["Body", "Front{S}", "FrontLower{S}"], "iterations": 25}, {"op": "move_pivot", "pairs": [["bone_11", "bone_12"], ["bone_15", "bone_16"]], "t": 0.65}]`

**Regression (1 Dec 2026, headless, no credits, no Studio).** Run from scratch on the finished S20 (quadruped_jointed) and S24 (bird), the commands reproduced their records:
- `mesh` gave identical IoU and aspect errors and the same `gate.py mesh` verdicts (S20 PASS, S24 DEVIATION on front/back aspect), and identical foot slices.
- `stray` gave the same deleted part and report.
- `surface` gave the same bake npz arrays, and `studs` gave byte-identical maps.
- `rig` (fix chain, convert, deform) gave the same joints, mapping and every deform number in both files, and the same `gate.py rig` verdicts (S20 DEVIATION with recovery p99 1.624 / 1.684%, S24 PASS with flap up 1.36).
- `gait` gave S20's recorded hoof heights, both its tuned keys and the template defaults.
- `init` gave the recorded `studs_per_unit` (8.0 and 7.1602).

## Runner checklist

In supervised mode, stop at each owner gate. In [autonomous mode](../../../reference-analysis/build/production/pet-batch-pipeline.md#autonomous-mode) (owner decision, 29 November 2026), the coordinator replaces steps 2, 4 and 8 with the automated gates there. Use no Chrome. Return your status block to the coordinator rather than stopping. Record every paid call (task id, idempotency key, quote, charge) in the species ledger. Standing budget: 130 credits per pet, once (100 mesh, 10 texture, 20 rig); a failed gate is FAIL, needs owner intervention, with no further spend.

0. **S0 kits.** `python tools/pet_forge/batch/generate_sheets.py settings/S01.json … --parallel 5 --report <out.json>`. It writes each attempt (`turnaround_prompt.py`), runs `codex exec` headless, repacks the sheet (`repack_sheet.py`), runs `check_views.py`, and retries as fresh generations with measured fixes. Up to four sheets per pet, then the best one is selected (best of four). Only a pet whose best sheet is past the tolerance is FAIL, needs owner intervention. Read the report JSON, not the images. See [S0 kit sheets runbook](#s0-kit-sheets-runbook).
1. **Inputs.** Ten settings files, ten kits passing `check_views.py`, a template per topology, the approved budget and cast definitions. Missing template: build it first as a one-pet pilot.
2. **S1 gate.** `grid.py images` of the ten sheets, plus the budget, in one message.
3. **S2 mesh.** For each pet: upload the four views and call `tripo_multiview_to_model` with `smart_mesh`, `Nexus-v2.0-20260801`, `quad: true`, `face_limit: 5000` and `texture: false`. Pass **`right.png` as `left` and `left.png` as `right`**, and log the mapping and file hashes first with `receipt.py mesh <ID> --batch <b>`. Fill the task id and charge with `receipt.py set <ID> <key> '{...}'`. Extract the download with `stage.py unzip`. Then run `stage.py mesh <ID> --glb <mesh.glb>`, which runs `silhouette_qa.py`, the clay limb renders and the foot slices. Count the limbs, write `qa/limb-check.json`, and re-run with `--limbs qa/limb-check.json` for `gate.py mesh`. Use `stage.py stray` when the QA reports a detached sliver part.
4. **S3 gate.** `grid.py qa` of all ten. A view below 0.85 gets one free Chrome Retry Selection, or the pet is held.
5. **S4.** Run the MCP texture at 2K with lighting removed, then export the FBX. Record each paid call with `receipt.py add`.
   - Run `stage.py init <ID> --work <textured dir> --fit y=<studs>`. It finds the FBX and basecolor, reads the surface and writes `studs_per_unit` and the path blocks.
   - Write your judgment (fit note, palette, `studs.colour` and regions, sockets, anchors, regions) as one JSON fragment and run `stage.py settings <ID> merge <fragment.json>`.
   - Run `stage.py studs <ID>`, and optionally `stage.py views <ID>` for textured renders.
   - Rig with `tripo_rig_model` (`topology` from the settings) and download the rigged file to `rig.tripo_rigged`, or to `rig.tripo_rigged_raw` when `rig.fixes` will be used. Then run `stage.py rig <ID> --gate`: fix chain, `convert_rig.py`, deform at the template extremes and cast poses, and `gate.py rig`.
   - It must print `sides ok True` and a rest error near zero. A pose over the limits is broken down by bone pair (`EXPLAIN`). Answer that with a free fix in `rig.fixes` and re-run. `stage.py weights` and `stage.py gaps` show the skin and any see-through.
6. **S5, same pass as S4.** Configure the species animation before the pet leaves the rig step: fill `motion` (idle, gait, both turns, Recovery, one distinct performance per cast slot on the server clock) through `stage.py settings <ID> merge`. Check the feet with `stage.py gait <ID>` (`--search` tunes quadruped_jointed keys, `--write` stores them). Then run `stage.py deform <ID> --only casts` and `make_profiles.py`. A failure is FAIL, needs owner intervention.
7. **S6.** Run `prepare_private.py <dest> --settings ... --rigs ...`. Run `python tools/studio_capacity.py` and launch only on `OPEN`; follow [AGENTS.md](../../../AGENTS.md#parallel-studio-testing-and-main-place-integration) on `REUSE` or `WAIT`. Then call `open_private_test(source_root=<dest>)` with the worker's one agent ID and start Play. Run `play_camera.luau` on the Client. For each pet, record the `move`, `recovery` and `casts` phases of `play_record.luau`, one video each, because capture stops at 30 s. Repeat `casts` until every slot has released. Copy each clip folder to `pet-forge/<ID>/play/<phase>/` right after capture. Build the contact sheet with `stage.py contact <ID>`, which picks frames by marker and release time (the manifest's `creation_timestamp_ms` is the video's zero).
8. **S7 gate.** Supervised mode: one grid and the recordings for the owner. Autonomous mode: run the Play gate on every phase. Call `close_private_test` as soon as the recordings are saved, whatever the verdict.
   - **Client, first:** `require(game.ReplicatedStorage.Shared.BatchReview.PlayProbe)({ species = "<ID>" })`.
   - **Server, then:** `require(game.ReplicatedStorage.Shared.BatchReview.PlayRecord)({ species = "<ID>", phase = "move" })`. Poll `BatchRecordState` until it reads `done`.
   - **Save both outputs:** `ServerStorage:GetAttribute("BatchRecord")` and `workspace.CurrentCamera.BatchProbe.Value`, as `<phase>-rec.json` and `<phase>-probe.json` under `pet-forge/<ID>/play/`.
   - **Repeat** for `recovery`. The `casts` phase is optional in autonomous mode. Abilities belong to the ability overhaul, so their result is information only and never fails the pet.
   - **Then run** `python tools/pet_forge/batch/play_gate.py settings/<ID>.json --move … --recovery … [--casts …] --out pet-forge/<ID>/play/play-gate.json`.
   - **Send the coordinator** the `PLAY_GATE` line and the contact sheet path.
9. **S8 ship.** Follow [Cloud integration](../../../reference-analysis/build/production/pet-batch-autonomous-prompt.md#cloud-integration): `studs_glb.py` and `upload_batch.js` per pet, then `make_cloud_args.py`, the rehearsal with `run_luau.py`, `write_rig_rbxmx.py` and `gate.py checkout`, then the cloud turn and the main-place Play check. Publishing only on the owner's explicit go.
10. **S9.** Update the ledgers and the [Pet Completion Tracker](https://claude.ai/artifact/FhLH7vEeyHHTyaKHzQeLzE) (Claude Docs Sheets connector), run `close_private_test` (Don't Save), then `finish_task`.

## S0 kit sheets runbook

**Before the run**
- Each settings file needs a `kit` block: identity line, form, colour regions, expression, landmarks, margins, the pack render and two construction images that exist on disk, `size_studs` from `designs.json` and `symmetric`. Missing images block the attempt instead of wasting a generation.
- Codex must be signed in, with the `image_generation` feature on in `~/.codex/config.toml`. The script finds `codex.exe` through `Get-AppxPackage OpenAI.Codex`, because WindowsApps refuses directory listing. Set `CODEX_EXE` to override.
- Test plumbing with a stand-in before spending allowance: set `CODEX_EXE` to a `.cmd` that copies an existing sheet to `%3\sheet-raw.png`, and set `PET_KIT_ROOT` to a scratch folder.

**Run**
- `python tools/pet_forge/batch/generate_sheets.py settings/S01.json … --parallel 5 --report D:/Roblox/SuperheroPets/<batch>/s0-report.json`
- Each sheet takes about 50–65 s and 16–22k Codex tokens on the owner's ChatGPT allowance. A pet that uses all four attempts costs about 4 minutes and about 80k tokens. Keep `--parallel` at 10 or fewer.
- Attempts land in `pet-forge/<ID>/kit/attempts/<n>/` and never replace an accepted kit. Folder numbers continue from older kits; the runner counts its four attempts per run.

**Best of four (owner rule, 29 November 2026)**
- Each pet gets up to four sheets. Attempt 1 uses the base prompt. Each later attempt is a fresh retry carrying the measured fixes of the best sheet so far. A sheet that passes every gate ends the run early.
- Each sheet's manifest gets a `selection` block with its measured values and `excess`, the summed distance past the gates (0 means a clean pass).
- The lowest-excess sheet is `selected` when every value is within the tolerance below. The other sheets are `not selected`, and a near miss is `selected (best of run, near the gates)`, not a failure.

  | Measure | Gate | Selected up to |
  | --- | --- | --- |
  | height spread | 3% | 4.5% |
  | ground spread | 1% | 1.5% |
  | front/back width spread, side length spread | 4% | 6% |
  | proportions against `size_studs` | 10% | 20% (design sizes are approximate) |
  | mirror IoU (symmetric pets) | 0.88 | 0.82 |

- These are never selected: a missing or unreadable sheet, views the repack cannot separate, a detached part (unexpected large components), a clearance failure after repacking, or a failed [limb check](#limb-check).
- Only when the best sheet is past the tolerance, or no sheet is usable, is the pet FAIL, needs owner intervention.
- The owner sees each selected sheet and its numbers in the S1 kit grid.
- In the stand-in test with the four real Prismhorn sheets, attempt 2 was selected: every gate passed except proportions, at 18% against the 20% tolerance.

**What each fault means**

| Checker failure | Cause | Handled by |
| --- | --- | --- |
| source cell lacks 8% clearance, within 4% of edge, height_spread, ground_spread | The generator lays out views loosely on its 3:1 canvas | `repack_sheet.py`, with no new generation |
| mirror_iou below 0.88 | After repacking, a profile still has its head turned toward the viewer | Fresh retry with the side-elevation fix |
| front_back_width_spread or side_length_spread above 4% | The views disagree in size | Fresh retry |
| design proportions exceed 10% | The creature is drawn too tall or too squat. Prismhorn came out 18% too narrow for its height. | Fresh retry with the measured direction and target ratio |
| N large components | A part drawn detached, or two views touching | Fresh retry. If the separation is designed, record `expected_large_components` in the kit block. |
| repack: could not find four separate views | Views touch or one is missing | Fresh retry |
| no sheet-raw.png produced | Codex did not save the image. The script first recovers a single new PNG from `~/.codex/generated_images` named in the log. | Fresh retry; read `codex-log.txt` |

**Lessons from the 29 November Prismhorn test**
- Editing the previous sheet made things worse each round, drifting from the faceted toy build toward a smooth cartoon, so retries are fresh generations.
- The generator returns 3:1 regardless of the 4:1 request, so the layout asks for 3:1 and the repack works on any width.
- Most layout failures were artefacts of the checker cutting a loose sheet at equal quarters. Always repack before reading mirror or width numbers.

**After a FAIL** (best sheet past the tolerance)
- Compare the attempts' `sheet-generated.png` files in one strip.
- Write any visual fault into the last manifest's `visual_failures` list, so a later retry carries it.
- Report the pet as FAIL, needs owner intervention. Do not start a fifth attempt without the owner.

## Orchestration

For several pets at once, follow the [orchestration cost rules](../../../reference-analysis/build/production/pet-batch-pipeline.md#autonomous-mode). In short:
- Run a canary first.
- Use Sonnet workers, each running a body-plan family in sequence.
- Workers call `gate.py` after S1, S2 and S4/S5 and run `status.py set` at every stage. They message the coordinator only on a FAIL, an owner decision or a shared-file diff.
- A new body plan adds its own `BodyPlanKinds/<kind>.luau`. Remove the kind from `STUB_KINDS` in `BodyPlanPose.luau` in the same change.
- Workers read Bridge broadcasts at every stage boundary with `python tools/agent_bridge/bridge.py inbox --agent <your ID>`. The coordinator does not repeat broadcasts to each session.

```
python tools/pet_forge/batch/gate.py mesh --id S13 --qa .../qa/silhouette-qa.json --limbs .../qa/limb-check.json
python tools/pet_forge/batch/gate.py rig  --id S13 --convert .../tripo-rig/convert-report.json --deform .../deform.json --deform .../deform-casts.json
python tools/pet_forge/batch/status.py set S13 --stage S4 --state working --credits 130
python tools/pet_forge/batch/status.py show
```

## Limb check

Owner rule (29 November 2026): be strict about extra limbs. `check_views.py` and `silhouette_qa.py` measure outlines and cannot count limbs, so the agent counts them by eye and records the counts.

**Before any paid mesh**, on the chosen sheet:
- In each of the four views, count the legs, feet, wings, arms, tails, fins, tentacles and other paired or radial parts. Compare the counts with the species card and the kit's `anatomy_checks`.
- Check that every pair reads as one pair in every view. Feet drawn side by side in the front and back views must not appear staggered fore and aft in the profiles as two separate pairs, because Tripo then builds both pairs. S13 Haildrum's mesh came back with four legs this way.
- Check that no limbs overlap or line up across views. Radial limbs go on the 45° diagonals, so each orthographic view shows them in clear, mirrored, countable pairs with daylight between them. S28 Inkwake's overlapping arms came back as about 14.
- Reject the sheet on any extra, missing or merged limb, even when every `check_views.py` gate passes. Such a sheet is never `selected`. The next attempt carries the count fix in `visual_failures`.
- Record the counts per view as `limb_check` in the kit `manifest.json`, e.g. `{"front": {"legs": 2, "wings": 2}, ...}`, with `"matches_card": true`.

**After the mesh lands** (before texture or rig spend):
- Count the same parts in the clay top, underside and four side renders.
- Count the toe groups in a top-down slice below 6% of the height.
- A count that differs from the card is FAIL, needs owner intervention, with no further spend. Record the counts in the mesh QA folder.
- **Remedy (owner rule, 29 Nov 2026):** Claude fixes or builds the faulty parts in Blender instead of a second paid Tripo pass. With the owner's approval, the Blender mesh then goes back through the limb check, silhouette QA, texture, studs, rig and gates.

## Conventions

- Game frame: model pivot on the floor, +Y up, rig faces −Z. Quadruped `L` joints sit at +X; avian `L` joints at −X (measured from the current rigs). `convert_rig.py` asserts both the joint and the weighted centroid of every sided bone.
- Tripo bone names are generic (`bone_N`) and its Left/Right labels are wrong for this game's frame. Templates map by position only.
- Studio deletes `tmp-capture-storage` clips after a while: copy each clip's folder out (manifest, pts, mp4) right after `video_capture` stops. Studio does not render local `rbxasset://` SurfaceAppearance maps, so review rigs carry the colour map as `TextureID`.
- Profile angles are degrees `[pitch, yaw, roll]`, authored for `L`; `R` mirrors yaw and roll.
