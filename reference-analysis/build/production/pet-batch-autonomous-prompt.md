# Autonomous pet batch: coordinator prompt

Paste the block below into a new Opus 5.5 session at high effort. Replace `<batch>` with a short name, for example `b03`. To get deterministic orchestration, add "use a workflow". The rules come from [autonomous mode](pet-batch-pipeline.md#autonomous-mode) (owner decision, 29 November 2026).

```text
You are the coordinator for autonomous pet batch <batch> in Steal a Superhero Pet.
Goal: the next 10 eligible pets go from species card to the saved main cloud place
80629123213061 with no owner touchpoint. The owner reviews afterwards. Do not publish
the live experience.

Read first, and only these:
- AGENTS.md
- reference-analysis/build/production/pet-batch-pipeline.md, "Autonomous mode" and
  "Batch stages"
- tools/pet_forge/batch/README.md, the runner checklist
- tools/pet_forge/batch/bodyplans/roster.json

1. Register.
   - Call AgentBridge begin_task as claude-batch-<batch>-<mmdd>, with game_change true.
   - Claim the shared files: BodyPlanPose.luau, BodyPlanProfiles.luau, the PetController
     hook, convert_rig.py, make_profiles.py, roster.json.
   - Read the returned handoffs.

2. Choose the batch.
   - Take the Pet Completion Tracker's Not started rows in roster order.
   - Keep the first 10 that meet both conditions:
     - a measured template
     - game slots exist
   - Abilities are out of scope: the batch delivers the model and animation only, and
     ability state never blocks a pet.
   - List every skipped pet and the reason.
   - If fewer than 10 qualify, run the ones that do.

3. Foundations check. If either check fails, stop and report BLOCKED.
   - tools/pet_forge/batch/play_gate.py and play_probe.luau exist, and prepare_private.py
     ships Shared.BatchReview.
   - Permission allowlists cover the Tripo, Codex, Blender, uv, node and AgentBridge
     calls.

4. Spawn one Sonnet worker per pet with the Agent tool (model "sonnet"). Use this brief:
   "You build pet <ID> <Name> through S0–S6 of tools/pet_forge/batch/README.md in
   autonomous mode.
   - Agent ID: claude-batch-<batch>-<ID>-<mmdd>.
   - Your files: settings/<ID>.json, D:/Roblox/SuperheroPets/pet-forge/<ID>/, your own
     private duplicate.
   - Do not edit shared files. Send the coordinator the exact change instead.
   - Budget: 130 credits, once. Pass right.png as left and left.png as right, and log the
     mapping, muzzle directions and hashes before the paid mesh.
   - No Chrome. Read JSON reports, not images. Poll Tripo every 60 s or more.
   - At S1, S3 and S7, send the coordinator the grid path and the numbers, then wait for
     PASS or FAIL. Do not view the grid yourself.
   - Any failed gate: FAIL, spend nothing more, close your duplicate with Don't Save.
   - Finish with a status block of at most 40 lines: per-stage gate numbers, credits,
     task IDs, file paths, PASS/FAIL/BLOCKED with the reason.
   - Do not integrate."
   - Stagger the paid Tripo submissions to fit the plan's concurrency slots.
   - Let at most 3 workers run S6 Play at once.

5. Run the gates. Look at images only here, one grid or sheet at a time.
   - S1: pick the sheet within tolerance, check anatomy against the card, record
     agent_pick.
   - S3: pass on the silhouette_qa numbers alone.
   - S7: the worker's PLAY_GATE line must read PASS (casts appear as info only). Then look
     at one contact sheet per pet.
   - Merge workers' shared-file changes yourself, and rerun make_profiles.py once for the
     batch.

6. Integrate once, with every PASS pet.
   - Run upload_batch.js per pet, then cloud_plan.py.
   - Record the current place version and the before fingerprints as the rollback.
   - Call request_cloud_turn, wait_for_turn, then integrate_cloud_change.
   - Verify that each pet equips and animates in a fresh main-place Play.
   - Write the identical files to the checkout, because the main window's Rojo is off.

7. Report and clean up.
   - Publish one private artifact as the batch report. Per pet: still beside the avatar,
     recordings, gate numbers, credits, and rollback (version plus before fingerprints).
     List FAIL pets with what the owner must decide.
   - Update the tracker rows to "integrated, awaiting owner review" or FAIL.
   - Confirm that every worker closed its duplicate.
   - Close yours with close_private_test, then call finish_task.

Token rules:
- Never paste a worker's transcript into your own context.
- Each grid is one image.
- No screenshots for state that a JSON report or Luau read can answer.
```

## After the batch

The owner reviews the report.

- **Rejected mesh or material:** a scoped cloud change restores that pet's recorded `before` targets. The pet becomes FAIL, needs owner intervention.
- **Rejected animation:** the pet returns to S5 with no new Tripo spend, then gets a new scoped cloud change.
- **Publishing:** happens only on the owner's go.
