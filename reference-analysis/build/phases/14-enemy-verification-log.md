# World 1 enemy verification log

This is the result log for the [mob and boss ability work order](11-mob-and-boss-abilities.md#prove-every-move), run against the integrated encounter in the project place (cloud place *Steal a Superhero Pet*, Studio Play, 2026-11-27). Every trial calls the normal cast path: `EnemyService` scheduler → `beginCast` → server warning → beat resolution. The fixture forces only the choice of move. Rotations were then verified separately with no forcing. [Runtime contract](12-enemy-runtime-contract.md) · [Roster data](../../../src/shared/Enemies/Roster.luau)

## Method

- **Victims.** Two Studio-only fixture avatars (`EnemyService.Studio("phantom")`) take part in targeting and hit tests exactly like players. **A** stands inside the expected footprint and **B** stands just outside it, so B is the "second avatar just outside the shape". For rings, B stands in the safe hole. For paired shapes, A stands in the safe gap and B in one shape. All other actors in the zone are parked (`freeze`) so one caster is isolated.
- **Trials per move.**
  - **Hit:** stand still through impact.
  - **Dodge:** A leaves the footprint 0.15 s after lock, before impact.
  - **Cancel:** the caster is killed 0.15 s into its wind-up, then force-respawned. The check is no resolution and no hit, warnings removed, and the next life's generation incremented.
  - **Sequence:** multi-beat moves only. A is hit by beat 1, then steps into a later beat's footprint, to prove the once-per-cast limit.
- **Evidence.** These live in the server cast log (`EnemyService.Studio("log")`): caster, generation, cast seq, lock/impact/end times, resolved footprints and per-victim hits with configured damage. The fixture module is `ServerStorage.MoveSuite` in the project place. It is Studio-only and should be removed before publishing. Its source is at `D:\Roblox\SuperheroPets\enemies\tests\`.
- **Damage columns.**
  - *Source-observed* is only a number read from footage.
  - *Configured* is the raw roster value.
  - *Actual* is what the avatar lost. The project has no defence or damage modifiers yet, so actual equals configured. On a real avatar the Pusher jab took **1000 → 997** in Play. Fixture-avatar deltas are quantised because Humanoid health is a 32-bit float near 1e9; for example, 7,200 reads as −7,168.

## Result per move

All 51 moves passed the hit, dodge and cancel trials, and all multi-beat moves passed the once-per-cast check. Every cancel left 0 warning parts and bumped the generation. "Warn" is the number of tagged warning footprints drawn for the cast.

| # | Move key | Footprint | Source-observed | Configured raw | Hit (A / B) | Dodge | Cancel | Warn | Notes |
|---:|---|---|---|---:|---|---|---|---:|---|
| 1 | Pusher.ShortJab | Lane 5×5 | — | 3 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Real avatar 1000→997 |
| 2 | Sweeper.CloseSweep | Self 8 | — | 4 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 3 | Charger.ShoulderCharge | Lane 6×13, dash | — | 5 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Root motion along locked lane |
| 4 | RelayScout.SignalSwing | Lane 5×6 | — | 14/17/20 | 1 / 0 ✔ (14) | 0 ✔ | ✔ | 1 | Pocket A |
| 5 | RelayScout.RodPulse | Self 9 | — | 19/23/27 | 1 / 0 ✔ (19) | 0 ✔ | ✔ | 1 | |
| 6 | DuneSalvager.SpadeSweep | Lane 7×22 | — | 28/34/42 | 1 / 0 ✔ (28) | 0 ✔ | ✔ | 1 | |
| 7 | DuneSalvager.ShieldDrop | Self 10 | — | 28/34/42 | 1 / 0 ✔ (28) | 0 ✔ | ✔ | 1 | |
| 8 | RimeAcolyte.SurveyLunge | Lane 7×23, dash | — | 60/75/90 | 1 / 0 ✔ (60) | 0 ✔ | ✔ | 1 | |
| 9 | RimeAcolyte.SurveyMark | Mark 10 | — | 75/94/113 | 1 / 0 ✔ (75) | 0 ✔ | ✔ | 1 | |
| 10 | VentStoker.VentPunch | Lane 6×9 | — | 280/322/364 | 1 / 0 ✔ (280) | 0 ✔ | ✔ | 1 | D₅ = 1,000 |
| 11 | VentStoker.CinderStamp | Self 9 | — | 400/460/520 | 1 / 0 ✔ (400) | 0 ✔ | ✔ | 1 | |
| 12 | FilterScavenger.PressureJet | Lane 6×19 | — | 1380/1587/1794 | 1 / 0 ✔ (1380) | 0 ✔ | ✔ | 1 | D₆ = 6,000 |
| 13 | FilterScavenger.CanisterDrop | Mark 9 | — | 2040/2346/2652 | 1 / 0 ✔ (2040) | 0 ✔ | ✔ | 1 | |
| 14 | SurgeLineman.ConductorDash | Lane 6×21, dash | — | 4680/5382/6084 | 1 / 0 ✔ (4680) | 0 ✔ | ✔ | 1 | D₇ = 18,000 |
| 15 | SurgeLineman.GroundContact | Mark 8 | — | 6480/7452/8424 | 1 / 0 ✔ (6480) | 0 ✔ | ✔ | 1 | |
| 16 | BraceWarden.BraceRam | Lane 8×14, dash | — | 9600/11040/12480 | 1 / 0 ✔ (9600) | 0 ✔ | ✔ | 1 | Authored 2026-11-28, D₈ = 40,000, fx `braceRam` |
| 17 | BraceWarden.PlateRebound | Self 11 | — | 14000/16100/18200 | 1 / 0 ✔ (14000) | 0 ✔ | ✔ | 1 | Authored, fx `plateRebound` |
| 18 | SightSurveyor.PointerCast | Lane 5×26 | — | 19200/22080/24960 | 1 / 0 ✔ (19200) | 0 ✔ | ✔ | 1 | Authored, D₉ = 80,000, fx `pointerCast` |
| 19 | SightSurveyor.SurveyRing | Ring 4–12 | — | 28800/33120/37440 | 1 (band) / 0 (hole) ✔ | 0 ✔ | ✔ | 1 | Safe hole verified. Authored, fx `surveyRing` |
| 20 | SealBearer.SealThrust | Lane 7×20, dash | — | 41600/47840/54080 | 1 / 0 ✔ (41600) | 0 ✔ | ✔ | 1 | Authored, D₁₀ = 160,000, fx `sealThrust` |
| 21 | SealBearer.TwinStamps | 2 × Mark 5 at ±7 | — | 64000/73600/83200 | 0 (gap) / 1 ✔ | gap 0 ✔ | ✔ | 2 | 4-stud centre gap verified. Authored, fx `twinStamps` |
| 22 | YardCustodian.GaugeLane | Lane 7×20 | — | 16 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 23 | YardCustodian.ArmStrike | Lane 6×6 | — | 7 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Edge fallback to lane implemented |
| 24 | YardCustodian.PlateShockwave | Mark 9 | — | 12 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 25 | RelayMarshal.SemaphoreLane | Lane 8×32 | — | 52 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 26 | RelayMarshal.ShutterFlash | Lane 6×18 | — | 32 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 27 | RelayMarshal.RallyDisc | Mark 12 | — | 40 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 28 | SunwellRegent.StaffSightline | Lane 9×40 | — | 95 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 29 | SunwellRegent.DialStrike | Mark 14 | — | 120 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 30 | SunwellRegent.ThreeEruptions | Lane 7×30 in 3 × 10-stud beats (+0/0.18/0.36) | — | 65 once | 1 / 0 ✔ | 0 ✔ | ✔ | 3 | Sequence: stepped into beat 3 after hit, still 1 hit ✔ |
| 31 | RimeAstronomer.LensPulse | Lane 8×38 | 147 (A 11:32.7) | 147 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 32 | RimeAstronomer.OrbitLane | Lane 10×44 | 369 (A 11:33.4) | 369 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 33 | RimeAstronomer.OrbitCollapse | Mark 16 | 170 (build/02) | 170 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 34 | FurnaceWarden.FurnaceLane | Lane 10×45 | — | 1000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 35 | FurnaceWarden.VentBurst | Self 15 | — | 800 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 36 | FurnaceWarden.SlagFall | Mark 12 | — | 1200 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 37 | PurgeOverseer.FilterPurge | Lane 11×48 | 6.3K hit at Fresh 27:02, unassigned | 6300 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 38 | PurgeOverseer.PressureDome | Self 17 | — | 7200 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 39 | PurgeOverseer.SettlingCloud | Mark 11 | — | 4200 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 40 | GildedConductor.ConductorLane | Lane 10×48 | 17.8K hit at Fresh 38:37, unassigned | 18000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 41 | GildedConductor.GroundBolt | Mark 12 | — | 18000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 42 | GildedConductor.CrownDischarge | Self 18 | — | 23400 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | |
| 43 | ButtressColossus.ButtressDrive | Lane 12×34 | — | 38000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Authored, fx `buttressDrive` |
| 44 | ButtressColossus.Counterweight | Mark 13 | — | 44000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Authored, fx `counterweight` |
| 45 | ButtressColossus.TwinPress | 2 × Lane 7×32 at ±7 | — | 50000 once | 0 (corridor) / 1 ✔ | corridor 0 ✔ | ✔ | 2 | 7-stud corridor verified. Authored, fx `twinPress` |
| 46 | MeridianSeer.MeridianSight | Lane 7×50 | — | 72000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Authored, fx `meridianSight` |
| 47 | MeridianSeer.SteppedOrbit | Ring 7–17 | — | 88000 | 1 (band) / 0 (hole) ✔ | 0 ✔ | ✔ | 1 | Authored, fx `steppedOrbit` |
| 48 | MeridianSeer.FallingMarkers | 2 × Mark 7 (+0 / +0.30, 16 forward) | — | 96000 once | 1 / 0 ✔ | 0 ✔ | ✔ | 2 | Sequence: moved into marker 2, still 1 hit ✔. Authored, fx `fallingMarkers` |
| 49 | SpireSealkeeper.SealCleave | Lane 11×48 | — | 160000 | 1 / 0 ✔ | 0 ✔ | ✔ | 1 | Authored, fx `sealCleave` |
| 50 | SpireSealkeeper.RecedingCrown | Ring 6–18 | — | 192000 | 1 (band) / 0 (hole) ✔ | 0 ✔ | ✔ | 1 | Authored, fx `recedingCrown` |
| 51 | SpireSealkeeper.ClosingSeal | Mark 12 (+0) then Lane 8×38 (+0.40) | — | 216000 once | 1 / 0 ✔ | 0 ✔ | ✔ | 2 | Sequence: moved into the lane after the disc, still 1 hit ✔. Authored, fx `closingSeal` / `closingSealLane` |

Rows 16–21 and 43–51 are **authored** under the owner decision of 2026-11-28 for the unfilmed slots 8–10. The authored pass kept every footprint, wind-up, recovery and damage value, so the hit, dodge, cancel and sequence results above still stand and were not re-run. Only the client `fx` and `pose` keys changed. The cast effects are verified in [the section below](#zones-810-authored-cast-effects-2026-11-28). Reference parity stays **Open** because no footage exists.

## Zones 8–10 authored cast effects (2026-11-28)

Each of the 15 zone 8–10 moves now has its own effect family in [`EnemyCastFx`](../../../src/client/controllers/EnemyCastFx.luau), listed under "Authored zone 8–10 families". Each family pairs temporary, non-colliding geometry with four layered Niagara Systems in `/Game/EnemyVFX/Late/<Family>/`: `Source`, `Crest`, `Ground` and `Impact`. There are 61 systems with 381 stage emitters, authored by [`bake_enemy_late.py`](../../../tools/niagara/bake_enemy_late.py) from the recipes in [`enemy_late_vfx.py`](../../../tools/niagara/enemy_late_vfx.py) in the dedicated UE 5.8.4 project `D:\Roblox\SuperheroPets\vfx\unreal\EnemyLate`. Each system bakes 32 frames. These are packed into 77 sheets. Each family has a `source` sheet (8×8 grid of 128 px cells: the wind-up in cells 0–31 and the travelling crest in cells 32–63), and its ground and impact each fill two 4×4 pages of 256 px. All 77 sheets were uploaded to the group, and their IDs are bound in `EnemyCastLateSheets.luau`. [Bake record](../../../world/art/EnemyVFX/late-manifest.json) · [Peaks](../../evidence/w1-zone8-10-cast-peaks.jpg) · [Wind-ups](../../evidence/w1-zone8-10-cast-windups.jpg)

**Method.** The checks ran in Studio Play in a private duplicate built from the checkout (`D:\Roblox\SuperheroPets\claude-w1-enemy-abilities-casts.rbxlx`). They used the normal cast path, with only the choice of move forced through `EnemyService.Studio("force")`. Each cast had one fixture target in front of an isolated caster, and the avatar was parked on the same floor outside aggro so that the zone stayed occupied. Frames were held on the server cast clock with the Studio-only review hold: the workspace attribute `EnemyFxFrozenAt` is read by both `EnemyCastFx` and `EnemyAnimator`, and `EnemyFxCamera` sets the review camera. The warnings that were live at the held time are pinned, and later warnings are hidden while a frame is held. Each move was captured from a player-eye combat camera at 75–88 % of its wind-up with its warning live, at release or peak, and, for selected moves, in the tail. A second cast was then captured at peak with the player's `ReducedEffects` set. Frames are in `D:\Roblox\SuperheroPets\zones\abilities\captures`, and per-zone contact sheets are in `zone8/9/10-cast-review.jpg`. The final pass (wind-up, peak, tail and reduced frames after the last fixes) used the uploaded IDs, and all 77 preloaded with `Success`. Earlier first-pass frames used local copies of the same PNGs through `EnemyVfxLocalSheets`.

| Move · fx | Geometry seen in Play | Attached / free / planted | Niagara seen (source · crest · print · impact) | Reduced | Result |
|---|---|---|---|---|---|
| BraceRam · `braceRam` | Iron tower shield with amber rim and boss, two hot furrows, slate chips | Shield on the caster's root through the dash; chips free; furrows and bursts planted | ✔ · ✔ · ✔ · ✔ (start and stop) | Shield, crest, first wake, print, burst | Pass |
| PlateRebound · `plateRebound` | Shield hoisted overhead, planted rim-down; flagstone ring heaving outward | Shield in the caster's hands; slab ring planted on the self disc | ✔ · ✔ · ✔ · ✔ | Shield, 6 slabs, sheets | Pass |
| ButtressDrive · `buttressDrive` | Five-panel shield wall rising at the lane start, sliding down the lane and toppling; five furrows | Sources on both shoulder guards; wall free after release; bursts planted along the lane | ✔ · ✔ · ✔ · ✔ ×3 | Wall, furrows, sheets | Pass |
| Counterweight · `counterweight` | Trebuchet weight on its rope over the mark, drop, squash, shards, snapped rope, chunks | Source at the raised hand; weight independent over the locked mark; burst at the mark centre | ✔ · — · ✔ (crater) · ✔ | Weight, 5 shards, sheets | Pass |
| TwinPress · `twinPress` | One banded battering ram per lane, cocked, then driven down its own lane | Sources on both hands; rams free on their own lanes; corridor never entered | ✔ · ✔ · ✔ · ✔ ×2 per lane | Rams, sheets | Pass |
| PointerCast · `pointerCast` | Brass telescope levelled in the hand, star beam, facet prisms, end star, trail motes | Telescope on the hand; beam from the live lens; prisms free; star and motes planted | ✔ · ✔ · ✔ · ✔ | Telescope, beam, sheets | Pass |
| SurveyRing · `surveyRing` | Brass survey ring with ticks and upright crystal shards on the band, crystal needle | Beads on the tracing wrist; ring planted on the band only | ✔ · ✔ · ✔ · ✔ ×2 | Ring (14 segments), shards, sheets | Pass |
| MeridianSight · `meridianSight` | Crystal orb with two brass bead rings, long star beam with four meridian rings, end shards | Orb on the hand; beam from the live orb; rings free; shards and bursts planted | ✔ · ✔ · ✔ · ✔ ×3 | Orb, beam, sheets | Pass |
| SteppedOrbit · `steppedOrbit` | Three planets stepping around the band in three jumps over a brass track, arc trails | Sources on both hands; planets and track planted on the band | ✔ · ✔ (per planet) · ✔ · ✔ | Planets, 12-segment track, sheets | Pass |
| FallingMarkers · `fallingMarkers` | Crystal star shard with brass cap falling over each mark, embedded and cooling; splinters | Source at the raised hand; each shard over its own locked mark | ✔ · — · ✔ (scar) · ✔ per beat | Shards, sheets | Pass |
| SealThrust · `sealThrust` | Gold lance with EditableMesh spike tip and square seal guard; seal mark at the stop | Lance on the caster's root through the dash; mark planted | ✔ · ✔ · ✔ · ✔ (start and stop) | Lance, wake, sheets | Pass |
| TwinStamps · `twinStamps` | Two gold seal discs with sun glyphs descending and stamping | Sources on both hands; each seal independent over its mark; gap untouched | ✔ · — · ✔ (glyph) · ✔ ×2 | Seals (4 rays), sheets | Pass |
| SealCleave · `sealCleave` | Gold seal blade overhead, slammed; white-gold cleave plane; gold seam with popping seal tiles | Blade on the hand; plane free; seam, tiles and bursts planted | ✔ · ✔ · ✔ · ✔ ×3 | Plane, seam, 7 tiles, sheets | Pass |
| RecedingCrown · `recedingCrown` | Gold bead halo; crown of gold EditableMesh tines and seal-glow band receding across the band | Halo over the head; crown planted on the band, never inside the safe radius | ✔ · ✔ ×4 · ✔ · ✔ ×4 | 10 tines, band, sheets | Pass |
| ClosingSeal · `closingSeal` / `closingSealLane` | Seal held overhead; broad stamp seal descends and closes up; seal wheel rolls down the lane | Seal on the hands; stamp independent over the mark; wheel free down the original aim | ✔ · ✔ · ✔ (disc and lane) · ✔ | Stamp, wheel, sheets | Pass |

Rose-red warnings stayed readable in every wind-up frame. The geometry sits beside or above the footprint, and the falling objects are smaller than the mark they fall on. The ring geometry stays on the band. Each release happens after the server removed the beat's warning. For two-beat moves, the warning of the later beat stayed visible during the first release.

**Fixes found in Play.** Source boards are depth-tested at their centre and were hidden by posed limbs, so they now sit 0.75 × rig scale in front of the body. The hoisted shield was turned more upright so its face reads. The Buttress Drive wall was lowered to 1.45 × rig scale so the Colossus's body stays visible, and its panel stagger was reduced. The counterweight was enlarged. The Closing Seal stamp now shrinks as it closes. The Twin Stamps burst was enlarged.

**Rebind to the hand-made rigs (looks pass, cloud version 167).** The table above was captured on the earlier rigs. The effects now attach to the new hand-made parts named in `EnemyRigs`. The Brace Warden template height is now 6.3 instead of 5.6. Brace Ram and Plate Rebound draw a translucent amber bulwark pane. It is 1.3 × 1.22 times the warden's own `TowerShieldFace` and sits 0.25 studs in front of it, following that part every frame. The iron shield drawn earlier remains only as a fallback for a rig without the part. Their source sits at `TowerShieldBoss`. Buttress Drive takes its two sources from `TowerShieldBossL` and `TowerShieldBossR`. The Meridian Seer's `CastSocket` is on its `StaffOrb`, so Meridian Sight, Stepped Orbit and Falling Markers start at the orb. Meridian Sight's bead rings and Stepped Orbit's planets circle it. These checks were made by measurement in Play in the private duplicate, without new captures. The Brace Warden had `EnemyHeight` 6.3 and rig scale 0.96, and its `NameplateAnchor` was at Y 6.45, above the head and crest. Its pane measured 2.1 × 3.3 studs at 0.25 studs from the face, and its source was 0.34 studs from `TowerShieldBoss`. On the Meridian Seer, `CastSocket` was parented to `StaffOrb` at height 13.5. Meridian Sight's source was 0.36 studs from the orb, with all 25 armillary parts within 1.68 studs, and Stepped Orbit's source was also 0.36 studs from the orb, with its planets at 2.41 studs. **Pass.**

**Cloud place (80629123213061).** In Edit, every changed module matched the checkout: `Roster`, `EnemyCastFx`, `EnemyCastLateSheets` (77 IDs), `EnemyCastMotion` and `EnemyAnimator`. No review helper was present in the place. `save_place` returned NotNeeded because Team Create saves the session. In cloud Play, a client preview of Counterweight and Twin Stamps drew its crest boards, and all 77 sheets preloaded. However, `screen_capture` returned a blank frame because the shared window was not in the foreground. **Pass** for synchronisation and loading. A visual check in the cloud place is **Open**.

**Open.** Reference parity (there is no footage). Observer, mobile and multi-client views. A capture of each tail for every move (tails were captured for Brace Ram, Counterweight and the Closing Seal lane only). Lane floor prints read faintly at shallow camera angles; they play after the warning has been removed. New captures of the bulwark pane, the Seer's StaffOrb sources and the Colossus shield-boss sources. The Colossus sources match the `TowerShieldBossL`/`R` names in `EnemyRigs`, but their positions were not measured in Play. A visual check of the casts in the cloud place.

## AI selection over two rotations (unforced)

| Actor | Observed sequence | Expected | Result |
|---|---|---|---|
| Pusher / Sweeper / Charger | own move ×3 | signature move only | ✔ |
| Relay Scout, Dune Salvager, Rime Acolyte, Vent Stoker, Filter Scavenger, Surge Lineman, Brace Warden, Sight Surveyor, Seal Bearer | 1 > 1 > 2 > 1 > 1 > 2 | second move on every third cast | ✔ (all nine) |
| Yard Custodian | GaugeLane > ArmStrike > PlateShockwave > ArmStrike ×2 | A B C B | ✔ |
| Relay Marshal | Semaphore > Shutter > Rally > Shutter ×2 | A B C B | ✔ |
| Sunwell Regent | Sightline > Dial > Eruptions ×2 | A B C | ✔ |
| Rime Astronomer | Lens > Orbit > Lens > Collapse ×2 | A B A C | ✔ |
| Furnace Warden | Furnace > Vent > Furnace > Slag > Furnace > Vent > Furnace | A B A C | ✔ (7 casts) |
| Purge Overseer | Purge > Cloud > Dome ×2 | A C B | ✔ |
| Gilded Conductor | Bolt > Lane > Bolt > Crown > Bolt > Lane > Bolt | B A B C | ✔ (7 casts) |
| Buttress Colossus | Drive > Counterweight > Press ×2 | A B C | ✔ |
| Meridian Seer | Sight > Orbit > Sight > Markers > Sight > Orbit > Sight | A B A C | ✔ (7 casts) |
| Spire Sealkeeper | Cleave > Crown > Seal > Cleave > Seal, twice | A B C A C | ✔ |

A pocket never had more than two damaging wind-ups at once. In the Yard pocket 1 approach, Pusher and Charger wound up together while the Sweeper waited, then the Sweeper wound up.

## Life cycle and safety checks

| Check | Result |
|---|---|
| Kill mid-wind-up, all 51 moves | No hit, no late resolution, warnings removed, generation +1 on respawn ✔ |
| Kill between beats (multi-beat) | Covered by the cancel trial for rows 21, 30, 45, 48 and 51, all killed before beat 1. Kill between beat 1 and beat 2 is **Open** (not run separately). |
| Stale event after respawn | Hits and casts are keyed by generation, and a `Canceled` event is broadcast. Damage from an old generation returns 0 (`Damage` checks the generation) ✔ |
| Leash / leaving the field | Leash now cancels unresolved beats before the return (code change during this run). Play re-check is **Open**. |
| Ordinary respawn spot | Waits for a slot at least 10 studs from every avatar, so a test dummy near home blocked the respawn as designed ✔ |
| Population | Yard 10, Grove 12, Basin 12, Array 13 ordinary (47) plus 6 × 12 in zones 5–10, and one guardian per court: 129 actors ✔ |
| Two real players: contributor vs spectator, both contributing, full bag, death while carrying | **Open.** The Studio MCP can only start a single-client Play. The rewards module exposes `Studio("Credit"/"Die"/"Bank")` for a manual two-client run. |
| Low effects, wall-shortened rush, low-quality warning boundary | **Open** (not run). Lanes are clipped against solids and the floor edge in code. |

## Gameplay path, rigs and plates (Play, single client)

| Check | Result | Evidence (scratch) |
|---|---|---|
| Catalog-dressed rigs | All 22 templates built from Roblox catalog items through `CreateHumanoidModelFromDescription` (R6), with `EnemyRigSource = catalog` for every template. Heights are Roster targets, except Seal Bearer at 6.37 (the mob scale clamp stops at the tall hat) | — |
| Two fixes found in Play | (1) `ShoulderAccessory` → `ShouldersAccessory`. Every shoulder-item look had failed to build, so the Yard and Bulwark zones had no actors. (2) Accessory handles are now snapped to their body attachments before measuring. The Dune Salvager had measured 43.9 studs because welds don't solve in ServerStorage | — |
| Notice → chase → wind-up → impact, Yard pocket 1 | Pass. At most two concurrent wind-ups. A real avatar took the jab (1000→997) | `D:\Roblox\SuperheroPets\enemies\play\yard-p1-*.jpg` |
| Ordinary kills through normal play | Pass. A starter pet's real casts killed Pusher, Sweeper and Charger. Cash rose by $15 per kill (fixture value), and Power increased | `yard-p1-ko-grounded.jpg` |
| K.O. → hide → respawn | Pass. K.O. at 0 s, costume and hull hidden at 1.55 s, respawned with a new generation and restored costume at 8.0 s | — |
| Yard Custodian clear | Pass. Cash +$320, Power +180, distinct clears 1, 1 pack reserved, Yard return unlocked, about 100 s respawn. The whole costume hid with the body. The personal chest and home beacon appeared | `yard-custodian-armstrike-lane.jpg`, `yard-custodian-ko-chest-beacon.jpg` |
| Overhead plate | Pass after a fix. Labels were created with `TextScaled` then `TextWrapped = false`, which turns scaling back off in this Studio build, so titles and digits drew at 8 px. With the order fixed, the plates read as pink name + gold level, a capsule track and centred `12 / 12` | `yard-p1-plates-close.jpg` |
| Respawn plate | The countdown was hidden behind the chest standing on the court mark. The anchor is now lifted above it (max(6.5, 0.8 × guardian height)). Re-capture is **Open** | — |
| Enemy tick robustness | Another session added work to `PetCombatManager`'s Heartbeat block, and it stalled the enemy step there (K.O.s never advanced). `EnemyService` now runs its own Heartbeat loop, so the external `Step` call is a no-op | — |
| Zones 2–10 visual pass at avatar scale; paired reference frames | **Open.** Play was stopped from outside the session roughly every 1–5 minutes during this run, by something other than this session and the Echowing session, which blocked the longer capture walk | — |
