---
name: game-vfx
description: Author and review pet abilities, mob and boss attacks, and standalone game VFX for Steal a Superhero Pet using the mandatory Unreal Engine Niagara workflow. Use for attacks, enemy wind-ups and releases, impacts, auras, telegraphs, flipbook baking and Roblox playback.
---

# Game VFX

**Unreal Engine Niagara is mandatory for every new or reauthored pet ability effect, mob and boss attack effect, and standalone game effect.** Author the effect in an actual Niagara System, render a take, and carry its visual output into the effect that plays in Roblox. For a wave that needs depth or a sweep that follows a moving wing, keep the 3D head or socket-driven trail in Roblox and integrate a Niagara-authored layer that contributes visibly to the move.

Open the [Niagara authoring project](../../../tools/niagara/SuperheroPetVFX.uproject) using the [setup and first-bake procedure](../../../reference-analysis/build/vfx-authoring.md#start-in-unreal-engine-niagara). Keep the Niagara System asset path, engine version, bake settings and exported sheet together in the effect's handoff. If Unreal is unavailable, report the Niagara bake as blocked. Python can pack or matte the rendered frames. A procedural placeholder, a project descriptor or a validated atlas alone leaves Niagara authoring open.

## Mob and boss attacks (owner rule)

Author every World 1 mob and guardian cast effect in Niagara, the same as a pet ability. That covers all 21 ordinary and 30 guardian moves in [the move sheets](../../../reference-analysis/build/phases/11-mob-and-boss-abilities.md), keyed by each move's `fx` family in [the roster](../../../src/shared/Enemies/Roster.luau). Build one Niagara System per `fx` family, with a variant per move where the footprint or colour differs, and save it under the Niagara project's enemy folder. Bake each one to a sheet that [the enemy cast effects](../../../src/client/controllers/EnemyCastFx.luau) loads through `EnemyCastFx.Textures`. The native Roblox layers there are placeholders: they keep timing and footprint correct until the bake lands, but they leave the effect open.

- **Warnings stay authoritative.** The server's ground warning (`EnemyWarnings`, tagged `EchowingCombatWarning`) is the hit shape. Never cover, recolour or move its border. Keep wind-up, release and decay layers inside the footprint, low and translucent. A ring effects only its band and leaves the safe hole clear.
- **Stage it on the cast clock.** Anticipation at `CastSocket` runs from `EnemyCastLockAt`. Release and peak land on `EnemyCastImpactAt` and each beat. Decay plays during recovery. Every `EnemyFX` `Impact` plays its release, including misses. `Canceled`, defeat and a generation change clear the effect at once and allow no late release.
- **Keep it readable.** In an occupied fight, keep the avatar's feet, the escape edge, the caster's lead limb and the target plate legible at full and reduced effects. Measure scale against the dressed rig: about 5 studs for a mob, 8.5–14 for a guardian.
- **Pair it with the reference.** Use the filmed actor in zones 1–7 (move sheet "What the footage establishes"). Zones 8–10 are labelled fixtures, so mark their visual parity open.

## Intensity, depth and stages (owner rule)

**Every effect uses highly intense visuals with real depth and several distinct stages, matching how the reference footage builds its moves.** Read C 02:31.1–02:32.5 (E), C 02:35.6–02:37.4 (R) and A 05:42–05:46 (combat) before authoring: fine compression lines gather, a broad luminous crest and hot core peak together, ridges separate in depth with the floor showing through, and a faint contour outlives the core. A thin single stroke, a flat billboard or a cut from wind-up straight to damage fails.

1. **Stage it.** Author at least four stages, each with its own shape and timing on the server clock: anticipation at the source (gathering lines, compression rings, pulling motes); release (an abrupt hot flash and a broad front leaving the body); travel or sustain (a body with ridges, a wake and a trail); peak or contact (the brightest core, shock rings, streak sparks); and decay (separated after-ridges, a lingering floor print, fading motes). Record first visible, peak and last frame for every stage.
2. **Give it depth.** Place layers at distinct heights and depths: a ground print, a mid-height body and elevated arcs or shells. Separate near and far ridges with clear space at least the width of the narrower ridge. Put a dark under-layer beneath additive layers so the effect holds on bright grass, sand and snow. Cross planes or wrap 3D shells so a side view shows volume.
3. **Make it intense.** Keep the brightest value on the leading edge and at contact. Stack an additive core over a broad glow and a streak or spark layer. Scale the peak to the move: a basic swing fills its footprint; E, R and Q dominate the frame for a moment. A narrow carrier such as a dart or note always sits inside a broad visible front that covers the whole damaging area at first damage, per the large-area rule in the pet ability contract.
4. **Keep it readable.** Reduced effects and low quality keep every stage's silhouette (fewer particles, never fewer stages). Keep enemy warnings, target HP and the escape edge legible through the peak.
5. **Make it feel powerful and let it linger.** Effects should read as stronger than the bare hit: bigger peaks, more layers and accents (sparks, landing flashes, rings) than the minimum. Tails last long enough to show the effect off, scaled to the move: a repeating basic clears before the next swing (about 0.5s), a single-target or lane technique lingers about 0.6–0.7s after contact, a burst holds its print and rings for about 0.8–1.0s, and a signature move can keep going for 2–3s, as Echowing's R does with repeated volleys of echo arcs landing across its footprint. A lingering tail is visual only: damage still resolves on the move's own server events and adds no hits.

Start from the motion the player needs to read. Identify what emits the effect, the direction it travels, what marks contact and what survives the fade. For pet casts, use the species' [pet ability contract](../pet-ability-build/SKILL.md) for its actor, sockets, timing and hit result. For a mob or boss cast, use the [enemy runtime contract](../../../reference-analysis/build/phases/12-enemy-runtime-contract.md) and the move sheet. For a standalone effect, use its owning event and scene. The [timestamped tutorial review and bake procedure](../../../reference-analysis/build/vfx-authoring.md) provides the visual examples, atlas command and Echowing integration points.

## Standalone feedback effects

Loot, level-up, chest, portal, gate, placement, rarity-reveal, evolution, rebirth and cosmetic effects are standalone game effects and use Niagara too. The [feedback effects catalog](../../../reference-analysis/build/phases/15-feedback-effects-catalog.md#niagara-systems-to-author) lists each system under `/Game/FeedbackVFX/<Family>/`, its stages and the catalog rows it serves.

## Temporary 3D geometry and Niagara for every ability

Every new or revised ability combines temporary three-dimensional geometry with visible Niagara VFX. Give the geometry a recognizable silhouette and motion specific to the ability. Give the Niagara layer a separate job at the source, along the path and at contact or decay. Both layers follow the server cast clock and footprint. Visual geometry is noncolliding and expires with its cast. In Studio Play, check both layers at combat distance through wind-up, peak and tail, including reduced effects. Compare the result with a different ability at the same camera angle. For a boss or mob, retain gaps over the warning boundary and escape path. Record the normal and reduced-effect views, the move-specific geometry, Niagara asset and final cleanup time.

Give each cast one dominant release shape. Start the leading limb before release, carry its motion into the shape, then peel progressively thinner and dimmer details from its moving edge. For a planted attack carry the gesture to its first planted contact. Check the handoff on adjacent native Play frames and at full speed with full and reduced effects. [Motion examples and review procedure](../../../reference-analysis/build/vfx-authoring.md#motion-from-wind-up-through-release)

For a mob or guardian, sample the previous position of the actual head for the wake. Keep each planted beat on its locked mark, and trace ring wakes around the safe centre. In Reduced Effects retain the posed source, physical head, first wake and loaded Niagara art. Use the [enemy recipes, bake commands and Play review](../../../reference-analysis/build/vfx-authoring.md#mob-and-guardian-cast-motion).

## Build the effect

1. Pick the first visible frame, peak and tail from a relevant reference. Measure scale against the avatar or pet and distinguish surface reactions from airborne shapes. Describe one concrete frame-to-frame change to reproduce with original art. An external VFX tutorial supplies an authoring technique. Use the project's gameplay footage or an owner decision for gameplay claims.
2. Choose the representation per layer. A changing puff or flash can be a flipbook. Give a directional attack a readable head, body and source from behind and from the side. For a swept wing or claw, place the inner and outer trail attachments on the actual animated rig. For a telegraph, use the real attack footprint and keep the escape edge readable through overlap.
3. Bake the Niagara simulation. Save a reproducible take with a fixed pivot, scale and padding. Export a sheet with Niagara Baker, or render matching square frame sequences for alpha recovery and packing. Scrub the first cell, brightest cell and last cell over light and dark backgrounds. Inspect a looping aura across its seam. Use the [baker and playback instructions](../../../reference-analysis/build/vfx-authoring.md#bake-an-original-effect) for an atlas.
4. Bind the layer to the normal client effect path. Use the accepted release for emission and the authoritative result for target contact. Preserve distinct wall and miss responses. Set the sheet layout, lifetime or loop rate to match the move. Verify the texture actually loaded on the selected template, including any authored Studio override. Keep a readable lower-cost version and release pooled instances when their tails end.

## Judge it in Play

Use the project's existing Studio session and exercise the ordinary trigger. Compare release, peak and tail at gameplay speed and avatar scale. For a swing, follow both sockets across successive poses. For a projectile, watch from behind the caster and across the path. For a ground effect, check the feet and the edge of the hazard. In an encounter, check that the target, its HP and the nearest safe ground stay legible in full and reduced effects. Inspect cleanup after repeated or interrupted casts.

Pair the Niagara take with the same effect triggered in Studio Play. Report the source system, exported texture, Roblox texture binding and the frame, layer or camera where the result differs. For a review-only request, record which of these you verified and the next test. Mark unmeasured Studio, observer or device results open. Keep trial frames and takes in the project's D-drive scratch location.

## Cast ownership in motion

Specify when each layer attaches, detaches and settles. Follow the correct player hand or team pet socket through wind-up, sustained guards and tether returns. Place released fronts and impacts at their server positions. Verify a moving manual cast and an independently moving pet in native Play. Consult the [movement and contact-light guide](../../../reference-analysis/build/vfx-authoring.md#moving-casts-contact-light-and-camera-feedback) for moving hit queries, camera comfort, lighting and test procedure.
