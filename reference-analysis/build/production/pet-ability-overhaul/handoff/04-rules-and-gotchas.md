# Chunk 4: rules and traps learned in the first session

## Cloud place and Rojo

- **The main window's Rojo plugin is off** (owner decision, 29 November). It had crashed with a C stack overflow and silently stopped syncing.
  - Checkout writes don't reach the cloud.
  - Integrate through the Bridge from the private tree, then write identical files to the checkout.
  - Never touch the main window's plugin.
- **Every cloud save captures the whole Edit session.** Integrate one package per held turn. The shared turn limit is three minutes.
- **Version notes must be plain words.** Request #395's note failed text moderation, which left the save status "uncertain". Inspect version history and use `reconcile_cloud_change`; never save twice.
- **An integration can fail at its play stage** with "Expected exactly one matching cloud Studio in Edit mode" (#393). Keep the plan's `play_check` light and run Play checks in a separate `request_studio_pass`.
- **How package 3's apply worked (#395).** The cloud window rejects HTTP to 127.0.0.1, which isn't on its allowlist, so an `apply_luau` can't fetch the text from a local server. The Bridge's command-line route also fails with a missing `mode` field when the text is inline. What worked: the MCP `request_cloud_turn` with `after` set to `{"tree":"private","file":...}`, which the Bridge freezes when it queues. The read check compared the full text.
- **Studio Play on the cloud place can reach real DataStores.** Test-only grants must never save.

## Learned in the second session (Phase 1, 29 November)

- **Every version note failed text moderation,** even in plain words (#413, #419, #423, #450, #452). Studio still saves, but the Bridge marks the outcome uncertain.
  - The routine: read the cloud targets back read-only, then call `reconcile_cloud_change` with the version Studio returned. Never save twice.
  - Open Cloud lists versions with `open_cloud_invoke` GET `/assets/v1/assets/80629123213061/versions?maxPageSize=8`, scope `asset:read`.
- **Another session's stuck operation blocks every integration** ("Cloud operation #N needs to finish or be reconciled"). #427, a Duskbell save, sat uncertain after its owner's turn expired.
  - The coordinator verified v205 in Open Cloud inside the operation's window and confirmed the cloud was in Edit with the targets present.
  - It then took a short `request_studio_pass` and reconciled it under that pass. The Bridge re-read the targets as applied.
  - Do that only with independent evidence, and say so in the release note.
- **Workers can't run `execute_luau` on the cloud window,** even read-only (the Bridge proxy blocks it). They read it with `script_read`, `script_grep`, `search_game_tree` and `inspect_instance`. The coordinator's own read-only `execute_luau` works.
- **Prepare in parallel, integrate in series.** All packages ran stage A at once; the cloud queue serialises stage B. Order only matters where one package requires another, and none of the Phase 1 packages did: the Director's modules are optional.
- **A file claim lapses after 300 s.** Workers re-run `begin_task` with the exact original task string and `game_change` value before writing the checkout. A different value is rejected as "a different task".
- **Data-safe cloud checks** cast only the player's current kit (Echowing on the owner's profile) into empty air. Use no seed, equip, purchase or kill. Springback and roster casts are proven in private Play.
- **`EnemyAnimator` leaves rigs more than 180 studs from the camera at rest** (identity transforms). To check enemy animation in cloud Play, move only the client camera within range.
- **The template pilots share `BodyPlanPose` and `Kit7Poses`** with the overhaul's cast performances, and the two files must ship together. Coordinate with `claude-template-pilots-coord-1129` before touching either.
- **Owner rule, 29 November: model rebuilds are not the coordinator's concern.** Don't review or answer the rebuild sessions' rig, socket or draft-cast messages (`claude-pilot-*`, template pilots); the owner reviews that work separately. Their interim cast drafts stand until the overhaul migrates that species. Act on a rebuild only when it blocks an overhaul step, and only as far as the overhaul needs.
  - S13 Haildrum's rebuild is marked FAIL pending the owner: its new mesh grew four legs. Author the S13 pilot on its current `AtlasPetRig` unless a new rig reaches the cloud first.

## Workers

- **Stopping the coordinator's turn, or hitting a usage limit, can kill every running worker.**
  - A worker killed by the app can't be resumed; one stopped by a usage limit can be resumed with `SendMessage`.
  - For a dead worker, start a fresh one with the same Bridge identity and `briefs\handover.md`. Its private window, private source and scratch survive.
  - Workers keep `PROGRESS.md` current after each milestone.
- **A worker started from one session reports only to that session.** Don't leave workers running across a handoff.
- **Subagents can't pause mid-run for review.** Ask for checkpoint returns instead ("show the three layers and return").
- **Private windows usually don't connect to Rojo.** Workers load source by serving the private tree with `python -m http.server` and pulling it with `HttpService:GetAsync` in Edit. Confirm the Studio script holds the latest edit before testing.
- **Unfocused windows record at about 15 fps.** For gameplay-speed video, take a short shared pass and focus the window.
- **Use lighter models only for footage and frame sweeps.** Design judgement and review stay on the main model.
- **Scratch, captures and frames go under `D:\Roblox\SuperheroPets\`,** never in the checkout. Back up before replacing any file; `src/` is mostly untracked.

## Seams that already bit someone

- **`kit` vs `abilityKit`.** `CastAccepted.kit` stays the species string, because the cooldown display compares it with `BatKit`. Migrated casts add `abilityKit`; look kits up by `abilityKit.kitId` and models by `speciesId`.
- **The mesh pool:**
  - pass `castId` and `quality`;
  - free with `ReleaseCast(castId)`;
  - `cframe` is the pivot frame;
  - the pool's Highlights count against the Director's 12 per cast.
- **Flipbooks:**
  - `ParticleEmitter.Size` is a half-extent;
  - a Beam runs texture V along its length;
  - in Niagara, set Position and Velocity directly.

  Full notes are in `reference-analysis/build/vfx-authoring.md`.
- **A frozen copy of a pet needs its pose copied.** `:Clone()` drops `Bone.Transform` on `BodyPlanPose` rigs, so afterimages and `CLONES` moves copy each bone into the clone and remove its `SpeciesId` and `OwnerUserId`. The helper is in `vfx-authoring.md` (found by the S04 pilot, 29 November).
- **Floor colour sampling** must index the non-queryable dressing parts under `Workspace.WorldReview`, because about 1,444 of 2,302 parts have CanQuery off.
- **Line endings.** Checkout `EchowingEffects.luau` is mixed CRLF and LF, and `GroundStarterEffects.luau` and `PetMoveNames.luau` are CRLF. Apply hunks with autocrlf off.

## Other sessions in this checkout

- **Model rebuilds** own bodies, rigs, faces and locomotion. Their `Kit7Poses` carries interim casts for the current moves, so replace them per species when its kit migrates.
- **Paid and event pets** have no bodies yet. Their kits wait for those bodies.
- **Portrait art** still shows old powers in places, such as F01's ki ball. That belongs to the portrait owner.
- **The compact hotbar's 64 px labels** overflow for most move names. That is a HUD follow-up.
