# Ability overhaul: foundation interfaces

The coordinator owns this page. It fixes the seams between the Phase 0 packages so six workers can build in parallel and still fit together at integration. Build against these shapes. If a seam does not work as written, return to the coordinator with the change you need instead of reshaping another package's side. Field names may be refined by the owning package as long as it reports the final shape in its return.

Read the [design direction](../pet-ability-overhaul.md) first. "Server clock" means `Workspace:GetServerTimeNow()` throughout.

## Gating: migrated species only

- A species is **migrated** when `src/shared/Pets/AbilityKits/<ID>.luau` exists and `AbilityKits.IsMigrated(id)` returns true. Package 2 creates `AbilityKits/init.luau` (the loader) and a Studio-only fixture kit `AbilityKits/T00.luau`. No real species is migrated in Phase 0 or 1.
- A global switch, the `AbilityOverhaul` boolean attribute on `ReplicatedStorage`, gates every new server and client path. Absent or false means off. Private duplicates set it true for tests. Phase 1 integrates the systems with no species migrated, so live play is unchanged.
- Every un-migrated species keeps its current server path, move tables, effect controllers and Niagara sheets exactly as they are. A new path that touches an un-migrated cast is a defect.
- Test entry points run only when `RunService:IsStudio()` is true. Expose them as module functions (`Module.Test(...)`) that `execute_luau` can call from the Play server or client context.

## Package 2 publishes (server data and events)

| Module | Contents |
| --- | --- |
| `src/shared/Pets/FootprintTokens.luau` | The 14 tokens from the design (`L-S` … `PATH`) as dimensions in studs, ±15% scale helper, and a point-in-footprint test usable on client and server |
| `src/shared/Pets/AbilityKits/init.luau` | Loader, `IsMigrated(id)`, `Get(id)` |
| `src/shared/Pets/AbilityKits/T00.luau` | Fixture kit exercising every token, all eight verbs, a 3- and a 4-beat M1, all three tempo classes, each caster movement kind and the boss rules |
| `src/shared/Pets/AbilityEvents.luau` | Typed constructors and field lists for the events below, readable by client modules |

A kit row per slot carries at least: `slot` (`M1`, `F`, `R`, `E`, `Q`), `name`, `archetype`, `token` and any stated radii, `tempo`, `tier` (juice tier `Light`, `Medium`, `Heavy`, `Ultimate`), `windup`, `release`, `travel`, `tail`, `damage` (one tunable multiplier per slot), `cooldown`, `verbs` and `movement`. M1 rows carry `beats`, one entry per beat with its own shape and a `finisher` flag, plus the 0.9-second reset. A kit also carries a client-readable `palette = { core, saturated, dark, complement }` and its hook state description.

Events go out on the existing `CastFX` remote beside today's kinds. Today's kinds keep their payloads for un-migrated casts.

| Kind | Payload (minimum) |
| --- | --- |
| `CastAccepted` (migrated casts add an `abilityKit` field) | `abilityKit = { version = 1, speciesId, slot, beat, tier, archetype, token, footprint, tempo, windupAt, releaseAt, contactAt, tailUntil, caster = { kind = "avatar" or "pet", userId, teamSlot } }`. The existing `kit` field stays the species ID string on every cast, because `BatCombatController` compares it to the `BatKit` attribute for the cooldown display. Clients detect a migrated cast by `abilityKit ~= nil`. (Changed 29 November after package 1 found the collision, Bridge #1489.) |
| `CastVerb` | `{ castId, verb, at, origin, targets = { { enemyId, boss, from, to, height, duration } } }` where `verb` is one of `Launch`, `Pull`, `Push`, `Slow`, `Freeze`, `Stun`, `Mark`, `Burn`, `Guard`, `Stagger`, `Flinch`. Bosses never receive displacement, Freeze or Stun; they receive `Flinch` and at most one `Stagger` per 8 s. |
| `CasterMove` | `{ castId, actor = "avatar" or "pet", kind = "Dash", "Blink", "Leap" or "Dive", from, to, start, finish, immuneUntil }` with `to` already validated against walls and zone bounds |
| `CastResolved` | Today's payload plus, for migrated casts, `hits = { { enemyId, position, damage, crit } }` |

**As built (package 2, 29 November).** The authoritative field list is the header of `src/shared/Pets/AbilityEvents.luau`, and `AbilityEvents.Check` enforces it.
- `abilityKit` adds `kitId`, `beats`, `finisher`, `name`, `residue` (energy, fire, electric, ice, ink or sand), `parts` (each with `at`, `endsAt`, `share`, and optional `sweep` or `chain`), `palette`, `movement` and `caster.species`. The top level adds `migrated = true`.
- `abilityKit.speciesId` is the casting body's species and `kitId` names the kit module. They differ only for the T00 fixture. Look kits up by `kitId` and models by `speciesId`.
- `CastVerb` adds `ownerId` and `part`, plus per-verb extras: `replaced`, `clipped`, `stretched`, `cause`, `delayed`, `nextAt`, Guard `factor`, and Burn `field.{id, tick, route, residue}`.
- `CasterMove` adds `ownerId`, `species`, `height` and `clipped`.
- `CastPulse` with `migrated = true` marks each MULTI part, sweep step, chain node, hazard planting and Burn tick. Later damaging parts carry `phase` 2, 3 and so on; the first part and sweep, chain and Burn-tick pulses carry none. Burn-tick pulses can arrive after `CastResolved`.
- `CastReleased` is sent for migrated casts too, with `migrated = true` and today's field names: `castId`, `ownerId`, `kit`, `slot`, `action`, `solo`, `actor`, `releaseAt`, `impactAt` (the first damaging frame), `origin`, `direction` and `endpoint`. The legacy controllers skip any event that carries `migrated = true` or an `abilityKit`, and `EchowingEffects` skips the legacy prediction for a migrated manual kit (`CastDirector.IsMigrated`, `CastDirector.SkipsLegacyPrediction`). Built and verified 29 November.
- `finisher` is a boolean on every migrated cast, true only on the last M1 beat.
- `CastResolved` adds `beat` and `hitsAlreadyShown`. A cancelled cast has outcome `canceled` and a `reason`. `CastRejected` adds `migrated` and a `move` table for blocked caster moves.
- Hook state is published as JSON in the player attribute `AbilityHook<caster>`. Enemy status goes in the attributes `EnemyStatus`, `EnemyStatusUntil`, `EnemySlowUntil` and `EnemyStaggerAt`.
- `EnemyService` gains `Displace`, `Stun`, `Slow`, `Stagger`, `StatusOf` and `ById`.
- Delivery primitives for law 10: a footprint `sweep` (a timed front; RETURN is two passes), a per-part `turn` (CLONES), a part `chain` (CHAIN) and a roaming Burn `hazard` (ROAMER). `CHARGE` is visible tiers over a fixed wind-up.

Package 2 also reports the footprint audit: each token measured against field dimensions, enemy spacing and aggro ranges, with the clear-speed consequence of holding damage versus scaling it.

## Package 1 publishes (Cast Director, client)

`src/client/controllers/CastDirector.luau`

```lua
local handle = CastDirector.Begin(spec)
-- spec = { castId, speciesId, slot, tier, moveName, casterModel, socket, -- socket: function() -> CFrame, read every frame
--          origin, direction, footprint, windupAt, releaseAt, contactAt, tailUntil, palette }
handle:Release()                 -- at releaseAt
handle:Contact(points, targets)  -- on the authoritative hit result
handle:End()                     -- at tailUntil or on cancel; frees everything at once
CastDirector.Quality(castId)     -- "Full" or "Reduced" under the three-Full-casts rule
CastDirector.ReduceFlashes()     -- true when the setting or the OS reduced-motion flag is on
```

- The Director derives the viewer class itself: the owner's manual cast, the owner's own pet, or another player's cast, and applies the who-sees-what table and the Q stagger.
- It owns the spectacle-stack layers that are not package 5's: aura flare, world dim, impact frame, hit-stop, camera shake, field-of-view punch, light, shockwave ring and dust skirt, audio envelope hooks and the switchable move-name banner.
- It calls package 5 for ground marks and debris through optional requires, so it runs when package 5 is absent.
- It adds `ReduceFlashes` to `src/client/feedback/Settings.luau`, defaulting to the OS reduced-motion flag. `ReducedEffects` keeps its current meaning.
- The three existing effect controllers (`EchowingEffects`, `GroundStarterEffects`, `RosterPetEffects`) call `Begin` only for migrated casts, identified by `payload.abilityKit`. For every other cast they behave exactly as today.

**As built (package 1, 29 November).**
- The handle adds `Quality()` and `Clock()`. The module adds `Clock(castId)`, `Budget`, `Log`, `Debug`, `SetAudioHook`, `Enabled`, and the adapter functions `Wants(kind, payload)` and `Event(kind, payload, context)`. `Contact(points, targets, opts)` takes `phase`, `beat` or `confirmed`.
- It reads `CastAccepted` (`abilityKit`), `CastReleased`, `CastPulse`, `CastResolved` and `CastRejected`. It ignores `CastVerb` and `CasterMove`.
- The owner switches are the attributes `CastDirectorImpactFrames`, `CastDirectorWorldDim` and `CastDirectorBanner`.
- Scene lights drop to 35% when another full-strength light or impact frame started within ⅓ s, so full-screen brightening never repeats faster than three times a second.
- It finds `GroundReaction` and `EnemyReaction` as siblings in `src/client/controllers`, and uses `VfxMeshPool` only once `Shared.Vfx.MeshKit` exists.
- Migrated events go to the Director only. Legacy draws and the legacy prediction are skipped for them, so a pilot species never plays its old effect beside the new one.

## Package 3 publishes (VFX mesh kit)

`src/shared/Vfx/MeshKit.luau` maps a kit name to `{ meshId, outlineMeshId, nativeSize, pivot, symmetric, notes }`. `src/client/controllers/VfxMeshPool.luau` provides:

```lua
local h = VfxMeshPool.Acquire(name, { material, color, transparency, outline = true, outlineColor, quality })
VfxMeshPool.Release(h)
-- helpers for the engine notes: spin a symmetric mesh on its axis, stacked counter-rotating shells
```

Pooled parts are anchored, `CanCollide`, `CanQuery` and `CanTouch` false, `CastShadow` false, and parented under one client folder.

**As built (package 3, 29 November).** 53 meshes: 43 energy shapes and 10 studded brick pieces, each with an inverted-hull outline. Receipts are in `world/art/VfxMeshKit/kit-receipts.csv`.
- `Acquire(name, { material, color, transparency, outline, outlineColor, quality, castId, size or scale, cframe, lifetime })` returns a handle, or nil when the switch is off or the cast's budget is spent. The handle has `SetSize`, `SetScale`, `PivotTo`, `GetPivot`, `SetColor`, `SetOutlineColor`, `SetTransparency`, `Spin`, `StopSpin`, `ScrollUV` and `Release`. The module also has `ReleaseCast(castId, delay)`, `Shells(name, opts)`, `Prewarm`, `Counters` and `Enabled`.
- `cframe` is the mesh's pivot frame (`MeshKit.PivotLocal`), not its box centre.
- Budgets are kept per `castId`: 120 parts Full and 50 Reduced. Every caller passes `castId` and `quality`, and the Cast Director's `End` calls `ReleaseCast(castId)`.
- Glass, ForceField and translucent meshes get a Highlight instead of a hull. Those Highlights count against the same per-cast budget (12 Full, 6 Reduced) as the Director's own.
- Energy meshes take Neon, Glass or ForceField. Brick pieces take SmoothPlastic or Plastic and the caller's colour.
- UV scroll is capped at four meshes per cast.
- **Phase 1 check:** templates load through client `CreateMeshPartAsync`. That is not yet verified on the cloud place or real clients for these group-owned assets. The fallback is prepared MeshParts in `ReplicatedStorage.VfxMeshKitTemplates`, which the pool reads first.

## Package 4 publishes (Niagara libraries and playback)

`src/shared/Vfx/AbilityLibrary.luau` maps `[library][effect]` to `{ emissive = { textureId, grid, frames, lifetime, cellSize }, dark = { ... }, chain = { ... } }`. `src/client/controllers/AbilityFlipbookPlayer.luau` provides:

```lua
local h = AbilityFlipbookPlayer.Burst(library, effect, { at, count, size, color, lifetime, velocity, quality })
local b = AbilityFlipbookPlayer.Beam(library, effect, attachment0, attachment1, { width, textureSpeed, quality })
AbilityFlipbookPlayer.Stop(h)
```

Emissive passes play with `LightEmission`. Dark passes play alpha-blended with `LightEmission = 0`. Niagara sources live under `/Game/AbilityLib/<Library>/` in `D:\Roblox\SuperheroPets\vfx\unreal\SuperheroPetVFX`, with copies of the saved assets under `tools/niagara/Content/AbilityLib/`.

## Package 5 publishes (ground and enemy reaction, client)

```lua
GroundReaction.Mark({ position, footprint, kind, residue, color, lifetime, quality })     -- crack, scorch or residue
GroundReaction.Debris({ position, radius, count, crater, quality })                      -- studded brick in the sampled floor colour
GroundReaction.WarningFactor(position) -- 0.35 inside an active enemy warning, else 1 (law 11)
EnemyReaction.React({ enemyId, verb, from, to, height, duration, boss, damage, big })
```

**As built (package 5, 29 November).** `Mark` and `Debris` accept more fields (`tier`, `rarityTier`, `palette`, `burnUntil`, `castId`, `seed`), plus `Sigil`, `DetonateSigil` and `Sample` helpers. `EnemyReaction.Hit` handles migrated `CastResolved` hits.
- It reads these `CastVerb` fields, which package 2 keeps stable: `castId`, `verb`, `at`, `origin` and `targets[].{enemyId, boss, from, to, height, duration}`. Mark adds `phase` and `ground`/`radius`, Guard targets add `ally`/`userId`, Burn adds `field.{footprint, duration, expiresAt}`, and detonations add `damage`.
- The tier comes from `abilityKit.tier`, looked up by `castId`. The residue style comes from `abilityKit.residue`, which package 2 adds.
- Floor colour is sampled from a grid of the thin, non-queryable dressing parts under `Workspace.WorldReview`, because about 1,444 of the 2,302 world parts have `CanQuery` off.
- Debris acquires pool pieces under its own cast IDs and frees them with `ReleaseCast`.

`EnemyReaction` listens to `CastVerb` itself so mechanics read even when no Cast Director is present. Enemy warnings tagged `EchowingCombatWarning` always stay legible: player ground layers inside one fade to 35% and nothing opaque sits below 4 studs.

## Package 7 boundary (atlas recast)

Species IDs and move `id` values never change. Package 7 changes player-facing text only: species names, power names and move display names in the atlas, `Names.luau`, `PetMoveNames.luau`, the `name` fields of the legacy move tables, cast pose and profile labels, card ability art and Index text. Package 2 does not edit the legacy move tables, so the two never collide.
