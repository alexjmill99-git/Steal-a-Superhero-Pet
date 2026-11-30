---
name: pet-forge
description: Build or rebuild a Steal a Superhero Pet companion from a reference-only turnaround through Tripo Studio MCP generation (Chrome only for free regional retries), UV stud texturing, continuous skinning, private Play review and scoped main-place integration.
---

# Pet forge

Use the Prismhorn kit 7 workflow for every new or rebuilt pet. The owner approved the finished follower and all five autonomous casts on 28 November 2026. Follow the [production runbook](../../../reference-analysis/build/production/tripo-pet-pipeline.md) and the [ability workflow](../pet-ability-build/SKILL.md).

1. Start the sheet from the species card and two approved gameplay construction images. Use explicit anatomy, depth, markings and named openings. Preserve the accepted four-view sheet and record which revision the owner selected.
2. Run Tripo mesh and texture generations through the Tripo Studio MCP (P2 `Nexus-v2.0-20260801`, `smart_mesh`, `quad: true`, `face_limit: 5000`, `texture: false` for the mesh). Ask for kit approval and the species budget in one message, using the known P2 Quad price. Render clay views and IoU locally with `tools/pet_forge/silhouette_qa.py` rather than with screenshots, and show the owner only a mesh that passes. Use Chrome only for a free **Edit Mesh → Retry Selection** on a local defect, because MCP retries are charged. Keep the selected Quad FBX and the raw Tripo texture.
   - **Profile slots are swapped relative to the kit names.** Pass `right.png` (muzzle points left) as `left` and `left.png` (muzzle points right) as `right`.
   - Record the mapping in the ledger. The other way round produces a second face at the back end, which shows up as a failing back-view IoU.
   - **Count limbs strictly before paying and after the mesh lands.** IoU and `check_views.py` cannot see a limb count. A sheet whose profiles stagger one pair of feet produced a four-legged bird (S13, 29 Nov). An octopus sheet with overlapping arms produced about 14 arms (S28). Follow the [limb check](../../../tools/pet_forge/batch/README.md#limb-check) and reject any mismatch with the species card.
   - [Slot table and MCP steps](../../../reference-analysis/build/production/tripo-pet-pipeline.md#2-generate-and-correct-shape-in-tripo)
   - Run mechanical generation inline or on a Sonnet agent with a short brief. Don't use two full-model agents driving a browser.
3. Freeze the approved mesh and UVs. Send shape adjustments to Tripo. Apply the regional square-stud finish to Tripo's texture through color, tangent-space normal and roughness maps. Show the actual textured model to the owner and identify any remaining differences.
4. Bind a continuous skin with normalized weights and the species' named bones. Verify the rest surface and UVs against the approved source. Put cast sockets on the posed anatomy. Match scale, orientation and floor pivot to the game. **In the same step, configure the species animation.** Every new or rebuilt pet ships with its own animation, never with poses inherited from an earlier rig.
   - Author idle, the travel gait (or flight or swim), turns in both directions, the Recovery role and a distinct physical performance for every cast slot.
   - Give the species a motion profile: the settings `motion` block, built by `make_profiles.py` into `BodyPlanProfiles` and driven by `src/shared/Pets/BodyPlanPose.luau`. A new body plan adds its own motion kind module, `src/shared/Pets/BodyPlanKinds/<kind>.luau`. `Kit7Poses.luau` keeps only the two hand-authored species, S01 and S02.
   - Key the performances to the server cast clock and each move's beats.
   - Review the widest stride, fold and cast extremes on the skinned mesh before Play.
   - [Animation contract](../../../reference-analysis/build/production/tripo-pet-pipeline.md#author-the-species-animation)
5. Use AgentBridge and native Studio Play in a disposable copy. Record the equipped follower with its new animation idling, moving, turning both ways and casting against real targets. Verify the material on the follower and each autonomous release and resolution. Use direct Studio recording tools. Keep the reviewed files and their identities with the species.
6. Once the owner approves the recording for integration, use the reviewed mesh, maps, animation, poses and sockets in the mapped rig and main place. Verify persistent assets in a fresh Play session and save through AgentBridge. Close the private copy and record the version.

For several pets at once, run the [ten-pet batch pipeline](../../../reference-analysis/build/production/pet-batch-pipeline.md). Its settings files, body-plan templates and scripts in `tools/pet_forge/batch/` carry the per-pet decisions. In supervised mode the owner reviews grids at four gates. In [autonomous mode](../../../reference-analysis/build/production/pet-batch-pipeline.md#autonomous-mode), an Opus coordinator and Sonnet workers replace those gates with automated ones. They integrate every passing pet, and the owner reviews afterwards with a recorded rollback for each pet. In that mode, steps 1, 3, 5 and 6 above take their approval from the gates. The coordinator runbook, which includes the worker brief and the two-line start prompt, is [pet-batch-autonomous-prompt.md](../../../reference-analysis/build/production/pet-batch-autonomous-prompt.md).

Use the [species handoff](../../../reference-analysis/build/production/pet-rebuild-handoff.md) for scale and anatomy and the [reference study](../../../reference-analysis/parity/pet-reference-3.md) for construction and panel finish. An explicit owner decision selects the accepted candidate. Record exceptions with the measured result.
