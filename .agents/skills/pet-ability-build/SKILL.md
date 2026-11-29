---
name: pet-ability-build
description: Specify, implement or review a Steal a Superhero Pet companion from pen assignment through equipped combat, especially autonomous casts, creature animation and layered ability effects. Use for worker handoffs, live gameplay integration and ability quality passes.
---

# Pet ability implementation

To make or rebuild a pet's body, rig binding and stud finish, use the [pet-forge skill](../pet-forge/SKILL.md). It is the standard process since 28 November 2026. For the species' anatomy, moves and review method, open the assigned ID in the [pet rebuild field manual](../../../reference-analysis/build/production/pet-rebuild-handoff.md). S28 Inkwake in cloud v185 is the owner-selected benchmark for individualized movement and release verification. [Illustrated worker edition](../../../reference-analysis/build/production/pet-rebuild-handoff.html)

For Echowing, start with the [bat worker packet](../../../reference-analysis/build/echowing/README.md). Its role table, combat contract, effects score and acceptance run are the working decisions. For a later pet, retain the owner rules and review method, then derive moves, sockets, timing and artwork from that species' catalog row, rig and reference. The bat's palette, layer counts, cooldowns and sector sizes belong to S02.

The paired choreography in the earlier bat packet is historical. Every manual cast originates from the avatar. The pet circles and fires independently on its own clocks, can take stray hits and revives through visible healing in its owner’s plot. Use the current [combat contract](../../../reference-analysis/build/02-world-combat-and-content.md#4-player-and-primary-pet-combat).

Use PetReference3 for the physical face, layered body geometry and regional square-stud finish. Check the modeled expression against the species portrait and at follower distance in Play. Preserve the species-specific oversized proportions. Stage several pets together to inspect expressions, relative scale and independent releases. The primary supplies the avatar’s moves. All five team positions support independent specials and pet MB1 filler. [Starter art and measurements](../../../reference-analysis/build/production/03-pet-models-rigs-and-animation.md)

### Owner rules for every ability

- **Large area of effect.** Every damaging input of every pet (manual and autonomous basics, E/F/R/Q, pet and avatar casts, evolved forms, every pulse) is a large AoE attack that hits every eligible enemy in its footprint, with no target cap. Auto-targeting the nearest enemy only supplies direction or centre. Starting sizes: at least a 12-stud disc, a 16 × 30 lane or an 18-stud 110°+ fan; the species atlas row sets each move's footprint. The damage query and the visible front cover the same area, art at most 10% past it. [Owner rule](../../../reference-analysis/14-superhero-pets.md) · [Move footprints](../../../reference-analysis/build/02-world-combat-and-content.md#seven-production-movesets)
- **Intense, deep, staged effects.** Every ability effect follows the [game-vfx](../game-vfx/SKILL.md) intensity rule: at least four distinct stages (anticipation, release, travel or sustain, peak or contact, decay), layers at separate depths with a dark under-layer, and a bright leading edge over a broad glow, matched against the reference footage.
- **Powerful, show-off tails.** Effects feel stronger than the bare hit and linger long enough to show off, scaled per move: basics clear before the next swing, bursts hold about a second, and a signature move can keep going for 2–3 seconds (Echowing R rains echo arcs across its footprint). Tails are visual only and add no hits. See the [game-vfx](../game-vfx/SKILL.md) intensity rule.

### Build both layers for each input

Every new or revised ability combines temporary three-dimensional geometry with visible Niagara VFX. Give the geometry a recognizable silhouette and motion specific to the ability. Give the Niagara layer a separate job at the source, along the path and at contact or decay. Both layers follow the server cast clock and footprint. Visual geometry is noncolliding and expires with its cast. In Studio Play, check both layers at combat distance through wind-up, peak and tail, including reduced effects. Compare the result with a different ability at the same camera angle. Specify how each piece deploys, what the Niagara layer follows and which part of the attack reaches each target. For example, Springback E rolls a plated body across the lane with swept-back hot wakes. Its F extends a slack tether and opens its teeth on the damaging return. Give each species and input its own reach, timing and silhouette.

Specify the wind-up pose, the forward stroke already underway at release, the primary silhouette and where its narrower wake begins. Check the avatar hand on the active rig type and the autonomous pet socket in motion. Record a gameplay-speed comparison and inspect release on adjacent frames. [Motion examples and review procedure](../../../reference-analysis/build/vfx-authoring.md#motion-from-wind-up-through-release)

### Establish the contract

1. Read the [owner rules](../../../reference-analysis/14-superhero-pets.md), relevant [family row](../../../reference-analysis/build/02-world-combat-and-content.md) and its actual rig and client/server entry points. Identify the production owner of each value and any local audition or HUD fixture that currently simulates it. Resolve disagreements using the [reference-parity workflow](../reference-parity/SKILL.md). Cite the clock alias and time beside each reading. Label observed, inferred, owner, proposal and open claims.
2. Specify both directions of pen/combat transfer. Give a timed fixture with place, primary, copies, level, total rate, fractional cash and kit before/after. Define legal destination, occupied/stale behavior, replay and reconnect. Carry a single logical pet through all visual roles. Give the artist real rig joints, socket path, origin axis, role anchors, pose priorities, timings and interruption behavior.
3. For each enabled input, write unlock, actor, legal aim/origin, release clock, travel, hit geometry, occlusion, max targets, per-target budget, miss behavior and cooldown. State who commits and who renders. Give a worked independent player and pet damage example, plus solo damage with the pet down. Specify what moves when a press is rejected, the pet is down, the target respawns, or a different ability is accepted during the first tail. Reuse [gameplay-build](../gameplay-build/SKILL.md) for progression and numeric provenance.

### Author the visual score

Use [game-vfx](../game-vfx/SKILL.md) for every ability's visual design, implementation and review. Unreal Engine Niagara is mandatory for new or reauthored ability effects. Include the Niagara System, baked output and its Roblox playback in the ability handoff.

* Select a clean cast with its hotbar visible and a second shot in an encounter. Sample across anticipation, emission, travel, contact and decay. Separate persistent aura/trail, enemy attacks and rewards from the ability. Track the first/last frames of each identifiable contour. Note what becomes brightest, how the outline changes, which layer sits nearest the camera, what disappears first and which floor markings survive. Keep the whole frame for scale when saving detail crops.
* Design around the pet's anatomical emitter and one readable motion. Give player, pet and solo versions. Specify which participant carries the damaging path, which contributes visual energy and when they meet. Write each event against server acceptance, release or confirmed impact. Use numeric widths, heights, separation, screen or stud scale, segment/particle counts, opacity, color, orientation, velocities and expiry where they affect the shot. Specify a recognizable distant silhouette independently of tiny particles.
* Give each layer a job, attachment or coordinate plane, start, peak and end. In a large cast separate a broad stroke, finer displaced ridges and a brief contact accent where the footage supports them. Place a low surface reaction and an elevated trajectory at distinct depths where the move calls for both. Inspect a side view. A narrow projectile can achieve intensity with a hard front and a fast release. Match the reference's hierarchy without assigning every move a giant explosion.
* Set the response to enemy, wall and empty air. Tie hit feedback and numbers to authoritative targets. Describe original sound envelopes, owner/observer camera behavior and the reduced-effects reading. Provide near/far choices, priority under simultaneous casts, pool limits and cancellation. Preserve the attack front, target HP and boss escape lane under load.

### Hand off and evaluate

Give each worker its writable component, input/output contract, dependencies, asset names and fixture with a concrete expected result. A missing production dependency needs a named test adapter plus a live integration test. For a specification request deliver the packet and mark implementation evidence open. For an implementation request exercise the normal player path and follow the project's same-place Studio instructions.

Use the [bat acceptance run](../../../reference-analysis/build/echowing/acceptance.md) as a worked example. Pair timestamped source and native views at similar avatar size, camera angle and occupancy. Check charge, peak and tail in motion, both sides of a transfer, hit/miss/wall, a live warning, solo, spectator and cleanup. Record measured values alongside the fixture and verdict. If fidelity falls short, identify the failing frame and layer, change its timing/shape/contrast, then repeat the same shot. Keep open provenance and the owner's approval explicit.

### Revise after a review

Record the move, source frame, failed Studio frame, cause, adjustment and repeated measurement in that species' packet. Change species data or art when only that move failed. Change this skill when a repeated omission or an owner decision changes how workers should specify or judge future pets. Update both project skill entry points together and link to one canonical species packet.

### Native capture check

Inspect the follower on the Play client before recording. Verify its mesh ID and moving silhouette in both pen and equipped roles. Check the same camera at the first visible frame, peak and tail against the reference using avatar height as the ruler. A close detail shot can resolve individual ridges. Keep a matched-distance shot for their apparent size. For fast projectiles, also record a lateral view through the full flight. Use server release/contact times to select frames, then check adjacent frames against the video itself.
