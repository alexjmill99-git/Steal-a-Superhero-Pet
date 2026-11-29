# World UI audit

Audit of every world-space UI surface against the owner's [world UI rule](../../../AGENTS.md#all-world-space-ui) and the [distance and sizing table](03-ui-work-orders.md#world-ui-distance-and-sizing). Cutoffs are the 03 starting values in studs. Tune them on the occupied map and record the final values here with the shots. File ownership follows the [enemy runtime contract](12-enemy-runtime-contract.md#file-ownership).

**Status key.** **Fixed** means this migration changed the source and the regenerated place. **Already compliant** means the construction already met the rule and the cutoff matches its role. **Owned elsewhere** means another workstream owns the file and the row gives the intended values. **Open** means a gap remains, with the reason. Each row also needs the [in-Play verification](#in-play-verification) before it can pass.

## Rule as built

- `BillboardGui.Size = UDim2.fromScale(widthStuds, heightStuds)`, root pixel offsets zero. Children use scale rectangles and `TextScaled`. No distance compensation, no `DistanceLowerLimit`/`DistanceStep` enlargement, no camera-driven `UIScale`, no minimum pixel size. Explicit finite `MaxDistance`. `AlwaysOnTop = false`.
- `SurfaceGui` keeps a fixed `Face`, `SizingMode = PixelsPerStud` with a fixed `PixelsPerStud`, and an explicit `MaxDistance`. A copy in `PlayerGui` adorned to a part restates the same cutoff.
- `ProximityPrompt.MaxActivationDistance` stays the character's interaction reach. It is unrelated to the visual cutoff.
- Generator cutoffs live in one table, `WORLD_UI_CUTOFFS` in [`tools/world_art.py`](../../../tools/world_art.py). `sign()` looks up its role by board name and raises if a new sign has no named role. A sign can also pass `max_distance=` explicitly.

## Placed instances in `world/WorldReview.rbxmx`

Counts come from parsing the model. **Before:** 54 `BillboardGui` and 40 `SurfaceGui`. All 40 surface GUIs had no `MaxDistance`. The 3 shop titles used 260, and the 51 figure plates used 45/110 against the role table. **After** regenerating with the ten-zone world extension: 3 `BillboardGui` and 58 `SurfaceGui`, with 0 violations. Every one has a finite `MaxDistance` > 0, every surface GUI uses `PixelsPerStud` with a fixed face, and no billboard root has a pixel offset. The world extension removed the 51 static figure plates, because live actors now spawn from markers and carry `EnemyPlates` plates. The model places no `ProximityPrompt`; all prompts are created at runtime. Audit script and JSON: `D:\Roblox\SuperheroPets\worldui\` (`audit.py`, `before.json`, `after.json`).

| Path (per plot or region) | Source | Role | Root size | Cutoff | AlwaysOnTop | Status |
| --- | --- | --- | --- | ---: | --- | --- |
| `Hub/Plots/PlotNN/Enclosure/PenGatePlate/SignFront` ×6 | `world_hub.pen` → `world_art.sign` | Pen number | 7.5 × 1.82 board · Front · 35 px/stud | 70 | n/a | Fixed (was uncapped) |
| `Hub/Plots/PlotNN/RestLodge/BayNumber/SignFront` ×6 | `world_hub.shelter` → `sign` | Bay number / owner sign | 9.53 × 2.54 board (7.5 × 2 at 1.27) · Front · 35 | 70 | n/a | Fixed (was uncapped) |
| `Hub/Plots/PlotNN/PenDispatch/Assignment/SignFront` ×6 | `world_hub.pen_management` → `sign` | Small assignment detail | 3.68 × 1.37 board · Front · 35 | 38 | n/a | Fixed (was uncapped) |
| `Hub/Plots/PlotNN/TrainingPoint/UpgradeStand/Case/LiftUpgrade` ×6 | `world_hub.lift_panel` | Station upgrade plaque | 6.10 × 4.13 case face (5.65 × 3.82 at 1.08) · Front · 60 | 38 | n/a | Fixed (was uncapped) |
| `Hub/VendorCourt/{Trail,Aura,Supply}Counter/ShopName/TitleBillboard` ×3 | `world_hub.shop_title` | Shop title | 16.4 × 3.25 studs, offsets 0 | 120 | false | Fixed (was 260) |
| `Hub/VendorCourt/{Trail,Aura,Supply}Counter/InteractionRing/RingFace` ×3 | `world_hub.shop_ring` | Shop approach ring | 24 × 24 floor disc · Top · 32 | 55 | n/a | Fixed (was uncapped) |
| `Hub/VendorCourt/{Penincome,Totalpower}Board/Category/SignFront` ×2 | `world_hub.record_board` → `sign` | Leaderboard title | 16.0 × 3.19 board (13.6 × 2.7 at 1.18) · Front · 35 | 85 | n/a | Fixed (was uncapped) |
| `Hub/VendorCourt/{Penincome,Totalpower}Board/EmptyStandings/SignFront` ×2 | `world_hub.record_board` → `sign` | Leaderboard rows | 14.0 × 2.12 board · Front · 35 | 48 | n/a | Fixed (was uncapped) |
| `Hub/FieldEntrance/Destination/SignFront` ×1 | `world_hub.field_gate` → `sign` | Region gate title | 24.6 × 3.3 board · Front · 35 | 150 | n/a | Fixed (was uncapped) |
| `Regions/<Zone>/Court/ForwardGate/Destination/SignFront` ×10 | `world_courts` → `sign` | Region gate title | 19.2 × 3.3 board · Front · 35 | 150 | n/a | Fixed through `sign()` role lookup; `world_courts.py` untouched |
| `Regions/<Zone>/Court/ReturnBeacon/ReturnPlaque/SignFront` ×10 | `world_courts.return_portal` → `sign` | Home beacon sign | 3.84 × 0.79 board · Front · 35 | 80 | n/a | Fixed through `sign()` role lookup; `world_courts.py` untouched |
| `Regions/{BulwarkSpan,MeridianReach,SealSpire}/Field/GreyboxFixture/FixtureLabel/Board/SignFront` ×3 | `world_fields` → `sign(max_distance=120)` | Greybox fixture title | 22 × 3.4 board · Front · 35 | 120 | n/a | Owned elsewhere (world extension). Compliant. |
| `Regions/{BulwarkSpan,MeridianReach,SealSpire}/Field/GreyboxFixture/LandmarkFixture/Label/SignFront` ×3 | `world_fields` → `sign(max_distance=80)` | Greybox landmark label | 9 × 1.6 board · Front · 35 | 80 | n/a | Owned elsewhere (world extension). Compliant. |
| ~~`.../EncounterPopulation/<Mob>/HeadAnchor` ×47 and `.../Court/EncounterPreview/<Guardian>/HeadAnchor` ×4~~ | `world_figures.nameplate` (removed) | Static preview plates, 7 × 0.85 / 10 × 1.2 studs at 45 / 110 | | | | Removed by the world extension. Live plates belong to `EnemyPlates`. |

## Runtime-created surfaces

| Surface | Source | Role | Root size | Cutoff | AlwaysOnTop | Activation reach | Status |
| --- | --- | --- | --- | ---: | --- | --- | --- |
| Pen resident income `PenRate` | [`PetController.luau`](../../../src/client/controllers/PetController.luau) `spawnBat` | Pet income | 4.2 × 1.1 studs (was 152 × 40 px), `TextScaled` | 32; 60 for the resident the local owner is inspecting in the pen panel | false | n/a | Fixed. The old script-side camera check (< 32) is replaced by `MaxDistance`. The inspected exception keeps the prior intent, which previously reached 75. The 60-stud value is a new named category: gate or station to the rear pen slot plus camera. Tune it in Play. |
| Pooled combat numbers `EchowingVisuals/Number` | [`EchowingGeometry.luau`](../../../src/client/controllers/EchowingGeometry.luau) `acquire`/`DamageNumber` | Per-target damage and crit | 3 × 1.25 studs × pop (1.35 for crit), offsets 0 | Mob 52, guardian 70, pickup 36 (was 110 for all) | false | n/a | Fixed. `DamageNumber` restates the cutoff whenever it reacquires an entry from the pool, because entries move between targets. The disabled warm pool starts at 52. [`EchowingScore.luau`](../../../src/client/controllers/EchowingScore.luau) passes `target.enemyId`; `"<Zone>.Guardian"` selects 70. An actor model argument applies `EnemyGuardian` and caps at `EnemyPlateCutoff`. No pickup values exist yet; `"Pickup"` reserves 36. |
| Lift Upgrade clone `<Plot>LiftUpgrade` in PlayerGui | [`PlotFixturePreview.client.luau`](../../../world/PlotFixturePreview.client.luau) | Station upgrade plaque | Cloned face · Front · 60 px/stud | 38 | n/a | 9 (`Deadlift` preview prompt) | Fixed. The clone inherits the template and restates Face, `PixelsPerStud` mode and the 38-stud cutoff. |
| Court preview toggles | [`CourtPreview.client.luau`](../../../world/CourtPreview.client.luau) | Guardian preview plate, chest and beacon faces | Toggles `Enabled` on authored GUIs only | Authored values (see placed table) | unchanged | View cleared court 13, Return to plaza 7 | Already compliant. Toggling never changes size or cutoff. The script now waits 5 s for the removed `EncounterPreview` and then stands down, so it creates no prompts and leaves the chest and beacon faces at their authored state. Retire it or point it at the live encounter. |
| Tutorial pointer world mark `TutorialWorldMark` in PlayerGui | [`HudPointer.luau`](../../../src/client/ui/HudPointer.luau) | World-anchored route marker | 1.8 × 1.7 studs, tip 3.6 studs above the target centre (12 for the step-5 guardian destination, now `Court.GuardianMark` instead of the removed `EncounterPreview`); glyph and outline are two `TextScaled` labels (outline at 1.16×) | 70 | false | n/a | Fixed. The projected screen label sat over the object at a constant 34 × 32 px. When the target is on screen in the clear band (y 17–75%, x 4–96%) and within 70 studs, a stud-sized billboard adorned to the target replaces it. Otherwise the fixed-size screen-edge arrow points at the target, including a far on-screen target beyond the cutoff. That arrow is HUD navigation. |
| Enemy plates, alerts, hit tally, respawn marker | [`EnemyPlates.luau`](../../../src/client/controllers/EnemyPlates.luau) | Ordinary and guardian plates | Roster `plate.width × plate.height` studs | Roster `plate.cutoff`: Pusher/Sweeper/Charger 52, Relay Scout 58, Dune Salvager 62, Rime Acolyte 64; Yard Custodian 95, Relay Marshal 105, Sunwell Regent 150, Rime Astronomer 155; later families 60/150 | false | n/a | Owned elsewhere (plates worker). Published on actors as `EnemyPlateCutoff`. |
| Enemy cast warnings | `EnemyWarnings.luau`, `EnemyCastFx.luau` | Ground warning geometry | Parts and beams, no GUI | n/a | n/a | n/a | Owned elsewhere. Add a row here if a warning gains GUI text. |
| Server Yard plate (`YardEncounters.luau`) | removed | Old fixed-pixel live Yard plate, `AlwaysOnTop = true` | n/a | n/a | n/a | n/a | Removed by the orchestrator. The file is gone from `src/server/managers`. |
| Guardian challenge prompt | `EnemyService.luau` | Interaction prompt | Default prompt UI | see Open | n/a | 12 | Owned elsewhere. Reach unchanged. |
| Pen gate, pen dispatch and deadlift prompts | `PlotFixturePreview.client.luau` | Interaction prompt | Default prompt UI | see Open | n/a | `B.PenReach` = 9 | Reach unchanged. |
| Audition captions | [`tools/echowing_audition.client.luau`](../../../tools/echowing_audition.client.luau) | Development rig gallery caption | Screen label at a projected point under a scripted fixed camera | n/a | n/a | n/a | Development tool only, not in the review place. Open if it ever ships. |

## Open

1. **Default `ProximityPrompt` artwork.** Every prompt uses the built-in style. Roblox renders it at a fixed pixel size and shows it only within `MaxActivationDistance` (7–13 studs from the character). It cannot take a camera cutoff or stud sizing. The 03 row asks for a 36-stud visual cutoff, which needs `Style = Custom` with a stud-sized billboard per prompt. That billboard would be hidden when the prompt is unavailable and would handle keyboard, gamepad and touch through the prompt events. Its look needs an art direction, and three prompt owners would each set `Style`. No custom prompt artwork exists to migrate.
2. **Pixel-width text outlines.** The shop title (`TextStrokeTransparency = 0`), pen income (`0.24`), figure plates and pooled numbers use the engine text stroke. Its width is a fixed number of screen pixels, so it does not scale with the label. The tutorial mark already uses a scaled second glyph. Replace the strokes the same way if the stroke reads too heavy at the cutoff or too thin up close. On `SurfaceGui` the Lift Upgrade `UIStroke` and ring strokes are canvas pixels at a fixed density and scale correctly.
3. **Tutorial mark occlusion.** `AlwaysOnTop = false` lets walls hide the mark within its range. If a court wall hides the guardian destination at a valid approach, decide between `true` for this one marker and moving its anchor.
4. **Guardian pointer range.** Step 5 points at `Court.GuardianMark`, about 59 studs inside the Yard entrance. With third-person camera distance, the world mark takes over from the edge arrow only a few steps into the court. Check that hand-off in Play.
5. **All cutoffs are starting values.** Record tuned values here after the occupied-map test.

## In-Play verification

For the orchestrator in native Play, in the project place. Keep FOV fixed. Record object path, distances, pixel widths and pass/fail per row.

- [ ] **Proportional size.** Per role, pick a stationary object. Move the camera back along the same ray to two in-range distances in a 1:2 ratio. The GUI's pixel width should roughly halve along with the object's, with the width ratio within 10%. Roles: pen number, bay number, assignment plaque, Lift Upgrade clone, shop title, approach ring, leaderboard title and rows, field and court destination, home plaque, pen income (normal and inspected), mob and guardian damage numbers, tutorial world mark, and enemy plates (plates worker).
- [ ] **Cutoff crossing.** Inspect each role 1 stud inside and 1 stud outside its cutoff, approaching and retreating. It shows inside and hides outside. Zoom the camera independently of the character to confirm the camera distance governs.
- [ ] **Pooled numbers.** Hit a Yard mob, then the Yard Custodian, then a mob again. Numbers on the guardian cut at 70 and those on the mob at 52 after pool reuse.
- [ ] **Tutorial pointer hand-off.** At step 3 (field entrance) and step 5 (guardian), retreat past 70 studs. The world mark disappears and the screen-edge arrow appears at the same moment. Neither shows twice and neither flickers at the boundary.
- [ ] **Wall occlusion.** Step behind a closed wall or court boundary. Object labels, plates, numbers and the tutorial mark are hidden by geometry and do not draw through.
- [ ] **Leave and re-enter.** Leave the range and return. State is intact: HP, prompt eligibility, Lift Upgrade level text and streaming of the plot fixture.
- [ ] **Prompt usability.** From third person with the camera behind the avatar, every prompt (Manage pen ×2, Train, Deadlift preview, View cleared court, Return to plaza, Challenge) appears and triggers at its reach. The visual cutoffs above never hide a label a valid use position needs.
- [ ] **Devices.** Repeat the size and cutoff checks at 16:9 and phone landscape.


## In-Play verification results (2026-11-27)

| Role | Test | Result |
|---|---|---|
| Region gate title (Hub → Calibration Yard, SurfaceGui, 150) | Camera on the face normal at 40 and 80 studs, FOV 70 | Projected sign width 488.8 → 244.4 px (ratio 2.000). The text shrank with the arch ✔ |
| Same sign | Camera at 149 and 151 studs, FOV 20 | Visible at 149, blank at 151 ✔. Re-entry is the same render path |
| Enemy plates, Yard (BillboardGui, stud root, 52) | Close (~14 studs) and about 44 studs | Plates keep the body proportion at both distances ✔. Cutoff ±1 capture is **Open** (Play was stopped from outside mid-test) |
| Screen-capture caveat | — | `MaxDistance` is measured from the real Studio or Play camera, not the capture tool's temporary camera. Captures must move the real camera |
| Default ProximityPrompt artwork | — | Still **Open** (see above) |
