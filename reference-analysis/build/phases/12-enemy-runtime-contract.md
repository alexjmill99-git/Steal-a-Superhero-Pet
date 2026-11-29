# Enemy runtime contract

Integration contract for the World 1 enemy roster. Every workstream builds against these names. Data lives once in [`src/shared/Enemies/Roster.luau`](../../../src/shared/Enemies/Roster.luau) and geometry once in [`src/shared/Enemies/Shapes.luau`](../../../src/shared/Enemies/Shapes.luau). The orchestrator owns both files and the server encounter. Request changes instead of editing another owner's file. [Handoff](09-enemy-implementation-handoff.md) · [Moves](11-mob-and-boss-abilities.md) · [Plates](10-enemy-ui-measurements.md)

## Identity

- **Zone key** is the region folder name under `Workspace.WorldReview.Regions` (`CalibrationYard` … `SealSpire`). Zone order and the preceding-clear dependency are `Roster.Zones[i].requires`.
- **Life ID** is `EnemyId` = `"<ZoneKey>.P<pocket>.<slot>"` for ordinary slots and `"<ZoneKey>.Guardian"` for the guardian, plus a monotonically increasing `EnemyGeneration`. A reward, tally, warning or cast belongs to exactly one (ID, generation).
- **Guardian clear ID** is `Roster.Zones[i].guardianId` (`W1.Custodian` … `W1.Empyreus`). Distinct clears are counted from these.
- **Move key** is `"<TemplateKey>.<MoveName>"`, for example `Pusher.ShortJab`. There are 21 ordinary and 30 guardian moves.

## Rig template (server `src/server/enemies/EnemyRigs.luau`)

`EnemyRigs.Build(templateKey) -> Model` returns a dressed stock **R6** block rig facing local −Z. Per the owner, looks are built from Roblox catalog items (classic shirt and pants, hats and rigid accessories) with `Players:CreateHumanoidModelFromDescription`. The asset table is at the top of the file. There is a plain-rig fallback if the catalog is unreachable, and a handful of parts marked `EnemyHandMade` cover what no item could carry. `EnemyService` runs its own Heartbeat tick.

- `Model.PrimaryPart = HumanoidRootPart`. Standard R6 parts: `Head`, `Torso`, `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`, with standard Motor6Ds `RootJoint` (in HRP), `Neck`, `Left Shoulder`, `Right Shoulder`, `Left Hip`, `Right Hip` (in Torso).
- `Humanoid` with an `Animator`, `RigType = R6`, `DisplayDistanceType = None`, `HealthDisplayType = AlwaysOff`, `BreakJointsOnDeath = false`, `RequiresNeck = false`.
- `EnemyQueryHull`: a transparent `Part` welded to the HRP, fitted to the body (excluding rods, crowns, horns and weapons), `CanQuery = true`, `CanCollide = false`, `CanTouch = false`, `Massless = true`.
- Attachments: `Head.NameplateAnchor` at the bottom centre of the plate (just above the highest fixed costume piece plus 0.03 track widths); `CastSocket` on the lead hand or tool tip; `HumanoidRootPart.GroundFX` on the floor between the feet.
- Costume pieces are welded to the limb, head or torso that carries them. They are noncollidable, nonqueryable, nontouching and massless, with the attribute `EnemyCostume = true`. Translucent pieces keep the attribute `EnemyBaseTransparency`.
- Model attributes are `EnemyTemplate`, `EnemyHeight` (sole to top, measured after build) and `EnemyShoulderWidth`. Guardians are scaled uniformly with `Model:ScaleTo` inside `Build`, so the returned bounds are final.

## Server-published state (attributes on each actor model)

Actors live in `Workspace.EnemyActors.<ZoneKey>`, are tagged `BatEnemy`, and use `ModelStreamingMode = Atomic`.

| Attribute | Meaning |
| --- | --- |
| `EnemyId`, `EnemyGeneration`, `EnemyZone`, `EnemyTemplate`, `EnemyGuardian` | Identity |
| `EnemyDisplayName`, `EnemyLevel`, `EnemyHP`, `EnemyMaxHP`, `EnemyDefeated` | Plate data. HP is authoritative and clamped. |
| `EnemyPlateWidth`, `EnemyPlateHeight`, `EnemyPlateCutoff` | Track W × H and the camera cutoff, in studs |
| `EnemyState`, `EnemyStateAt` | `Idle`, `Notice`, `Chase`, `Windup`, `Release`, `Recover`, `Return`, `KO`, `Dead`, and the server time the state began |
| `EnemyTargetUserId` | Current avatar target |
| `EnemyCastMove`, `EnemyCastSeq`, `EnemyCastLockAt`, `EnemyCastImpactAt`, `EnemyCastEndAt`, `EnemyCastAim` | The active cast. The impact is the first damaging beat and the end is the last. Cleared on resolve or cancel. `EnemyCastSeq` increases per cast. |
| `EnemyRespawnAt`, `EnemyCourtMark` | Respawn deadline (server clock) and the guardian court marker position (Vector3) for the respawn plate |

Warnings are server parts under `Workspace.EnemyWarnings`, one tagged `EchowingCombatWarning` border per footprint. Each carries `WarningShape` (`Lane`, `Disc` or `Ring`), `WarningOrigin`, `WarningDirection`, `WarningWidth`, `WarningLength`, `WarningRadius`, `WarningInner`, `WarningEndsAt` (that beat's impact), `WarningEnemyId`, `WarningGeneration`, `WarningCastSeq`, `WarningBeat`, `WarningIndex` (the footprint's position in the move's `parts`) and `WarningMove`. On a ring, `WarningRadius` is the outer radius and `WarningInner` the inner. `EnemyCastAim` is a horizontal unit direction. The server removes each beat's warning parts when that beat resolves.

## Remotes

`ReplicatedStorage.EnemyNet.EnemyFX` (RemoteEvent, server → client) goes to players within 220 studs of the actor:

- `("Impact", {enemyId, generation, seq, move, beat, beatAt, footprints, hits = {{userId, damage}}})` fires at each damaging beat, including misses. `beatAt = impactAt + beat` uses the server clock. `footprints` contains the locked, clipped shapes resolved on that beat, including their original part indices. Clients start a delayed release at its elapsed age and ignore duplicate beats or canceled generations.
- `("Canceled", {enemyId, generation, seq, reason})` fires on defeat, leash, reset or generation change.
- `("Defeated", {enemyId, generation, guardian, respawnAt})`.

Player hits on enemies keep the existing `EchowingNet.CastFX` `CastResolved` payload (`targets = {enemyId, generation, damage, crit, hp, defeated}`), which the plate tally reads.

## Rewards (`src/server/managers/EncounterRewards.luau`)

The encounter service calls `Rewards.CreditKill(player, grant) -> boolean` once per eligible contributor:

- `grant.rewardId` is `"<serverInstance>:<EnemyId>:<generation>"`.
- The other fields are `zoneKey`, `zoneIndex`, `pocket` (nil for the guardian), `guardian`, `guardianId`, `level` and `maxHp`.

Calls are idempotent per (player, rewardId). An ordinary kill pays cash and Power. A guardian kill pays cash and Power and records the distinct clear. It grants personal return and forward clearance and reserves packs up to bag space. The rewards module owns the court chest, return beacon and forward-gate interactions. `Rewards.Init()` runs before the encounter service. `Rewards.HasClear(player, guardianId)` gates an uncleared player's guardian challenge.

## File ownership

| Workstream | Files |
| --- | --- |
| Orchestrator | `src/shared/Enemies/*`, `src/server/managers/EnemyService.luau`, `EnemyWarnings.luau`, `PetCombatManager.luau` integration, this contract |
| Rigs and animation | `src/server/enemies/EnemyRigs.luau`, `src/client/controllers/EnemyAnimator.luau` |
| Plates and world-space enemy UI | `src/client/controllers/EnemyPlates.luau` |
| Cast VFX and audio | `src/client/controllers/EnemyCastFx.luau`, `EnemyCastMotion.luau`, generated `EnemyCastFxSheets.luau` and the [Niagara and Play workflow](../vfx-authoring.md#mob-and-guardian-cast-motion) |
| Rewards | `src/server/managers/EncounterRewards.luau`, `PetRoleManager.luau`, `PetRoleProfile.luau`, the return/carry wiring in `BatCombatController.luau` |
| World extension and spawn markers | `tools/world_fields.py`, `tools/world_courts.py`, `tools/world_figures.py`, `tools/build_review_world.py`, `world/WorldReview.rbxmx` |
| World UI migration | `tools/world_art.py`, `tools/world_hub.py`, `world/*.client.luau`, `PetController.luau`, `EchowingGeometry.luau`, `HudPointer.luau`, and the audit doc |

Spawn markers are `Regions.<Zone>.Field.Pockets.Pocket<n>.SpawnMarkers.Slot<k>`: anchored, invisible, noncolliding and nonqueryable parts. Their CFrame is the floor point and facing, with attributes `EnemyTemplate` and `SlotIndex`. The guardian spawns at `Court.GuardianMark` facing −Z, toward the entrance. While markers are absent, the service falls back to the pivots of the legacy `EncounterPopulation` figures and hides those figures.

Only the orchestrator drives Studio.
