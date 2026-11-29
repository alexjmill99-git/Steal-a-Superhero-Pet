# 15a · Feedback runtime: receipts, director, layers, pools, flags and sound

[Feedback catalog](15-feedback-effects-catalog.md) · [Production chapter 07](../production/07-interface-and-feedback.md) · [World UI distance table](03-ui-work-orders.md#world-ui-distance-and-sizing) · [VFX authoring](../vfx-authoring.md)

**Deliverable.** This chapter is the build contract for the catalog's "Runtime structure". It names each receipt the server emits, the client modules that present it, the layer order, the pool caps and coalescing rules, the six owner flags, the settings hooks and the sound buses. It also says which module owns each catalog row, so implementation slices never edit the same file. Approved by the orchestrating session on 2026-11-28 as the Phase 2 basis. Owner approval of the six flags is still open.

## 1 · What exists and what stays Open

The inventory of 2026-11-28 found these server writers. A row can be built only where its result is committed on the server.

| Server system | Owner | Results it commits today |
| --- | --- | --- |
| Encounter payouts, streak, guardian chest, carry, bank, loss, gates | `src/server/managers/EncounterRewards.luau` | `CreditKill`, `grantGuardian`, `openChest`, `bank`, `resolveLoss`, `onDeath`, `returnHome`, gate admission in `step()` |
| Enemies, K.O., respawn | `src/server/managers/EnemyService.luau` | `defeat()` broadcasts `EnemyNet.EnemyFX "Defeated"` |
| Cash, Power, level, training, pen, packs, pet requests | `src/server/managers/PetRoleManager.luau` | `CreditEncounter`, `updateTraining`, `BankWrappers`, `RecordLoss`, the `RoleRequest` actions (`Assign`, `AssignBest`, `PenEquip`, `Evolve`, `EvolveAll`, `EquipBest`, `Open*Pack` and the rest) |

The following have **no server system**. Their rows stay **Open (system missing)**, and their presenters are not built. Fixture grants in `HudReview` and `PetBinder` are not receipts and never drive feedback on the live route.

- Rebirth: W6, H4.
- Upgrades shop: F6, M5.
- Daily or free claim: M3, M4.
- Trails and auras: W4, T4.
- Vendor stalls: W5.
- Potions and buffs: H7.
- Paid purchase: T6, M6.
- Field chest targets: L2.
- Hub free pack: L8.
- Index claim: P11.
- Shrine lock: G4.
- Live tutorial objective: G1–G3. These present in fixture mode only, so their live parity stays Open.

C3, C4 and C5 belong to the enemy and pet move phases (11, 12 and pet-ability-build), so they are out of this runtime. X1–X6 are not parity rows.

## 2 · Receipt contract

Shared module `src/shared/Net/FeedbackContract.luau` freezes the kind names and field lists. Transport is one `RemoteEvent`, `ReplicatedStorage.FeedbackNet.Receipt`. `FireClient(player, receipt)` sends it to the player who earned the result. Receipts never carry instructions. The server has already applied the result when it emits.

Every receipt has `{ kind, id, seq, at }`:

- `id` is the committed result's own key (`rewardId`, `bankId`, `lossId`, the request number).
- `seq` is a per-player counter.
- `at` is `workspace:GetServerTimeNow()`.

The client discards an `id` it has already presented, keeping a bounded memory of 512 ids. Presentation never grants, so a duplicate can only double a picture, and the dedupe stops that too.

| Kind | Emitted by (server) | Payload fields | Rows |
| --- | --- | --- | --- |
| `KillReward` | `EncounterRewards.CreditKill` after `Roles.CreditEncounter` returns `ok`, not duplicate | `enemyId, guardian, origin: Vector3, cash, power, streak, streakBonus, streakEndsAt, cashTotal, powerTotal` | L1, F2, F4, H1, H2 |
| `Level` | `PetRoleManager.publishProgress` / `updateTraining` when `playerLevel` rises | `from, to, firstOfSession, origin` | F5, H2 |
| `TrainingTick` | `PetRoleManager.updateTraining` per tick | `power, powerTotal, origin` | F1, W3 |
| `ChestReady` | `EncounterRewards.grantGuardian` when `fit > 0` | `zoneKey, origin, wrappers: {tier}, carried, capacity` | L3 |
| `ChestOpened` | `EncounterRewards.openChest` with fresh wrappers | `zoneKey, origin, wrappers: {tier}, carried, capacity` | L3, L4 |
| `Banked` | `EncounterRewards.bank` after `BankWrappers` saves | `count, tiers, packCount` | L6, H3 |
| `Teleport` | `EncounterRewards.returnHome` before `PivotTo(home)` | `from: Vector3, to: CFrame, reason: "Beacon" \| "Capacity"` | W1 |
| `Death` | `EncounterRewards.onDeath` | `origin, lost, lossId?` | C6 |
| `GateOpened` | `EncounterRewards.step` when a zone first enters `OpenGates` for this player | `zoneKey, origin` | T3, W2 |
| `ZoneEntered` | `EncounterRewards.step` when `zoneIndexAt` changes for this player | `zoneKey, title, biome` | T7 |
| `Notice` | `EncounterRewards.notice(player, text, tone)`, `PetRoleManager.onRequest` replies | `tone: "info" \| "error" \| "milestone" \| "warning" \| "hint", code, text` | T1, T2, T3, L5, P12 |
| `Placed` | `PetRoleManager` `Assign` / `AssignBest` commit | `places: {place, species}, best: boolean` | P7, P8 |
| `Evolved` | `PetRoleManager` `Evolve` / `EvolveAll` commit | `species, fromLevel, toLevel` | P9, P10 |
| `PenIncome` | No emitter. The client samples `BatCash` and `snapshot.rate` (H1 roll, L7 puff) | none | H1, L7 |

The existing `RewardNotice` and `RewardNoticeAt` attributes keep being written for compatibility. The client shows the `Notice` receipt only and never both.

The Studio hook `FeedbackReceipts.Studio("Emit", player, kind, payload)` lets the studio-runner emit a receipt for captures. It runs only when `RunService:IsStudio()`.

## 3 · Client modules and file ownership

New folder: `src/client/feedback/`. The controller `src/client/controllers/FeedbackDirector.luau` joins `init.client.luau` after `HudController` and before `EnemyAnimator`.

| Module | Job | Rows it owns |
| --- | --- | --- |
| `controllers/FeedbackDirector.luau` | Connects `FeedbackNet.Receipt`, dedupes, fans out by kind, owns the `Debug.Fire(kind, payload)` presentation-only test path | none directly |
| `feedback/Flags.luau` | Owner flags and minor authored options (section 8) | all flags |
| `feedback/Settings.luau` | Reads settings attributes. `Changed` signal | all |
| `feedback/Sound.luau` | SoundGroups, cue registry, per-family rate limits, streak pitch | sound columns |
| `feedback/Store.luau` | Signal hub the HUD subscribes to: `counter`, `punch`, `level`, `badge`, `flight`, `banner`, `hp` channels | H1, H2, H3, F5 data |
| `feedback/Pools.luau` | Generic pooled instance factory with hard caps and eviction | none |
| `feedback/WorldText.luau` | Stud-sized floaters: kill reward, training tick, pickup values, LEVEL UP ghost, carry count | F1, F2, F4, L4 |
| `feedback/Loot.luau` | Kill-loot pieces, burst, rest, magnetize to HumanoidRootPart, pack flight to carry socket | L1, L3, L4, L5 |
| `feedback/Toasts.luau` | Top-centre toast stack (reference) or three lanes (flag), the zone title | T1–T7, L5, P12, F6 |
| `feedback/ScreenFx.luau` | Teleport wash, bumper, scrim, low-HP pulse (flag) | W1, P1, C6, H6 flag |
| `feedback/Flights.luau` | Screen-space flights from a world point to a HUD control (`AbsolutePosition`) | L6, L8, P5, M3 |
| `feedback/VfxTemplates.luau` | Builds `ReplicatedStorage.FeedbackVFX` placeholder templates with Roblox emitters. Reads baked sheets from `FeedbackVfxSheets` | all Niagara systems |
| `feedback/FeedbackVfxSheets.luau` | Generated table of baked sheet ids per system. `""` while blocked | Niagara |

Existing files and the rows they own:

| File | Rows | Change |
| --- | --- | --- |
| `ui/HudGroups.luau` | H1, H2, H3, H5, H6, H8, F4 chip | Subscribe to `Store` for tween, punch, badge and banner. Replace the static streak chip with the live `KillStreak*` attributes. Render the toast slot from `Toasts` only. |
| `ui/HudApp.luau` | H1/H2 data, local refusals | `toast()` calls `Toasts.Push`. Remove the local `feedback` string. Feed `Store` the latest server values. |
| `ui/MenuKit.luau` | M1, M2 | Shell open and close motion, tab-switch brighten and click cue, empty-body delay per flag |
| `ui/PackReveal*.luau` | P1–P5 | Route existing sounds through the UI bus. Add rarity ring and ray Niagara binding. Collect flight to the binder button. |
| `ui/PetBinder.luau`, `ui/PetRolePanel.luau` | P6, P7 picker, P9, P10, P12, M7 | Request replies go to `Toasts` (retire the transfer label as a second top-centre channel). Tile blink and in-place update. |
| `ui/HudPointer.luau` | G2, G3 | Fixture-only chevron and bob timing |
| `controllers/EnemyPlates.luau` | F3, F7, C2, C1 flash | Verify the existing behaviour. Add the K.O. pop timing and the `HitSpark` call. |
| `controllers/EnemyAnimator.luau` | C1 knock and ragdoll | Verify only |
| `controllers/PetController.luau` | W7, P7 land, P9 burst (flag) | Placement rise tween, evolution burst hook |
| `controllers/VfxPlayer.luau` | Niagara playback | Add `VfxPlayer.AddLibrary(folder)` so `Play` resolves names from `FeedbackVFX` after `EchowingVFX` |
| `controllers/EchowingAudio.luau`, PackReveal sounds | Bus routing | Parent their sounds to `WorldSFX` and `UI` respectively |
| `tools/install_feedback_sounds.py` (new) | Sound | Synthesizes original cues into Studio content, like `install_pack_sounds.py` |

## 4 · Layer stack

The order runs front to back, with the ScreenGui `DisplayOrder` for each.

| Layer | Instance | DisplayOrder | Notes |
| --- | --- | ---: | --- |
| Teleport wash | `FeedbackWash` ScreenGui | 40 | W1 observes the wash covering the HUD (A 02:51.15), so it sits above everything, including the takeover. |
| Takeover | PackReveal's ScreenGui | 30 | Unchanged |
| Modal stack | HUD overlay route | 5 (ZIndex 20) | Unchanged |
| Toast lanes | `FeedbackToasts` ScreenGui | 6 | Above the HUD, below modals' takeover. Top centre under the HP bar. |
| HUD | `ExpeditionHUD` | 5 | Unchanged |
| Screen FX | `FeedbackScreenFx` ScreenGui | 4 | Darken, scrim, low-HP pulse (flag) |
| World labels | `BillboardGui`s in `workspace.FeedbackWorld` | none | Stud-sized, explicit `MaxDistance`, `AlwaysOnTop = false` |
| World FX | `VfxPlayer` clones, loot meshes | none | Noncolliding, `CanQuery = false`, `CanTouch = false` |

Every feedback ScreenGui uses `IgnoreGuiInset = false`, `ScreenInsets = DeviceSafeInsets` and `ResetOnSpawn = false`.

## 5 · World UI roles

These are fixed `MaxDistance` values from the [distance table](03-ui-work-orders.md#world-ui-distance-and-sizing). The root `Size` is `UDim2.fromScale(widthStuds, heightStuds)` with zero offsets. Distance scaling and `UIScale` stay disabled.

| Role | Root (studs) | MaxDistance |
| --- | --- | ---: |
| Pickup value, training tick (F1), kill reward (F2) over the local avatar | 4 × 1.1 | 36 |
| Streak chip (F4) over the avatar | 3.2 × 1.2 | 36 |
| Carry fraction (L4) | 2.4 × 1 | 44 |
| Mob hit tally, K.O. (F3) | existing | 52 (zone value via `EnemyPlateCutoff`) |
| Guardian tally, K.O., respawn plate (F3, F7) | existing | 70 / guardian plate 95–155 |
| Pen income label (W7) | existing | 32 |
| LEVEL UP ghost over the head (F5) | 4 × 1 | 36 |

## 6 · Pools, caps and coalescing

| Pool | Cap | Over the cap |
| --- | ---: | --- |
| Loot pieces | 60 | Oldest resting piece magnetizes immediately |
| World floaters | 24 | Oldest is recycled |
| Flights | 12 | New flight snaps the oldest to its target |
| Toast lines | 3 per lane, or 3 stacked in reference mode | Oldest line drops |
| VfxPlayer clones | existing per-template pools, fleck cap 72 | existing |

Coalescing:

- **Cash and Power floaters.** A `KillReward` within 0.3 s of the last one merges into the visible floater: the values add and the text re-pops. Outside the window, a new value **replaces** the old floater (F2). It never stacks.
- **Training ticks (F1).** At most 10 alive. Past that, the oldest recycles.
- **Level label (F5).** The newest level replaces the label in place. Chained levels re-pop.
- **Pickup ticks.** One per 0.08 s at most. Pitch rises 4% per tick across a streak and resets after 0.6 s idle. Only plays when the `PickupSounds` flag is on.
- **Refusal repeats (T2).** Reference mode adds a line about 3% lower, up to three. Lanes mode refreshes the top line with "×N".

## 7 · Counter settlement (H1, H2)

`Store` keeps `target` (the latest server value from `BatCash`, `BatPower`, `BatXP`, `BatPlayerLevel`) and `shown`.

During a loot stream, a `KillReward` places `cash` and `power` in `held`. The HUD shows `target − held`. Each arriving piece releases its share, and each step punches the label 6% over 0.1 s. When the stream ends, or 2.0 s after the receipt at most, `held` returns to 0. The label then tweens over 0.25 s to `target`, so it always lands on the server value.

Pen income (`BatCash` rising without a receipt) rolls continuously, with no punch and no icon flight. A decrease (a spend) snaps without a tween. If a menu opens mid-flight, the stream still completes, because it is world-space and ticks on `RenderStepped`.

## 8 · Owner flags and authored options

`feedback/Flags.luau` exports `Flags.Get(name) → boolean` and `Flags.Changed`. Defaults reproduce the reference. In Studio, `ReplicatedStorage.FeedbackNet` attributes `Flag<Name>` override the default, for before/after captures only. In production the defaults stand until the owner decides.

| Flag | Default (reference) | On (authored proposal) | Rows |
| --- | --- | --- | --- |
| `RebirthBurst` | Hard cut | White wash 0.2 s, `Progress/RebirthBurst`, milestone toast, Power count-down 0.4 s | W6 (system missing; presenter stub only) |
| `LowHpPulse` | No warning | Red edge pulse below 25% HP. Off with reduced effects. | H6 |
| `ToastLanes` | Single stack: lines overprint, repeats add lines | Three lanes (milestone, info/error, hint), 3 lines each, separate band under the objective card, ×N refresh | T1–T7 |
| `EvolveBurst` | Text, in-place tile change, triple cue, no particles | `Collection/EvolveBurst` on the tile and pen pet, 0.4 s portrait swap | P9 |
| `PickupSounds` | No pickup or income sound | Coalesced pickup ticks with rising pitch | L1, L7 |
| `MenuFirstFrame` | Body shows empty for 0.25 s, then contents | Contents on the first frame | M1 |

These minor authored options also default off and are reported with the flags: `MoveReadyFlash` (H5), `ObjectivePunch` (G1), `UpgradeRowFlash` (M5), `ShortBumper` (P1), `ErrorBlip` (T2), `LevelChimePolicy` (F5: full sting on the first and every 10th level, soft chime otherwise) and `PenChipStack` (L7/X3).

## 9 · Settings hooks

`feedback/Settings.luau` reads the player attributes below. The Settings panel itself is outside this phase. Studio sets them directly.

| Attribute | Default | Effect |
| --- | --- | --- |
| `SettingMusic` | true | `Music` SoundGroup volume 0 when false |
| `SettingSoundEffects` | true | `UI` and `WorldSFX` volume 0 when false |
| `SettingCameraShake` | true | Removes shake only |
| `SettingOthersCosmetics` | true | Hides other players' cosmetic effects, never combat warnings |
| `EffectsQuality` | `"Auto"` (`"Low"`, `"Medium"`, `"High"`) | `VfxPlayer` quality 1, 2, 3. Auto is 3. |
| `ReducedEffects` | false, or `GuiService.ReducedMotionEnabled` | Quality 1. The wash is 50% white instead of 85%. No low-HP pulse. Floaters keep their silhouette, but bursts emit fewer pieces (loot caps at 8 pieces per kill). |

`EffectsQuality` and `ReducedEffects` are the names `PetCard` and `EnemyCastFx` already read.

## 10 · Sound buses and cues

`feedback/Sound.luau` creates `SoundService.Music`, `SoundService.UI` and `SoundService.WorldSFX` (SoundGroups) if they are absent. The backing loop is one `Sound` in `Music`. It starts once and never restarts per screen. No loop asset exists yet, so music stays **Open**.

Each cue in the [catalog cue sheet](15-feedback-effects-catalog.md#sound-cue-sheet) is registered as `{ name, bus, ids, volume, minGap }`. `Sound.Play(name, { pitch, at })` enforces `minGap` per family. UI cues use `SoundService:PlayLocalSound` through a pooled `Sound` parented to the `UI` group. World cues use a pooled `Sound` on an attachment at the origin.

Assets resolve in this order:

1. The `ReplicatedStorage.FeedbackNet` attribute `Sound<Cue>` (an uploaded `rbxassetid`).
2. In Studio, `rbxasset://sounds/SuperheroPetFeedback/<Cue>.wav`, installed by `tools/install_feedback_sounds.py`.
3. Otherwise silent. The picture still reads, per the mute test.

## 11 · Niagara binding

`feedback/VfxTemplates.luau` builds one template Model per catalog system, named `FB_<Family>_<System>` (for example `FB_Loot_LootSpark`), into `ReplicatedStorage.FeedbackVFX`. Each emitter carries the `VfxPlayer` attributes `Tier`, `EmitCount`, `EmitDelay` and `Fleck`. The model carries `Lifetime` and `NiagaraSystem = "/Game/FeedbackVFX/<Family>/NS_<System>"`.

When `FeedbackVfxSheets[<System>]` holds an id, the emitter uses the baked flipbook (Grid4x4, OneShot or Loop, with the frame rate from the manifest), and the model sets `NiagaraBake = "baked"`. Otherwise it plays a Roblox placeholder with the same stage timing and sets `NiagaraBake = "blocked"`. A row whose system is `"blocked"` is reported **Placeholder-awaiting-Niagara**, never Done.

Bake pipeline: Unreal 5.8 at `D:\EpicGames\UE_5.8` runs a capture script modelled on `tools/niagara/bake_enemy_casts.py` with `-ExecutePythonScript`. That writes frames under `D:\Roblox\SuperheroPets\vfx\feedback\<System>\`. Then `tools/bake_vfx_flipbook.py` packs the sheets, an installer copies them to Studio content and regenerates `FeedbackVfxSheets.luau`, and the uploaded ids are passed in by hand. Studio-only playback reads `rbxasset://textures/SuperheroPetFeedbackVFX/<System>.png` when `FeedbackNet:GetAttribute("FeedbackVfxLocalSheets")` is true.

## 12 · Verification hooks

- **Client:** `FeedbackDirector.Debug.Fire(kind, payload)` presents a receipt with no grant, and `FeedbackDirector.Debug.State()` returns pool counts, live toasts, flags and settings. Captures of presentation-only rows use it and say so in the review log.
- **Server:** `FeedbackReceipts.Studio("Emit", …)`, plus the existing `Rewards.Studio` and `PetRoleManager.SeedStudio` for real grants. A row is Done only when its capture comes from a real server grant, or the review log states that a presentation-only path was used.

## 13 · Slice plan (no two slices share a file)

| Slice | Rows | Files it owns |
| --- | --- | --- |
| Foundation | section 2–11 plumbing | `FeedbackContract`, `FeedbackReceipts` (server), `FeedbackDirector`, `feedback/Flags`, `Settings`, `Sound`, `Store`, `Pools`, `WorldText` (pooled stud-sized floater API), `VfxTemplates`, `FeedbackVfxSheets`, `VfxPlayer` (`AddLibrary` only), server emit call sites in `EncounterRewards` and `PetRoleManager`, `init.client.luau`, `init.server.luau` |
| (a) Loot | L1, L3, L4, L5 | `feedback/Loot.luau` (new) |
| (b) Floating text and HUD | F1, F2, F4, F5, H1, H2, H3, H5, H6, H8 | `feedback/Floaters.luau` (new: F1/F2/F4/F5 presenters over `WorldText`), `ui/HudGroups.luau`, `ui/HudApp.luau` |
| (c) Toasts and guidance | T1–T3, T5, T7, G2, G3, L5 text, P12 text | `feedback/Toasts.luau` (new), `ui/HudPointer.luau` |
| (d) Combat, death, travel | C1, C2, C6, F3, F7, W1, W2, W3 | `feedback/ScreenFx.luau` (new), `feedback/World.luau` (new: W1/W2/W3/C6 world presenters), `controllers/EnemyPlates.luau` (verify, HitSpark call) |
| (e) Packs, pen, collection | P1–P10, P12, L6, W7 | `ui/PackReveal*.luau`, `ui/PetBinder.luau`, `ui/PetRolePanel.luau`, `feedback/Flights.luau` (new), `controllers/PetController.luau` |
| (f) Menus | M1, M2, M7 | `ui/MenuKit.luau` |

The director routes each receipt kind to one presenter module by name. A presenter module that hasn't landed yet is skipped with a single warning, so slices can run in parallel: (a) through (f) touch disjoint files once the foundation is in.
