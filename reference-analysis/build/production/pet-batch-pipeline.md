# Ten-pet batch pipeline

The owner requested this plan on 28 November 2026. It hands off ten pets at once with low token use, while keeping every [`AGENTS.md`](../../../AGENTS.md) rule for the Prismhorn kit 7 method: four-view sheet, Tripo P2 Quad mesh, Tripo texture, regional square studs, a continuous skinned rig, per-species animation, private Studio Play review, then integration in cloud place `80629123213061`. The [Tripo runbook](tripo-pet-pipeline.md) and the [pet-forge skill](../../../.agents/skills/pet-forge/SKILL.md) still govern each step. This page adds the batch layer.

Tools live in [`tools/pet_forge/batch/`](../../../tools/pet_forge/batch/README.md). The runner checklist there is the agent's script for one batch.

## Principles

- Per-pet decisions live in a settings file, not in agent judgment.
- Tripo does the mesh, texture and rig through the Tripo Studio MCP (Max credits).
- Scripts do QA, studs, conversion, renders and recordings.
- Images appear only at owner gates, as grids.
- One Sonnet agent, one private Studio duplicate and one cloud turn per batch.
- Supervised mode has four owner touchpoints per batch: S1, S3, S7 and the publish go. [Autonomous mode](#autonomous-mode) replaces S1, S3 and S7 with automated gates and a review after integration.

## One-time foundations

### F0 Kit-sheet generation

The owner moved the four-view sheet into the pipeline on 28 November 2026, so a batch can go from ten settings files to ten Tripo-ready kits. [`turnaround_prompt.py`](../../../tools/pet_forge/batch/turnaround_prompt.py) ports the Codex `pet-turnaround-prompt` skill. The per-pet text lives in each settings file's `kit` block: identity line, form, colour regions, expression, landmarks, margins, size, symmetry and the three reference images. The script assembles the prompt, using the strict view rules in the [turnaround work order](pet-turnaround-generation-prompt.md).

How the earlier GPT runs stayed consistent, from the S01–S45 kit manifests:

- One sheet per generation, never four separate images.
- Three inputs only, in the same order: the pack render, then two construction views. The 28 November Springback v1 run did not save its construction images. The generator now copies them, numbered, into the attempt folder and records their hashes.
- Explicit placement in the prompt: views centred at 12.5, 37.5, 62.5 and 87.5% of the width, feet 88% down, at least 12% clearance in each cell.
- Corrections were image edits of the previous sheet ("Edit image ONE only. Lock all four silhouettes…") with the pack render attached, not fresh generations.
- `check_views.py` gated every attempt. The calibration batch took four to seven attempts per pet, and most ended `needs_owner`.

The generator builds these anchors in. Every pet gets the same layout and style paragraphs and the same reference order. A correction attempt is written from the previous attempt's checker failures, edits that sheet, and is capped at four attempts.

### F1 Body-plan templates

One template per Tripo rig topology: `quadruped`, `avian`, `biped`, `serpentine`, `aquatic`, `hexapod`, `octopod` and `others`. Each is a JSON file in `tools/pet_forge/batch/bodyplans/` holding:

- Tripo's skeleton bone names mapped to the game's bone names, by anatomical role and measured side, never by Tripo's label alone
- socket rules: `CastOrigin`, `Label`, `GroundFX`, `PortraitAim`, plus receivers where relevant
- the parameters for the shared pose controller [`src/shared/Pets/BodyPlanPose.luau`](../../../src/shared/Pets/BodyPlanPose.luau): idle breathing, gait, flight or swim cycle, directional turn lean, recovery and hover

The pose controller generalises the existing ones: `NativePetRig.luau`, `AtlasPetRig.luau`, `Echowing.luau` and the bone poses in `src/client/controllers/PetController.luau`. It writes `Bone.Transform` through the same model-pivot basis `PetController` already uses.

**Sides.** Template joint names and sides match the existing rigs. All rigs face −Z in the model-pivot frame with the pivot on the floor. Measured from the rig files with `read_rig_template.py`:

| Rig | `L` joints sit at | Front |
| --- | --- | --- |
| `SpringbackRig`, `PrismhornRig` (quadruped) | +X (FrontL x = +1.105, HindL x = +1.105) | −Z (Head z = −1.411) |
| `EchowingRig` (avian) | −X (WingL x = −0.490, EarL x = −0.422) | −Z (CastOrigin z = −0.585) |

The quadruped `L` is therefore the creature's anatomical right; the avian `L` is its anatomical left. The converter checks every mapped bone's side numerically against the template and stops on a mismatch. Left/right mix-ups have already cost credits.

### F2 Motion-profile schema

A per-species data block ([`motion-profile.schema.json`](../../../tools/pet_forge/batch/motion-profile.schema.json)) covering:

- lead joint, gait timing, stride, bob, secondary motion (tail, wings, ears)
- turn style, signature idle accent and recovery
- one cast-performance entry per cast: wind-up pose, releasing joint or socket, follow-through, and timing on the server cast clock

Casts come from the [ability-overhaul definitions](pet-ability-overhaul.md). Profiles satisfy the `AGENTS.md` animation rules: idle, travel, directional turn, recovery and a distinct physical performance per cast, with joints chosen from anatomy.

### F3 Batch tools

In `tools/pet_forge/batch/`:

- a runner checklist for the agent
- an outline-score grid built on `tools/pet_forge/silhouette_qa.py`
- a generic stud bake, generalised from `D:/Roblox/SuperheroPets/pet-forge/shared/stud-finish-k7/bake.py`, with the per-species colour and region rule in the settings file
- a Tripo-rig to Roblox skinned-mesh converter, generalised from `D:/Roblox/SuperheroPets/pet-forge/S03/tripo/reference-only-kit-7/private-play/local-review.py`, with rest-error and left/right checks against the template
- a review-grid builder
- a Play recorder that equips each pet of a batch in turn and records idle, travel, turns, recovery and every autonomous cast against a real target, then writes a contact sheet
- an asset uploader with receipts
- a generator for the scoped `request_cloud_turn` plan

### F4 Pilot

Rig S01 Springback (`quadruped`) and S02 Echowing (`avian`) with Tripo `tripo_rig_model`, drive them with the F1 templates and F2 profiles, and record them in private Play. The approved meshes are web-generated, so the MCP cannot see them: import the approved FBX with `tripo_import_model` (`use_original_uv: true`, `skip_normalization: true`), then rig it. Compare the result with the hand-rigged baseline. Report the cost, rest error, deformation at extremes, how the Play recording reads, and a recommendation: Tripo rig or hand rig. Results go in [Pilot results](#pilot-results).

## Inputs each batch needs before it starts

1. Ten approved kits: a four-view sheet, crops passing `tools/pet_forge/check_views.py`, a prompt, and a manifest naming the species card and the two construction references.
2. Ten settings files in `tools/pet_forge/batch/settings/`, each extending `tools/pet_forge/species/S0x.json` with:
   - ID, name and Tripo topology
   - game size and fit axis, and palette
   - stud rule: which colour gets studs and which regions stay smooth
   - body-plan template and motion profile
   - cast list
   - roster, pack, drop and shop placement, and card-portrait source
3. A body-plan template for every topology in the batch. Build a missing one first, as a one-pet pilot.
4. **Standing credit budget (owner rule, 28 November 2026):** up to 130 credits per pet, once per pet, with no per-pet approval. That covers 100 for the P2 Quad mesh, 10 for the 2K texture with lighting removed and 20 for the rig. A pet that fails any gate (view check, outline score, side check, rest error or Play) is marked **FAIL, needs owner intervention** in its ledger and in the batch report. It gets no second paid generation and no spend beyond 130 without the owner. A free Chrome Retry Selection is still allowed. Image generation for the kit sheet is outside this credit budget (see S0).
5. The casts defined in the ability-overhaul docs: server cast clock and footprint, with Niagara VFX ready or explicitly deferred per the [`game-vfx` skill](../../../.agents/skills/game-vfx/SKILL.md).
6. Game slots: roster IDs, pack and drop tables, index and shop entries, and the shared card renderer.

## Batch stages

- **S0 (agent): kit sheets.**
  - **Inputs:** the settings file's `kit` block, the pack render and two construction references.
  - **Prompt:** `turnaround_prompt.py new settings/<ID>.json` writes the attempt folder with `prompt.txt`, the numbered references, `references.json`, a manifest seeded for the checker and `build-handoff.txt`.
  - **Generation (owner decision, 28 November 2026): the Codex CLI.** `generate_sheets.py settings/<ID>.json … --parallel 5` runs the whole S0 loop per pet: new attempt, `codex exec`, `repack_sheet.py`, `check_views.py`, then up to three fresh retries, and selects the best of the four. Each run is headless:
    `codex exec -C <attempt> -s workspace-write --skip-git-repo-check --ephemeral -o <attempt>/codex-last.txt -i <img1> -i <img2> -i <img3> -- "<task + prompt.txt>"`
    The binary sits in a versioned WindowsApps folder, which the script resolves through `Get-AppxPackage OpenAI.Codex`. Its model and the `image_generation` feature come from `~/.codex/config.toml`. Each manifest records seconds, Codex tokens and the exit code. Images draw on the owner's ChatGPT allowance, not Claude or Tripo credits; the 28 November test took 59 s and about 17.5k Codex tokens per sheet.
  - **Layout:** the generator returns 3:1 sheets, so the fixed layout asks for a 3:1 canvas. Each cell is taller than it is wide, so the longest view is scaled to fill at most three quarters of its cell width. The layout also says outright that the profiles are exact side elevations, with the head facing along the body. `check_views.py` is unchanged: it letterboxes each cell and measures clearance against the cell's own width and height, so the 8% source clearance and the other thresholds hold for 3:1.
  - **Acceptance test, S03 Prismhorn (29 November 2026): FAIL after four attempts.** It took 213 s and 81,662 Codex tokens (`gpt-6.2-sol`, high effort). Output is in `D:/Roblox/SuperheroPets/pet-forge/batch-pilot/codex-accept/`; the approved kit is untouched.
    - Identity and palette stayed consistent, and height and ground line passed every time: spread 0.0–1.3%.
    - What kept failing:
      - Both profiles turn the head toward the viewer. Mirror IoU was 0.70–0.82, against a gate of 0.88.
      - The horns crowd the cell edges, so the clearance check failed.
      - Front and back widths differed by 21–39%.
      - Proportions were off by more than 10%.
    - The edit-based corrections drifted from attempt 1's faceted toy construction toward a smooth cartoon, and each round added failures (6, then 7, 8, 9).
    - Fixes adopted by the owner on 29 November 2026:
      - **Local repack before the gate.** `repack_sheet.py` finds the four views, scales them by one common factor, and seats them in equal cells of a 3072 × 1024 canvas on one baseline with 12% clearance. The untouched output is kept as `sheet-generated.png`. Re-checked offline on the same four sheets, mirror IoU rose from 0.70–0.82 to 0.95–0.97, and the width and length spreads fell to 0.9–6.9%. The low scores had mostly been the checker cutting a loosely laid-out 3:1 sheet at equal quarters. After repacking, attempts 2 and 3 failed only on proportions: front views 18% too narrow for their height, profiles 9–16% too short.
      - **Fresh retries.** `turnaround_prompt.py retry` rebuilds the base prompt from the original three references and appends only the content fixes, with measured direction (for example "came out 18% too narrow; make them 0.78× as wide as tall"). Layout faults are left to the repack. `correct`, which edits the previous sheet, remains but is not used.
      - **Proportions in the base prompt.** The layout paragraph now states the design's width : height : length and the ratios they imply for the front and the profiles.
  - **Gate:** `check_views.py` runs on the repacked sheet and checks height, baseline, widths, clearance, components, mirror IoU and proportions. Each pet gets up to four sheets: a clean pass ends early, and every other attempt is a fresh retry with measured fixes. **Best of four (owner rule, 29 November 2026):** the best sheet is selected when it is within tolerance of the gates (1.5× each spread limit, 20% on proportions, mirror IoU 0.82). Only a pet whose best sheet is past that, or that has no usable sheet, is FAIL, needs owner intervention. [S0 runbook and troubleshooting](../../../tools/pet_forge/batch/README.md#s0-kit-sheets-runbook)
  - **Then:** the passing kits go to the S1 grid and on to Tripo meshing at S2.
- **S1 (owner):** one grid of the ten kits, in one reply. The standing 130-credit rule replaces a per-batch budget approval.
- **S2 (agent):** MCP upload, then `tripo_multiview_to_model` with `smart_mesh`, `Nexus-v2.0-20260801`, `quad`, `face_limit` 5000, `texture: false`. **Pass `right.png` as `left` and `left.png` as `right`.** Run the outline score. Any view below 0.85 IoU gets one free Chrome Retry Selection, or the pet is held.
- **S3 (owner):** one clay grid with the scores.
- **S4 (agent):**
  - MCP texture at 2K with lighting removed
  - stud bake
  - Tripo rig by topology (owner decision, 29 November 2026). The hand rig is the fallback only for a pet that fails the side, rest-error or deformation gate, and only with the owner.
  - conversion, plus rest-error and left/right checks
- **S5 (agent): species animation, in the same pass as the rig.** Owner rule, 28 November 2026: no pet leaves S4 with poses written for an earlier rig. ([Animation contract](tripo-pet-pipeline.md#author-the-species-animation).)
  - Fill each motion profile from the template and the species' anatomy: idle (breath, attention, secondary motion), the gait, flight or swim, turns both ways driven by yaw rate, the Recovery role, and one distinct performance per cast slot keyed to the server cast clock and the move's beats.
  - Run `make_profiles.py`, which fails on a missing or duplicated cast performance.
  - Run `deform_check.py` at the template's extremes plus each cast's windup and follow-through. Record stretch, flipped triangles and foot contact, and preview the key poses as one contact sheet.
  - A pet whose rig or animation fails here is FAIL, needs owner intervention.
- **S6 (agent, private duplicate):** make every pet fully playable:
  - roster, pen, equipped follower, collection portrait (tall rounded card), pack and drop, and shop
  - world labels following the `AGENTS.md` world-UI distance rules
  - autonomous casts on the server cast clock
  - recordings per pet with its own animation: idle, travel, both turns, Recovery and every cast slot released against a real target (`play_record.luau` phases), plus a batch contact sheet
- **S7 (owner):** one grid and the recordings. The owner approves the model, material and animation together; a pet whose animation is rejected goes back to S5 without new Tripo spend.
- **S8 (agent, ship):**
  - upload restricted assets and keep the receipts
  - one scoped AgentBridge cloud turn for the batch on place `80629123213061`
  - verify in a fresh main-place Play, then save with the request ID
  - **Publishing the live experience happens only on the owner's explicit go.**
- **S9:** update the ledgers and the [Pet Completion Tracker](https://claude.ai/artifact/FhLH7vEeyHHTyaKHzQeLzE), one row per pet with each stage's result, close the duplicate with Don't Save, then `finish_task`. Pick each new batch from the tracker's Not started rows, and write the batch name into their Batch column at S1.

## Autonomous mode

**Owner decision, 29 November 2026:** a batch may run from the owner's request to a saved main place with no owner touchpoint. Pets that pass every automated gate are integrated first and reviewed by the owner afterwards. Publishing the live experience still waits for the owner's explicit go. The coordinator's runbook, worker brief and cloud-integration rules are in [pet-batch-autonomous-prompt.md](pet-batch-autonomous-prompt.md); a batch starts from the two-line prompt at its top.

**Roles**
- **Coordinator: one Opus agent at high effort.** It picks eligible pets and holds the shared files (`BodyPlanPose`, `BodyPlanCore`, `BodyPlanProfiles`, `convert_rig.py`, `make_profiles.py`, `roster.json`, the `PetController` hook). It makes the visual calls, runs the single batch cloud turn and writes the report. It reads `status.py show` and the workers' gate JSON, not their transcripts.
- **Workers: Sonnet agents,** each running several pets in sequence through S0–S6 with the runner checklist. Opus is used only for a new template, a motion kind or a FAIL diagnosis. Each worker owns its motion kind module (`src/shared/Pets/BodyPlanKinds/<kind>.luau`) and its pets' settings. It sends the coordinator only changes to the other shared files and never edits those itself.
- **Scripts** do the mechanical work. Agents poll Tripo tasks at long intervals and never stream images into their context outside the coordinator's grid checks.

**Eligibility (checked by the coordinator before any spend)**
- The pet's body-plan template is `measured` in `bodyplans/roster.json`. A pet on a draft template is skipped and listed in the report, unless the batch is explicitly a template pilot under the [template-pilot handoff](template-pilot-handoff.md).
- **Abilities are out of scope (owner decision, 29 November 2026).** A batch delivers the model and its animation. Cast mechanics, cast performances and Niagara effects belong to the ability overhaul, so a pet's ability state never blocks it, and a batch authors no Niagara effects.
- It has a species card, `designs.json` size and game slots (roster ID, pack and drop tables, index and shop entries).

Pick the batch from the [Pet Completion Tracker](https://claude.ai/artifact/FhLH7vEeyHHTyaKHzQeLzE) Not started rows that meet all three, in roster order.

**Automated gates replacing the owner's gates**

| Replaces | Gate | Pass |
| --- | --- | --- |
| S1 kit grid | `generate_sheets.py` best of four, then the coordinator's look at one grid of the selected sheets | Selected within tolerance, correct limb count and anatomy against the card, recorded as `agent_pick` in the kit manifest |
| S3 clay grid | `silhouette_qa.py`, then `gate.py mesh` | Back view at least 0.85 IoU, no face at the rump, clay limb count matching the card. A front or profile view under 0.85, or an aspect error above 5%, is a recorded DEVIATION, not a stop (template-pilot rulings, 29 Nov). |
| S4/S5 | `convert_rig.py`, `deform_check.py`, `make_profiles.py` | `sides ok True`, rest error under 1e-5 studs, p99 stretch at most 1.7, edges beyond ±50% at most 2%, idle, gait, both turns and Recovery profiled |
| S7 Play review | Logged assertions from the `play_record.luau` phases | No script errors; follower stays within its follow distance; every mapped bone moves during `move` and `recovery`; portraits render as 4:5 and 2:3 cards; every world label has `MaxDistance` set. The `casts` phase is optional, and when run its result is information only. |
| S7 visual | The coordinator's look at each pet's contact sheet, one image per pet | Material on the follower, no detached or clipping parts, readable silhouette beside the avatar |

The deformation limits are new. They sit just above the worst Tripo-rig pilot pose (S01 tuck, 1.62 and 1.60%).

`make_profiles.py` still asserts a performance for every listed cast. Until the template-pilot coordinator, who owns that file, relaxes the check, give each listed cast a minimal distinct entry (a small wind-up lean on the lead joint) so the check passes, and leave the real performance to the ability overhaul.

**The S7 Play gate** runs three steps, documented in the [runner checklist](../../../tools/pet_forge/batch/README.md#runner-checklist):
- [`play_record.luau`](../../../tools/pet_forge/batch/play_record.luau) on the Server runs each phase and logs server errors and the cast ledger.
- [`play_probe.luau`](../../../tools/pet_forge/batch/play_probe.luau) on the Client samples the follower, audits its labels and portraits, and returns about 1.5 KB per phase.
- [`play_gate.py`](../../../tools/pet_forge/batch/play_gate.py) writes one PASS or FAIL JSON per pet. Its limits default to the table above and can be overridden in a settings file's `gate` block (`follow_max`, `presence`, `bone_min_deg`, `static_bones`, `recovery_moving`, `aspect_tol`, `ignore_errors`).

`prepare_private.py` ships the recorder and probe as modules under `ReplicatedStorage.Shared.BatchReview`, so each phase is a one-line `require` call.

Live check, 29 November 2026, on S01 in a project snapshot:
- Every model and animation check passed: no errors, 100% presence, the follower within 14.4 studs, all nine body-plan bones moving, recovery returning with every bone moving, both portraits at their aspects and four world labels with `MaxDistance`. Result: `PLAY_GATE S01 PASS (info: casts)`.
- In the casts runs, slot 4 (DoubleWind) never released. That is reported for the ability overhaul and does not fail the pet.

A pet that fails any gate is **FAIL, needs owner intervention**, with no further spend, and the batch continues without it. The standing budget is unchanged: 130 credits per pet, once.

**Orchestration cost rules (owner request, 29 November 2026)**

The 13-pet template pilot taught these. Most of its tokens went to coordination, not to building pets.
- **Canary first.** Run one or two pets end to end through S6 before fanning out, and fix every pipeline bug they hit in the shared tools. In the pilot, these bugs were each found three to five times in parallel:
  - swapped profile files;
  - Retry Selection not reaching MCP meshes;
  - FBX orientation;
  - the PetController bone list;
  - rig routing;
  - cast-key ids;
  - hover.
- **Script the rulings.** `gate.py sheet|mesh|rig` returns PASS, DEVIATION or FAIL from the reports, following the written rules. PASS and DEVIATION carry on with no coordinator round trip. Only a FAIL or an owner decision reaches the coordinator. An owner override goes in with `--owner-override "<owner's words>"`.
- **Shared ledger, exception-only messages.** Workers update `status.py set <ID> ...` at each stage, and `gate.py` writes its verdicts there too. The coordinator reads `status.py show`. Messages carry only a FAIL, an owner decision or a shared-file diff, each in at most 15 lines. Broadcasts go on the Bridge only, not to every session as well.
- **No hand merges of motion code.** Each motion kind is its own module, `BodyPlanKinds/<kind>.luau`, built on `BodyPlanCore` helpers and owned by its worker. `BodyPlanPose` loads it by `motion.kind`. `make_profiles.py` accepts any kind with a module or in `STUB_KINDS`.
- **Match parallelism to the real limits.** Play allows about 4 private Studio passes at once and Tripo about 3 paid jobs. Four workers, each running a body-plan family in sequence, finish in about the same wall time as one session per pet, and each worker reuses what it learned.
- **Pre-authorize the budgeted paid calls.** Allow the Tripo mesh, texture and rig tools in the worker sessions' permission settings before the run, for that run's budget. A relayed go does not satisfy a session's permission check (S13 and S28 stalled on this).
- **Read numbers, not images.** Use JSON reports. The owner sees images at review, and the coordinator looks at one contact sheet per pet.
- **Owner decisions at checkpoints.** Collect owner decisions into one ask instead of one per event. Finished pets wait for one batch approval.

**Shortcuts that save tokens**
- No Chrome in autonomous mode. A localized mesh blemish that would need a free **Retry Selection** is a FAIL listed for the owner, because driving the browser costs more tokens than the rest of the pet.
- Allow the MCP and shell calls the workers use before starting (`/fewer-permission-prompts`), so no worker stalls on a prompt.
- The batch can run as a Workflow when the owner asks for one, with one pipeline stage per S-step and the status block as each stage's schema.
- Tripo's developer API would cut polling tokens further, but it uses a separate credit balance and is still an open owner decision.

**Integration and rollback**
- Before the cloud turn, the coordinator records the current main-place version and the `before` fingerprint of every target in `cloud_plan.py`'s output. That pair is each pet's rollback.
- One `request_cloud_turn` covers every passing pet. After `integrate_cloud_change`, verify in a fresh main-place Play that each pet equips and animates, then write the same files to the checkout (the main window's Rojo is off).
- **Owner review after integration.** The batch report lists each pet with its still beside the avatar, its recordings, gate numbers, credits and its rollback. The coordinator posts the report as a private artifact and adds the rows to the tracker with `integrated, awaiting owner review`.
  - **Rejected mesh or material:** a scoped cloud change restores that pet's `before` targets. The pet is FAIL, needs owner intervention, with no second paid generation.
  - **Rejected animation:** back to S5 with no new Tripo spend, then a new scoped cloud change.
- Publishing the live experience happens only on the owner's explicit go.

## Open owner decisions

**Decided 28 November 2026 by the owner:** Tripo rig for batches, with the hand rig as fallback. Merge the pose controllers: port `Kit7Poses`' spring easing into `BodyPlanPose` so all skinned pets share one runtime. The template for each of the 77 pets is in [`bodyplans/roster.json`](../../../tools/pet_forge/batch/bodyplans/roster.json).

These are surfaced for the owner and not decided by agents:

- Studio MCP (Max credits, some tokens per call) or Tripo's developer API (scripted, near-zero tokens, separate credit balance).
- ~~Tripo rig or hand rig.~~ Decided on 29 November 2026: the owner adopted the Tripo rig as the batch default, based on the pilot below.
- **One pose controller for skinned pets.** Two now exist. `Kit7Poses.luau` (the S01/S02 hand-rig session) uses per-species Luau functions with damped springs, selected by a `PoseSet = "Kit7"` value on the template. `BodyPlanPose.luau` (this pipeline) reads the per-species numbers from the settings files, so a batch adds no per-species code. Recommendation: keep `BodyPlanPose` for batches and port `Kit7Poses`' spring easing into it, so that both rigs share one runtime.
- ~~The S0 sheet route.~~ Decided on 28 November 2026: the owner chose the Codex CLI after a headless test, which closes the Tripo web image route and the Chrome question. The pricing check still stands for reference: Tripo's Max plan gives image generation "20 free/day + 80% off thereafter", and unlimited is Team only.

## Completed pets

The owner accepted S01 Springback and S02 Echowing as complete on 29 November 2026, in the in-game version: hand rig plus `Kit7Poses`, integrated by the hand-rig session. The Tripo-rig versions from the pilot below stay out of the game. The [Pet Completion Tracker](https://claude.ai/artifact/FhLH7vEeyHHTyaKHzQeLzE) lists every roster pet and its stage results.

## Pilot results

The pilot ran on 28 November 2026, with the owner's approval given in this session. It cost **40 credits**: Tripo's usage history shows two rigging charges of 20, and the imports were free. Each rig took about 35–90 s.

| | S01 Springback (`quadruped`) | S02 Echowing (`avian`) |
| --- | --- | --- |
| Tripo models | import `01a2252a-fb95-74cd-…`, rig `01a22532-cf83-76e2-…` | import `01a2252b-2282-71f1-…`, rig `01a22534-e713-7043-…` |
| Surface | 5,777 vertices, identical to the approved FBX (Tripo surface drift 0.0) | identical (drift 0.0) |
| Rest error | 1.1e-7 studs | 2.6e-7 studs |
| Side checks | all pass; FrontL at x +0.98, centroid +1.15 | all pass; WingL at x −0.43, centroid −1.31 |
| Mirror pairs | legs within 0.12 studs laterally | wings and wrists within 0.08 studs |

Deformation at the template extremes, on the same mesh with the same angles. Hand-rig values are from its 21:13 files. The two rigs pivot their bones at different points, so this is indicative, not exact.

| Pose | Tripo rig: p99 stretch / edges beyond ±50% / flipped triangles | Hand rig |
| --- | --- | --- |
| S01 stride | 1.28 / 0.27% / 0 | 1.31 / 0.56% / 10 |
| S01 tuck (Unstrung wind-up) | 1.62 / 1.60% / 4 | 1.97 / 2.44% / 83 |
| S01 tail whip | 1.27 / 0.29% / 35 | 1.30 / 0.83% / 161 |
| S01 head turn | 1.13 / 0.15% / 4 | 1.29 / 0.63% / 18 |
| S02 flap up | 1.28 / 0.71% / 9 | 2.32 / 4.28% / 10 |
| S02 flap down | 1.11 / 0.21% / 41 | 1.11 / 0.82% / 85 |
| S02 fold (recovery) | 1.21 / 0.13% / 0 | 1.54 / 1.30% / 60 |
| S02 scream down | 1.39 / 0.72% / 59 | 1.74 / 3.16% / 274 |

**What the first Tripo rigs taught the templates:**
- Tripo names its bones by its own chain logic. On Springback, the chain it calls `Head_0…8` is the raised tail, `Spine_1` is the real head, and its "Right" limbs sit on the creature's left.
- Leaf bone tails can point below the floor, so the floor bound on the leg rule starts at −1.
- Echowing's wing fingers fan out from a wrist hub, so Wrist starts at the first branching bone.
- Face bones sit just below the ears, so ears need y ≥ 0.68.
- The quadruped hub bone is on the floor, so Body pivots at the body's centre.

With these fixed, both pets mapped without per-pet rules.

**Private Play.** The equipped followers used the converted rigs and the stud-finished colour maps, driven by `BodyPlanPose` and the S01/S02 profiles. Each pet was recorded idle, travelling, turning both ways, recovering at the plot and healed. All five autonomous casts per pet released against CalibrationYard enemies on the server clock. Springback strides, leans into turns and swings its tail. Echowing hovers with its wings attached through flap, bank and every cast.

- Clips: `D:/Roblox/SuperheroPets/pet-forge/batch-pilot/play/S0x-tripo-clip*.mp4`
- Contact sheets: `S0x-tripo-review-sheet.jpg` in the same folder

**Review limits:**
- Studio does not render local `rbxasset://` `SurfaceAppearance` maps, so the review shows the colour map through `TextureID` without the stud normal relief. Production uses uploaded maps.
- The avatar's high walk speed makes the travel and turn segments short, about 2.5 s.
- Studio deletes capture files after a while, so the recorder copies each clip out as soon as it stops.

**Adopted as the batch default by the owner on 29 November 2026.** It costs 20 credits and about a minute per pet, with no per-pet rigging code. The surface and UVs come back byte-identical, and it beat the hand rig's deformation at every extreme measured. Keep the hand rig as the fallback for any pet that fails the side, rest or deformation gates. The recordings above are the evidence.
