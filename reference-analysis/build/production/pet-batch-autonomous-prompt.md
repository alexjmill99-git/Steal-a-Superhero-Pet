# Autonomous pet batch: coordinator runbook

This file is the whole brief for an autonomous pet batch ([autonomous mode](pet-batch-pipeline.md#autonomous-mode), owner decision, 29 November 2026). It carries the lessons of the 13-pet template pilot ([handoff](template-pilot-handoff.md)). Improve it here when a batch teaches something, not in the prompt.

## Start a batch

Paste this into a new **Sonnet 5.5** session at high effort. The coordinator mostly reads JSON and runs scripts. It hands the judgement calls to short Opus subagents, so quality stays where it was at a fraction of the tokens. Those calls are the sheet and contact-sheet looks, Play stills, FAIL diagnosis and everything under [Escalate to Opus](#escalate-to-opus).

```text
Coordinate autonomous pet batch <batch> (10 pets) by following
reference-analysis/build/production/pet-batch-autonomous-prompt.md.
```

- To name the pets yourself, add `Pets: S05, S06, ...`.
- For a different batch size, change the number.
- For a batch over 10, add "use a workflow". Worker results then come back as small structured results instead of piling up in the coordinator's conversation.
- Start every batch in a fresh session. A long coordinator conversation gets summarised, and each summary is expensive.
- Before starting, allow the Tripo mesh, texture and rig tools in that session's permission settings for the batch's budget. Workers run as subagents of the coordinator and use its permissions. An approval relayed from another session never passes a session's permission check.

### One-time setup (owner)

- **Permissions.** Add these to `permissions.allow` in `.claude/settings.local.json` once. Agents never edit permission settings themselves.
  - **Tripo:** `mcp__tripo__tripo_create_image_upload_grant`, `mcp__tripo__tripo_multiview_to_model`, `mcp__tripo__tripo_texture_model`, `mcp__tripo__tripo_rig_model`, `mcp__tripo__tripo_export_model`, `mcp__tripo__tripo_get_model_task`, `mcp__tripo__tripo_get_model_task_progress`, `mcp__tripo__tripo_get_model_asset`, `mcp__tripo__tripo_get_model_export`.
    - Only mesh, texture, rig and export can spend credits.
    - Text-to-model and the other paid tools stay behind a prompt.
  - **Bridge:** `mcp__AgentBridge__begin_task`, `open_private_test`, `close_private_test`, `request_cloud_turn`, `wait_for_turn`, `integrate_cloud_change`, `reconcile_cloud_change`, `release_cloud_turn`, `request_studio_pass` and `finish_task`, each written with the `mcp__AgentBridge__` prefix.
  - **Shell:** `Bash(blender:*)`, `Bash(node tools/pet_forge/batch/upload_batch.js:*)`, `Bash(uv run tools/pet_forge/batch/run_luau.py:*)`, `Bash(python tools/pet_forge/batch/:*)`, `Bash(python tools/studio_capacity.py:*)`, `Bash(rojo build:*)`, `Bash(codex:*)`.
- **Credits.** Check the Tripo Studio balance covers the batch, at 130 credits per pet.
- **Bridge code.** Nothing to restart: each new session starts its own Agent Bridge process from the checkout.

## Coordinator steps

The goal is that the batch's pets go from species card to the saved main cloud place `80629123213061`, with the owner reviewing them afterwards. Never publish the live experience.

**0. Read, and only these:**
- `AGENTS.md`
- [pet-batch-pipeline.md](pet-batch-pipeline.md): "Autonomous mode", including "Orchestration cost rules", and "Batch stages"
- [`tools/pet_forge/batch/README.md`](../../../tools/pet_forge/batch/README.md): the runner checklist, "Limb check" and "Orchestration"
- [`bodyplans/roster.json`](../../../tools/pet_forge/batch/bodyplans/roster.json)
- this file

**1. Register.**
- Call AgentBridge `begin_task` as `claude-batch-<batch>-<mmdd>` with `game_change` true.
- Claim the shared files: `BodyPlanPose.luau`, `BodyPlanCore.luau`, `BodyPlanProfiles.luau`, the `PetController` hook, `CompanionMotion.luau`, `convert_rig.py`, `make_profiles.py`, `roster.json` and `code.project.json`.
- Read the returned handoffs.

**2. Choose the batch.** Skip this step if the prompt names the pets.
- Walk `roster.json` in roster order, using the tracker ([Pet Completion Tracker](https://claude.ai/artifact/FhLH7vEeyHHTyaKHzQeLzE)) and `reference-analysis/build/pet-atlas/designs.json`.
- Take pets that meet all of these:
  - a `measured` template
  - a species card, a size and game slots
  - a tracker row still Not started
  - no rig already in the cloud. Read the cloud `BodyPlanProfiles` keys, a read-only Luau call.
- Abilities are out of scope: the batch delivers the model and animation only, and no Niagara work.
- List every skipped pet with its reason.

**3. Foundations check.** Stop and report BLOCKED if either fails.
- `play_gate.py`, `play_probe.luau`, `gate.py` and `status.py` exist, and `prepare_private.py` ships `Shared.BatchReview`.
- This session may call the Tripo mesh, texture and rig tools, Codex, Blender, uv, node and the AgentBridge tools. Read `.claude/settings.local.json` and compare it with [One-time setup](#one-time-setup-owner). If a rule is missing, report BLOCKED with the missing rules for the owner to add, and spend nothing.

**4. Canary.**
- Run the first pet of the batch's largest family through S0–S6 alone, before any fan-out.
- Settle every open item that `roster.json`'s `measured_on` notes record for the canary's template, through an Opus subagent ([Escalate to Opus](#escalate-to-opus)). Fix the template before the other pets use it.
  - Example: the quadruped_jointed default hind-leg flex signs sink S01's swinging hind foot about 0.26 studs.
- Fix every tool bug the canary hits in the shared tools.

**5. Fan out.**
- Use at most 4 Sonnet workers (Agent tool, model `sonnet`), whatever the batch size. Studio Play and Tripo concurrency are the limits, so a bigger batch gives each worker more pets instead of adding workers.
- Each worker runs one body-plan family in sequence, and splits a large family across two workers.
- For a batch over 10, integrate the first 10 that pass once they are ready, while the workers continue. Finished pets then reach the cloud sooner, and a mid-batch problem doesn't hold back the rest.
- Brief each worker in one line:
  `Build pets <IDs> following the "Worker brief" section of reference-analysis/build/production/pet-batch-autonomous-prompt.md. Batch <batch>, family <family>.`
- Stagger paid Tripo submissions, about 3 at once. At most 3 workers run S6 Play at once.

**6. Gates and shared files.**
- Read `status.py show` and each pet's `gates.json`, never worker transcripts.
- Send each visual call to an Opus subagent (Agent tool, model `opus`) with the image path and the card, and keep only its verdict. The images never enter the coordinator's context.
  - **S1:** the selected sheet. Check anatomy and limb count against the card, then record `agent_pick`.
  - **S7:** one contact sheet per pet. Check the material, that nothing is detached or clipping, and that the silhouette reads beside the avatar.
- Send a FAIL that needs diagnosis to an Opus subagent too.
- Merge workers' shared-file diffs yourself only when they are trivial: a data row, a constant or a one-line guard. Send any other diff to an Opus subagent ([Escalate to Opus](#escalate-to-opus)). Then rerun `make_profiles.py` once for the batch.

### Escalate to Opus

The coordinator runs the written steps. Hand these to an Opus subagent (Agent tool, model `opus`) and act on its answer:
- **Shared-file diffs:** any diff to `convert_rig.py`, `make_profiles.py`, `BodyPlanPose.luau`, `BodyPlanCore.luau`, `PetController` or `CompanionMotion.luau` that changes logic. Brief the subagent with the diff, the worker's reason and the files. It merges the change, reruns the converter regression on S01 or the affected pilot, and reports.
- **Template questions:** the canary's open template item, and any template default a worker wants changed.
- **Anything outside this runbook:** an error the runbook doesn't name, a tool that behaves differently from its description, a capacity or memory problem that WAIT doesn't clear, or two rules that conflict. Pause the affected step, keep independent steps running, and brief the subagent with what happened and what the runbook says.

Keep each brief to the facts and the file paths. The subagent's answer replaces your own judgement on that point. Pass anything that needs the owner on to the owner.

**7. Integrate the PASS pets.**
- Follow [Cloud integration](#cloud-integration).
- Put at most 10 pets in one cloud turn. A plan takes at most 64 targets, and the 180 s turn has to cover the main-place Play check of every pet in it.
- A larger batch integrates in several turns. Each turn has its own rollback record.

**8. Report and clean up.**
- Publish one private artifact as the batch report. For each pet, include:
  - its still beside the avatar
  - its recordings
  - its gate numbers
  - its credits
  - its rollback: the place version plus the before fingerprints
- List FAIL pets with the decision the owner must make.
- Update the tracker rows to `integrated, awaiting owner review` or FAIL.
- Add a line to this file for anything the batch taught.
- Run `python tools/studio_capacity.py --close-stale` and confirm that no worker window remains.
- Call `close_private_test`, then `finish_task`.

**Token rules**
- Never paste a worker's transcript into your own context.
- Images go to Opus subagents, shrunk to about 1024 px on the long side first. Each grid or sheet is one image.
- Take no screenshot for state that a JSON report or a Luau read can answer.
- Run long Luau through `run_luau.py --out`, never by pasting it into `execute_luau`.
- Collect owner questions into one ask at the end.

## Worker brief

You build the pets named in your prompt through S0–S6 of the [runner checklist](../../../tools/pet_forge/batch/README.md#runner-checklist) in autonomous mode. Do not integrate.

- **Identity.** Use one bridge agent ID, `claude-batch-<batch>-<family>-<mmdd>`, and one private duplicate for all your pets.
  - Before every `open_private_test`, run `list_roblox_studios` and `python tools/studio_capacity.py` (OPEN / REUSE / WAIT).
  - Close the duplicate as soon as each Play pass ends.
- **Files.**
  - Yours: `settings/<ID>.json`, `D:/Roblox/SuperheroPets/pet-forge/<ID>/`, and your family's `src/shared/Pets/BodyPlanKinds/<kind>.luau`.
  - For any other shared file, send the coordinator the exact diff and never edit it yourself.
- **Budget.** 130 credits per pet, once. Record every paid call in `tools/pet_forge/species/<ID>-receipts.json`.
- **Tripo slot swap.** Pass `right.png` (muzzle left) as `left` and `left.png` (muzzle right) as `right`. Log the mapping, the muzzle directions and the hashes before the paid mesh.
- **Limb check.**
  - Count the legs, feet, wings, tails and radial parts in every kit view, and again on the clay mesh, against the card. Record `limb_check`.
  - A mismatch is a FAIL.
  - Put radial limbs on the 45° diagonals.
- **Size from the creature.** Large animals are large pets, so set `fit_studs` from the card and `designs.json`.
- **Cheap reads.**
  - No Chrome. Read JSON reports, not images.
  - Make the first Tripo check at the typical finish time (about 2–3 min for a mesh, about 1 min for texture or rig), then every 60 s.
  - Shrink any image to about 1024 px on the long side before anyone looks at it.
  - Run long Luau through `run_luau.py --out`.
- **Gates.** Run `gate.py sheet|mesh|rig` at each stage, then `status.py set <ID> ...`.
  - PASS and DEVIATION carry on without a message.
  - On a FAIL, spend nothing more on that pet. Message the coordinator in at most 15 lines, then continue with your next pet.
  - A structural defect, such as an extra, missing or merged limb, is a FAIL for the owner. Do not run a second Tripo pass or a Blender rebuild without the owner.
- **Checkpoints.** At S1 and S7, message the coordinator the selected sheet or contact-sheet path plus the numbers, then wait for PASS or FAIL.
- **Known traps.**
  - A flying atlas species needs `motion.hover.studs`. 0 is valid. Without it, the pet follows at the Atlas Flying height of 1.45.
  - `make_profiles.py` needs a minimal distinct entry for every listed cast.
  - Cast keys are full action IDs.
  - Avoid kit prompts like "round thick discs" on toe pads: Tripo models them as separate pieces.
  - Put every BlockArt anchor the pet needs, such as limb-tip trail anchors, in settings `rig.anchors`, so the converter writes it. Integration builds the rig from the review rig, so an anchor added later by hand is lost.
  - Put any `PetPassiveCatalog` change in settings `rig.catalog_line` as `{"from": <cloud line>, "to": <new line>}`, and send the coordinator the checkout diff.
- **Finish.**
  - Send a status block of at most 40 lines: per-stage gate numbers, credits, task IDs, file paths, and PASS, FAIL or BLOCKED with the reason.
  - Confirm that no window under your ID remains.

## Cloud integration

The scripts do the work. They were tested on S28 and S53 in a private copy on 29 Nov 2026: they rebuilt both pilots' hand-made rigs within 0.0005 studs, and a rollback-then-integrate cycle verified cleanly. Up to 10 pets go in one group.

1. **Stud-scale rig and uploads, per pet.** Roblox imports an uploaded GLB at Blender scale and drops unweighted socket bones, so the cloud rig is built from a stud-scale GLB:
   - `blender -b -P tools/pet_forge/batch/studs_glb.py -- tools/pet_forge/batch/settings/<ID>.json`
   - `node tools/pet_forge/batch/upload_batch.js tools/pet_forge/batch/settings/<ID>.json`
2. **Plan.**
   - Run: `python tools/pet_forge/batch/make_cloud_args.py D:/Roblox/SuperheroPets/pet-forge/<batch>/cloud-<n> --agent <your id> --label "<words>" <IDs>`
   - It writes:
     - `cloud-turn-args.json`, with one target each for the rigs, the profile rows and the catalog lines
     - `rollback-<ID>-args.json` per pet
     - `rehearse.luau`
     - the Play-check files
   - The plan follows every rule the pilot learned: a neutral title, no `play_check`, no trailing `return`, existing paths, row-scoped edits, and a clone-require edit check.
   - The rig builder, `rig_build.luau`, keeps every imported bone with its imported rotation and recreates only the missing sockets. Rebuilding weighted bones without their imported rotation is what scrambled S55 in the cloud.
3. **Rehearse.** Run it in your private copy, then write the checkout files and gate them:
   - `uv run tools/pet_forge/batch/run_luau.py --agent <id> <dir>/rehearse.luau --out <dir>/rehearsal.json`
   - `python tools/pet_forge/batch/write_rig_rbxmx.py <dir> <dir>/rehearsal.json`
     - It writes each text `.rbxmx` and its `code.project.json` mapping, matching the cloud build.
   - `python tools/pet_forge/batch/gate.py checkout --id <batch>`
     - It catches a binary rig, a mistyped pivot or a failing `rojo build` before anyone else's build breaks.
4. **Turn.**
   - Close and reopen your private copy, so the bridge checks the plan against the new checkout.
   - Run: `uv run --with "mcp==1.30.0" --with "psutil==7.2.2" --with "filelock==3.32.7" python tools/agent_bridge/bridge.py workflow request_cloud_turn --input <dir>/cloud-turn-args.json`
   - Then call `wait_for_turn` and `integrate_cloud_change`.
   - The bridge writes a version note made of words only. If Roblox still rejects the note, the bridge rereads the saved place and records the save itself. Reconcile by hand only if it reports `uncertain`.
5. **Main-place Play check.** Request a studio pass, then:
   - start Play in the main place;
   - `uv run tools/pet_forge/batch/run_luau.py --agent <id> --main --turn <request id> --mode Server <dir>/play-seed.luau`
   - `... --mode Client <dir>/play-probe-1.luau --out <dir>/probe-1.txt`, and `play-probe-2.luau` for pets 6–10
   - stop Play at once. A forgotten main-place Play blocks every agent's integration preflight.

   Each pet line must read PASS: the rig spawned, its bones move, its pivot is within 0.15 studs of its hover, and no block art shows.
6. **Stills.** Bone numbers alone missed S55's scrambled mesh. An Opus subagent takes one main-place Play still per pet (seed, `screen_capture` at scale 0.5) in its own short studio pass. It returns only a verdict per pet: material and shape as reviewed.
7. **Rollback.** A rejected pet goes back out with its `rollback-<ID>-args.json` through the same turn flow.

## After the batch

The owner reviews the report.

- **Rejected mesh or material:** run that pet's `rollback-<ID>-args.json` through a cloud turn. The pet becomes FAIL, needs owner intervention.
- **Rejected animation:** the pet returns to S5 with no new Tripo spend. Its corrected profile row then goes in as a new scoped cloud change.
- **Publishing:** happens only on the owner's go.
