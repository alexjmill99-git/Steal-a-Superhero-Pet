# Echowing combat pass: auto-target, landing hits, effect workflow and F rework

**Area-damage revision.** This brief records the earlier targeting and feel pass. Retain target acquisition for aim. The [revised five large-area queries](combat.md#one-input-to-one-result) supersede its caps, old dimensions and narrow F damage path for new work.

This is a work order for one implementer. You are working in the Steal a Superhero Pet repository on the Echowing's combat. The owner played the current build and reported four problems:

1. Fighting looks stiff next to the reference game.
2. Hits often do not land even when the enemy is plainly in range. They should almost always land.
3. Fighting must always auto-target the nearest enemy. The player should never have to aim.
4. Effects come out of the bat's position as a separate event. The bat's effects should extend the attack so it reads as one motion that also flows from the player's body. F (Needle note) needs a full visual rework.

The work below fixes those in that order of importance: targeting and hit geometry first, because no effect work matters while swings miss; then the effect workflow; then M1 and F visuals; then verification in Studio.

Read `AGENTS.md` first. Its rules on the Studio session, scratch files under `D:\Roblox\SuperheroPets\`, and marking unverified reference behaviour as open all apply to this job. Then read the existing packet: [combat.md](combat.md), [effects.md](effects.md), [acceptance.md](acceptance.md) and [studio-review.md](studio-review.md).

## What is wrong today, and where

These are findings from reading the code. Confirm each one in Play before changing it, and say so in your report if one turns out to be wrong.

| # | Cause | Where |
| --- | --- | --- |
| 1 | The aim point is the mouse cursor's world ray (screen centre on touch and gamepad). In a third-person camera the cursor usually rests on the ground near the avatar, behind it, or far past the enemy. The server faces every sector and projectile at that point. | `src/client/controllers/BatCombatController.luau:35`, `src/server/managers/PetCombatManager.luau:273` |
| 2 | F, E and Q fly from hand height toward that 3D point. When the point is on the floor, the projectile dives into the ground in front of the enemy, and a solid wins ties. This is the main reason F misses. | `PetCombatManager.luau:276-287`, `BatCombatGeometry.luau:106` |
| 3 | On the bat's turn, the basic sweep is tested from the bat's proxy, 3.1 studs to the avatar's right, facing from there to the aim point. Every second swing therefore has a different vertex and facing from the one the player expects. | `PetCombatManager.luau:121-136` |
| 4 | Sector range is measured to the enemy hull's centre. The guardian's body can be touching the avatar while its centre is outside 8 studs. | `PetCombatManager.luau:227-231` |
| 5 | The sweep is drawn 17.3 studs long across ±66°, but the hit test is 8 studs across ±50°. The picture covers enemies the server never tests, so the player sees a hit that deals nothing. | `src/client/controllers/EchowingScore.luau:343-345` versus `src/shared/BatMoves.luau:6-13` |
| 6 | Direction is fixed to the aim point captured at acceptance. Yard enemies move at 12 studs/s, so by release the target has moved. | `PetCombatManager.luau:276-282` |
| 7 | The owner sees nothing until `CastAccepted` returns from the server, so every swing starts a round trip late. | `src/client/controllers/EchowingEffects.luau:224` |
| 8 | A landed hit shows a 0.06 s pin, a small ripple and a number. The enemy itself does not react. Landed hits are easy to read as misses. | `EchowingScore.luau:897-934` |
| 9 | Every effect is a set of untextured `Beam` strokes rebuilt each frame from a pool of 680 (a sampled peak of 313 live). There are no particles, flipbooks, trails or textures. This is the source of the flat, mechanical look. | `src/client/controllers/EchowingGeometry.luau`, `EchowingScore.luau` |

## Reference evidence on targeting

A coarse footage sweep (contact sheets, 0.1–0.5 s spacing) found:

- **Observed.** No lock-on marker, ring, arrow or line on any enemy (Fresh 01:10–01:17, Fresh 05:36–05:42, A 02:14–02:20).
- **Observed.** The avatar keeps running in its movement direction while damage numbers and K.O. tags appear on enemies beside it. It does not stop or visibly turn to face them.
- **Observed.** In C 02:30.3–02:30.9 the cursor sits at the avatar while the F streak travels elsewhere, so F does not follow the cursor in that clip.
- **Open.** Whether the reference picks the nearest enemy, the camera direction or the movement direction. The sheets are too coarse to tell, and they did not cover A 05:40–05:51 or C 02:31–02:38 densely.

The owner's decision governs: **attacks always auto-target the nearest enemy.** Build that. Keep the reference's exact rule marked open in `combat.md`. Take two things from the footage as defaults: no on-enemy lock marker, and the avatar stays free to run while attacking.

Before you tune ranges, pull denser frames with `python tools/reference_frames/refshot.py` for A 05:40–05:51 and Fresh 01:10–01:17 at 0.1 s spacing and check how far away enemies are when numbers appear, in avatar heights. Use that to sanity-check the proposed ranges below. If it stays undeterminable, say so and keep the proposals.

## Part 1: Auto-target and hits that land

### Target selection

Add `src/shared/BatTargeting.luau`, a pure module used by both client and server so they agree.

- Input: avatar root position, a list of live candidates (id, generation, hull CFrame and size), and the currently held target.
- Distance is horizontal distance from the avatar root to the **nearest point of the hull**, not its centre. Reuse the clamp in `BatCombatGeometry.NearestPoint`; move it to the shared module if that is cleaner.
- Pick the nearest candidate within `ACQUIRE_RANGE = 34` studs. This covers the longest move (Q at 38 is capped by its own travel) and exceeds the Yard aggro range of 25, so anything attacking the player is targetable.
- Hold the current target until it dies, changes generation, or leaves `ACQUIRE_RANGE + 4`. Switch earlier only when another candidate is nearer by more than 2 studs. Without this margin the target flickers between two enemies at similar distance.
- Ties break by stable enemy id.

These numbers are proposals. Put them in `BatMoves.luau` with a `-- proposal` comment like the existing values.

### Client

- The client needs to find enemies. Tag enemy models on the server in `YardEncounters.register` (for example `BatEnemy`) and read `EnemyId`, `EnemyGeneration`, `EnemyHP` and the `EnemyQueryHull` child, all of which already replicate.
- Run selection every frame while the avatar is in a combat zone. Expose the current target from `BatCombatController` so effects and the pet can read it.
- Send `targetId` and `targetGeneration` in `RequestCast`. Keep sending an aim point, but change what it means: with a target it is the target's hull centre; with no target it is 100 studs along the avatar's horizontal look direction. Remove the cursor ray from aiming entirely. The cursor must not affect attack direction on any input type.
- No lock marker on the enemy. The swing direction and the hit reaction carry the information.
- Do not turn off `Humanoid.AutoRotate` or force the root to face the target. The avatar keeps running freely, as in the footage. Turn only the upper body: during a cast's wind-up and release, twist the waist and neck toward the target, clamped to ±70° of yaw, and ease back over 0.15 s. Past the clamp the swing still goes to the target; the effect geometry does the pointing.
- The bat faces the live target position, not the stale `r.aim` point (`PetController.luau:180`, `:320`).

### Server

The server stays the only authority on damage. The client's target is a hint.

- At acceptance, accept the hinted target if it is live, in the caster's zone, matches the generation, and passes the shared selection range with 6 studs of tolerance for latency. Otherwise run the shared selection itself. Store the chosen id on the cast.
- At release, re-read that enemy's current position. If it died in the wind-up, reselect. With no target at all, face the avatar's horizontal look vector.
- **Every hit volume is centred on the avatar**, for both partners. Delete the bat-proxy branch from hit geometry. The bat's socket is a visual origin only. Keep `actor` alternating exactly as today; it now changes only the picture and the ledger.
- **Sectors (M1, R).** Vertex at the avatar root, facing the target. Measure range to the nearest hull point, horizontally. An enemy passes the angle test if its centre bearing is inside the half-angle, or if any part of its hull is. The locked target always passes the angle test when it is within range, since the sector faces it by construction. Keep the 6-stud vertical gate and the max-target counts.
- **Line of sight.** Cast from chest height at the avatar root. Count the enemy as visible if either its hull centre or its nearest hull point is unobstructed. Today a low prop between the hand and the hull centre cancels a hit on an enemy the player can see.
- **Projectiles (E, F, Q).** With a locked target, aim at the hull centre and re-aim each simulation step toward its current position, limited to 240°/s of turn. Keep the swept solid test, so walls still block. This removes the floor dive and the miss on a strafing enemy. Add `targetId` to `CastReleased` so clients draw the same path. With no target, fly straight and level along the facing direction. Q keeps its endpoint rule: detonate at the target, or at max range with none.
- **Basic reach.** Raise M1 from 8 to 10 studs and keep 100°. With hull-surface measurement this is a real increase, and it is a balance change, so list it for owner review. Draw the sweep to match (Part 3). The rule from here on: **art never extends more than 10% past the volume the server tests.**
- Keep cooldowns, the 0.22 s shared lock, parity, damage formula, crit rule, solo scale, sequence and replay handling exactly as they are. `acceptance.md` fixtures such as 12 → 9 → 6 → 3 → 0 must still pass.

### Responsiveness

- **Owner prediction.** On input, if the local cooldown and shared lock say the cast is legal, start the wind-up pose, the hand trail and the anticipation layer immediately, keyed by request sequence. On `CastAccepted`, adopt the server clock for the rest. On `CastRejected`, cancel within one frame. Never predict damage numbers, enemy reactions or impact layers; those wait for `CastResolved`. `combat.md` already allows this ("Local prediction may show a brief wind-up; reconcile it by sequence").
- **Hit reaction on the enemy**, driven only by `CastResolved` targets:
  - A `Highlight` flash on the enemy mesh: white fill at 0.35 transparency, to aqua, to gone, over 0.10 s. The model already owns an `AttackTell` highlight; use a second instance or share it carefully so the red attack tell is never suppressed.
  - Damage number: pop from 0.7× to 1.15× to 1× scale in 0.08 s, then drift up. Crits are larger and gold-white.
  - Owner-only hit-stop for M1 and F: slow the avatar's cast pose and the active effect clock to 15% speed for 0.05 s. Skip when Reduced Motion is on. Never pause movement or input.
- **Avatar animation.** The avatar's attack is currently one shoulder joint rotated in code (`PetController.luau:338`). Add waist twist and a short follow-through so the body takes part. If you author real animation clips, use Action priority on upper-body joints only, keep the release pose at the server release time, and keep the procedural pose as the fallback while the clip loads.

## Part 2: Effect workflow

### What the Roblox documentation says

These facts come from the Creator Hub pages on [particle emitters](https://create.roblox.com/docs/effects/particle-emitters), [beams](https://create.roblox.com/docs/effects/beams), [trails](https://create.roblox.com/docs/effects/trails) and the [ParticleEmitter reference](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter). Read those pages before building; check anything here that looks out of date.

- `ParticleEmitter:Emit(n)` fires a one-shot burst (default 16). For combat, set `Enabled = false` and `Rate = 0`, and burst from script. `Clear()` removes live particles.
- `Rate` is capped at 400/s per emitter on desktop and 100/s on mobile. `Lifetime` caps at 20 s.
- Flipbooks: `FlipbookLayout` is `None`, `Grid2x2`, `Grid4x4`, `Grid8x8` or `Custom`. The texture must be square, at most 1024 px. `FlipbookFramerate` caps at 30. `FlipbookMode` is `Loop`, `OneShot`, `PingPong` or `Random`; use `OneShot` for hits. Leave transparent padding between frames.
- Clients switch flipbooks off automatically when memory is low. **Every effect must still read with its flipbook layers missing.**
- `Orientation = VelocityParallel` with a **negative** `Squash` gives stretched spark streaks. `Squash` is a `NumberSequence`.
- `LightEmission` 1 is additive, 0 is normal blending. `LightInfluence` 0 with `Brightness` keeps an effect independent of scene lighting. `ZOffset` moves a particle toward the camera without changing its screen size; use it to keep a contact flash in front of the enemy.
- `Sphere` and `Cylinder` emitter shapes display incorrectly when the emitter is parented to an `Attachment`. Use `Box` or `Disc`, or parent to a part.
- Large particles cost fill-rate, and stacked transparent layers cost overdraw.
- A `Beam` is a cubic Bézier: `CurveSize0` and `CurveSize1` set the control points along each attachment's X axis, so rotating attachments bends it. `TextureSpeed` scrolls the texture, `TextureMode` and `TextureLength` set the repeat, `FaceCamera` billboards it.
- A `Trail` runs between two attachments on a moving part. Width is their spacing. A short `Lifetime` gives a snappy slash trail.
- Particle output varies with the player's graphics quality. Forum posts disagree on whether `Emit(n)` is scaled. Test at Studio's Editor Quality Level 1 and 21 instead of trusting either claim.

Forum threads on combat ([hitboxes](https://devforum.roblox.com/t/the-basics-of-combat-games-hitboxes/3002930), [responsive combat](https://devforum.roblox.com/t/responsive-combat/2840397)) agree on the split used above: play effects immediately on the client, let the server decide damage. Treat forum advice as unverified.

### New workflow

Move from "draw everything as beam strokes in code" to **authored effect assets played by a small player module**, with the existing ribbon renderer kept only where a shape must be computed.

- **Assets.** Build templates in Edit mode in the project place, under `ReplicatedStorage.EchowingVFX`, one `Model` or `Folder` per effect (`SweepPlayer`, `SweepBat`, `NeedleMuzzle`, `NeedleLance`, `NeedleImpact`, `HitSpark`, and so on). Each is a small anchored, non-colliding, non-queryable part with attachments holding `ParticleEmitter`, `Beam` and `Trail` instances. Follow the [project Studio workflow](../../../AGENTS.md#parallel-studio-testing-and-main-place-integration) for private tests, shared turns and final integration.
- **Attributes.** On each emitter set `EmitCount` (number) and `EmitDelay` (seconds). This is a common community convention, not an engine feature. On each template set `Lifetime` (seconds until it can be recycled).
- **Player module.** Add `src/client/controllers/VfxPlayer.luau`:
  - `Play(name, cframe, options)` takes a pooled clone, places it, and schedules each emitter's `Emit(EmitCount)` after its `EmitDelay` against the cast's server clock. If the cast arrived late, skip layers whose time has passed.
  - `options` carries scale, quality tier, an optional `follow` attachment and an optional seed.
  - Return a handle with `Stop()` that clears particles and trails and returns the clone to the pool.
  - Pre-warm at start: clone each template once, parent it far below the map, emit one particle, and call `ContentProvider:PreloadAsync` on the textures. This avoids the missing first burst reported on freshly cloned emitters.
  - Recycle a clone only after its `Lifetime`; destroying a parent straight after `Emit` deletes the particles.
- **Quality tiers.** Keep the existing three tiers and the reduced-effects flag from `EchowingEffects.qualityFor`. Tier 3 plays every layer. Tier 2 halves `EmitCount` and drops secondary sparks. Tier 1 plays only the base silhouette and the terminal flash. Keep the caps in `effects.md` (72 cosmetic flecks, one local light, two full-detail bursts per viewer).
- **Layer recipe for every effect.** Build these in order and stop adding when the read is clear:
  1. Silhouette: a textured beam or the existing ribbon. This layer alone must show origin, direction and end, since it is what survives low quality and missing flipbooks.
  2. A dark under-layer (`LightEmission` 0, colour `#264763`) beneath any additive layer. `studio-review.md` records that M1 and F were lost against bright grass; additive-only art washes out there.
  3. A bright core (`LightEmission` 1, ice-white `#F1FFFC`), narrow and short-lived.
  4. One flipbook burst at the moment of release or contact.
  5. Streak sparks (`VelocityParallel`, negative `Squash`, drag 4–6).
  6. Motion: a `Trail` on the hand, wing tips or projectile head.
- **Textures.** Original art only, as `effects.md` already requires. Check how the existing ability glyph atlas and `tools/bake_pack_foil.js` produce and upload images, and follow that route. You need roughly: a soft radial glow (256), the kite fleck already specified in `effects.md` (128), a streak gradient for beams (512×64), a thin ring (512), a 4×4 slash flipbook (1024) and a 4×4 impact-burst flipbook (1024). Do not pull Creator Store effect packs.
- **Scope.** Rebuild M1 and F on the new workflow, plus the shared hit reaction. Leave E, R and Q on the ribbon renderer in this pass, but route their impact sparks and enemy reactions through the new shared pieces. Do not delete `EchowingGeometry` or `EchowingScore`.

## Part 3: One attack from two bodies

The owner's note was: effects come out from the bat's position, but the bat's effects should extend range so the attack is fluid from the player's body as well. The owner has confirmed what that means: the pair produces **one** continuous attack that starts at the player's body and that the bat visibly joins and lengthens, never a second, separate effect off to the side.

**M1, player turn.** A hand `Trail` follows the swing. The crescent is centred on the avatar, faces the target and reaches 10 studs, matching the hit. It sweeps left to right. The bat adds a thin outer rim, 0.04 s late, running from its `Head.CastOrigin` socket around the far edge of the crescent.

**M1, bat turn.** The bat darts 1.5–2 studs toward the target and back within the swing (visual only). Its crescent has the **same centre and reach** as the player's, starts on the bat's side and sweeps right to left across the avatar's front. A short curved beam joins the bat's socket to the start of the crescent so the eye follows it in from the bat. The avatar makes a small forward gesture, so both bodies move on every swing.

**Both turns.** Trim reach from 17.3 to 11 studs at most, and the arc from ±66° to ±55°. Keep the alternating sweep direction so an observer can still tell whose turn it was, as `effects.md` requires.

**E, F, Q.** The projectile leaves the avatar's hand. The bat's contribution starts at its ear and cast sockets and merges into the projectile's path within the first third of the flight, instead of ending at the hand before release.

**Solo.** Drop the bat layers and keep the avatar's layers at full strength.

## Part 4: F rework, "Needle note"

F today is two thin beam filaments and a small ball. The reference F (C 02:30.4–02:31.0) reads as: a small bright tick at the caster, then a long thin double-lined white streak about three avatar heights long inside a faint wider glow, which shortens toward its tip and is gone in about 0.4–0.5 s. Keep that character: thin, fast, precise. It must stay narrower and quieter than E.

Times are seconds from acceptance (**I+** is from server impact). Sizes are studs. These are authored targets to tune in Play.

| Phase | Picture |
| --- | --- |
| 0–0.10, gather | A pinpoint glint at the hand grows from 0.1 to 0.35. Six to eight flecks pull inward to it. Two thin curved beams run from the bat's ear receivers to the hand with opposite bends. The avatar points at the target. Predicted locally for the owner. |
| 0.10, release | A one-shot muzzle flipbook at the hand, about 2.2 wide, for 0.08 s. Two thin sonic rings perpendicular to travel expand from 0.4 to 1.3 radius over 0.10 s, the second 0.03 s late and 0.5 further along. |
| Flight, the lance | Three stacked beams from tail to head: a dark under-layer 0.9 wide; an aqua sheath 0.7 wide, half additive, with a fast-scrolling streak texture; an ice-white core 0.28 wide tapering to 0 at the tail. A second hairline 0.2 to one side keeps the reference's double line. The head is a small bright dart with a 0.08 s trail. |
| Flight, tail | For the first 0.08 s the tail stays pinned to the live hand socket, so the lance visibly leaves the body. Then it releases and chases the head, closing the gap within 0.18 s. The streak should shorten toward its tip, as the reference does, and never hang in the air as a static line. |
| Flight, sonar pulses | Every 5 studs the head passes, leave one thin ring perpendicular to travel that grows from 0.35 to 1.1 radius and fades in 0.12 s. Four at most. This is the bat's signature on the move. |
| Flight, bat | On a paired cast the bat fires a thinner twin lance (core 0.15) from `Head.CastOrigin` that curves in and merges with the main lance about 35% of the way to the target. Omit when solo. |
| I, enemy | A contact flash with `ZOffset` toward the camera, 1.4 wide, 0.06 s. Eight to ten streak sparks spray in a 35° cone **continuing along the travel direction**, out the far side of the target, at 30–45 studs/s with drag 5 for 0.18 s. One thin ring on the target, perpendicular to travel, 0.4 to 1.6 radius. The shared enemy flash, number pop and owner hit-stop. |
| I, wall | Two short reflected ticks and three sparks along the surface. No ring, no number. |
| No contact | Head and lance thin out over 0.08 s at range. No flash. |
| Clear | Everything gone by I+0.25. |

The path follows the server's homing path: draw the head at the server-timed distance along the curve toward the target's current hull centre, using `targetId` from `CastReleased`. Never draw a hit before `CastResolved` confirms it.

The existing F sound (a 1.2 kHz descending chirp) stays; add the quiet impact tick already specified in `effects.md`.

## Constraints

- Server authority is unchanged: only `PetCombatManager` applies damage, and never from `Touched` or animation events.
- Do not change damage factors, cooldowns, the shared lock, parity rules or the solo scale. The M1 reach and the targeting ranges are the only numeric changes, and both go to the owner as proposals.
- Do not touch `src/shared/NetRay`.
- Enemy warning art must stay readable: keep the existing masking of friendly floor layers over active warnings.
- Update the documents in the same change as the code, as the packet's README requires: the query rows and aim rules in `combat.md`, the M1 and F sections of `effects.md`, the boundary fixtures in `acceptance.md` (the 7.9/8.1 studs and 49°/51° cases change), and comments in `BatMoves.luau`. Mark the reference's targeting rule as open in `combat.md`.
- Scratch captures go under `D:\Roblox\SuperheroPets\`, never in the repository.

## Verification

Use the project place and the Studio window already in use. Exercise the normal player path in Play, not a gallery audition.

1. **Hit rate.** Fixed non-crits. Stand within reach of one moving Yard enemy with the camera pointing away from it and the cursor on the ground behind the avatar. Fire 20 held basics. All 20 must appear in the server ledger (`Combat.GetCastLedger`) as hits. Repeat while strafing in a circle around it.
2. **F.** From 30, 20 and 8 studs at a strafing enemy, 10 casts each: all hit. Then with a pillar between: all resolve as wall. Then with no enemy in range: flies level and expires.
3. **Guardian.** Stand touching the guardian's side, outside 8 studs of its centre: every basic lands.
4. **Target switching.** Kill one of two adjacent enemies; the next swing goes to the other with no input change. Stand between two enemies at equal distance for 10 s; the target does not flicker.
5. **Regression.** Re-run the "Normal fight", "Paired, solo and spectator" and "Lifecycle" rows of `acceptance.md`. Damage values must be unchanged.
6. **Art matches hits.** Place an enemy at 11.5 studs. Swing. The sweep must visibly fall short of it.
7. **Reference comparison.** Pair C 02:30.4–02:31.0 with a native F cast at matching avatar size and camera angle, and Fresh 05:36–05:42 with native basics at the guardian. Capture first visible frame, peak and last frame for each, plus a side view of F through its full flight.
8. **Quality and load.** Repeat M1 and F at Editor Quality Level 1 and 21 and with reduced effects. Origin, direction and end must still read. Record median and p95 frame time for a 20-cast sequence and compare with the figures in `studio-review.md` (16.66 / 18.75 ms). After the tails expire there must be no live emitters, trails, beams or highlights from finished casts.

## Report back

When you finish, report:

- Which of the nine causes you confirmed, and any that were wrong.
- Ledger results for checks 1–5 with counts.
- Paired capture paths for check 7 and frame times for check 8.
- Every value you changed, old and new, marked as a proposal for the owner.
- Anything you could not verify, stated as open. Leave approval to the owner.
