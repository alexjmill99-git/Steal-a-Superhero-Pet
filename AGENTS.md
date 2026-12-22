# Steal a Superhero Pet

Run Tripo mesh and texture generations through the **Tripo Studio MCP**, which draws on the same credit pool at the web price. Upload the four views, run `tripo_multiview_to_model`, fetch the GLB from `tripo_get_model_asset`, and render clay views and silhouette IoU locally with `tools/pet_forge/silhouette_qa.py` in headless Blender. Settings:

- `family: smart_mesh`
- `model_version: Nexus-v2.0-20260801` (P2)
- `quad: true`
- `face_limit: 5000`
- `texture: false`

Use the owner-approved P2 Quad price of 100 credits as the quote unless Tripo announces a change. Choose **Quad** for rig sources and export the FBX with `tripo_export_model`.

Free retries do not apply through the MCP, where a retry is a paid new job. For a localized P2 mesh blemish, open that model in the Tripo Studio web workspace in Google Chrome. Use the free **Edit Mesh → Retry Selection** there and keep Chrome to that targeted step. Inspect the repaired area from several angles and keep the best version. Re-read the balance after each retry and stop if it changes. Use Chrome for nothing else in Tripo. Meshes generated through the MCP do not appear in the web workspace, so this retry cannot reach them.

For a difficult case that Tripo gets wrong, such as an extra, missing or merged limb or a structural defect, Claude builds or fixes the mesh in Blender rather than paying for another Tripo pass (owner rule, 29 Nov 2026). Keep the Tripo surface wherever it is right, edit only the faulty parts and show the owner the result. Once the owner approves, the Blender mesh goes back through the pipeline: limb check, silhouette QA, texture, studs, rig and gates. A second Tripo mesh needs the owner's explicit approval.

Tripo's profile slots are swapped relative to the kit file names. Pass `right.png` (muzzle points left) as `left` and `left.png` (muzzle points right) as `right`. Before every paid generation, record the slot-to-file mapping and each image's muzzle direction. After generation, a back-view IoU below 0.85 or a face at the rump means rejection. Apply this rule even when a request names the slots the other way. Say so in the reply. [Slot table](reference-analysis/build/production/tripo-pet-pipeline.md#2-generate-and-correct-shape-in-tripo)

Count every limb and appendage against the species card before each paid generation and again on the mesh (owner rule, 29 Nov 2026). In each view of a candidate kit sheet, count the legs, feet, wings, arms, tails, fins and radial parts. A pair drawn side by side in the front and back views must not appear staggered into two pairs in the profiles. Reject a sheet with any extra, missing or merged limb even when `check_views.py` passes. After generation, count the same parts in the clay top, underside and four side views, and the feet in a top-down slice below 6% of the height. A mismatch means rejection. Record the counts per view as `limb_check` in the kit manifest and the mesh QA. Place radial limbs on the 45° diagonals so that no view stacks them. [Limb check](tools/pet_forge/batch/README.md#limb-check)

Every new or rebuilt pet follows the owner-approved Prismhorn kit 7 method. Start the four-view sheet from the species card and two gameplay construction references. Keep the owner's selected sheet, send shape corrections to Tripo, generate the Tripo texture, and apply regional square studs to its UV color, normal and roughness maps. Bind the approved continuous mesh, verify the rest shape, and record its movement and autonomous casts in private Studio Play. For a single pet built outside a batch, show the actual finished still and Play recording to the owner and integrate the reviewed mesh, material and animations through AgentBridge after approval. A batch run under the [autonomous batch mode](reference-analysis/build/production/pet-batch-pipeline.md#autonomous-mode) instead integrates every pet that passes all automated gates and gives the owner the stills and recordings afterwards, with a recorded rollback for each pet (owner decision, 29 November 2026). Publishing the live experience still waits for the owner's go. Track each paid stage against the owner's species budget. [Pet-forge skill](.agents/skills/pet-forge/SKILL.md) · [Production runbook](reference-analysis/build/production/tripo-pet-pipeline.md)

When there is insufficient information about a feature that should follow *Steal a Superpower!*, ask the user to enter the original superhero game and record that feature. Check the footage and timestamped analysis already in this workspace first. Tell the user the exact starting state, actions and before/after values or screens that would settle the question.

Keep an unverified reference behavior marked as open. A prototype assumption may help compare designs, but it does not establish how the original works. A direct design decision from the user governs the new game. Continue work on independent features with sufficient evidence.

For a run with several pets, follow the [orchestration cost rules](reference-analysis/build/production/pet-batch-pipeline.md#autonomous-mode):
- Run a canary pet through the whole pipeline before fanning out.
- Use Sonnet workers that each run a body-plan family in sequence.
- Workers record stage verdicts with `gate.py` and status with `status.py`, and message the coordinator only on a FAIL, an owner decision or a shared-file change.
- Each motion kind lives in its own `src/shared/Pets/BodyPlanKinds/<kind>.luau`, owned by the worker who authors it.

## Pet abilities and visual effects

“Pet” is the companion’s role. The roster can include any kind of creature. Use original mythical beings, monsters, living constructs, spirits and invented lifeforms alongside animals. Give unfamiliar body plans a place from the early packs onward. As players progress, make the power visible in the creature’s silhouette and the way it carries itself. Compare an early and later unlock beside the same avatar with names, rarity colors and effects hidden. [Creature design and progression](reference-analysis/build/pet-atlas/README.md#creature-variety-and-visible-power)

Use PetReference3 as the visual target for new and rebuilt pets. Model layered contours, overlapping plates and a physical expression into the Tripo source. Match square stud relief and smooth trim by anatomical region. Preserve the species pack palette and oversized proportions. Stage each lineup beside a human-sized avatar. Prismhorn towers over the avatar, Springback reads through its length, and Echowing through its wingspan. Scale the carrier, bones, sockets, shadow and label clearance together. Size each pet from its creature (owner rule, 29 Nov 2026). Large animals are large pets, several times the player's height and roughly a third to a half of real-life size, and each large species gets its own size. S27 Deepcall's whale is 20 studs long. [Size by species](reference-analysis/build/pet-atlas/README.md#size-by-species) Check the live world and collection portrait. [Timestamped pet study](reference-analysis/parity/pet-reference-3.md)

Give each species a physical way to show attention and expression. Model the eyes, lids and muzzle where its anatomy calls for them. A masked construct might incline its whole faceplate and narrow an opening over an inner lens. Show that construction in the four kit views and check its depth in profile and its expression during a turn at follower distance. Existing face art supplies design reference for rebuilds.

Creating or rebuilding a pet includes authoring animation for that individual species. Give it an idle, travel gait or swim, directional turn, recovery and a distinct physical performance for each available cast. Choose which joints initiate the motion from the animal’s anatomy and its signature ability. Verify the animations on its equipped follower in native Play and record them with its model review.

Unreal Engine Niagara is mandatory for every new or reauthored pet ability effect, every mob and boss attack effect and every standalone game effect. Follow the [game-vfx skill](.agents/skills/game-vfx/SKILL.md) to author the Niagara System, bake its output and verify it in Roblox Studio Play. For pet casts, pair it with [pet-ability-build](.agents/skills/pet-ability-build/SKILL.md) so the visual release, path and contact agree with the rig and combat result. For mob and boss casts, pair it with [gameplay-build](.agents/skills/gameplay-build/SKILL.md) and the [enemy runtime contract](reference-analysis/build/phases/12-enemy-runtime-contract.md) so the effect lands on the server cast clock and never hides the ground warning.

Every new or revised ability combines temporary three-dimensional geometry with visible Niagara VFX. Give the geometry a recognizable silhouette and motion specific to the ability. Give the Niagara layer a separate job at the source, along the path and at contact or decay. Both layers follow the server cast clock and footprint. Visual geometry is noncolliding and expires with its cast. In Studio Play, check both layers at combat distance through wind-up, peak and tail, including reduced effects. Compare the result with a different ability at the same camera angle.

Declare which parts of each ability stay attached to the caster, which fly independently after release, and where each impact is planted. Look up the casting owner's hand or the particular team pet's posed socket every frame for attached effects. Check moving manual and autonomous casts in Play. A returning grab must meet the moving caster, with its damage swept along the same return path as its visible head.

## Pet card portraits

Display every in-game pet portrait as a tall, rounded trading card. Use 4:5 width to height in inventory, Index, shop, starter and pen views, and 2:3 for pack backs, reveals and receipts. Fit the card inside its slot so even a square slot or an unavailable portrait keeps the rectangular card silhouette. Use the shared card renderer. Apply foil over the full scenic artwork and keep the signature ability as its own layer above the art so its intensity can follow the pet's evolution.

Carry the casting limb through release. Start its swing during wind-up, open one dominant move-specific shape from the posed socket, then let thinner, dimmer details separate from that shape along its path. A planted eruption may send the motion down into the ground before its crown opens. Keep the damaging footprint legible from the first damaging frame. In Studio Play, scrub the frames immediately before and after release and replay them at gameplay speed. Check the hand or pet socket, the dominant shape, the first separated detail and the final tail at full and reduced effects. Use [Slugger E and Echowing E](reference-analysis/evidence/echowing-e-crest-comparison.mp4) as the motion reference.

For mobs and guardians, carry the posed weapon into one moving front on the accepted server beat. Leave the ring centre, gap between parallel lanes and escape edge readable. Reduced Effects keeps the weapon cue, physical head, first wake and baked Niagara art. Record a native field move and a guardian move at the same angle and check a miss, a later beat and an interruption. [Enemy cast authoring and review](reference-analysis/build/vfx-authoring.md#mob-and-guardian-cast-motion)

## All world-space UI

Give every world-space UI element an explicit, finite maximum viewing distance suited to its object and purpose. Keep its apparent size proportional to the object as the camera backs away, then hide it at the cutoff. Disable distance-based enlargement. This applies to enemy and pet labels, combat text, signs, prompts, prices, timers, waypoints and any future UI attached or projected onto a world position, including temporary effects and previews.

For a `BillboardGui`, use a stud-sized root with zero pixel offsets in `Size`. For a `SurfaceGui`, keep the physical face and pixel density fixed. Set `MaxDistance` on both. Give custom prompt artwork the same visual policy and set the interaction range separately. Inspect two camera distances and cross the cutoff in native Play. Use the [world UI distance table](reference-analysis/build/phases/03-ui-work-orders.md#world-ui-distance-and-sizing) for starting values and the audit procedure.

## Phase acceptance

Each phase must match the build quality shown for its scope in the reference game. Before presenting it for approval, pair timestamped reference frames with native Studio views at comparable avatar scale, camera angle, occupancy and state. Check the details that a player actually sees or uses. For a world route, walk it in Play and compare the entrance, encounter and reward views. For a menu or gameplay phase, exercise the same interaction and compare its before and after states. Fix visible or functional shortfalls in that phase. Mark unverified comparisons open and leave approval to the owner.

## Parallel Studio testing and main-place integration

These rules apply to every Claude and GPT session, including workers and resumed tasks. Agents may open their own disposable local duplicates in separate Studio windows for development and Play tests. Start from the current project, name each copy for the agent and task, and keep it under `D:\Roblox\SuperheroPets\`. Keep the intended changes reproducible from claimed source files or a scoped model or edit script so they can be applied to the current game.

Studio windows and machine memory are limited. Studio prompts or refuses past an unknown number of instances, and launches hang in `opening` when RAM runs short. Before every `open_private_test`, call `list_roblox_studios` and run `python tools/studio_capacity.py` (owner rule, 29 Nov 2026). It counts Studio windows against a cap of 10 including the main cloud place, requires 10 GB free RAM and CPU below 90%, and matches each duplicate to its bridge owner.

- **OPEN**: open your duplicate.
- **REUSE**: a leftover duplicate from a finished, closed or untracked owner, or an extra launch, holds a slot. Run `python tools/studio_capacity.py --close-stale` to discard leftovers without saving, then check again.
- **WAIT**: do not launch. Continue work that needs no Studio, then check again after a few minutes. If you're still waiting after 15 minutes, report it to your coordinator or the owner. Never close a window whose owner is still working, even when the report calls that owner quiet.

Keep one duplicate per agent. A worker running several pets or stages keeps one bridge agent ID, so `open_private_test` reuses its open window. Close it before reopening for a fresh snapshot, rather than starting a new ID and a second window. Open the duplicate only when commands are ready, and close it as soon as testing ends, not at the end of a long task.

Use AgentBridge `open_private_test` to build a snapshot of the project's mapped sources or open a prepared place in scratch. This tool opens or reuses your duplicate without a shared turn. If it reports `opening`, wait about 30 seconds and repeat the same call with the same agent ID. Check `list_roblox_studios` first and never start a second launch while a window for your duplicate exists. Use the returned `studio_id` and your `bridge_agent` on private test commands. Recheck identity after reconnecting. For live sync, connect only the private copy to the returned Rojo port and edit its isolated source. Transfer the intended changes back to the claimed source files for the game.

Reserve a shared turn for main cloud changes or operations that drive the shared desktop, such as using File > Open, typing into the foreground window or clicking a discard dialog. A direct file launch, waiting for MCP discovery and commands addressed to your private copy can all proceed independently. Cancel your own launch-only queue request when using the direct path.

For every game change, the final implementation belongs in the main cloud place, **Steal a Superhero Pet** (place ID `80629123213061`). Prepare the change in advance. On your shared turn, identify the cloud session and confirm its place ID, inspect the latest affected objects and integrate only your change, preserving other agents' work. Save to the cloud place and verify the changed behavior there. Applying a whole test place over the game would discard concurrent work.

Use `request_cloud_turn` with each target's baseline, desired value and behavior check. The bridge runs those checks privately before queueing. Use `wait_for_turn` on the existing request, then `integrate_cloud_change`. The bridge rechecks the current game, applies the scoped change, verifies it in the main place, saves with the request ID in the version note and releases the turn. Use `release_cloud_turn` when abandoning a request or ending a manual pass. Inspect an uncertain save in Studio and version history before recording its outcome with `reconcile_cloud_change`. [Workflow and recovery](tools/agent_bridge/README.md#agent-workflow)

Before ending the task or going idle, including after cancellation, a blocked test, a FAIL verdict or a hand-off, stop Play in each duplicate you opened and call `close_private_test`. If a window survives, close it and choose **Don't Save** or **Discard** if prompted. Run `python tools/studio_capacity.py` and verify that no window under your agent ID remains. A coordinator runs it with `--close-stale` after each worker finishes and before fanning out more workers. Leave the main cloud place and other agents' windows open. Report any outstanding integration or cleanup before marking the work complete.

## Share Studio through the Agent Bridge

This game pins Agent Bridge as a private Git submodule at `tools/agent_bridge`. On a fresh clone, run `git submodule update --init --recursive` before starting either MCP server. The game checkout owns `agent-bridge.json` and its shared queue.

Run [Agent Bridge](tools/agent_bridge/README.md) from this checkout with its default `.tmp/agent-bridge` state so every Claude and GPT session shares one queue. Use AgentBridge `begin_task` at task start with a unique ID (`claude-<task>-<mmdd>` or `gpt-<task>-<mmdd>`), the files you will edit and whether the task changes the game. Read the returned handoffs. Begin edits once the file request is held. If the client has not reloaded the project MCP servers, the same workflow tools are available through `python tools/agent_bridge/bridge.py workflow`.

Request `studio:control` only when commands for the shared window are ready. Wait for `acquire` to report `held`, list sessions again, confirm the target and its mode, and check that any earlier Play session or command has finished. Use the turn for one short sequence of edits, Luau calls, Play checks, captures or input. Read-only inspection of bridge or session state is available throughout.

As soon as the sequence finishes, stop your shared Play session, remove your probes and release with a short handoff note. Release before coding, reviewing captures, waiting or switching tasks. If another session is queued, finish cleanup and requeue at the back for further commands. Cancel your queued turn if you switch to private testing or are no longer ready. Continue independent work while others use the game. Run `close_private_test` and then `finish_task`. For interrupted work, report the blocked or cancelled outcome and the remaining work.

## When the owner is using the PC

The owner has an "I'm using the PC" tray switch (owner request, 22 Dec 2026). Before driving the desktop mouse or keyboard, bringing a window forward or using the owner's Chrome, run `python tools/agent_bridge/agent_bridge/pc_switch.py status`. While it prints `on`, hold those steps, including through scripts, and continue work that does not need the desktop. Run the same script with `wait` to resume when it turns off. Never quit or toggle the switch. Keep private Studio copies hidden, including while recording. [Switch details](tools/agent_bridge/docs/technical-reference.md#im-using-the-pc-switch)

## Scratch files

Save temporary files, extracted video frames, contact sheets, Studio screenshots and other generated images under `D:\Roblox\SuperheroPets\`, outside this repository. Do not write them to `.tmp/` or anywhere else in the checkout. `tools/reference_frames/refshot.py` already writes to `D:\Roblox\SuperheroPets\ref\`. An image worth keeping as evidence is copied into `reference-analysis/evidence/` deliberately, with a line in that folder's README.
