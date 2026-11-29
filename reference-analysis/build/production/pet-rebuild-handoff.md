# Pet rebuild field manual

**Steal a Superhero Pet · Artist and implementation handoff · 28 November 2026**

The owner selected **S28 Inkwake, cloud version 185**, as the earlier movement benchmark. Use its evidence to judge what a complete pet looks like. Then open the sheet for your assigned ID. Each sheet identifies the old body or first-build print, the masses and joints to construct, the painted face, the intended colors, a unique movement set, five cast performances (now superseded, see [Scope change](#scope-change-models-only)) and a comparison that can fail in Play. One ID earns one ledger entry and one recorded cloud result.

[Jump to a species](#jump-to-a-species) · [S28 benchmark sheet](#S28) · [Illustrated edition with photographs and shop prints](pet-rebuild-handoff.html) · [Species ledger](pet-rebuild-ledger.md) · [Inkwake’s six matched views, field checks and version receipt](../../evidence/inkwake-rebuild/index.html)

## Current body and face direction

The [Prismhorn production runbook](tripo-pet-pipeline.md) governs every pet build and rebuild. Read the earlier brick, paint and carrier recipes below as descriptions of anatomy and visual landmarks. Build the visible body in Tripo, apply the stud finish to its texture and bind its continuous skin. The ability owner supplies the active moves. Record those moves on the equipped follower before requesting main-place integration.

For every species sheet and the illustrated edition, PetReference3 supersedes the earlier construction and painted-face instructions. Use each existing face drawing, asset ID and expression description as identity reference. Recreate its distinctive eye shapes, pupils, brow, cheek shapes and mouth in the head geometry. Old S28 evidence records the earlier build. Follow the current kit and finish process for the next version. [Reference study](../../parity/pet-reference-3.md) · [Tripo runbook](tripo-pet-pipeline.md)

## Scope change: models only

**Owner decision, 28 November 2026.** This manual now covers models, rigs, physical faces, sockets and locomotion. Abilities belong to the [pet ability overhaul](pet-ability-overhaul.md), which redesigns every pet's power, mechanics, footprints and effects and owns the cast animation for each move. Ability and cast work described here is halted.

What that changes in this manual:

- **Every sheet's five-action table is superseded.** Each one carries a notice. Build the body, face, rig and the idle, travel, turn and recovery set. Do not author cast poses from the table.
- **Step 5 below** still applies to rigging and to the idle, travel, turn and recovery set. Its "all five described attacks" is superseded.
- **Step 6 below** is superseded. Keep the active move data, footprints, cooldowns and effects while checking each existing cast against the new body and socket. Keep the pet's ID, role and existing sockets working so nothing breaks before its new kit lands.
- **Each sheet's Play acceptance** still applies to the body, face, scale and locomotion. Its cast checks are superseded.
- **27 species have a new power and 21 have a new name.** IDs are unchanged. The old and new names are in the overhaul's [New names](pet-ability-overhaul.md#new-names) table. Until the atlas recast lands, this manual and the game still show the old names.

What a model task still owes the ability work:

- A cast origin on the anatomy that emits, with paired origins where the sheet lists them, and every joint articulated that a cast could plausibly drive.
- Any extra socket or joint the new kit asks for. The ability coordinator posts these needs as Agent Bridge handoffs. Examples: a talon grip for a carried mace on S30, a prop hand on L09, a detachable tail on S46.
- No temporary prop geometry. Hammers, maces, boards and similar props are built by the ability work as cast effects.

## Roster and assignments

| Production path | IDs | Physical identities | Assignment |
| --- | --- | ---: | --- |
| Mapped starter templates | S01–S03 | 3 | Rebuild all three on their actual animated carriers. Preserve the different oversized impressions of length, span and height. |
| Supplied rigid rigs | S04–S13 | 10 | Rebuild individual children of the supplied model library. Follow the exact ID through the native pose path. |
| Atlas-built standard pets | S14–S58 | 45 | S28 is the verified benchmark. Rebuild the remaining 44 individually. |
| Atlas-built limited and featured | L01–L18 and F01 | 19 | Rebuild all 19 against their individual shop fronts. |
| Pass and direct editions | P01–P02 and E01–E06 | 0 | Author eight reusable, addressable first bodies, eight distinct modeled faces and eight individual movement sets. |
| **Total** | **85 IDs** | **77 physical at baseline** | **One benchmark, 76 further rebuilds and eight first builds.** |

Reconciliation combined the three mapped starter assets, the ten supplied species, 64 atlas recipe IDs, individual combat kits, the 77 animal records, all 33 ordinary balance rows plus 43 exclusive outcomes and the featured identity, the passive catalog and the shop art index. These sources account for all 85. The 47 premium illustrations cover 39 existing IDs and eight first builds. Twenty of the 39 are also standard-series IDs. A level-10 offer, gift, multi-pack, wrapper, historical bat study or duplicated instance in a pen does not create another species. At the start of a build batch, compare the latest mapped and cloud rig inventories again, including supplied models with a `SpeciesId` attribute. Add a full sheet and ledger row for any genuinely new identity. [Mapped game sources](../../../code.project.json) · [Animal atlas](../pet-atlas/designs.json) · [Paid build handoff](paid-pet-build-handoff.md) · [Starting audit by ID](../../evidence/pet-model-audit.html)

The 77 physical IDs account for 385 registered actions. The eight first-build sheets add 40 proposed performances. The original grades describe the starting shapes. The seven “Refine” bodies receive the same structural rebuild, move authoring and evidence as the other existing pets. Design text and proposed dimensions on the sheets describe work to perform. Only S28 has this rebuild’s saved version and motion evidence. Owner art approval is per finished result.

## How Inkwake earned the baseline

**Read the animal.** In the old three-quarter shot the widest feature was a square shelf across the face. The side showed two stacked boxes of almost constant depth. From the rear the short blue-green bars radiated from a full square core. The original had 158 visible pieces, 119 named as studs. It could read as another many-legged pet. The octopus print showed a swollen wine-colored mantle leaning back over a small oral crown, eight muscular arms, rolled sea-green undersides, pale suckers and a side siphon. S53 Glassrain was the silhouette control. Its continuous bell, underbell emitter and hanging flexible strands should stay visibly different from S28’s low, spreading arms. S25 Stormnet provides a second useful test of eight legs versus eight arms. [Starting audit](../../evidence/pet-model-audit.html#S28) · [Matched comparison](../../evidence/inkwake-rebuild/matched-views.jpg)

**Remove the offending volume first.** A first pass began separating the arms and rounding the mantle. The broad face backing and stacked horizontal ledges around the hood still dominated the three-quarter view. A later faceted version introduced modeled gold eyes, pupils and a mouth. The owner called out the physical face. The final pass removed those expression pieces, narrowed the face support, restored the original expression as a transparent decal and articulated the arms through the curl. On another species, inspect the *silhouette of the bare core* between courses. If the old box still fills a throat, waist or joint gap, cut the core before adding another layer. [Approved body and face layers](../../evidence/inkwake-rebuild/index.html)

**Build a mantle with measurable changes of section.** The sculpt defines nine elliptical outlines bounding eight bands. The bottom outline has horizontal radii 0.74 × 0.68 studs at height 2.02. The broadest section is 1.90 × 1.61 at 4.30. The top outline closes to 0.49 × 0.49 at 5.96. The center moves rearward from Z 0.05 to 1.12 and slightly to the side. Twelve pitched facets fit each band to its two neighbors. Alternate bands offset their angular seams. A narrow internal fill joins the shell, a small cap finishes it, and selected rose marks wrap over the high side and rear. The low crown, narrow collar and separate cheek support leave daylight around the front arm roots. These measurements describe this octopus. Choose sections around the widest and narrowest points of each other animal. [Mantle, head and arm construction](../../../src/shared/Pets/SculptInkwake.luau)

**Give each appendage its own route and ownership.** Eight paths each use ten landmarks and nine tapering runs. Width changes from 1.02 to 0.135 studs, thickness from 0.78 to 0.10. Each root, middle and tip group owns three successive runs. The undersurface rotates outward as the arm bends, exposing the alternating sucker rims, inset wells and bevels. The front pair projects past the face, the lateral wrists lift at different places, and the rear pair hooks upward. An elevated frame counts eight separate tips. The inner origins sit partially under the mantle. Separate head, funnel and hood pivots let the arms brace while the shell compresses. The approval criterion is the contour change at follower distance, plus visible construction when the camera approaches. [Compare all six angles](../../evidence/inkwake-rebuild/index.html)

**Let the paint carry the expression.** Seven short backing courses narrow above and below the cheeks. A transparent, non-shadowing 2.94 × 1.91 stud carrier, 0.018 deep, sits on the head at (0, 2.96, −1.458). The front decal uses the complete species face, asset `123163531447140`. A second 256 × 256 transparent image, `90526777416931`, shares its UVs and draws only gold iris pigment one layer above. The base print supplies eye contours, pupils, catchlights, cheek markings and mouth. Both layers loaded and faded in Play. Use one original face texture where it matches the art. When a targeted recolor preserves the original expression, keep its alpha, coordinates and layer order, and document the uploaded asset. On a first build, draw the complete face for that ID. Sculpt ears, beak length, muzzle volume or a protective ruff around the print. Place brows, tusks and cheek plates where they leave the expression visible in the gameplay view. [Face overlay](../../evidence/inkwake-rebuild/S28IrisGold.png) · [Upload receipt](../../evidence/inkwake-rebuild/S28IrisGold.receipt.json)

**Translate the palette by anatomical region.** The approved shell uses wine `#692D50`, plum `#763455`, rear shade `#6A3154`, rose `#A96183` and selected blush `#BB7598`. The arm undersides use teal `#5BA593`, sea glass `#77B6A1` and a recessed green `#316D69`. Rims use ivory `#FAE1C7` and wells `#CCAC94`. The gold is confined to the printed iris. The older face recipe retains its original colors so that regenerating the base decal still produces the same image. Compare the collection print, opaque animal illustration and neutral-lit native body side by side before adjusting the dorsal/ventral split. [Illustration swatches and collection print](../../evidence/inkwake-rebuild/matched-views.jpg) · [Source colors](../../../src/shared/Pets/SculptInkwake.luau)

**Put the origin on the moving material.** The cheek assembly follows `Body → Head → FaceJaw → Emitter → CastOrigin`. The visible rolled lip, bore and throat move with the emitter. Its two child groups carry `CastOriginL` and `CastOriginR`. The neutral fallback of the central outlet is (1.29993, 2.55599, −1.58584) in model space. The posed client reads the attachment each frame. `PortraitAim` follows the head. `GroundFX` and `Label` follow the root. Two aura placements sit on opposite mantle shoulders, 2.609 studs apart. Four wake placements follow the returning hooks of arms 5–8. If art moves a nozzle, wrist or horn, update the fallback, per-event source, passive selectors, portrait and clearance together. [Atlas routing and mounts](../../../src/shared/Pets/AtlasPetRig.luau) · [Rest profile](../../../src/shared/Pets/AtlasBodyRecipes.luau) · [Passive selectors](../../../src/shared/Pets/PetPassiveCatalog.luau)

**Animate the animal through the whole action.** Three-second breathing rocks the hood while the arms explore at offset phases. Travel has a short propulsive jet then a longer glide. Inside arms gather and outside arms reach on a signed turn. Steering eases over 0.125 seconds and resets after a teleport. Recovery lowers the crown, tucks the arms and holds a four-second breath. Five accepted action IDs select different body shapes. The front pair braces and the nozzle swings for Siphon Drop. The raised side bank passes across the body for Brine Curtain. The open crown gathers inwards for Undertint. A forward load reverses into a rear catch for Negative Tide. For Midnight Mantle the crown lifts 0.33 studs, then descends as the arms open. The same client pose drives both the rendered bore and the outgoing cast. [Species movement implementation](../../../src/shared/Pets/InkwakePose.luau) · [Controller and accepted release clock](../../../src/client/controllers/PetController.luau) · [Motion reel](../../evidence/inkwake-rebuild/motion.mp4)

**Inspect the seven integration targets.** `SculptInkwake` authored the rest geometry. `AtlasPetRig` selected S28 and built its face and sockets. `AtlasBodyRecipes` supplied the envelope and neutral fallback origins. `InkwakePose` authored movement and cast shapes. `NativePetRig` collected every decal on a piece for fading. `PetController` bound the correct species, heading and accepted action to that pose. `PetPassiveCatalog` moved its existing aura and wake to the sculpt. The shared changes support a concrete need found on this species. Inspect each new ID’s actual path before porting any of them. [Native binding and fade](../../../src/shared/Pets/NativePetRig.luau) · [Model and animation guide](03-pet-models-rigs-and-animation.md)

| S28 evidence | Observed in the pilot | How to use it |
| --- | --- | --- |
| Six landmark samples | Maximum change between idle phases 0.499 stud, glide/stroke 1.145, opposing turns 1.010. The closest pair of different cast releases still differed by 1.240 studs on at least one sampled landmark. | Choose visible points appropriate to the next animal. Compare the same gait phase and equal camera distance. |
| Outlet registration | Controlled pose error below 0.000001 stud. Largest sampled drift during five production attacks about 0.0000672 stud. | Measure the distance from the visible terminal material to the posed socket before, across and after release while the follower moves. |
| Ground and articulation | 475 parts in the pose sampler. Lowest sampled corner 0.008 stud below the rig pivot. Pen pivot 0.55 stud above its floor. Equipped combat pivot 1.45 above the walking surface. | Record pivot lift and actual contact or hover. Sample folded and extended extremes as well as neutral. |
| Real encounter | All five actions accepted, released and resolved. Siphon Drop, Undertint and Midnight Mantle registered enemy outcomes. Brine Curtain resolved at a wall and in open air. Negative Tide resolved in open air. | Record the observed outcome. A miss verifies motion and cleanup. A hit claim needs a corresponding hit result. |
| Fixed crowd | Same ten pen residents and five equipped pets. S28 visible parts 158 → 442. Visible scene pieces 1,932 → 2,216. Desktop median rendered interval 16.58 → 16.70 ms and p95 21.31 → 20.94 ms over 120 frames per run. | Count visible art separately from total animated instances. Repeat this comparison as the cumulative team and pen get more expensive. These are observations on one desktop. |
| Captured and saved | The controlled pose recording reported zero dropped frames. The full field capture reported 188 drops over 902 encoded frames. The main-place Play check found the equipped follower and its moving socket. Version history identifies place 80629123213061, v185, AgentBridge request 251. | Use the controlled clip to judge adjacent poses and the field clip to judge the ordinary gameplay read. Record the real cloud version per new ID. |

[Native comparison, population views and version-history capture](../../evidence/inkwake-rebuild/index.html) · [Controlled and autonomous motion](../../evidence/inkwake-rebuild/motion.mp4)

## Build one assigned species

1. **Reserve the ID and take the before.** Read AGENTS.md. Begin an AgentBridge task with the files and targets you actually own. List Studio sessions and open a private test from current mapped sources under the project scratch drive. Verify your bridge agent and Studio ID. For an existing body, spawn the same ID through its ordinary pen and equipped paths. For a first build, record the missing exact-ID result and the shop cell before authoring an audition rig. Record the template, `SpeciesId`, current face asset, standing dimensions, pivots, socket names/parents, labels and active action IDs. Save the camera transform, FOV, lighting, avatar height, root pose and floor height for each matched view. For a first build, record the exact shop front and its cell in the before column.
2. **Block the animal at avatar scale.** Place a human-sized avatar next to the animal on a neutral floor. Locate the spine, center of support, widest cross-section and visible gaps on the real-animal reference and printed card. Draw the front, side and rear outlines in the same rest pose. Mark shoulder, hip, jaw hinge, distal joints and outlet. Align the clay silhouette to the body envelope on the sheet. Keep a flyer airborne at its intended lift. For a quadruped or bird, decide which heel, hoof, toe or sole actually contacts the ground. Inspect silhouettes with names, passive art and attack effects hidden.
3. **Spend bricks on changing the volume.** Start with neck, chest, rib cage, belly, waist and rump or their anatomical equivalents. Vary width, depth and placement between successive short courses. Offset joins and overlap plates where the contour bends. Cut underlying fill back from visible gaps. Build the near and far limbs from their own roots, with overlap at hinges and smaller plates toward the endpoint. Count toes, feathers, ribs, wing pairs or tendrils where the sheet calls for them. Add exposed studs to broad planes and selected joints at a consistent scale. Check that the profile and rear silhouette have visibly changed before dressing the front surfaces.
4. **Fit the permanent materials and texture.** Open the actual print shown on the sheet. For paid pets, crop the specified shop cell before sampling. Sample an unobstructed middle value on the animal’s back, underside, defining marking and principal hard material. Record hex, region and sampled pixel or marked crop in the ledger evidence. Check sampled plastic in neutral light and the real world with game lighting. The color text assigns materials by region. Computed swatches on ordinary sheets are frequent, opaque **illustration** pixels, useful for hue/value comparison. Their order does not identify anatomy. Background scenery, glow, halos and echoed creatures have separate roles. Preserve registration when placing the species face onto its head. Tilt and fold the head to check pupil visibility, mask edge, contrast, render order, transparency, occlusion and fade on the live pen and equipped body. Then compare its posed head to the actual static 4:5 collection or shop image at display size. [Portrait renderer](../../../src/client/ui/PetPortrait.luau)
5. **Bind and drive the rig.** Associate each visible brick with exactly one moving group. Give the parent and child a shallow overlap through the full motion. Locate the release attachment on the particular visible claw, bill, siphon or hand that emits. Capture both the posed attachment and the neutral fallback, and test any paired origins. Give the species its own idle, travel cycle, turn in both directions, recovery and all five described attacks. Let a limb begin its action during wind-up, carry through the true release, then settle its distal joint and return to the correct locomotion phase. Test walking into a turn and casting while following. A color change, new effect or generic whole-model bob cannot demonstrate the requested anatomical movement.
6. **Exercise the existing gameplay contract.** Preserve the stable ID, role, unlocks, event stream, effect clocks, footprints, cooldowns and grants. The move tables on an existing sheet give the actual production ID and configured release delay in seconds at this snapshot. Read the accepted event for actual release, repeats, guard, projectile travel, planting and return. For attacks that use a socket proxy, the server uses PetCombatManager.socketProxy and the body profile. Other area queries can be rooted at the pet position. The client reads the moving attachment through PetController.GetSocket for the visual attack. After relocating the outlet, compare the posed visual point, configured rest offset and server footprint in the same moving cast. [Server launch proxy](../../../src/server/managers/PetCombatManager.luau) · [Client effect sources](../../../src/client/controllers/RosterPetEffects.luau). Check charge, frame before release, first independent or planted frame, contact, later beats and recovery. Follow the moving owner’s hand for manual casts and the specific team pet’s posed socket for autonomous casts. Reauthoring a gameplay effect invokes the project’s Niagara and temporary 3D effect workflow. The anatomy and pose changes primarily reuse the existing effects. [Pet ability skill](../../../.agents/skills/pet-ability-build/SKILL.md) · [VFX workflow](../../../.agents/skills/game-vfx/SKILL.md)
7. **Inspect at player scale, fix, repeat.** Capture the views below. Put the named comparison species beside the target using one camera and lighting. Judge the tail, face, shoulder, skirt, wing or gait called out in that sheet. If the supposed improvement disappears at normal distance, return to mass and spacing. If a limb clips, inspect each hinge and its part ownership. If a cast starts in empty air, compare the visible endpoint and reported attachment in world space while both turn. Keep the bone, mesh, skin, label, portrait anchor and shadow aligned as you correct offsets.
8. **Integrate only the verified change.** Use AgentBridge to request the cloud turn with precise targets, latest baselines, desired values and behavior checks. Wait on that request and integrate only the intended objects into **Steal a Superhero Pet, 80629123213061**. Preserve concurrent edits, remove probes, and verify the target in the main place. Record the saved version, request ID and evidence for every species in the batch. For an uncertain save reconcile the real version history. Stop private Play, close the duplicate with Discard and finish the task. Leave a blocked species explicitly open with its missing dependency while verified independent IDs proceed. [AgentBridge workflow](../../../tools/agent_bridge/README.md) · [Project instructions](../../../AGENTS.md)

### Choose the correct source and animation path

| Path | Where the worker starts | What can silently fail |
| --- | --- | --- |
| S01–S03 | Inspect the mapped SpringbackRig, EchowingRig or PrismhornRig, their skinned carriers and bone-named BlockArt groups. Author the visible bricks and face in [the starter BlockArt builder](../../../tools/build_starter_block_art.py) and rebuild its mapped template. The ground-starter and Echowing exporters supply the carriers. Preserve the primary mesh and scaled bone rest transforms. | An added folder without a same-named carrier bone fails binding. PetController also indexes a particular set of starter joint names and prefixes. Explicitly bind added animated joints such as a new jaw, then verify their parts move in Play. The starter renderer currently collects only the first Decal on a piece. A second painted layer on a starter requires explicit registration and testing of every layer during fade. [Starter binding](../../../src/shared/Pets/StarterBlockArt.luau) · [Ground-starter authoring](../../../tools/build_ground_starter_rigs.py) · [Echowing authoring](../../../tools/build_echowing_rigs.py) |
| S04–S13 | Inspect the exact model inside NextTenPets and its construction records. The supplied rig takes precedence over an atlas recipe. Use the [native lineup builder](../../../tools/next_pet_lineup.luau) with the A/B recipe for your species. Export that child into the current [mapped NextTenPets library](../../../world/art/NextTen/NextTenPets.rbxm), preserving its siblings. A recipe edit alone does not update the runtime template. Pair rigid Articulation joints with matching BlockArt groups. Update the native release poses that address renamed joints. | A beautiful atlas-only change stays invisible when the supplied template wins. Check the actual equipped model’s ID, the rebuilt art landmark and its moving endpoint in Play. [Source A](../../../tools/next_pet_model_data_a.luau) · [Source B](../../../tools/next_pet_model_data_b.luau) · [Existing joint poses](../../../src/shared/Pets/RosterCastPoses.luau) |
| S14–S58, L01–L18, F01 | Inspect the row in AtlasBodyRecipes, its actual body builder and AtlasFaceTextures. Preserve the model-space axis convention, PrimaryPart, Articulation tree, matching art folders and noncolliding decorative parts. NativePetRig resolves parents before children and transforms the bound parts together. | A generic family recipe can produce identical waists and feet across several species. Use per-ID section profiles, roots, paths and poses, then inspect the native output for that ID. Match any changed passive selector to a part on the new rig. [Atlas builder](../../../src/shared/Pets/AtlasPetRig.luau) · [Face assets](../../../src/shared/Pets/AtlasFaceTextures.luau) · [Native animation](../../../src/shared/Pets/NativePetRig.luau) |
| P01–P02, E01–E06 | Build an exact-ID reusable rig, unique uploaded face, body profile, pose binding and working outlet. Test by requesting that exact body in private Play and by resolving the body on the main place after scoped integration. Separate the body proof from delivery of the eventual purchase or pass grant. | An unknown ID passed to Starters.Get falls back to S02. The current follower iterates CombatOrder and its attribute watcher matches S/L/F IDs. Passive sheet rows exist for the eight with empty aura/trail selectors. Test requested ID = actual SpeciesId, art landmarks, five distinct poses and real sockets. Bind the new selectors and route presentation deliberately. Where catalog, eligibility, production move events or ownership are still open, label isolated pose playback and leave production combat/fulfillment checks open. [Lookup behavior](../../../src/shared/Pets/Starters.luau) · [Follower](../../../src/client/controllers/PetController.luau) · [Current shop rows](../../../src/client/ui/PaidEditionGallery.luau) |

The per-ID passive selector strings below are the **previous bindings to inspect**. Preserve their visual location and intent when you replace or rename a piece. For an empty selector, verify whether the rarity and assigned passive treatment actually call for a visible layer. A sheet being present does not establish that an exact-ID moving attachment exists. Neutral envelope dimensions are authored presentation targets in studs along X width, Y height and Z length. A bounding box measured in Play can differ at a folded wing, moving tail or elevated pose. First-build envelopes and joint names are design proposals. Confirm clearances and write down the final values.

### Evidence to attach to each ledger row

| Capture or test | Same conditions to hold | Evidence that settles the question |
| --- | --- | --- |
| Front three-quarter, true side and straight rear, plus rear three-quarter where useful | Same avatar, floor, species pivot, focal length, framing and orientation within each before/after pair. Use a 5–5.5 stud avatar. S28 used 5.46. | Show the major masses, weight-bearing contacts, widest point, and silhouette beyond the old core. Mark one changed contour in each view. A first build uses its labeled shop card as the starting reference. |
| Construction close-up and elevated view where helpful | Same stud scale, uncluttered neutral light. Hide labels, auras and cast dressing. | Show one root-to-tip path, joint overlap, distinct underside, counted extremities and the exposed stud scale. Show the brow, pupil and muzzle at different depths, plus a close view of a studded panel and its rim. |
| Normal follower and lookalike | Same camera scale for both animals beside the avatar. Enter shadow, cross the camera, reverse and stop with the normal follower camera. | Identify both species by their outline with names and effects hidden. Compare the animal and face to the actual card, including folded and rear views. |
| Movement and cast | Record native idle, travel, both signed turns, rest/recovery and all authored actions. Use a normal-speed field section and a fixed-camera examination of the representative release. Keep the accepted action ID and event log with the capture. | Note which landmarks moved, their direction, whether feet skate or fold into the trunk, and where the outlet lies at release. Demonstrate each cast’s individual load, stroke and recovery. Record observed hit, miss or wall outcomes and cleanup. |
| Pen, equipped team and presentation | Repeat the same population, camera, lighting, graphics quality, warm-up and sample window before and after. Include a densely occupied ten-slot pen and five equipped pets where available. Inspect the collection/starter or shop card and active follower. | Report visible art parts, total posed parts when available, total visible scene cost, frame-count, median and p95 in ms, hardware/client class and captured drops. Check label and shadow at two distances and beyond UI cutoff, camera framing, fold/turn clearances and effects-hidden read. Investigate a cumulative regression before the next batch. |
| Cloud and owner review | Same change set tested privately. Save the place ID, version, bridge request and scope. | Supply paths to the actual after images and motion plus the specific observed improvement. Record any unverified result and keep that ID open until corrected. Owner art sign-off is distinct from the worker’s Play and cloud checks. |

**Ledger entry to copy.** ID and display name · previous version, old shape or first-build card · geometry removed, replacement pieces and joint ownership · artwork/cell and body color samples · improvement visible in each matched shot · nearest lookalike and differentiator · face asset and loaded/faded result · idle, travel, both turns, recovery and five cast checks · outlet/foot/label/portrait observations · populated scene costs · private evidence · main-place version/request · blockers · owner decision. Save temporary frames and instruments under `D:\Roblox\SuperheroPets\`. Promote selected evidence deliberately and add its link to the evidence README. [Live ledger](pet-rebuild-ledger.md) · [Evidence index](../../evidence/README.md)

**Construction references.** PetReference2 at 01:28 shows how a few offset head planes, muzzle and feet read beside a human avatar. At 01:36, ears, rear outline and a bright tail remain useful in a much darker follow view. The audit’s linked brick-built animals illustrate mechanical solutions, including how to fit sloped courses to an octopus mantle and space eight independent roots. Use the actual animal’s reference photo to settle limb count, stance and proportions. The generated art supplies its character, palette and costume. [Timestamped frames and brick examples](../../evidence/pet-model-audit.html) · [Construction analysis](pet-model-quality-audit.md)

## Species sheets

Each ID below has an individual design. Start with its condition, art and build instructions, then use its action table and test paragraph at the bench. On paid sheets the retail image controls costume, color and the advertised release. If a legacy collection image differs, keep that difference visible in the review. Retail naming and pose proposals do not silently rename enabled gameplay moves or change their clocks.

#### Jump to a species

[S01 Springback](#S01) · [S02 Echowing](#S02) · [S03 Prismhorn](#S03) · [S04 Zipjack](#S04) · [S05 Mistcloak](#S05) · [S06 Fennecho](#S06)

[S07 Switchstep](#S07) · [S08 Rivetclaw](#S08) · [S09 Frostveil](#S09) · [S10 Voltquill](#S10) · [S11 Fogglass](#S11) · [S12 Tideshell](#S12)

[S13 Haildrum](#S13) · [S14 Skyrush](#S14) · [S15 Coilcrest](#S15) · [S16 Verdigris](#S16) · [S17 Breakwater](#S17) · [S18 Glassbolt](#S18)

[S19 Snowlens](#S19) · [S20 Rainlope](#S20) · [S21 Cragfist](#S21) · [S22 Clocktide](#S22) · [S23 Cloudseed](#S23) · [S24 Floeglide](#S24)

[S25 Stormnet](#S25) · [S26 Zephyroo](#S26) · [S27 Hollowbell](#S27) · [S28 Inkwake](#S28) · [S29 Whiteout](#S29) · [S30 Downburst](#S30)

[S31 Blueflash](#S31) · [S32 Faultline](#S32) · [S33 Cairnshell](#S33) · [S34 Beacorn](#S34) · [S35 Snowdial](#S35) · [S36 Sirocco](#S36)

[S37 Atlasback](#S37) · [S38 Chimecrest](#S38) · [S39 Reedveil](#S39) · [S40 Vanetail](#S40) · [S41 Moontide](#S41) · [S42 Meridart](#S42)

[S43 Eclipsa](#S43) · [S44 Zenith](#S44) · [S45 Starlace](#S45) · [S46 Prismotl](#S46) · [S47 Sunorbit](#S47) · [S48 Cometrail](#S48)

[S49 Highwater](#S49) · [S50 Sevenbell](#S50) · [S51 Crownfang](#S51) · [S52 Orbithorn](#S52) · [S53 Glassrain](#S53) · [S54 Typhoon](#S54)

[S55 Lodestar](#S55) · [S56 Longnight](#S56) · [S57 Sunwheel](#S57) · [S58 Galecrown](#S58) · [L01 Stormray](#L01) · [L02 Squallfin](#L02)

[L03 Stillwind](#L03) · [L04 Ashbell](#L04) · [L05 Duskbell](#L05) · [L06 Belltusk](#L06) · [L07 Reapjack](#L07) · [L08 Dawnchime](#L08)

[L09 Floecrest](#L09) · [L10 Sleetcoat](#L10) · [L11 Icewire](#L11) · [L12 Berguga](#L12) · [L13 Winterglass](#L13) · [L14 Foilroll](#L14)

[L15 Sunstreak](#L15) · [L16 Foilwing](#L16) · [L17 Sunbastion](#L17) · [L18 Goldchirr](#L18) · [F01 Vortexlynx](#F01) · [P01 Quasar Red Panda](#P01)

[P02 Spearwing Gyrfalcon](#P02) · [E01 Hollowhoof](#E01) · [E02 Brickwright Beaver](#E02) · [E03 Fission Newt](#E03) · [E04 Fracture Hound](#E04) · [E05 Nullcrow](#E05)

[E06 Cindermimic](#E06)

<a id="S01"></a>

### S01 · Springback

*Short-tailed Pangolin · Mapped skinned starter · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S01) · [Animal reference · Manis pentadactyla](https://www.inaturalist.org/photos/86534237) · [Illustrated sheet](pet-rebuild-handoff.html#S01)

**Starting condition.** The overlapping orange scutes and open tail coil identify Springback from behind. In profile the snout ends in a square block and all four feet have the same boot shape.

**Target silhouette.** Keep the card's copper pangolin low and long. Its shoulders carry a continuous scute arch, with the rear coil turning above the rump and a tapered snout outside the foreclaws.

**Scale and clearance.** Starter carrier scale 1.70×. Current label height 4.70 studs and shadow footprint 3.10 × 5.30 studs. Measure the entire visible body separately.

**Build the major masses.** Use five belly sections. Widen the second and third ribs, inset the fourth by a quarter and shorten the rear course. Overlap copper scutes down and back in staggered chevrons over an umber skin. Leave a slim cream belly strip below each flank.

**Construct and attach the appendages.** Build the forelimb from elbow, palm and five digits, with three conspicuously longer digging claws. Set the middle claw furthest forward. Make the hind heel longer and its toes blunter. Segment the tail around its open center with a broad base and progressively narrower pin-jointed scales.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://103400346523844`. Keep the original face decal visible across the skull front. Build two cream snout steps below the eyes, slimming the second to half the width of the first. Use the print for mouth, eyes and expression.

**Apply the printed palette.** Give the overlapping back scutes rust orange with darker brown seams. Turn to warm tan on the throat and belly and pale bone on the long claw tips. Keep the silhouette warm through the full coil.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#973A29` · `#EE6B3C` · `#FBD6AB` · `#250E0E` · `#4F2119`.

**Rig and moving release.** Preserve the skinned Springback carrier and FrontL/R, HindL/R and TailBase → TailArc → TailTip bones. Assign overlaps to the upstream hinge on one edge and downstream hinge on the other. Keep CastOrigin on the terminal cap.

Current world passive targets to verify after the rebuild. Aura `TailTip/Spring cap@top`. Trail `TailTip/Spring cap@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift weight from one forepad to the other while the scutes rise slightly over the ribs. Let the tip tighten the coil a fraction after the belly settles. |
| Travel | Walk low on staggered paws. Let the shoulder and hip on opposite sides advance together, and delay the outer tail arc behind the pelvis. |
| Turn in both directions | Plant the inside hind foot and turn the shoulder first. The tip should lag toward the outside long enough for the open coil to appear against the flank. |
| Rest and recovery | Rest the belly between splayed foreclaws. Lower the chin toward them and let the outer coil cradle the tip clear of the floor. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Spring jab · `SpringJab` · 0.09 s | 150° fan · 20-stud radius. Overlapping tail scales snap into a broad forehand. A bright bevel travels across the armored fan. | Load TailBase across the flank. Snap the successive joints through the broad sweeping jab, then let the tip settle one beat behind the base. |
| E | Pressure wave · `PressureWave` · 0.42 s | Lane · 24 × 52 studs. A plated roller crosses the lane once. Its hot edges turn under load and shed swept-back pressure wakes. | Wind the coil down beside the rear foot. Drive the cap forward as the plated roller releases, then open the belly and rewind the arc. |
| F | Ratchet return · `RatchetReturn` · 0.18 s | Lane · 18 × 44 studs. A slack tether flies out harmlessly. Its hook opens into a toothed crossbar that damages on the return. | Stretch the coil away from its body on the harmless outbound beat. Draw the elbow and tail back as the toothed head returns along the damaging path, finishing at the moving caster. |
| R | Double wind · `DoubleWind` · 0.23 s | Two 14-stud discs · centers 9 studs left/right. Two forepad impacts land on opposite sides, 0.42 seconds apart. Each lifts armor around its own strike. | Drop one shoulder with the first forepad strike, transfer weight through the belly, then strike with the opposite pad on the second beat. Unload both wrists to neutral. |
| Q | Unstrung · `Unstrung` · 0.44 s | Three advancing discs · radii 13 / 17 / 23 studs. Three armored eruptions breach the ground 6, 20 and 37 studs downfield at release, +0.48 and +0.83 seconds. | Crouch beneath the coil. Unwind the three tail segments in the direction of the three ground eruptions, allowing each backward reaction to diminish before the tail settles. |

**Lookalike comparison.** Beside L14 Foilroll, retain a visible hole through Springback's coil, the long probing muzzle and a downward-facing digging palm. Foilroll carries a different banded armor and tail outline. [Compare L14 Foilroll](#L14)

**Play acceptance for this ID.** In rear and side follower shots check a clear opening at least one claw wide. Scrub the return while the owner turns and check that Ratchet meets the moving caster. The new belly must clear all four moving limbs.

<a id="S02"></a>

### S02 · Echowing

*Brown Long-eared Bat · Mapped skinned starter · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S02) · [Animal reference · Plecotus auritus](https://www.inaturalist.org/photos/4050832) · [Illustrated sheet](pet-rebuild-handoff.html#S02)

**Starting condition.** The ears carry the face. From the front the gold wing edges read as narrow arms, with little membrane visible beside the body.

**Target silhouette.** Keep the bat airborne. The open gaps between the tall receiver ears and below the finger-supported scallops make the wingspan read even from behind.

**Scale and clearance.** Starter carrier scale 1.36×. Current label height 3.88 studs and shadow footprint 2.49 × 1.81 studs. Measure the entire visible body separately.

**Build the major masses.** Replace the chest box with a narrow waist, wide scapular yoke and three stepped sternum plates. Use navy fur and a small gold-rimmed waveform badge. Chamfer the crown around the ears and keep the belly clear of the trailing membrane.

**Construct and attach the appendages.** Extend each teal membrane from upper arm through wrist into three unequal finger bays. Lay short plates along each fan and cut a deep notch between its lobes. Use gold at the leading edge, separate thumb hooks, and small suspended hind feet.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://132958728515654`. Keep the custom printed expression and navy facial mask. Shape the ear cups as open stepped shells, building their teal lining away from the decal plane. Include a short muzzle below the print.

**Apply the printed palette.** Keep the body and wing fingers midnight blue. Reserve teal for the membranes and pale cyan for the inner ears. Pick up the narrow warm gold leading edge and cream fangs without making the entire wing yellow.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#014454` · `#040E1E` · `#0B6679` · `#233155` · `#737D7A`.

**Rig and moving release.** Retain EchowingRig, original Body/Head, EarL/R, WingL/R and WristL/R. Attach proximal web to the wing and distal bays to the wrist. Preserve the shared ear release socket and wing edge sockets on their posed carriers.

Current world passive targets to verify after the rebuild. Aura `Ear*/Receiver fold@top`. Trail `Wrist*/Wingtip@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hover with a deep inner-wing stroke and a later wrist fold. Let the two ears sample different headings while the chest hangs between the wing roots. |
| Travel | Lean the sternum forward. Shorten the upstroke, flatten the distal fans on the downstroke and trail the feet behind the hips. |
| Turn in both directions | Bank with the outside wing extended, inside wrist closed and ears turning toward the target. Reverse the asymmetry on the corresponding right turn. |
| Rest and recovery | Keep a low-energy hover over the recovery position. Fold wrists near the chest, reduce stroke amplitude and droop one ear before lifting it slowly. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Echo sweep · `EchoSweep` · 0.10 s | 120° fan · 18-stud radius. The active wrist or ear edge draws a hooked pressure crescent across the full fan. | Cock the ears and one wrist across the chest. Sweep through the crescent release and let the thumb lead the damped return. |
| E | Resonant burst · `ResonantBurst` · 0.60 s | Disc · 15-stud radius. Crossed charge loops compress a note. The launched core opens three banked crests around its landing point. | Compress both receivers toward the center while the wings counterbalance. Pitch the head and open the wrists through the launched note, settling after the banked crests separate. |
| F | Needle note · `NeedleNote` · 0.10 s | Lane · 16 × 32 studs. A thin aiming filament leads a much wider sonic sheet through the entire lane. | Hold a narrow hover, align the two receiver openings down the lane and jab the crown forward as the filament becomes a sheet. Relax the tips last. |
| R | Echo fan · `EchoFan` · 0.30 s | Forward semicircle · 18-stud radius. Two high arcs cross above one damaging forward semicircle. | Twist opposite wings up at unequal heights. Cross their wrist directions through the fan release and reopen the lower lobe after the upper one. |
| Q | Overdrive chorus · `OverdriveChorus` · 0.52 s | Disc · 19-stud radius. Three airborne voices converge on one aimed point and release one broad open-rim burst. | Rise on a deep downstroke. Cant the ears through the three converging voices, then open a wide symmetric wing silhouette at the shared burst and sink back to hover. |

**Lookalike comparison.** Compared with L05 Duskbell, Echowing should show an unmistakable ear V and three cut-ins along each short wing. Duskbell's longer flying-fox muzzle and broad apron should read differently. [Compare L05 Duskbell](#L05)

**Play acceptance for this ID.** At mid-wingbeat, capture front and rear views at follower distance. Require clear separation between three distal bays per wing. Measure the visible launch at the posed ear bridge for independent E.

<a id="S03"></a>

### S03 · Prismhorn

*Bighorn Sheep · Mapped skinned starter · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S03) · [Animal reference · Ovis canadensis](https://www.inaturalist.org/photos/5005575) · [Illustrated sheet](pet-rebuild-handoff.html#S03)

**Starting condition.** The split horns and height sell the ram. The broad purple flank has a straight roof and a vertical rump. Purple also conflicts with the owner’s blue Prismhorn direction.

**Target silhouette.** Tower above the avatar on four cloven hooves. Carry the heaviest fleece on a high shoulder and chest, taper the barrel ahead of the hind legs, and leave open space inside both gilded horn curves. The cream ruff and gold forked horns must read against the violet fleece from the front and rear.

**Scale and clearance.** Starter carrier scale 2.85×. Current label height 9.85 studs and shadow footprint 4.96 × 6.23 studs. Measure the entire visible body separately.

**Build the major masses.** Build a tall barrel on four weight-bearing legs. Across six short fleece courses rise to the withers, narrow at the last rib, widen briefly at the hip and step down the rump. Stagger warm cream throat curls below the indigo jaw.

**Construct and attach the appendages.** Give front legs a straight load line and hind legs an angled hock and short pastern. Separate each cloven toe by a real slot. Wind both horns from thick brass roots around the ear spaces, then narrow their separate pale-faced forks.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://73967335709469`. Retain the ram's original face painting and all its eye and mouth detail. Taper the physical muzzle below it and surround the temples with wool and horn seats. Leave both ear outlines outside the horns.

**Apply the printed palette.** The pictured fleece is deep violet, with cream chest, cheek and flank locks and warm gold horns. Earlier explicit owner direction calls for blue Prismhorn. Use the supplied print as the color target for this handoff. A blue variant needs a matching approved print before the assets can be judged as a pair.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#71307A` · `#FEE7C2` · `#D19835` · `#402040` · `#B6BFBA`.

[Earlier owner direction on Prismhorn](../../14-superhero-pets.md)

**Rig and moving release.** Keep PrismhornRig, its original scaled carrier and Body/Head/FrontL/R/HindL/R bones. Parent both horn branches to Head, preserving the projecting CastOrigin between the peaks. Keep the original portrait and label offsets under review if the crown height changes.

Current world passive targets to verify after the rebuild. Aura `Head/Split horn prong@pair`. Trail `Head/Split horn prong@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift weight onto one split hoof. Lift the sternum in a slow breath and let a small neck roll move both forks as one horned skull. |
| Travel | Walk with deliberate diagonal steps. Let the front hooves meet the floor before the shoulders commit. Compress the rear hock and extend it as the body passes. |
| Turn in both directions | Plant the near front hoof and sweep both horns around it. Let the hind quarters follow and keep the inner fork away from the near shoulder. |
| Rest and recovery | Fold knees into a sternal rest. Tilt both forks outward from the ground and settle the lower ruff between forelegs. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Prism ram · `PrismRam` · 0.12 s | 120° fan · 18-stud radius. Both horn forks project a faceted wedge that sweeps outward as the ram takes one step. | Load the front hooves, dip both horn forks, then step through their forward wedge. Lift the head after the front hoof lands. |
| E | Split barrier · `SplitBarrier` · 0.40 s | Disc · 17-stud radius. A planted pane divides at the horns and its two leaves press across the whole field. | Brace with front hooves apart. Push the brow into the pane and separate its leaves by a short head sweep, then shift weight back. |
| F | Facet hinge · `FacetHinge` · 1.2 s | Lane · 16 × 32 studs. A long translucent panel pivots from horizontal to vertical, sweeping the lane as it rises. | Hold a low horizontal horn line. Extend the neck through the panel's rising hinge and bring the fork back down after it passes upright. |
| R | Bevel lock · `BevelLock` · 0.38 s | Disc · 16-stud radius. Four pane edges tilt inward and press through the marked floor together. | Square the hips, draw the head inward, then push both forks down together as the four beveled edges close. Unlock the knees after contact. |
| Q | Vault of facets · `VaultOfFacets` · 0.68 s | Disc · 21-stud radius. A low prism vault assembles around the area, then flattens into one bright damaging plane. | Lower the fleece between widely planted legs. Lift the projecting horns to seat the vault and flatten the neck line through its collapse before rising to neutral. |

**Lookalike comparison.** Compare with S35 Snowdial. Prismhorn towers over the human and has two sharp forked exits from its horns. Snowdial's ibex carries long backward-sweeping growth rings. [Compare S35 Snowdial](#S35)

**Play acceptance for this ID.** Frame the crown and a human avatar together. Check daylight at both horn forks, each hoof cleft and at the inset loin. During the lowest vault pose both horn tips must clear the shoulder and ground.

<a id="S04"></a>

### S04 · Zipjack

*Black-tailed Jackrabbit · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S04) · [Animal reference · Lepus californicus](https://www.inaturalist.org/photos/15013277) · [Illustrated sheet](pet-rebuild-handoff.html#S04)

**Starting condition.** The crouch, large haunch and long rear foot already distinguish the jackrabbit. Its two ears end as straight cut bars.

**Target silhouette.** The print shows a sand-and-cream jackrabbit with dark ear tips and powerful folded haunches. A narrow chest sits ahead of the broadest thigh. One ear points higher than its partner.

**Scale and clearance.** Supplied native rig at 1×. Current label height 7.05 studs and shadow footprint 2.95 × 3.73 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Lay a sloping saddle between the shoulder and paired haunch bridges. Use four short rib sections, deepest at the sternum, and a separate high croup. Step the little tail flag into a pointed pale underside.

**Construct and attach the appendages.** Shape each ear from narrow root to broad paddle to dark pointed tip. Build the thigh as three overlapping lobes, then a thin angled hock above a long slate heel guard. Use small grouped front toes and splayed rear toes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://139935545384412`. Leave the complete jackrabbit painting on a shallow cream face carrier. Build two small cheek volumes beside it and a narrow snout beneath. Keep inner ear pink and slate-mint heel details subordinate to sand fur.

**Apply the printed palette.** Carry tawny sand across the hare’s back and haunch, cream under its jaw and belly, dark brown on the ear rims and warm pink inside them. Keep the extended rear foot in the coat family.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#DFA97F` · `#FADABF` · `#936A53` · `#604B44` · `#C28D69`.

**Rig and moving release.** Retain EarL/R, HaunchL/R, HockL/R, ForefootL/R, Hips and Tail native groups. The outer right heel guard must move with HockR and carry its existing CastOrigin.

Current world passive targets to verify after the rebuild. Aura `Hock*/Long slate heel guard@out`. Trail `Hock*/Rear sole@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Alternate listening ears while the chest rests on close forepaws. Give the near hock a small weight shift that leaves the heel down. |
| Travel | Extend the paired rear hocks in a bounding kick, stretch the saddle, then recover hips under the ribs after the forefeet receive the landing. |
| Turn in both directions | Steer from the planted outside heel and kick the inner heel toward the new line. The two ears trail the head turn independently. |
| Rest and recovery | Tuck the rear feet forward alongside the belly, lower the cheek to the front paws and retain an offset between the ear tips. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Wind kick · `WindKick` · 0.12 s | 120° fan · 18-stud radius. The outside heel banks speed through a sweeping kick, drawing a mint wake across the fan. | Pull the right hock under the saddle, then sweep the outer heel ahead of the chest. Set it back beneath the haunch as the wake clears. |
| E | Slipstream dash · `SlipstreamDash` · 0.24 s | Lane · 18 × 36 studs. The hare races the full lane. Its trailing air catches up from the start and hits the lane a second beat later. | Drop the sternum and throw the rear toes into a long extension. Let the trailing heel recover on the following air beat. |
| F | Turnstile · `Turnstile` · 0.23 s | Disc · 14-stud radius. A planted heel becomes a pivot. A complete circle of disturbed air sweeps outward. | Plant one heel and rotate hips, shoulders and ears around that point. Unwind the free rear leg as the circular disturbance expands. |
| R | Overtake · `Overtake` · 0.32 s | Lane · 20 × 40 studs. Two opposite wakes race in from either end and damage their whole swept paths. | Sweep one heel out and transfer to the other as the opposite wake approaches. Finish crossed slightly at the ears and untwist the saddle. |
| Q | Last lap · `LastLap` · 0.37 s | Disc · 20-stud radius. A sprint around the boundary banks momentum until a single release crosses the interior. | Run low around the boundary, bank shoulder and ears into the curve, then extend both rear legs on the final cross-field release and land on the forefeet. |

**Lookalike comparison.** Compared with S26 Zephyroo, Zipjack's crouch rests on all four limbs. It needs slab-like posterior haunches and full paddle ears beside Zephyroo's long balancing tail and bipedal feet. [Compare S26 Zephyroo](#S26)

**Play acceptance for this ID.** From the rear, require two dark tips at different heights and one heel clearly visible beyond each folded thigh. In the kick, inspect the right heel socket and the gap to the tucked forefeet.

<a id="S05"></a>

### S05 · Mistcloak

*Striped Skunk · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S05) · [Animal reference · Mephitis mephitis](https://www.inaturalist.org/photos/233452676) · [Illustrated sheet](pet-rebuild-handoff.html#S05)

**Starting condition.** The stripe identifies the skunk from behind. The lifted tail divides into two narrow prongs over a rectangular back.

**Target silhouette.** Build a long low charcoal skunk with a pale forked dorsal stripe running into a single full plume. The back tapers below its upright tail, leaving an arch of daylight.

**Scale and clearance.** Supplied native rig at 1×. Current label height 6.15 studs and shadow footprint 3.30 × 5.00 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Widen the ribs behind the front legs, flatten the belly and slope the rump. Build stripe sections into the upper fur as continuous stepped strips. Narrow the skull through the cheek and nose.

**Construct and attach the appendages.** Build the plume around three stout lower courses, flare four offset courses above them, then split only the terminal lobes. Put white on their outside arcs and a small muted jade highlight at each end. Give paws short curved digging toes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://120905949558994`. Keep the existing crooked smile, eyes and stripe bridge in the face texture. Back it with shallow forehead and cheeks, with the dark nasal tip below the printed eyes.

**Apply the printed palette.** Build a charcoal-plum coat with a broad ivory stripe crossing the brow, arched spine and full tail. At follower distance the stripe should remain continuous through the bend.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#FDF0E2` · `#483844` · `#1F131B` · `#A2A994` · `#31232E`.

**Rig and moving release.** Keep Body, Head, ForefootL/R, HindfootL/R, TailBase, TailFanL/R. Keep CastOrigin at the plume's existing center and VaporOutletL/R on their moving terminal fans. Build the root and lobes across those hinges.

Current world passive targets to verify after the rebuild. Aura `TailFan*/Vapor lobe cap@top`. Trail `TailFan*/Jade outlet tips@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Walk the nose through two small sniffing angles while the tail ruffles from root toward lobe. Let only the top lobes drift out of phase. |
| Travel | Use a low waddling walk. The tail leans against the faster shoulder roll and its two tips settle later than the main brush. |
| Turn in both directions | Pivot at the forefeet, present the plume off one shoulder and delay its return until the hindfeet complete the turn. |
| Rest and recovery | Lower the plume along one flank with a gap behind the shoulder. Draw the paws beneath the belly and keep the muzzle and stripe recognizable. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Mist dart · `MistDart` · 0.08 s | Disc · 13-stud radius. A pin of jade vapor expands into a low scalloped gas bloom at its endpoint. | Gather the plume behind the head and flick the center outlet over one shoulder. Reopen the fan as the dart departs. |
| E | Vapor cloak · `VaporCloak` · 0.35 s | Lane · 18 × 36 studs. The two tail fans peel a dense moving blanket over the lane. Its leading folds pulse across everyone they reach. | Fold both lobes together, peel them apart into the blanket's width, and carry the tail root through its first pulse. Set the tips back over the rump. |
| F | Condensation trap · `CondensationTrap` · 0.20 s | Disc · 15-stud radius. The mist settles, beads up and drops as one dense area shower after a short delay. | Raise both lobes, suspend the brush through the delay, then dip the tips as condensation drops. Return the chin to its sniffing pose. |
| R | Tailwind inversion · `TailwindInversion` · 0.23 s | 120° fan · 20-stud radius. The two tail lobes turn against each other and pull the vapor back across its original fan. | Turn the tail base away, counterrotate the two lobes through the returning fan and release the tension from tip to shoulder. |
| Q | Closed weather · `ClosedWeather` · 0.47 s | Disc · 21-stud radius. A dome of vapor encloses the field, then condenses from top to floor in three broad pulses. | Lift the plume upright to dome height, then compress it in three descending bobs with the field pulses. Recover from the rear feet forward. |

**Lookalike comparison.** Beside S09 Frostveil, Mistcloak has a white split stripe continuing into a high double-lobed plume. Frostveil carries one tapering brush low behind its hips. [Compare S09 Frostveil](#S09)

**Play acceptance for this ID.** Check that the lower half of the tail has a continuous envelope in profile and rear view. During inversion, confirm both terminal outlets remain on distinct lobes and clear the ears.

<a id="S06"></a>

### S06 · Fennecho

*Fennec Fox · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S06) · [Animal reference · Vulpes zerda](https://www.inaturalist.org/photos/38258258) · [Illustrated sheet](pet-rebuild-handoff.html#S06)

**Starting condition.** The tall forked ears are distinctive, but the openings extend so far down that they read as two tuning forks. The fox has a flat-sided chest.

**Target silhouette.** Build the card's warm fawn fennec with cocoa feet, a narrow fox jaw and outsized ears that widen above the skull. Preserve the blue-gray interiors and ochre-copper rims.

**Scale and clearance.** Supplied native rig at 1×. Current label height 6.90 studs and shadow footprint 3.20 × 4.65 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Start at a narrow chest, widen the mid-ribcage, tuck the waist and swell the rear thighs. Raise the neck above the shoulder and taper the long body into a plume with a pale tip.

**Construct and attach the appendages.** Cup each ear with a broad recessed lower panel, flared walls and a small open tuning notch only near the top. Step four overlapping plates into each curved rim. Build digitigrade knees, hocks, compact forepaws and a tapered brush.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://92882501240456`. Use only the original alert face print for expression. Step the physical cheek down toward a narrow nose below the mask. Keep the rim of each ear outside the painted cheek.

**Apply the printed palette.** Use orange sand on the back, pale cream over the cheeks and throat, warm dark ear rims with cool blue-grey interiors, and a dark nose. Preserve the light face against the large ears.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#FBDEBE` · `#F5B87B` · `#C76738` · `#D1885A` · `#2B1717`.

**Rig and moving release.** Keep TuningEarL/R, Head, Neck, ForelegL/R, HindlegL/R and TailBase/TailBrush. Preserve TuningTipL/R on the terminal guides and central CastOrigin on Head.

Current world passive targets to verify after the rebuild. Aura `TuningEar*/Copper hinge pin@out`. Trail `TuningEar*/Tall copper tine tip@top`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Listen first with one ear and then its partner. Keep the head still until the second ear has settled. Let the brush tip make a small delayed flick. |
| Travel | Use a light trot on diagonal pairs with a small vertical hop. Draw the brush outward on acceleration and keep the tall ears level. |
| Turn in both directions | Aim the nearer ear toward the target before the head turns. Bank the shoulder and sweep the brush opposite the curve for balance. |
| Rest and recovery | Fold the body around its front paws and lower one ear slightly along the brush. Keep the notch in the other ear visible above the skull. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Fork flick · `ForkFlick` · 0.10 s | 120° fan · 18-stud radius. The ear tips emit slightly displaced fronts. Their meeting line sweeps the whole fan. | Angle one ear outward and flick both rims toward alignment. Hold the tips in phase for the crossing fronts, then let them settle separately. |
| E | Tremolo burst · `TremoloBurst` · 0.31 s | Disc · 16-stud radius. The braces vibrate at different rates and three audible beats pass through everyone in the field. | Load both braces inward, oscillate them at visibly different amplitudes through the three beats, then damp the near ear first. |
| F | Silent interval · `SilentInterval` · 0.23 s | Disc · 14-stud radius. The ears cancel one another, leaving a visible quiet circle that collapses across its occupants after a pause. | Bring both cups parallel and hold a moment of near-stillness. Close the upper notches toward one another as the quiet field collapses, then re-open. |
| R | Countertone · `Countertone` · 0.30 s | Lane · 18 × 36 studs. A return wave meets the outgoing note and walks an interference band down the lane. | Send the nearer ear forward, bring the farther ear back through the returning wave and rotate the head through their phase crossing. Settle with both blades upright. |
| Q | Standing choir · `StandingChoir` · 0.40 s | Disc · 20-stud radius. Two stationary wave systems drift out of phase. Bright antinodes cross the entire circle twice. | Lift both ears wide, hold their roots steady and rock their distal rims twice in contrary directions. Resolve with a centered head and a delayed brush-tip flick. |

**Lookalike comparison.** Beside S09 Frostveil, Fennecho's ear blades should be wider than the head together, with two clear upper notches. Frostveil should read through winter ruff and low heavy tail. [Compare S09 Frostveil](#S09)

**Play acceptance for this ID.** Check the contours with both ears fully forward and 25 degrees apart. Verify printed expression, recessed interiors and paired emitter tips at resting and peak vibrato.

<a id="S07"></a>

### S07 · Switchstep

*Tokay Gecko · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S07) · [Animal reference · Gekko gecko](https://www.inaturalist.org/photos/356069249) · [Illustrated sheet](pet-rebuild-handoff.html#S07)

**Starting condition.** The splayed toe pads and long segmented tail already read as a gecko. The head is a deep rectangular slab when viewed from the side.

**Target silhouette.** The illustrated gecko holds its head low between broad cheeks. Four splayed feet and a long, banded, curving tail give it a much wider and longer footprint than its waist.

**Scale and clearance.** Supplied native rig at 1×. Current label height 3.13 studs and shadow footprint 5.28 × 6.45 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Use a low, broad rib cage on five short stations. Reduce the last rib and neck widths. Layer olive, ochre-yellow and dark mottled back patches following the actual print, with a pale jaw underside and bright turquoise pads.

**Construct and attach the appendages.** Give each limb an outward upper segment and a returning forearm. Fan five individually tapered digits from the palm and give each toe a disk at its endpoint. Run the thick banded tail through its six original bends, thinning every pair of segments.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://76933027887959`. Keep the gold slit eyes and their markings inside the existing painted face. Lower the chin, taper the nose and widen the cheek directly behind each eye using a separate shallow plate.

**Apply the printed palette.** Use olive and yellow across the patterned back, dark earth between the bands, and turquoise-green on the toe pads. Continue the yellow and dark bands down the tapering tail.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#654E13` · `#FDB300` · `#FDE7BB` · `#877240` · `#BBBDA0`.

**Rig and moving release.** Retain ForelimbL/R, ForepadL/R, HindlimbL/R, HindpadL/R and Tail1 through Tail6. Keep CastOrigin on ForepadR and TransferPadL on the opposite pad. Rotate digits with their owning palms.

Current world passive targets to verify after the rebuild. Aura `ForepadL/Teal transfer print@top,HindpadR/Teal transfer print@top`. Trail `Forepad*/Chalk-edged climbing pad@out,Hindpad*/Chalk-edged climbing pad@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Press and release individual toe banks in sequence. Counterweight the small head tilt with the last two tail joints. |
| Travel | Creep close to the floor, planting diagonal feet with the outside toes touching last. Propagate a shallow lateral wave down the body to the tail tip. |
| Turn in both directions | Keep two pads planted under the inside flank. Reach the far forepad across the new heading and sweep the tail around the outside. |
| Rest and recovery | Flatten belly and chin over the forelegs, relaxing the wrists so all pads still show. Hold the tail in a shallow S. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Pad sweep · `PadSweep` · 0.09 s | 120° fan · 18-stud radius. The lifted palm prints a fan of short-lived spatial folds that shut outward in sequence. | Peel the outer toes up from the leading pad. Sweep the exposed palm across the fan as the folds close, then press toes down from center outward. |
| E | Switchback spool · `SwitchbackSpool` · 0.30 s | Lane · 18 × 36 studs. Two offset lanes are stitched into one broad zigzag route. the gecko blinks between ends as the seams close. | Wind the banded tail toward one shoulder. Point the leading palm to one end of the zigzag, transfer weight to the opposite palm at the second end and flatten the body. |
| F | Swap print · `SwapPrint` · 0.21 s | Disc · 14-stud radius. Two pad-shaped rifts exchange positions inside the marked disc and the entire disc ripples. | Expose the two palms at different heights. Exchange the apparent lead hand on the field swap and settle with the torso centered between the pads. |
| R | Upside step · `UpsideStep` · 0.24 s | Disc · 16-stud radius. A ceiling-side fold briefly appears over the field, then transfers a broad impact to the ground. | Start in a belly-low crouch, roll one palm up toward the ceiling fold, then drive it downward through the transfer. Absorb the closing stroke at the elbows. |
| Q | Four-corner transit · `FourCornerTransit` · 0.38 s | Disc · 21-stud radius. Four splayed pad anchors outline a transit field. A single closing seam traverses all four corners. | Splay four feet to four corners, raise each pad in succession through the orbit and finish by pressing both front palms flat as the closing seam passes. |

**Lookalike comparison.** Compare to S16 Verdigris. Switchstep should show broad discrete pad discs and a yellow-banded tail, while Verdigris carries separate copper gill fans. [Compare S16 Verdigris](#S16)

**Play acceptance for this ID.** Look down on the high forepad with three toe tips visible separately. During the low crawl no disc should float more than one toe thickness above its intended contact plane.

<a id="S08"></a>

### S08 · Rivetclaw

*European Badger · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S08) · [Animal reference · Meles meles](https://www.inaturalist.org/photos/187833913) · [Illustrated sheet](pet-rebuild-handoff.html#S08)

**Starting condition.** The badger’s mask, heavy shoulders and broad forepaws read well head-on. The dark side behind those shoulders is almost uninterrupted.

**Target silhouette.** The badger's strongest mass sits over its digging forefeet. Build an ivory-striped graphite head projecting past broad pewter shoulder shells, then taper the back down toward a compact rear.

**Scale and clearance.** Supplied native rig at 1×. Current label height 3.82 studs and shadow footprint 4.60 × 5.05 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Stack three shoulder courses above an inset sternum. Run four shortening flank plates in a slope to the rump, with a waist break ahead of stronger hind thighs. Separate warm brass rivets on the armor from the card's pale fur stripes.

**Construct and attach the appendages.** Fit each shoulder shell around a turning limb. Shape a thick wrist tapering into a broad forepad with five stepped claws. Make the inner foreclaws longer than rear toes. Give the short tail a broad root and blunt tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://139297402067596`. Preserve the original mask, markings and expression in the face texture. Build a broad brow roof and low muzzle at its perimeter without covering the eye strips.

**Apply the printed palette.** Give the shoulders iron grey, shadow the lower coat in charcoal, and run broken ivory bands through the face and nape. Keep the digging claws pale and easy to locate against the dark forefeet.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#65565A` · `#FCEDDE` · `#493D41` · `#221B1F` · `#9B8C88`.

**Rig and moving release.** Keep ShoulderShellL/R, ForeplateL/R, HindlegL/R, Tail, Body and Head. CastOrigin stays on ForeplateR. The recoil sockets stay on their corresponding shoulder shells.

Current world passive targets to verify after the rebuild. Aura `ShoulderShell*/Recoil rivet@out`. Trail `Foreplate*/Rivet on impact pad@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock from one planted foreplate to the other. Move the snout slightly above the claws and return each plate to a flush resting position. |
| Travel | Walk with a shoulder-led roll and short digging steps. Retract the rear toes before the opposite heavy foreclaw comes down. |
| Turn in both directions | Settle over the inside foreplate, crank the shoulder shell into the turn, and let the hind feet step the heavy trunk around it. |
| Rest and recovery | Rest the sternum low above crossed front paws, retract the shoulder shells and lower the muzzle between their forward edges. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Rivet jab · `RivetJab` · 0.15 s | 120° fan · 18-stud radius. The foreplate dents, then springs flat and throws stored force across its face. | Draw the right wrist inward, cock its foreplate, then extend the wrist until the plate lies flat at discharge. Recoil against the leading shoulder. |
| E | Pile-driver wave · `PileDriverWave` · 0.38 s | Lane · 18 × 36 studs. Rows of brass rivets depress in sequence and drive a segmented slab through the lane. | Load behind the leading plate, lower the shoulder, then press the paw forward on the traveling slab beat. Allow a smaller staggered kick through the opposite shell. |
| F | Catch and set · `CatchAndSet` · 0.27 s | Disc · 14-stud radius. The plates clamp inward, then a stored impact opens under every enemy in the marked disc. | Bring both foreplates inward to catch the load. Hold the braced gap briefly and thrust the paired plates down as the stored impact opens. |
| R | Reverse peen · `ReversePeen` · 0.24 s | Lane · 16 × 32 studs. A visibly dented strip reforms from its far end and pushes a reverse wave back toward the paw. | Reach beyond the nose with one forepaw and reverse its wrist flexion as the strip reforms toward the pet. Return rearward from the shoulder instead of pulling the head through the paw. |
| Q | Pressure vessel · `PressureVessel` · 0.46 s | Disc · 21-stud radius. Both shoulders unload their stored force in concentric expanding steel-colored fronts. | Compress both shells toward the sternum, widen the braced forefeet and kick the shoulders apart on the expanding fronts. Set weight back between hind legs afterward. |

**Lookalike comparison.** Beside S21 Cragfist, show a longer striped skull and sloping rear with armor concentrated on the shoulders. Cragfist should look compact and heaviest at the wrists. [Compare S21 Cragfist](#S21)

**Play acceptance for this ID.** From the side, require four visible back height changes and front claw projections at least a toe-width longer than the rear. Check both shoulder mounts during the deepest brace.

<a id="S09"></a>

### S09 · Frostveil

*Arctic Fox · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S09) · [Animal reference · Vulpes lagopus](https://www.inaturalist.org/photos/388749029) · [Illustrated sheet](pet-rebuild-handoff.html#S09)

**Starting condition.** The pale brush is recognizable from behind, but it falls in a few abrupt steps. The long straight face and upright ears flatten the fox’s profile.

**Target silhouette.** Build the arctic fox's pointed face, woolly ruff and thick single brush that sweeps low behind the hips. Match the icy gray-blue upper coat and extensive white cheeks, legs and brush tip in the card.

**Scale and clearance.** Supplied native rig at 1×. Current label height 6.65 studs and shadow footprint 3.05 × 6.70 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Form a deep winter chest from staggered fur locks, tuck the last rib inward and widen the hips. Give the back a gentle rise at the withers and a drop toward the tail root. Inset the waist by roughly one quarter of chest width.

**Construct and attach the appendages.** Sculpt slim upper limbs and small snow paws below the fur cuffs. Give the brush three overlapping lobes tied to its flexing joints, widest in the middle with sloped side plates and an irregular ivory tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://107550438858718`. Keep the arctic fox's printed mask and expression fully visible. Taper its physical cheek wedges toward a small short muzzle and put the ears on slightly outward-canted bases.

**Apply the printed palette.** Use icy grey along the back, white below the jaw, at the paws and on the brush tip, and a muted blue-grey on the far side. The aurora belongs behind the fox.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#393A47` · `#9CABC2` · `#6A7181` · `#FBF2E6` · `#C9C5C5`.

**Rig and moving release.** Keep Brush1 → Brush2 → Brush3, EarL/R, ForeL/R, HindL/R and Head. The forward breath socket must remain coupled to Head and emerge just ahead of the muzzle.

Current world passive targets to verify after the rebuild. Aura `Fore*/Dark shank@out`. Trail `Brush3/Brush tier 6@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Raise the nose into a sniff, swivel the near ear and roll the white brush tip across the floor behind the opposite shoulder. |
| Travel | Trot in diagonal pairs with a level head. Allow the brush to swing slowly from its base and reach maximum deflection at the tip after the planted diagonal. |
| Turn in both directions | Hold the near shoulder low and throw the brush toward the outside, revealing its graduated cross-section as the head turns toward the new path. |
| Rest and recovery | Curl the tail beside the muzzle, tuck the paws into the winter ruff and keep the forehead and both ear tips clear. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Frost fang · `FrostFang` · 0.11 s | Disc · 13-stud radius. A cold breath seed drains heat from a whole landing patch. Frost reaches its rim before the white plume fades. | Draw the muzzle toward the ruff, hold the brush to the outside and thrust the nose into the breath seed. Return the chin after the patch frosts. |
| E | Glacier veil · `GlacierVeil` · 0.33 s | Disc · 16-stud radius. A curtain of cold descends through an aimed patch and repeatedly frosts eligible enemies inside. | Lift the head above the chest, send a downward nod through the freezing curtain and sustain low pulses while the tail remains spread. |
| F | Cold sink · `ColdSink` · 0.24 s | Lane · 18 × 36 studs. A strip goes pale as heat streams back toward the muzzle. Each crossed hull takes the lane hit. | Stretch the neck along the aimed strip, then pull the muzzle back with the incoming heat. Bring the shoulders back beneath the head on recovery. |
| R | White breath · `WhiteBreath` · 0.22 s | 120° fan · 20-stud radius. The fox exhales one broad fan, then the visible ice lace fractures across the same footprint. | Turn the head toward one edge of the sector, breathe across it and stiffen the jaw for the shattering beat. Let the brush return to neutral afterward. |
| Q | Heat eclipse · `HeatEclipse` · 0.43 s | Disc · 21-stud radius. A dark thermal center pulls color from the field before a tall crown of ice collapses outward. | Lift the muzzle high, draw the head and chest inward around the thermal center, then flare the ruff and tail as the ice crown collapses outward. |

**Lookalike comparison.** Compare with S06 Fennecho. Frostveil should show modest triangular ears and a heavy pale brush nearly the length of its trunk. Fennecho's ears dominate its silhouette. [Compare S06 Fennecho](#S06)

**Play acceptance for this ID.** Side and rear shots should show a narrow tail root, wide middle and fine tip without gaps at either bend. Verify that the brush does not enter the breath path during a 90-degree turn.

<a id="S10"></a>

### S10 · Voltquill

*North American Porcupine · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S10) · [Animal reference · Erethizon dorsatum](https://www.inaturalist.org/photos/688667600) · [Illustrated sheet](pet-rebuild-handoff.html#S10)

**Starting condition.** The quills make the porcupine easy to find. Side-on they form a comb above a nearly vertical flank and a blunt rear wall.

**Target silhouette.** The porcupine card shows a low espresso body and an armor-like fan of separate pale-banded, yellow-tipped quills. Its quills wrap from the short shoulder spikes over the hips toward the tail.

**Scale and clearance.** Supplied native rig at 1×. Current label height 6.35 studs and shadow footprint 3.81 × 4.86 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Build a pear-shaped body, widest above the rear feet. Inset the lowest belly and shave both upper shoulder corners. Separate the last row of dark body bricks from the outside quill roots.

**Construct and attach the appendages.** Place three staggered quill banks. Make short, wide-rooted shoulder quills, longer swept side blades and the tallest central blades. Step each through a pale band into a narrow yellow tip. Give feet four low digits and short foreclaws.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://82573168353868`. Use the original porcupine's painted expression and dark nose markings. Build short cheek lobes and a tapered bridge below its printed eyes while keeping the ears in front of the fan.

**Apply the printed palette.** Keep the coat warm near-black brown. Stack the quills in bands of plum, cream and yellow-gold, with light tips silhouetted over the dark body.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#5E5163` · `#FEEDC6` · `#613937` · `#372029` · `#24101A`.

**Rig and moving release.** Keep QuillBankL, QuillBankCore and QuillBankR independent. CastOrigin stays on the core and CastOriginL/R on the corresponding outside banks. ForeL/R and HindL/R must still carry the animal beneath the fan.

Current world passive targets to verify after the rebuild. Aura `QuillBank*/Gold bevel tip@top,QuillBankCore/Gold bevel tip@top`. Trail `QuillBank*/Gold bevel tip@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Breathe into the rounded back. Ruffle the shoulder quills first and send a small settling flutter into the two outside banks. |
| Travel | Shuffle on compact feet with side-to-side weight transfer. Leave the center quills comparatively steady and lag the outside tips with each step. |
| Turn in both directions | Move the snout into the turn, draw the nearest quills close to the flank, and spread the outside bank to balance the hips. |
| Rest and recovery | Lower the belly, tuck the snout and fold the outside quills over the feet. Keep gaps between the tips instead of flattening the fan. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Static quill · `StaticQuill` · 0.08 s | Disc · 13-stud radius. Outer quills charge a local field. A bright discharge crosses the entire struck patch. | Raise one outer quill bank, align the core tip into its charged field and let the core flick forward. Keep the other bank bracing the body. |
| E | Arc volley · `ArcVolley` · 0.28 s | Lane · 18 × 36 studs. A staggered row of quill conductors fills the lane with parallel current sheets. | Raise left, center and right banks in sequence down the volley. Let each drop after its own discharge while the body stays planted. |
| F | Induction bed · `InductionBed` · 0.24 s | Disc · 15-stud radius. Alternating outer quills reverse the field and lift bright iron filings through the occupied disc. | Roll one bank outward then the opposite inward, alternating the exposed pale bands. Finish with the core pointed upward through the filings. |
| R | Opposed poles · `OpposedPoles` · 0.32 s | Lane · 20 × 40 studs. Two banks of quills spark from opposite sides of the lane, closing the space between them. | Open the two outside banks to opposite sides of the lane, rotate both toward the center at discharge and draw their roots tight to the hips. |
| Q | Faraday fan · `FaradayFan` · 0.39 s | Disc · 21-stud radius. The fan raises a ribbed cage around the area. Current washes across its interior in two pulses. | Raise a wide fan in three banks, brace all feet, then rock the three banks together through the two field pulses. Let the center stay raised longest. |

**Lookalike comparison.** Compare with S01 Springback. Voltquill should have converging, pointed yellow ends across a high rear fan and no coil. Springback presents overlapping broad plates. [Compare S01 Springback](#S01)

**Play acceptance for this ID.** At rear three-quarter view trace both outer bank tips and the central crest. At maximum recoil check for daylight between banks and confirm all three emission sockets follow their bank.

<a id="S11"></a>

### S11 · Fogglass

*Gray Treefrog · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S11) · [Animal reference · Dryophytes versicolor](https://www.inaturalist.org/photos/40622) · [Illustrated sheet](pet-rebuild-handoff.html#S11)

**Starting condition.** Raised eyes, wide mouth and splayed pads make a strong frog front. From behind, the folded thighs look like two square boxes.

**Target silhouette.** Build a compact treefrog with a very wide low mouth, high orbital bulges, pale cheek sacs and clearly folded jumping thighs. Follow the gray-green mottling and pale underside in the actual print.

**Scale and clearance.** Supplied native rig at 1×. Current label height 4.49 studs and shadow footprint 4.75 × 4.44 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Make the trunk wedge from wide shoulders to narrow pelvis in four short sections. Stack lower belly courses under the center and taper throat layers toward two separate cheek pouches.

**Construct and attach the appendages.** Reverse-fold each thigh beside the pelvis, widen it toward the knee, then return a thinner shin forward to the ankle. Fan the digits at the wrist and ankle, ending each in an independent circular pad.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://138313182958690`. Keep the gray treefrog's eyes, mouth and expression on the original print. Sculpt the rounded orbital roofs and pouch rims outside the printed eyes and mouth. Color the sacs smoky pale green.

**Apply the printed palette.** Use a grey-olive back with irregular pale markings and cream on the low underside. Paint the cheek sacs translucent-looking pale sage in value, with a darker outline at their attachment.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#D7D2B3` · `#BABB98` · `#777368` · `#4F4D44` · `#A0A786`.

**Rig and moving release.** Keep CheekL/R independently posed with their lateral outlets. Preserve the central Head CastOrigin below the mouth, and retain ForeL/R and HindL/R. Let separate pouch plates expand around their own hinges.

Current world passive targets to verify after the rebuild. Aura `Cheek*/Convex lens plate@out`. Trail `Cheek*/Cheek lens rim@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Pulse the throat before the cheek sacs rise. Let the left pouch inflate slightly more than the right, then settle the pads without moving the folded thighs. |
| Travel | Drive a hop by unfolding the thighs, then return the ankle toward the hip before landing on the front pads. Compress the belly after the front contact. |
| Turn in both directions | Press a single outside hind foot, yaw the shoulder toward the target and catch the rotated landing with wider-spaced front pads. |
| Rest and recovery | Tuck both shins under the thighs and lower the pouches until they nearly touch the front knuckles. Leave a narrow mouth gap visible. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Cheek pop · `CheekPop` · 0.13 s | Disc · 13-stud radius. An inflated cheek releases a hollow lens. It magnifies the ground patch, then shatters across it. | Inflate the leading cheek to one side and pop it toward the mark. Contract the sac against its rim as the hollow lens lands. |
| E | Fogbank roll · `FogbankRoll` · 0.34 s | Lane · 18 × 36 studs. Cloud lenses overlap down the lane, briefly producing duplicate silhouettes before each lens pops. | Roll inflation from the near sac to the far sac along the successive lenses. Keep the throat low and rock the elbows as each lens pops. |
| F | False shore · `FalseShore` · 0.22 s | 120° fan · 18-stud radius. The frog projects a false horizon over the fan and peels the optical layer toward the viewer. | Lift the chin and expand both pouches to establish a false horizon. Twist one cheek toward camera to peel it away and reset the neck. |
| R | Double exposure · `DoubleExposure` · 0.23 s | Disc · 16-stud radius. Two images of the target area slide apart and snap back into register for a field hit. | Separate the cheek fronts laterally, suspend their two overlapping images, then snap both sacs inward with the impact. |
| Q | Hall of dew · `HallOfDew` · 0.41 s | Disc · 20-stud radius. Six lens walls rotate around the disc. Their combined image collapses through everyone inside. | Lift the sternum on planted toe pads. Inflate and swivel the two pouches around the field, then release the throat and drop the body as the lens walls collapse. |

**Lookalike comparison.** Beside L04 Ashbell, Fogglass should keep its long spring-loaded thigh/shin fold and wide separated pads. Ashbell reads through a squat toad body and darker ash pouches. [Compare L04 Ashbell](#L04)

**Play acceptance for this ID.** From the rear confirm a V-shaped gap within each folded hind leg. At full pouch inflation require two visible orbital roofs, four foot silhouettes and a clear forward cheek socket.

<a id="S12"></a>

### S12 · Tideshell

*Diamondback Terrapin · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S12) · [Animal reference · Malaclemys terrapin](https://www.inaturalist.org/photos/47064077) · [Illustrated sheet](pet-rebuild-handoff.html#S12)

**Starting condition.** The layered shell and contrasting skirt identify the terrapin. It has a flat upper deck, a square perimeter and a blunt cream head.

**Target silhouette.** Shape a diamondback terrapin with a broad oval shell and a raised central keel. The shoreline card shows dark olive-blue scutes, a pale mottled neck and warm ochre rim. Keep the turtle low to the waterline.

**Scale and clearance.** Supplied native rig at 1×. Current label height 4.22 studs and shadow footprint 5.40 × 6.78 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Build the shell in six fore-aft scute rows with narrower first and last rows. Stagger an inset second tier and a short navy ridge. Give the plastron a separate warm lower edge visible beneath the overhang.

**Construct and attach the appendages.** Give front and rear legs thick angled roots, short forearms and three separate claw tips. Extend the tapered head on two narrow neck sections. Step the short tail out below the rear shell lip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://120690566796900`. Preserve the speckled terrapin face painting. Use a narrow beak at the lower muzzle and small brow ledges outside the painted eye marks. Carry the cheek markings into the neck color break.

**Apply the printed palette.** Build a muted olive/slate dome, dark divisions between shell shields, a warm ochre rim and speckled tan head and limbs. Keep the sea’s saturated cyan off the shell.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#30393E` · `#50656C` · `#3B4B54` · `#9B9C7D` · `#19222F`.

**Rig and moving release.** Keep Body as rigid hull, with independent Neck, Head, Tail, ForeL/R and HindL/R. Center CastOrigin on Body at the front rim. Verify shell movement against the walking foot pivots.

Current world passive targets to verify after the rebuild. Aura `Body/Outer shell scute@pair`. Trail `Body/Keel runner@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Let the neck extend and turn while the shell stays low. Slide one rear foot a small distance and settle the shell onto that diagonal. |
| Travel | Walk with opposing feet and a measured hull roll. Draw the neck forward during the swing and back beneath the lip as the forefoot plants. |
| Turn in both directions | Anchor the inside rear foot, swivel the shell on a shallow bank and reach the outer front foot around its rim. |
| Rest and recovery | Retract the neck until the beak sits just outside the shell. Fold forelegs under the front skirt and let rear claws remain visible from behind. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Keel shove · `KeelShove` · 0.14 s | 120° fan · 18-stud radius. The shell lip parts water into two diverging bow waves across a broad fan. | Rock the shell back, then shove the warm front lip through the water with the forelegs braced. Extend the neck after the two bow waves separate. |
| E | Bowbreaker · `Bowbreaker` · 0.39 s | Disc · 17-stud radius. The keel depresses a circular volume of water. Its raised edge breaks back across the whole disc. | Widen all four feet, press the keel down and let the shell rise against the returning disc edge. Keep the front shoulders outside the hull. |
| F | Bilge surge · `BilgeSurge` · 0.21 s | Lane · 16 × 32 studs. Water drains out of the lane, then refills it in one fast reverse rush. | Retract the neck and pull both front feet back as the lane drains. Reach and thrust the shell forward when the reverse rush arrives. |
| R | Hull roll · `HullRoll` · 0.32 s | Lane · 20 × 40 studs. The turtle banks and a full-width ridge rolls sideways across the lane. | Lift the near shell edge using the near foreleg, roll the hull through the ridge and return weight to the opposite forefoot. |
| Q | Dry dock · `DryDock` · 0.44 s | Disc · 21-stud radius. A temporary hollow exposes the floor before the water floods back from its circumference. | Raise the shell on straightened legs to open the hollow. Draw the feet under the hull and settle it flat as the flood returns. |

**Lookalike comparison.** Compare with S33 Cairnshell. The terrapin's low oval dome, long reaching neck and splayed webbed feet should contrast with the giant tortoise's high shell and columnar legs. [Compare S33 Cairnshell](#S33)

**Play acceptance for this ID.** From above, require a narrower first and final scute row. From floor height, see daylight below the shell lip at all four ankles. During hull roll the central cast socket remains at the front hardware.

<a id="S13"></a>

### S13 · Haildrum

*Pileated Woodpecker · Supplied NextTenPets rig · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S13) · [Animal reference · Dryocopus pileatus](https://www.inaturalist.org/photos/168915535) · [Illustrated sheet](pet-rebuild-handoff.html#S13)

**Starting condition.** The red diagonal crest and upright silhouette identify the woodpecker. Its chest is a flat shield and its toes read as prongs.

**Target silhouette.** The woodpecker print shows a blue-black draped wing mantle, narrow ivory throat, long pointed beak and swept red crest. Give the body a forward-leaning stance over gripping toes.

**Scale and clearance.** Supplied native rig at 1×. Current label height 7.87 studs and shadow footprint 3.20 × 4.11 studs. Measure the whole body and joint extremes in Play before setting final presentation offsets.

**Build the major masses.** Build a narrow pelvis above the legs, widening into a rounded breast. Overlap four progressively shorter pale breast tiles toward the belly. Let two bracing tail feathers angle back behind the toes.

**Construct and attach the appendages.** Build each wing from a shoulder cap, folded elbow, two overlapping primary layers and separated feather tips. Give each foot a zygodactyl grip with two forward and two rearward toes. Taper the bill through three short wedges.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://122402188587539`. Keep printed eye, stripe, beak seam and expression on the species-specific decal. Sculpt the bill below its eye line and step the red crest backward as a separate diagonal outside the face panel.

**Apply the printed palette.** Use dark indigo wings, an ivory throat and face, black neck stripes and a vivid scarlet crest. The red should occupy the crown rather than the wing coverts.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#2E385F` · `#FDF2DF` · `#D51B2B` · `#232944` · `#060404`.

**Rig and moving release.** Keep Head, Crest, FootL/R, WingL/R, Tail and Body. The rigid beak tip carries the forward Head CastOrigin. Keep its peak clear of the feet throughout the peck.

Current world passive targets to verify after the rebuild. Aura `Head/Chisel blade@pair`. Trail `Foot*/Gripping toe@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock on the toes while the tail braces behind the heels. Tilt the head to listen, pause, then flick the crest a little later. |
| Travel | Use short hopping steps, release the rear toes before each lift and let the folded primaries bounce over the rump on landing. |
| Turn in both directions | Grip with the inside foot, release the outside rear toes and swivel the neck before the tail pivots into the new direction. |
| Rest and recovery | Fold the toes under the body against a virtual perch and rest the bill along the upper breast. Keep the red crest outside the wing roof. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Chisel tap · `ChiselTap` · 0.12 s | 120° fan · 18-stud radius. A peck sends ripples along the ground grain in a wide fan. | Pull the neck back over braced toes and peck once into the grain fan. Lift the bill along its original line while the tail absorbs the recoil. |
| E | Hollow roll · `HollowRoll` · 0.30 s | Lane · 18 × 36 studs. Three pecks drive separate traveling ridges through one length of ground, fastest ridge last. | Prime the head at increasing speed for the three pecks. Rebound shallower between strokes and return to the listening tilt after the fastest ridge. |
| F | Sounding bore · `SoundingBore` · 0.19 s | Disc · 14-stud radius. The beak sounds a buried cavity. Its traced rim collapses inward after the return echo. | Point the bill down, tap to sound the cavity, then turn one side of the head toward the returning echo before the collapse. |
| R | Heartwood beat · `HeartwoodBeat` · 0.29 s | Disc · 16-stud radius. Two perpendicular sets of grain lines lift and fall beneath the whole disc. | Twist the torso into the first grain direction and strike. Reorient the head and drive a second perpendicular stroke while the feet remain gripping. |
| Q | Fault drum · `FaultDrum` · 0.52 s | Lane · 22 × 44 studs. Closely spaced pecks release a rolling corrugation that sweeps the entire broad corridor. | Anchor the tail and toes, raise the crest and execute a short train of fast pecks. Finish with one deeper downward stroke as the rolling corridor clears. |

**Lookalike comparison.** Compare with L11 Icewire. Haildrum needs a long narrow chisel, pronounced swept red crest and a visible rearward tail brace. Icewire carries its pale crest and wider perch-beak silhouette. [Compare L11 Icewire](#L11)

**Play acceptance for this ID.** At the low point of a peck, verify the beak ends beyond the furthest breast tile and both foot tips. Capture the rear toe curl and the silhouette of the raised crest at follower distance.

<a id="S14"></a>

### S14 · Skyrush

*European Polecat · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S14) · [Animal reference · Mustela putorius](https://www.inaturalist.org/photos/189056705) · [Illustrated sheet](pet-rebuild-handoff.html#S14)

**Starting condition.** The long polecat has a level back, vertical flanks and a tiny raised tail tile. From behind it is almost interchangeable with Vanetail.

**Target silhouette.** The polecat's ivory mask and chocolate forequarters lead into a long flexible trunk. Build a broad cream saddle, brown legs and a tapered chocolate-to-turquoise tail vane as in the collection illustration.

**Scale and clearance.** Authored neutral envelope 4.1 × 4.2 × 8.8 studs (width × height × length). Current recipe form `weasel` and release family `tail`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Run six shallow rib and loin sections over a thin spine. Widen the shoulder and hind thigh, inset a long waist by one third, and keep the low belly clear between the feet. Undercut the tail base before the widening airfoil.

**Construct and attach the appendages.** Give short limbs angular elbows, muscular thighs, thin hocks and wide flat paws. Section the tail through three changes of direction, ending in a flared turquoise vane with a thin stepped trailing edge.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://103295903413858`. Retain the complete masked expression as its decal. Narrow the snout below the eyes, round the small ears and sculpt cream cheek fur back into the darker nape.

**Apply the printed palette.** Use warm brown over the back, a dark mask and feet and cream across the face and chest. Reserve turquoise for the outer trailing tail vane.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#201519` · `#4C3338` · `#B0826F` · `#F6CDB3` · `#FCEAD9`.

**Rig and moving release.** Keep the native Body, Head, Tail, Emitter and CastOrigin names. Add fore/mid spine and tail-arc/vane child joints around the visible bends. Reparent the existing emitter beneath the operating vane at the very tip and match the fallback point.

Current world passive targets to verify after the rebuild. Aura `Tail/Raised Tail Vane@pair`. Trail `Tail/Raised Tail Vane@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Arch the ribcage on an inhale and let the long spine ease straight. Make the turquoise edge twist in a small figure eight behind the hind paws. |
| Travel | Bound with a traveling bend from shoulders to hips. The rear feet gather beneath the ribs before the spine stretches. Let the vane unroll last. |
| Turn in both directions | Advance the shoulder into a turn while the pelvis follows on a delayed arc. Keep the near edge of the vane outside the ear on the catch-up stroke. |
| Rest and recovery | Lie long with the hips offset, one forepaw under the chin and the flexible tail curved beside the belly. Keep the turquoise blade outside the silhouette. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Vane cut · `S14VaneCut` · 0.1 s | 120° fan · 18-stud radius. The blade tail stretches beyond its normal reach, bends into a bow, then sweeps the fan on recoil. | Bow the tail and spine in the same direction, recoil the blade past the shoulder to cut the fan, then let the hips unwind. |
| E | Silver slipstream · `S14SilverSlipstream` · 0.32 s | Lane · 18 × 36 studs. A stretched ribbon of air bows down the lane and snaps back through it. | Stretch the torso down the lane, unroll the vane from its base and draw the tail back on the returning slipstream. The forepaws brace during recovery. |
| F | Sling loop · `S14SlingLoop` · 0.26 s | Disc · 14-stud radius. The vane lassos the perimeter in air, then releases the tension through the enclosed disc. | Curl the vane into a lasso beside the hip and lead the perimeter with its tip. Tighten the loop at discharge and let the torso straighten slowly. |
| R | Elastic turn · `S14ElasticTurn` · 0.34 s | 120° fan · 20-stud radius. The ferret arches its spine and whips a long airfoil through two adjacent sectors. | Arch the waist toward the first sector and reverse it through the second. The tail follows the hip turn with an elastic delay before dropping low. |
| Q | Snap sail · `S14SnapSail` · 0.49 s | Lane · 22 × 44 studs. An inflated sail of air stalls over the lane, then turns edge-on and sweeps its entire width. | Expand the vane broadside over a planted rear paw, hold it through the stall and roll it edge-on into the final sweep. Rest the tip behind the hips. |

**Lookalike comparison.** Compare with S40 Vanetail. Skyrush should expose a soft elongated waist and broad tail blade, while Vanetail carries the heavier green-edged shoulder equipment. [Compare S40 Vanetail](#S40)

**Play acceptance for this ID.** In lateral view show clear shoulder, narrow lumbar gap and haunch before the tail. At maximum vane snap require at least one plate of clearance between the blade and near ear and no hole at either spine hinge.

<a id="S15"></a>

### S15 · Coilcrest

*Sulphur-crested Cockatoo · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S15) · [Animal reference · Cacatua galerita](https://www.inaturalist.org/photos/508608907) · [Illustrated sheet](pet-rebuild-handoff.html#S15)

**Starting condition.** The loop crest identifies Coilcrest. A square head and chest panel hide the cockatoo’s cheek, hooked bill and shoulder.

**Target silhouette.** Build a light cream cockatoo standing over two grasping feet. Its swept orange-copper crest and suspended lemon bead dominate the skull. Folded cream primaries should overlap in a narrow descending fan.

**Scale and clearance.** Authored neutral envelope 5.5 × 7.1 × 5.8 studs (width × height × length). Current recipe form `bird` and release family `crest`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Give the breast three rounded tiers and taper the belly into the pelvis and tail. Step feather edges down the throat in pale lemon shadows, leaving the wings broadly white as in the print.

**Construct and attach the appendages.** Build the crest as a curling series of orange blade-like feathers with one visible hole around its bead. Put a clear joint at the root of each arc. Make the tail a long fan, detail the elbow, and give each foot two forward and two rearward gripping toes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://89162056378818`. Keep the cockatoo's eye and expression on its painted face. Set a dark hooked upper bill below it, with an independent short lower bill. Leave the bead and facial print unobscured from front three-quarter.

**Apply the printed palette.** Layer ivory and pale straw feathers over dark feet. Give the rolled crest copper-orange faces and darker brown separations, with a small bright eye accent on the texture.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#FCEED7` · `#241919` · `#C3602D` · `#AA9884` · `#42312D`.

**Rig and moving release.** Retain Head, Crest, Body, WingL/R, LegL/R and tail group. Add tip joints beneath Crest and parent Emitter to the bead-bearing terminal segment so both its socket and moving bead share exactly one transform.

Current world passive targets to verify after the rebuild. Aura `Crest/Open Crest Wire@top`. Trail `Crest/Open Crest Wire@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift weight onto one foot and lift three crest feathers successively. Let the bead swing a little within the opening before the crest recloses. |
| Travel | Step with a slight bob of the head opposite each grasping foot. The folded wing tips stay overlapped while the crest trails the body vertically. |
| Turn in both directions | Grip with the inside toes, turn the beak first and let the copper arc sweep behind it. Unfold the far elbow just enough to balance the pivot. |
| Rest and recovery | Lower the crest and wrap the toes beneath the belly, with the tip of the dark bill resting beside the upper breast. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Crest spark · `S15CrestSpark` · 0.09 s | 120° fan · 18-stud radius. A crest click becomes a broad wedge of lemon light projected from the bead. | Bring the leading feather near the bead, click the crest tip outward through the light wedge and recoil the top feather after the flash. |
| E | Coil discharge · `S15CoilDischarge` · 0.34 s | Lane · 18 × 36 studs. Successive crest turns convert a rising note into moving bands of light across the lane. | Load the coil in from its base, open successive crest turns along the rising note and let each stop briefly as a moving light band separates. |
| F | Pitch prism · `S15PitchPrism` · 0.21 s | Disc · 14-stud radius. A rising trill splits into colored planes that fill a disc one pitch at a time. | Tilt the head up through the trill. Increase the tip opening incrementally for each higher plane and lower it gradually through recovery. |
| R | Daybreak chord · `S15DaybreakChord` · 0.33 s | 120° fan · 20-stud radius. Three crest notes merge into one broad fan of white light with separated color edges. | Spread three crest feathers to different angles, draw them together on the chord and send the bead forward into the single fan. Settle the lowest feather first. |
| Q | Aftertone · `S15Aftertone` · 0.49 s | Disc · 21-stud radius. The bead falls silent as stored light blooms across the field in three delayed exposures. | Stand tall and hold the bead still. Release stored exposures through three small delayed crest-tip pulses while the rest of the bird gradually relaxes. |

**Lookalike comparison.** Beside Haildrum S13, distinguish Coilcrest by its large orange spiral, compact hooked beak and cream coat. Haildrum has a long axial chisel and straight red swept crest. [Compare S13 Haildrum](#S13)

**Play acceptance for this ID.** At collection size require a visible bead with a clear interior margin around at least half its silhouette. At full actuation the emitter must stay on the terminal part without popping across an open gap.

<a id="S16"></a>

### S16 · Verdigris

*Great crested newt · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S16) · [Animal reference · Triturus cristatus](https://www.inaturalist.org/photos/604580707) · [Illustrated sheet](pet-rebuild-handoff.html#S16)

**Starting condition.** The dorsal accents sit on a box. The newt’s tail terminates close to the rump and the central flank spans almost the full animal uninterrupted.

**Target silhouette.** The collection card shows a dark green crested newt with a jagged back, mottled yellow flanks, cream throat and orange-copper gills. Keep the head low and wide ahead of an undulating, deep-sided tail.

**Scale and clearance.** Authored neutral envelope 4.8 × 4.0 × 8.3 studs (width × height × length). Current recipe form `newt` and release family `gills`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build five low rib sections, with its widest forward ribs preceding a narrow shoulder-gill gap. Stagger dark dorsal plates into a jagged crest descending onto the first two tail sections. Add yellow mottling as flush colored plates along the flanks.

**Construct and attach the appendages.** Splay short limbs sideways with clear elbow and wrist bends. Splay the front digits in small grouped plates and the rear digits around a broader foot. Shape each copper gill fan from a thick neck root into separate blades.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://134772212014324`. Preserve the original slit-eyed print and throat markings. Shape cheek lobes behind the printed eyes and a shallow lower jaw under the texture without raising the muzzle above the ridge of the skull.

**Apply the printed palette.** Use forest green across the newt, dark ridges and a warm ochre chain of flank markings. Pick out the frilled gills in coral-orange. Keep the limbs green around their dark joints.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#113333` · `#F99619` · `#0A1D1D` · `#2C726E` · `#FBD79A`.

**Rig and moving release.** Keep FaceJaw, Head, ForeL/R, HindL/R, Tail and EmitterL/R. Add separately swinging gill bases beneath the neck. Keep the paired vent attachments at the exterior blades and the shared origin in front of the neck.

Current world passive targets to verify after the rebuild. Aura `Emitter*/Gill Blade@out`. Trail `Body/Dorsal Power Fin@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lift the gill slats from the neck one after the other and tuck them back on the exhale. Drift the tip of the crested tail away from the recovering foot. |
| Travel | Crawl with a shallow S-bend passing along four rib segments, feet planted in diagonal pairs. The dorsal ridge should undulate with the body, then subside toward the tail tip. |
| Turn in both directions | Shorten the inside flank, reach the outer elbow toward the new path and sweep the tail outside. Tilt the near gill up to keep its plate clear of the turning forefoot. |
| Rest and recovery | Lay the throat low and curl the tail around one hip. Allow small respiration in the gills while the toes remain spread. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Gill spit · `S16GillSpit` · 0.09 s | Disc · 13-stud radius. A bead from the forward vent spreads an oxidized skin across its landing patch. | Close the near fan, puff the throat and snap its forward vent open on the released bead. Reopen the fan around the returning breath. |
| E | Patina tide · `S16PatinaTide` · 0.34 s | Lane · 18 × 36 studs. The gills exhale a copper-green sheet. Its changing surface travels through the entire lane. | Send an opening wave from the bases to the distal gill slats. Push the jaw downfield as the patina sheet rolls off and close each fan from the trailing edge. |
| F | Verdant film · `S16VerdantFilm` · 0.28 s | Disc · 14-stud radius. A thin deposited film cracks visibly from the edges inward and pulses under every occupant. | Hold the gills broad to lay the film down, then draw their outer blades toward the throat as it cracks inward. Return the chin to its low line after the last pulse. |
| R | Tarnish reversal · `S16TarnishReversal` · 0.32 s | 120° fan · 20-stud radius. The near gill strips patina back across a fan, exposing a bright moving metal face. | Flare the far gill, roll the head toward the near vent and strip the near fan backward through the reverse sweep. Relax the tail behind the planted forefeet. |
| Q | Copper winter · `S16CopperWinter` · 0.5 s | Disc · 21-stud radius. Successive copper, teal and chalk surfaces form across one large patch and slough away. | Layer three measured throat expansions. Change gill spread at each surface shed, then close the final slats around the neck as the copper, teal and chalk layers dissipate. |

**Lookalike comparison.** Compare with S23 Cloudseed. Verdigris has blade-shaped copper fans and a serrated ridge on a green-yellow body. Cloudseed needs rounded pale pods against a spotted lavender back. [Compare S23 Cloudseed](#S23)

**Play acceptance for this ID.** Hold a 30-degree turn at full gill opening. Verify a clear strip of neck between each fan and its front wrist, and the exact visible tips beneath both vent sockets.

<a id="S17"></a>

### S17 · Breakwater

*Walrus · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S17) · [Animal reference · Odobenus rosmarus](https://www.inaturalist.org/photos/65857) · [Illustrated sheet](pet-rebuild-handoff.html#S17)

**Starting condition.** The tusks are visible, but the walrus has a flat roof, vertical rear and two thin side paddles. Its torso looks suspended between them.

**Target silhouette.** Build a tusked walrus resting its chest and belly on the substrate. The print shows warm brown hide, a buff moustache pad and long ivory tusks. The massive chest should taper toward two rear flippers rather than stop abruptly.

**Scale and clearance.** Authored neutral envelope 6.9 × 5.9 × 8.0 studs (width × height × length). Current recipe form `walrus` and release family `tusks`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Start broad behind the shoulders. Stack short transverse blubber folds around a low belly, then step width and height down through the rump. Raise the nape in two overlapping folds that turn with the head.

**Construct and attach the appendages.** Build long front flippers from shoulder socket, flattened upper blade and paddle with five finger lines. Set both hind flippers together at the tapered rear and fan their toes outward. Build each tusk from a thick seat through a mild forward curve to a narrow tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://130738727793943`. Keep the painted expression on the walrus's shallow face plane. Sculpt two buff whisker pads below the eye region, parted enough to expose the tusks from three-quarter view. Keep any painted whiskers in the decal.

**Apply the printed palette.** Use warm chestnut skin, a paler tan whisker pad and two creamy ivory tusks. Keep recesses between the shoulder, foreflipper and belly reddish brown.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#894F3F` · `#502C24` · `#CE8B6D` · `#F0C9B0` · `#714032`.

**Rig and moving release.** Keep Body and Head, hinge FaceJaw below the neck and keep the HornL/R tusk carriers for paired outlets. Center the main CastOrigin in front of the tusk pair. Match it under full neck swing.

Current world passive targets to verify after the rebuild. Aura `Horn*/Horn Root@mid`. Trail `Fin*/Leading Spar@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Raise the muzzle, take a long breath through the neck folds and shift the front flippers under its weight. Allow tusks to rock together as the jaw settles. |
| Travel | Reach one front flipper forward, pull the chest over it and let the belly and paired rear paddles drag after. Use a slow alternate shuffle. |
| Turn in both directions | Plant the inside flipper and paddle harder on the far side. Let the heavy rump swing wide, with the tusks staying clear of the ground. |
| Rest and recovery | Set the belly down fully, lay both front flippers out, and hold the tusks above the surface on a modest upturned muzzle. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Tusk brace · `S17TuskBrace` · 0.18 s | 120° fan · 18-stud radius. The tusks cup a broad wall of water and swing it outward on the neck turn. | Draw the held water against both tusks. Swing the neck across the target fan, keeping both flippers planted, then center the jaw. |
| E | Breakwater ring · `S17BreakwaterRing` · 0.34 s | Disc · 17-stud radius. Two tusks hold a water wall apart. Releasing them sends backwash across the enclosed area. | Spread the tusk line wide by lifting the head, pause against the enclosing ring and lower the head through its backwash. Absorb the force in the chest. |
| F | Floodgate · `S17Floodgate` · 0.28 s | Lane · 18 × 36 studs. Two water panels open at the tusks and a broad rush pours through the gap. | Angle one tusk side forward and then the other, opening the floodgate panels with a yaw through center. Brace the chest as the rush escapes the gap. |
| R | Surge tank · `S17SurgeTank` · 0.38 s | Disc · 16-stud radius. A standing column compresses under the tusks then bursts across its base. | Push the head down onto the standing column, hold the compression, then lift both tusks straight through its outbreak and relax the front paddles. |
| Q | Harbor mouth · `S17HarborMouth` · 0.46 s | 120° fan · 24-stud radius. Opposing breakwaters form at the fan edges and throw water inward across every point between. | Rotate the tusks out toward opposite breakwaters and lean between them. Draw the head back as water folds inward, keeping the near toe tips visible. |

**Lookalike comparison.** Compared with L09 Floecrest, Breakwater's large tusk gap, moustache and broad chest-supported foreflippers should be readable behind the avatar. Floecrest's seal head lacks the projecting tusk pair. [Compare L09 Floecrest](#L09)

**Play acceptance for this ID.** Shoot low from the side at deepest brace and verify that the chest meets the floor before the tusk tips. Require two divergent rear flippers beyond a visibly tapering rump.

<a id="S18"></a>

### S18 · Glassbolt

*European Mantis · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S18) · [Animal reference · Mantis religiosa](https://www.inaturalist.org/photos/180063407) · [Illustrated sheet](pet-rebuild-handoff.html#S18)

**Starting condition.** Four long support rods dominate the mantis. Its green head and thorax merge into a box and the grasping arms barely project from it.

**Target silhouette.** The mantis card is bright yellow-green with gold inner scythes. Give it a narrow elevated prothorax, triangular swiveling head, prominently folded raptorial forearms, and a long abdomen narrowing beneath closed wings.

**Scale and clearance.** Authored neutral envelope 5.4 × 7.0 × 6.2 studs (width × height × length). Current recipe form `mantis` and release family `claws`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Split head, neck, narrow thorax and abdomen into distinct masses. Build the abdomen from five overlapping tapered tergites. Tilt the thorax up out of their front edge. The neck must show both above and below the foreleg roots.

**Construct and attach the appendages.** Build four walking legs with thick little coxae, high elbows and tapered distal tarsi. Give both grasping arms a long coxa, broad femur, toothed tibia and a compact folded wrist. Show an actual V between the forward scythe halves.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://134748779966794`. Use the full original face decal on a shallow triangular carrier. Build the broad outer head corners and narrow chin around the painting, with two fine antennae rising behind the brow.

**Apply the printed palette.** Read the insect in leaf green and yellow-green. Use darker olive at segment joints and brighter straw-green on the edges of its raised forelegs.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#8EB51D` · `#EDF38E` · `#273B0F` · `#5F8317` · `#A3B841`.

**Rig and moving release.** Keep ForeR/ForeL as the moving grasping roots and retain Emitter, EmitterL/R and their attachments. Add nested elbow and scythe joints below each forearm, mounting the visible blade face and outlet on the same inner wrist.

Current world passive targets to verify after the rebuild. Aura `Fore*/Scythe Edge@out`. Trail `Fore*/Scythe Edge@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Keep four tarsi planted and rock the prothorax once while the head tracks independently. Let one folded forearm open a few degrees, then close again. |
| Travel | Advance a pair of walking legs and rock through the opposite pair with the folded scythes held aloft. The long abdomen follows the thorax a fraction later. |
| Turn in both directions | Turn the triangular head first. Move the outside middle foot long, use the nearer rear tarsus as a pivot and draw the far scythe into the new line. |
| Rest and recovery | Lower the abdomen onto the rear legs and fold the scythes tight against the chest, maintaining an opening between the folded wrist and head. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Sickle snap · `S18SickleSnap` · 0.08 s | 120° fan · 18-stud radius. Clear forearm blades cross and project a sheet of amber-edged shear through a fan. | Cock the two wrists outward, snap their inner cutting faces past one another over the fan and reopen to a guarded V. |
| E | Glass circuit · `S18GlassCircuit` · 0.35 s | Lane · 18 × 36 studs. Light reflects internally between the blades, drawing a broad zigzag cutting plane down the lane. | Angle the first blade down the lane and turn the second through the returning reflection. Continue the zigzag with sequential elbow extensions before folding the scythes. |
| F | Critical angle · `S18CriticalAngle` · 0.25 s | Disc · 14-stud radius. The mantis changes one wrist angle. A floating sheet turns and sweeps the entire disc. | Hold the left blade steady and rotate the right wrist through the critical plane. Twist the head to track the sweep and relax both tips together. |
| R | Double bevel · `S18DoubleBevel` · 0.34 s | 120° fan · 20-stud radius. Two broad refracted planes cross in sequence and leave a clean gap above the floor. | Raise the near scythe high, cross it with the far one, then cross the other way on the second broad plane. Keep the scythes separated vertically. |
| Q | Total reflection · `S18TotalReflection` · 0.51 s | Lane · 22 × 44 studs. Multiple internal reflections build one wide sheet between the scythes, then the sheet travels intact. | Gather both scythes around a narrow gap, cycle the inner wrists through the accumulating reflections and extend both elbows together to launch the sheet. Retract from the elbows before closing the tips. |

**Lookalike comparison.** Compare to S22 Clocktide. In profile, Glassbolt should have two large raised catching arms and four fine supporting legs. Clocktide's largest joints belong behind its wing covers. [Compare S22 Clocktide](#S22)

**Play acceptance for this ID.** With ID and effects hidden, require the triangular head to show inside the scythe opening from front three-quarter. Check the blade tips at maximum cross for body intersections.

<a id="S19"></a>

### S19 · Snowlens

*Boreal Owl · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S19) · [Animal reference · Aegolius funereus](https://www.inaturalist.org/photos/43710040) · [Illustrated sheet](pet-rebuild-handoff.html#S19)

**Starting condition.** The round eye markings read as an owl. Their carrier is a tall square and the body ends in a broad vertical breast over small feet.

**Target silhouette.** The card shows a round-faced white-and-brown owl with dark speckled wings, gray toes and pale blue-green eyes. Build a round skull above a tapered breast, keeping the folded wing patches dark enough to frame the face.

**Scale and clearance.** Authored neutral envelope 5.6 × 6.5 × 4.9 studs (width × height × length). Current recipe form `owl` and release family `eyes`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Make the facial disc wider around the temples than the jaw. Build the body on a deep breast keel with overlapping white feather rows tapering toward the foot line, and support the dark mantle on rounded shoulders.

**Construct and attach the appendages.** Give folded wings a thick shoulder, inset elbow and staggered brown-and-cream primaries. Build short feathered ankles and separate gripping talons. Tuck a short barred tail between the wing tips.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://136644203001987`. Preserve both owl eyes, pupils, lens rings, beak markings and expression on the existing texture. Frame the printed discs with an outer feather ruff. Leave the painted beak intact and use the lower feather disc to give the skull depth around it.

**Apply the printed palette.** Use white from facial disc through breast, broken charcoal-brown flecks on crown, mantle and wings, and cool aqua in the eyes. Keep the wings’ mottling broad enough to survive the rear camera.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#1A1416` · `#4F3E3C` · `#F4ECEC` · `#B0AFB8` · `#31292B`.

**Rig and moving release.** Keep Head yaw independent of Body. Keep the main Emitter and both eye-aligned EmitterL/R on the skull, preserving their offsets at maximum turn. Bind feathers and talons to their respective WingL/R and LegL/R.

Current world passive targets to verify after the rebuild. Aura `Head/Brow Step@pair`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lift the breast as the head turns to hold one gaze. Add a quick head reset while the ruff and chest settle. Do not animate expressions with geometry. |
| Travel | Move in short two-foot hops with folded wings slightly loosened. Stretch into the landing and pull the talons back under the tapered breast. |
| Turn in both directions | Turn the head further than the body first. Grip with the inside talons, swing the outside foot and let the dark wing shoulder catch up. |
| Rest and recovery | Round the back and fold both wings across the flank. Let the head settle low into the ruff above the two gripping feet. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Lens shard · `S19LensShard` · 0.12 s | Disc · 13-stud radius. The owl focuses cold into a landing disc. Its soft edge sharpens until the whole area flashes. | Pull the round head back, focus a forward nod through the frost shard and hold the gaze until the soft patch edge sharpens. Return the chin slowly. |
| E | Snow focus · `S19SnowFocus` · 0.34 s | Disc · 16-stud radius. Two lens images align over the chosen point and a circular bank of frost comes into focus. | Angle the face slightly off-axis, square it toward the marked point and draw the two eye origins into their aligned presentation. Hold the breast still for the focus pulse. |
| F | Defocus · `S19Defocus` · 0.27 s | 120° fan · 18-stud radius. The eye lenses widen and turn a thin focal point into a broad frost fan. | Lift the head away from the chest and open the wings just enough to widen the silhouette. Turn the head across the expanding fan and refold its shoulders. |
| R | Parallax frost · `S19ParallaxFrost` · 0.34 s | Lane · 18 × 36 studs. The two eyes cast offset frost strips that slide together across a full lane. | Aim one side of the skull first and shift the other into alignment for the crossing strips. Counterbalance with an opposite tail tilt, then level the breast. |
| Q | Diopter field · `S19DiopterField` · 0.49 s | Disc · 21-stud radius. Three concentric focal planes descend at different speeds and freeze through the field in sequence. | Rise on the talons and nod down in three distinct levels as the focal planes descend. Finish with the talons compressed and the dark wings folded around the torso. |

**Lookalike comparison.** Compared with L13 Winterglass, Snowlens needs its patterned folded primaries and round boreal facial frame. Winterglass's actual crystalline snow-owl print should retain a separate silhouette. [Compare L13 Winterglass](#L13)

**Play acceptance for this ID.** At 48-pixel portrait size confirm two complete printed lens rings. At full head yaw and down-nod require all three named origins to follow the same skull transform with no drift.

<a id="S20"></a>

### S20 · Rainlope

*Thomson's Gazelle · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S20) · [Animal reference · Eudorcas thomsonii](https://www.inaturalist.org/photos/70540735) · [Illustrated sheet](pet-rebuild-handoff.html#S20)

**Starting condition.** Two short horns cap a narrow head, while straight limbs hold up a rectangular gazelle flank. The rear angle loses its fast-running profile.

**Target silhouette.** Follow the tawny gazelle's light belly, long legs, narrow dark-tipped curving horns and blue-black flowing mane in the storm card. Its chest should sit high over thin, springy lower legs.

**Scale and clearance.** Authored neutral envelope 4.5 × 8.0 × 7.2 studs (width × height × length). Current recipe form `gazelle` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Deepen the brisket at the shoulder, narrow the last two rib courses and raise the lean hip above the tucked waist. Build the mane as a forelock and separate backward-flowing layers over a long neck.

**Construct and attach the appendages.** Build forelegs with knees above slim cannons and hind legs with prominent hocks, tapering to small split hooves. Build two horns in tapered curved sections, leaving a visible sky channel between their roots and tips.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://84456912607487`. Keep the whole gazelle face expression and dark muzzle strip in the species texture. Taper the head beneath the bridge, with ears flaring out below the horns. Keep the mane outside the print.

**Apply the printed palette.** Use tawny ochre flanks, an ivory belly and rump, black lateral stripes and dark horns. Carry cool slate-blue through the mane sweeping backward.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#36467B` · `#D58743` · `#151217` · `#F1E1CD` · `#B0A198`.

**Rig and moving release.** Keep Head, ForeL/R, HindL/R, HornL/R, Emitter and EmitterL/R. Add two child mane joints off the neck while keeping the forward horn-arc outlets on their moving horn carriers.

Current world passive targets to verify after the rebuild. Aura `Horn*/Horn Root@mid`. Trail `Body/Species Panel rainMane@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lift the chin, flick one ear and shift a rear hoof under the hip. Delay the flowing rear mane strip as the neck returns to level. |
| Travel | Bound from compressed hocks with extended lower legs, head held steady. Let the mane stream between horn and leg height while the torso flexes at the loin. |
| Turn in both directions | Plant the inner hoof under the body, bank the ribs and lead the turn with the forward horn arc. The rear mane should sweep outward after the shoulders. |
| Rest and recovery | Fold the front knees under the brisket, tuck the rear hocks beside the belly and lower the mane over one shoulder. Keep both horns clear of the floor. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Rain stride · `S20RainStride` · 0.13 s | 120° fan · 18-stud radius. A dipped horn combs falling rain into a wide running fan. | Dip the horn pair while striding, comb the leading horn out across the fan and drive forward from the opposite hind foot. Lift the muzzle after the hoof strike. |
| E | Monsoon spindle · `S20MonsoonSpindle` · 0.34 s | Lane · 18 × 36 studs. The gazelle bends a curtain of rain around its horns and rolls that curtain along its path. | Bow the neck into the rain curtain, rotate the horns through a rolling sweep and extend the mane over the rump while the curtain travels. Restore the head on the next stride. |
| F | Cloudburst step · `S20CloudburstStep` · 0.28 s | Disc · 15-stud radius. A hoof plant lifts a patch of vapor. It falls back as one dense circular shower. | Raise the forehoof and horns together, stamp the hoof and lift vapor, then incline the head into the circular shower and recover the rear weight. |
| R | Crossing squalls · `S20CrossingSqualls` · 0.34 s | Disc · 17-stud radius. Two slanting rain fronts traverse the same large patch from different bearings. | Lunge toward one bearing with the near horn, transfer through the hip, and lead the opposite horn across the second squall. Keep the feet staggered on landing. |
| Q | Season break · `S20SeasonBreak` · 0.47 s | 120° fan · 24-stud radius. A moving monsoon wall passes through the broad fan, pauses as fine drizzle, then sweeps back. | Lean into the outbound wall, hold the horn line still for its drizzle pause, then lift the neck and counterturn through its return. Let the mane trail the final reversal. |

**Lookalike comparison.** Compare with S34 Beacorn. Rainlope should show a narrow curved horn pair and flowing dark mane. Beacorn's hooded skull and long straight gemsbok horns break a different outline. [Compare S34 Beacorn](#S34)

**Play acceptance for this ID.** From the side require clear gaps immediately behind the brisket and ahead of the rear hock. At a full running dip show the horn tips above the mane and track both outlets.

<a id="S21"></a>

### S21 · Cragfist

*Bare-nosed Wombat · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S21) · [Animal reference · Vombatus ursinus](https://www.inaturalist.org/photos/586427647) · [Illustrated sheet](pet-rebuild-handoff.html#S21)

**Starting condition.** The wrist armor is clear. Behind it a flat tabletop back, level belly and long side wall conceal the wombat’s compact mass.

**Target silhouette.** Build a squat ochre wombat with a deep chest, broad haunches, rounded snout and stone-armored wrists. The printed animal has dark basalt forepaws against tawny fur and pale claws.

**Scale and clearance.** Authored neutral envelope 6.4 × 4.7 × 7.2 studs (width × height × length). Current recipe form `wombat` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Use three thick shoulder sections, then pull the lower ribs up and inward. Widen the hips again beneath a descending back. Step rump and cheeks into compact lobes instead of carrying a single wall between the feet.

**Construct and attach the appendages.** Wrap basalt shells around each fleshy wrist and leave an elbow gap. Give each paw a palm and staggered cream digging claws. Make the unarmored hind feet short and broad with distinct pads.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://83290314760321`. Carry the entire wombat expression on its face decal. Taper the nose bridge toward the blunt muzzle and shape the short ears as rounded wedges outside the cheek outline.

**Apply the printed palette.** Use orange-brown fur with dark, broken shoulder streaks, heavy slate forepaws and pale digging claws. Preserve the warm fur-to-dark-wrist break on both sides.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#8D4F2E` · `#DF8D3F` · `#522C22` · `#22100C` · `#5F433E`.

**Rig and moving release.** Keep ForeR/L driving the knuckle shells and their emitters. Add child elbow or wrist hinges only as needed, with the physical lead knuckle and current CastOrigin on the same downstream group as the strike.

Current world passive targets to verify after the rebuild. Aura `Fore*/Braced Foreplate@out`. Trail `Fore*/Paw@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lean slowly from one flat digging palm to the other. Tilt the nose down briefly and let one shell settle against the floor after the forearm. |
| Travel | Walk in short deliberate steps, moving the forepaw and opposite hip as a compact mass. The rump should sway across the feet without stretching the waist long. |
| Turn in both directions | Plant the inside stone wrist, reach the outside paw in a semicircle and draw the squat hindquarters around the pivot. Keep the muzzle ahead of the planted shell. |
| Rest and recovery | Rest on the belly with the shelled knuckles lying slightly forward. Lower the nape so the rump remains visible behind it. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Basalt jab · `S21BasaltJab` · 0.13 s | 120° fan · 18-stud radius. Knuckle cracks brighten and unload stored strain as a low fan. | Wind the right knuckle back, drive its dark stone face forward across the low fan and stop it above the floor. Recover the wrist beneath the shoulder. |
| E | Crag press · `S21CragPress` · 0.37 s | Lane · 18 × 36 studs. A basalt layer slides under the lane and heaves upward in sections. | Place both knuckles down with a low chest and push forward through a rising sequence of lane sections. Let the front toes lift at the last heave. |
| F | Load point · `S21LoadPoint` · 0.29 s | Disc · 14-stud radius. The paws load opposite sides of a slab until the whole marked disc buckles. | Spread the forepaws to opposite sides, compress both elbows, then squeeze the shells inward on the buckling disc. Lift the muzzle on recovery. |
| R | Shear bed · `S21ShearBed` · 0.33 s | Lane · 20 × 40 studs. Two strata slide sideways past each other across the lane. | Brace one paw forward and pull the other sideways across the opposing layers. Reverse the hip lean as the strata pass, leaving the lead claw readable. |
| Q | Mountain release · `S21MountainRelease` · 0.5 s | Disc · 21-stud radius. Three buried stress rings lift as terraces, then fall flat through the field. | Sink the hips and shoulder together, then rise through three progressively smaller knuckle heaves aligned to the terraces. Return both flat paws to their original footprint. |

**Lookalike comparison.** Compare with S08 Rivetclaw. The wombat is rounder and shorter, with stone concentrated at the knuckles. The badger carries long muzzle stripes, a sloping back and metal shoulder shells. [Compare S08 Rivetclaw](#S08)

**Play acceptance for this ID.** At follower distance inspect one clear waist reduction between wrists and rump. During a jab verify separate contours for the lead claw, muzzle and trailing shell at the first damaging frame.

<a id="S22"></a>

### S22 · Clocktide

*European Field Cricket · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S22) · [Animal reference · Gryllus campestris](https://www.inaturalist.org/photos/157317382) · [Illustrated sheet](pet-rebuild-handoff.html#S22)

**Starting condition.** Clocktide has the same support rods as the other insects. Nothing in the rear silhouette suggests a cricket’s oversized jumping thighs.

**Target silhouette.** The cricket print shows leaf-green chitin, blue folded wing covers, bronze-gold hind-thigh hardware and very long antennae. Its raised rear femora should dominate the silhouette.

**Scale and clearance.** Authored neutral envelope 5.0 × 5.8 × 7.2 studs (width × height × length). Current recipe form `cricket` and release family `back`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Split the skull and small thoracic shield from a longer abdomen. Stagger short beveled abdominal plates beneath two narrow blue covers. Leave a central seam and taper both covers toward the folded jumping legs.

**Construct and attach the appendages.** Attach three leg pairs to the thorax. Make the first two shallow and light. Build each rear femur as a broad raised wedge with a bronze dial, then a long thin folded shin and multi-plate foot. Segment the antennae into long tapering curves.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://115147446356122`. Keep the oval cricket expression on the painted face. Build low side cheeks and a short mouthpart below it, with antenna roots set above and behind the printed eyes.

**Apply the printed palette.** Lay olive green through the body and folded hind legs, muted gold inside the large leg hinge and a strong petrol-blue stripe or plate over the back.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#4F661E` · `#14160C` · `#8D9D31` · `#333C1B` · `#C2CD4A`.

**Rig and moving release.** Preserve HindR/L as the active rear controls and use additional child shin joints. Retain the paired Emitter controls and current cast attachments at the raised wing-file contact, with split wing covers on their own hinges.

Current world passive targets to verify after the rebuild. Aura `Hind*/Leg Hinge@out`. Trail `Hind*/Leg Hinge@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock one hind femur against its raised file and hold the other dial still, then alternate. Add small independent leading-antenna sweeps over the forefeet. |
| Travel | Take several short six-legged steps before extending the thick hind thighs together. Fold the shin close on takeoff, reopen it for landing and close the wing covers. |
| Turn in both directions | Reach with the inner antenna, rotate the thorax over the middle feet and swing the outside hind tarsus into the new heading. The dial must remain visible on that thigh. |
| Rest and recovery | Lower the abdomen, lay both hind shins alongside their femora, and cross the antennae loosely above the head without intersecting its decal. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Ridge scrape · `S22RidgeScrape` · 0.1 s | 120° fan · 18-stud radius. The cricket plays a scrape twice, with the second wave arriving before the first fades. | Bring one raised ridge against the opposite file, drag it through the first scrape and execute a shorter repeat before the first dies. Lift the cover to release contact. |
| E | Clockwork peal · `S22ClockworkPeal` · 0.31 s | Disc · 16-stud radius. The thigh dials hold three vibration fronts at the rim and let them traverse the field in quick succession. | Load both bronze thigh dials, hold the wing files just apart and let them strike and separate three times on the peal beats. Settle the hind heels last. |
| F | Skipped beat · `S22SkippedBeat` · 0.22 s | Lane · 16 × 32 studs. One section of time vanishes and a broad ripple jumps to the far end, then sweeps back. | Begin a regular alternating scrape, arrest the following stroke, then restart in reverse as the displaced ripple sweeps back. Leave the antennae moving through the held beat. |
| R | Borrowed second · `S22BorrowedSecond` · 0.35 s | Disc · 15-stud radius. A hovering dial hand sweeps the disc slowly, then the same field repeats at twice the speed. | Lift the rear femur slowly under the imagined dial hand, sweep it once, then scrape back at double speed. Reset both files together at the end. |
| Q | Midnight backlog · `S22MidnightBacklog` · 0.48 s | Disc · 21-stud radius. Stored beats hang motionless around the perimeter until the wing files release the whole sequence. | Tense the thighs and hold both covers open while the perimeter beats accumulate. Snap the files together once, let the hind legs vibrate through the stored sequence and return to a low crouch. |

**Lookalike comparison.** Compare with S18 Glassbolt. Clocktide needs its largest limb mass behind the thorax, high jumping thighs and long antennae. Glassbolt carries its largest blades ahead of the skull. [Compare S18 Glassbolt](#S18)

**Play acceptance for this ID.** From the side require one clear triangular gap between each bent hind femur and shin with the dial visible. Freeze at maximum scrape and confirm the emitter lies at ridges that actually meet.

<a id="S23"></a>

### S23 · Cloudseed

*Spotted Salamander · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S23) · [Animal reference · Ambystoma maculatum](https://www.inaturalist.org/photos/86183826) · [Illustrated sheet](pet-rebuild-handoff.html#S23)

**Starting condition.** The spotted salamander shares Verdigris’s rectangular flank and short tail. Its seed gills are visible as small side fins.

**Target silhouette.** The Cloudseed card shows a lavender, cream-spotted salamander. Its pale rounded gill pods and long spotted tail define it from the side and from above.

**Scale and clearance.** Authored neutral envelope 5.0 × 4.3 × 8.1 studs (width × height × length). Current recipe form `newt` and release family `gills`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Shape a low skull, slender neck, rounded belly and tapering tail from separate, slightly curved stations. Alternate cream markings across the neck and flank, decreasing their size toward the tip. Keep bare neck visible in front of the chest.

**Construct and attach the appendages.** Give four short bowed legs wide planted toes. Build each pod as a pale bulb on a narrow stem, with a yellow-green pore at its outer end. Stagger three pod sizes along each neck side, above the shoulder articulation.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://135528958379327`. Keep the spotted salamander's printed eyes, smile and expression on its unbroken face decal. Shape a cream lower jaw and cheek transitions around the panel without adding separate eye pieces.

**Apply the printed palette.** Keep the body soft violet with cream patches and a cream underside. The rounded pods are pale ivory with yellow and lilac details. Leave visible violet between successive pods.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#2C1E33` · `#D5C2CA` · `#5C4C6B` · `#FEF5EC` · `#917E95`.

**Rig and moving release.** Preserve FaceJaw and the paired EmitterL/R controls. Add separate neck pod roots and a three-link tail beneath the existing Tail branch. Attach both physical front pores to the active emitters and preserve the main CastOrigin used by the kit.

Current world passive targets to verify after the rebuild. Aura `Emitter*/Gill Blade@out`. Trail `Emitter*/Gill Blade@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Inflate one pod at a time from front to back and ease the jaw open as they settle. Let the rear of the spotted tail sway beside a planted back foot. |
| Travel | Crawl in short diagonal steps with a wave along the tail. Let the heavier rearward pods bounce slightly later than the forward pores as the shoulder lands. |
| Turn in both directions | Plant the rear foot inside the turn, rotate the head and draw the tail around the outside. Close the near pod fan a few degrees as the near wrist advances. |
| Rest and recovery | Lay the belly low and tuck the limbs beneath the spotted flanks. Curl the tail in a loose C and keep the front pods raised enough to breathe. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Pod bead · `S23PodBead` · 0.09 s | Disc · 13-stud radius. A gill pod deposits seed mist that erupts into a broad cushion of shoots. | Lean the near front pod toward the mark and release its bead with a short jaw pulse. Reopen the pod stem as the cushion of shoots rises. |
| E | Cloudseed bank · `S23CloudseedBank` · 0.35 s | Lane · 18 × 36 studs. A cloud rolls ahead while soft roots lift the lane behind its advancing edge. | Bow through the pod bank from first stem to last, push the head forward as the cloud rolls and let the shoulders follow the rising roots down the lane. |
| F | Floating nursery · `S23FloatingNursery` · 0.27 s | Disc · 15-stud radius. Three suspended pods seed a shared patch. A single canopy rises across it. | Lift three pod clusters in sequence, pause with the head raised, then lower all three smoothly onto the shared canopy beat. Recover with the tail in a shallow curve. |
| R | Germination front · `S23GerminationFront` · 0.31 s | 120° fan · 20-stud radius. The neck fans open in sequence and drive a widening bloom through the fan. | Open the left and right neck fans in order from front pore toward the nape. Send a single broad exhale far down the fan and tuck the front pods back. |
| Q | Season in a breath · `S23SeasonInABreath` · 0.49 s | Disc · 21-stud radius. A full canopy sprouts, flowers and sheds a heavy seed shower across the same disc. | Prime the pods against the neck, spread them through sprout and flower phases, then lower the jaw and let the terminal buds dip on the seed shower. |

**Lookalike comparison.** Compare with S16 Verdigris. The rounded cream pod clusters and spotted lavender trunk should distinguish Cloudseed when every effect is hidden beside Verdigris's serrated crest and flat copper fans. [Compare S16 Verdigris](#S16)

**Play acceptance for this ID.** In a normal follower shot, trace a neck gap between the foremost pod cluster and planted forefoot on each side. Check the ultimate with opposing fans and all three tail joints flexed.

<a id="S24"></a>

### S24 · Floeglide

*Atlantic Puffin · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S24) · [Animal reference · Fratercula arctica](https://www.inaturalist.org/photos/90318491) · [Illustrated sheet](pet-rebuild-handoff.html#S24)

**Starting condition.** The puffin’s pale face survives, but its bill projects as a thin bar and its torso has a vertical front. The folded wing shelves carry most of its color.

**Target silhouette.** Build the stocky Atlantic puffin with a broad triangular orange bill with a dark base, white cheek, black back and orange webbed feet. Its wings should be short, sturdy paddles with ice-blue shelf faces under dark tops.

**Scale and clearance.** Authored neutral envelope 7.6 × 5.9 × 5.0 studs (width × height × length). Current recipe form `puffin` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build a rounded black shoulder dome over a white puffed breast. Narrow the belly into the orange feet, and tighten the rear into a short flared tail instead of a straight wall.

**Construct and attach the appendages.** Stack bill plates from a deep side-on base to a blunt tip. Form each wing with a short thick upper arm, hinged elbow and three overlapping flight-feather shelves. Make the webbed feet from three splayed toes and thin intervening plates.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://135176893106859`. Preserve the original puffin face paint including eye markings. Keep the cheek broad and white around the published expression. Add the multicolor bill below and in front of the printed eye line.

**Apply the printed palette.** Use charcoal over the back and flight feathers, white on cheek and belly, and orange on bill and feet. Check the white cheek against the black crown in the folded pose.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#F9EFE9` · `#B5A9AB` · `#51505A` · `#312C34` · `#433E47`.

**Rig and moving release.** Keep WingR/L, Head, LegR/L, Emitter and EmitterL/R. Add shelf-tip children to the folded wing panels as needed. The visible leading shelf and its active socket must share a rotating carrier.

Current world passive targets to verify after the rebuild. Aura `Wing*/Stepped Flight Panel@top`. Trail `Wing*/Leading Spar@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Stand upright, shift from one orange web to the other and lift the bill as the wing shelves settle against the body. Let the outside primaries slide over each other slightly. |
| Travel | Use quick compact wing strokes to enter a low glide. Tuck webbed feet against the belly and keep the near shelf angled so its blue underside remains visible on banks. |
| Turn in both directions | Pitch the inside shelf down and open the outside elbow, turn the bill into the new heading and bring both feet under the body as the bank levels. |
| Rest and recovery | Tuck the wings in tight against each black flank. Rest belly above the folded orange webs, with the colored bill low against the unpainted throat. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Shelf shard · `S24ShelfShard` · 0.09 s | 120° fan · 18-stud radius. The puffin banks and slides a broad plate of ice off its wing. | Lift the right wing at the elbow, bank the shelf down and slide the projected plate off its leading edge. Pull the tucked feet in on recovery. |
| E | Drift shelf · `S24DriftShelf` · 0.3 s | Lane · 18 × 36 studs. A chain of floating shelves tilts from end to end, each throwing its broad face through the lane. | Set both wings at offset pitches, then tip the near shelf, elbow and far shelf in sequence through the drifting chain. Finish on a broad, even glide. |
| F | Shelf break · `S24ShelfBreak` · 0.27 s | Disc · 14-stud radius. A suspended platform cracks from its center and drops across the entire disc. | Hold a shelf flat like a suspended platform, then fold at the central hinge on the crack and push the shoulder down through the drop. Reopen the wing after the disc clears. |
| R | Camber ice · `S24CamberIce` · 0.35 s | 120° fan · 20-stud radius. The near wing rolls a thick plate through a fan like a banking airfoil. | Rotate the near wrist into a thick airfoil edge, bank the chest and roll the wing through the fan. Sweep the opposite shelf up to catch the level finish. |
| Q | Continental drift · `S24ContinentalDrift` · 0.46 s | Disc · 21-stud radius. Two ice shelves converge, ride up over each other and fall across the field. | Open both shelves wide, draw them together on converging lines, let one climb over the other, then depress both elbows as the field falls. Separate the tips cleanly on recovery. |

**Lookalike comparison.** Compared with S44 Zenith, give Floeglide a tall orange bill profile, round breast and short paddling wings. Zenith's loon has a longer neck and narrow bill. [Compare S44 Zenith](#S44)

**Play acceptance for this ID.** Side view at follower distance should show bill depth exceeding its tip thickness by at least a factor of three. Check shelf clearance past the beak and webbed feet in the deepest bank.

<a id="S25"></a>

### S25 · Stormnet

*Yellow Garden Spider · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S25) · [Animal reference · Argiope aurantia](https://www.inaturalist.org/photos/102387595) · [Illustrated sheet](pet-rebuild-handoff.html#S25)

**Starting condition.** Eight legs exist, but each is two narrow bars with a fixed bend. The side view stacks all four near legs against one straight-sided trunk. The brass crest reads as three fins.

**Target silhouette.** Build a low front cephalothorax with a clearly raised oval abdomen behind it. The Stormnet card has dark navy chitin, slate leg bends and a connected gold mesh over the abdomen. All eight legs attach to the front body.

**Scale and clearance.** Authored neutral envelope 7.4 × 4.9 × 6.8 studs (width × height × length). Current recipe form `spider` and release family `claws`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Form the abdomen from seven lozenge-like stations, widest a little behind center. Narrow the pedicel visibly ahead of it and deepen the lower abdomen. Fit three interlinked, low-profile brass threads around its contour with actual holes between the runs.

**Construct and attach the appendages.** Give each of four limb pairs a separately spaced root, layered proximal segment, thicker knee and tapering distal leg ending in a short hooked foot. Fan the forefeet forward and rear feet aft. Place adjacent near-side knees at different heights.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://90199470048988`. Use the spider's full original clustered-eye paint. Build low chelicerae beneath the decal and a narrow front guide between the forelegs. Avoid any additional physical pupil or eye cluster that doubles the texture.

**Apply the printed palette.** Use midnight blue-black across abdomen and legs, warm brass markings on the back and colder grey at leg joints. Keep bright web effects off the permanent outline.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#33354E` · `#615E7C` · `#110F1C` · `#F6E8BA` · `#7B7180`.

**Rig and moving release.** Keep ForeR/L as the projecting foreleg controls and preserve the existing named first/middle/rear leg carriers, including RearL/R. Insert knee and distal child pivots. Parent the physical front guides and emitters to the corresponding posed front segments while the rear lattice follows the abdomen.

Current world passive targets to verify after the rebuild. Aura `Body/Dorsal Power Fin@back,Hind*/Leg Hinge@out`. Trail `Rear*/Leg Tip@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Raise one front guide as if sensing a thread and lower it before the opposite rear knee shifts. Keep most feet planted so the abdomen appears suspended rather than bobbing. |
| Travel | Use alternating groups of four legs, with adjacent ipsilateral legs planted on opposite half cycles. Advance each foot along its own radial line and keep the front pair away from the face. |
| Turn in both directions | Pivot around two staggered inside feet, stride with the outer legs and let the abdomen lag the small forebody. Stagger the four knees to preserve small gaps even at peak yaw. |
| Rest and recovery | Fold middle and rear shins under the abdomen in stages, keeping front guides in a guarded V. Leave the pedicel and raised gold mesh visible. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Thread zap · `S25ThreadZap` · 0.08 s | 120° fan · 18-stud radius. Tension travels along a cast web fan, pulsing every cell it crosses. | Pull the two front guides apart to tension a web, flick the right one across the fan and let a brief rear-net shiver settle down the legs. |
| E | Storm lattice · `S25StormLattice` · 0.34 s | Disc · 17-stud radius. The spider anchors a conductive web around the field and plucks it from the forelegs. The whole net pulses. | Plant the rear and middle pairs around the perimeter, bow the front legs inward and pluck across the prepared conducting net. Release the distal guides before relaxing the abdomen. |
| F | Trip mesh · `S25TripMesh` · 0.3 s | Lane · 18 × 36 studs. A drawn web strip springs upright like a broad curtain across the lane. | Crouch with the front tips near the floor. Draw them sharply up through the upright curtain and let the rear feet absorb the rising tension. |
| R | Slack line · `S25SlackLine` · 0.35 s | Disc · 16-stud radius. The net falls slack, then all radial threads pull taut through the occupied field. | Drop the abdomen and let the two forelimbs go slack. Snap all radial legs back to tension through the inward hit, then settle the knee hinges one pair at a time. |
| Q | Canopy snare · `S25CanopySnare` · 0.48 s | Disc · 21-stud radius. A high web canopy lowers onto the footprint, then releases stored tension in widening rings. | Raise the abdomen and rear lattice over a widely planted stance. Draw the front guides down to lower the canopy, pulse through the expanding rings and finish with the four near-side knees still separated. |

**Lookalike comparison.** Beside S28 Inkwake, Stormnet should show eight hard knees and pointed feet emerging from the front body beneath a separate rear abdomen. Inkwake has eight curled arms and a high mantle over its crown. [Compare S28 Inkwake](#S28)

**Play acceptance for this ID.** At high oblique angle connect all eight roots to eight feet. From the side identify four different near-side knee silhouettes. At a cast beat, verify the front guides stay between the foreleg tips and the rear net flex remains on its shell.

<a id="S26"></a>

### S26 · Zephyroo

*Lesser Egyptian Jerboa · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S26) · [Animal reference · Jaculus jaculus](https://www.inaturalist.org/photos/10364628) · [Actual shop print · cell 1](../../../storefront/paid-pets/Weatherfront.png) · [Illustrated sheet](pet-rebuild-handoff.html#S26)

**Starting condition.** The jerboa stands on four similar supports. Ear rods and the tail’s terminal tile suggest a small generic quadruped from both angles.

**Target silhouette.** The Weatherfront shop illustration shows a pale cinnamon jerboa mid-bound, pink-lined ears, emerald visor and heel fittings, an ivory chest and a pale end tuft. Give its two huge hind feet and long balancing tail priority over the small forepaws. Keep the spirit double in the existing effect layer.

**Scale and clearance.** Authored neutral envelope 4.3 × 7.3 × 7.1 studs (width × height × length). Current recipe form `hare` and release family `heel`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Lift the narrow chest above a compact rounded pelvis. Use three short rib sections, two cheek sections and wide upper hind thighs under the tail root. Preserve the pink interior and emerald-and-gold fittings from the shop card.

**Construct and attach the appendages.** Lengthen each rear metatarsal beneath a folded, narrower shin. Give each foot a raised heel guard and three distinct forward toes. Build the long tail in a counterbalanced S with a flared leaf-like tuft and keep the forepaws slim and lifted.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://83028658660812`. Use the unique complete painted face beneath the visor. Build only the open rim of the brow hardware above or beside that paint. Keep the large pink ear cups separate and rising from visible roots.

**Apply the printed palette.** Weatherfront shows a small tan and ivory jerboa, very large pink-inner ears, teal/gold crown and wrist/ankle bands. The giant green figure behind it is its echo. Keep the ears and fine tail in the animal palette.

Shop pigment source `Weatherfront.png`, cell 1, counting left to right across each row of three, asset `74492043385346`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. inner ear `#FBA6CB` (149, 214) · coat `#F0CD70` (174, 266) · green cuff `#46837F` (203, 306). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Preserve HindR/L as the existing striking controls and Emitter/EmitterL/R on the launched heels. Add articulated pelvis, hock, long foot and tail sections. The right heel guard must follow its actual foot through the extended suspended pose.

Current world passive targets to verify after the rebuild. Aura `Hind*/Paw@top`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Balance on both hind feet, adjust the small raised forepaws and swing the long tuft through a shallow counterweight arc. Let one oversize ear settle later than the other. |
| Travel | Compress the hips low, extend the long hind feet into an elastic bound, then fold the heels forward before landing. The tail trails the launch and swings ahead to brake the landing. |
| Turn in both directions | Kick off the outside heel, yaw in the airborne phase and reach the inside heel toward the new landing. Sweep the tuft outward so the body change reads even with no trail. |
| Rest and recovery | Sit on folded hind limbs with forepaws together and the tail laid to one side. Angle both long ears slightly backward, leaving the visor and original expression visible. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Tassel kick · `S26TasselKick` · 0.13 s | 120° fan · 18-stud radius. The jerboa changes direction at the top of its jump and throws momentum across the fan. | Pull the knees forward in the air, change heading, then strike sideways with the near emerald heel. Catch the rebound with the tail and opposite foot. |
| E | Zephyr vault · `S26ZephyrVault` · 0.35 s | Lane · 18 × 36 studs. Two leaps leave vaulted air fronts that spring down along the same broad corridor. | Load both hocks and throw two bounds into the shared corridor. Separate the two airborne kicks by a visible landing compression and end in a controlled two-foot stop. |
| F | Dead stop · `S26DeadStop` · 0.24 s | Disc · 14-stud radius. The body halts in midair and sheds its remaining speed into a circular ground burst. | Stretch through the takeoff and hold the torso and tail for an instant at the apex. Send the heels sharply down on the burst and bend the hips for landing. |
| R | Heel transfer · `S26HeelTransfer` · 0.29 s | 120° fan · 20-stud radius. The two hind feet exchange momentum and send offset fronts across the fan. | Cock one heel under the body, transfer the kick to the airborne opposite foot and let their wakes offset. Land on the second heel with the forepaws drawn tight. |
| Q | Zero-gravity hop · `S26ZeroGravityHop` · 0.49 s | Disc · 21-stud radius. Three suspended landings cross the field, then a final downward pulse fills the entire disc. | Alternate three suspended reaches with the tuft counterbalancing each change. Gather both feet for the final downward pulse, then open the hips after landing. |

**Lookalike comparison.** Beside S04 Zipjack, require a bipedal teardrop pose with little forearms clear of the floor, very long hind feet and a tufted balancing tail. Zipjack carries weight across a four-limbed crouch and short tail. [Compare S04 Zipjack](#S04)

**Play acceptance for this ID.** Compare to the actual Weatherfront cell 1 as well as the body print. Check two cleanly separated heels and tuft in the apex shot. Test terminal sockets through the direction change, with spirit effects hidden for the geometry pass.

<a id="S27"></a>

### S27 · Hollowbell

*Humpback Whale · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S27) · [Animal reference · Megaptera novaeangliae](https://www.inaturalist.org/photos/255461843) · [Illustrated sheet](pet-rebuild-handoff.html#S27)

**Starting condition.** Hollowbell’s back and side end abruptly at a vertical wall. A broad rectangular muzzle and short rear fork leave little humpback silhouette.

**Target silhouette.** Match the humpback card's long indigo-plum back, cream pleated throat, long pale-edged flippers, distinct rear peduncle and wide notched flukes with gold-edged tips. Keep the pectorals well in front of the tail.

**Scale and clearance.** Authored neutral envelope 5.5 × 5.2 × 9.7 studs (width × height × length). Current recipe form `whale` and release family `blowhole`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Sculpt a broad head into a rounded rib cage using seven transverse sections. Raise a small dorsal hump behind the widest section. Drop and narrow the last three sections into the tail stock. Fit curved pale throat pleats below the skull.

**Construct and attach the appendages.** Set long pectoral flippers low on broad shoulder roots, stepping their leading edges toward narrow tips. Shorten tail stock sections toward the fluke hinge. Fan the left and right flukes apart from a deep central notch.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://88748553498122`. Keep the whole calm whale expression on its decal. Step the projecting lower jaw and round the lips around it. Continue the cream throat beneath the face without a shelf. Put the blowhole lip in the dorsal head surface.

**Apply the printed palette.** Use deep blue-violet dorsally, cream along the ventral jaw and flippers, and warm gold outlining the flukes. Treat the cyan blowhole plume as a separate effect.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#251A40` · `#FDE8C8` · `#BEA095` · `#4A3874` · `#685D8F`.

**Rig and moving release.** Keep Head driving the primary blowhole Emitter and existing CastOrigin. Preserve articulated FinL/R and Tail controls. Add a two-stage stock flex and a fluke hinge beneath Tail. The blowhole ring and its attachment must nod together.

Current world passive targets to verify after the rebuild. Aura `Tail/Tail Taper@back`. Trail `Tail/Tail Taper@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Remain suspended. Roll the broad back through a shallow breath and lift the blowhole slightly before the head settles. Let the paired flukes tilt afterward. |
| Travel | Swim with a vertical wave through the tail stock, strongest at the flukes. Keep broad head movement shallow while the shoulder flippers trim the roll. |
| Turn in both directions | Bank toward the inside flipper, rotate the stock to follow the head, and let both fluke tips sweep outside the turn. Preserve the central notch in the banked view. |
| Rest and recovery | Lower into a gentle suspended rest with both flippers angled down and the stock slightly curled. Keep the pleated chin above the surface. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Bell note · `S27BellNote` · 0.09 s | 120° fan · 18-stud radius. A forward blowhole pulse maps the ground in a widening sound fan. | Lift the blowhole in a measured inhalation, dip the head slightly forward through the widening pressure fan and let the flipper tips settle afterward. |
| E | Sounding bell · `S27SoundingBell` · 0.34 s | Disc · 16-stud radius. A deep probe returns from below at its landing point, driving a broad upward pressure disc. | Arch into a dive pose with raised flukes, send the blowhole probe downfield and lift the head on the returning pressure disc. Level the stock last. |
| F | Bottom echo · `S27BottomEcho` · 0.24 s | Lane · 18 × 36 studs. A sounding travels under the floor and comes back along the lane from the far end. | Turn the forehead toward the lane, send the sounding and hold the flukes still. Roll the throat back toward the body as the echo travels home. |
| R | Depth interval · `S27DepthInterval` · 0.35 s | Disc · 17-stud radius. Two readings at different depths return as a low roll and a delayed high wall. | Dip the head below its resting axis on the low reading. Rise through a second taller arc on the delayed high wall and let the flukes counterbalance both. |
| Q | Ocean floor · `S27OceanFloor` · 0.46 s | Disc · 21-stud radius. A deep sound returns to the surface as three contours that traverse the entire field. | Bring the flippers close and lower the head as if sounding deep water. Rise through three contour returns, transferring each beat progressively from throat through stock to flukes. |

**Lookalike comparison.** Compare with L12 Berguga. Hollowbell should show very long pectorals and broad notched flukes behind a tapered peduncle. The beluga has a white melon head and short rounded flippers. [Compare L12 Berguga](#L12)

**Play acceptance for this ID.** Check the blowhole in front three-quarter at maximum pitch and the fluke notch in rear view at peak downstroke. Require a visible change in width from broad ribs through the tail stock to the open flukes.

<a id="S28"></a>

### S28 · Inkwake

*Common Octopus · Atlas-built body · Owner-selected benchmark · v185*

[Audit views and original finding](../../evidence/pet-model-audit.html#S28) · [Animal reference · Octopus vulgaris](https://www.inaturalist.org/photos/166419253) · [Illustrated sheet](pet-rebuild-handoff.html#S28)

**Starting condition.** The octopus has eight short spokes under two large boxes. Its pale jaw projects across nearly the full face. The painted card has a lifted mantle, rolling arms and visible sucker sides.

**Target silhouette.** The common octopus spans the floor beneath a rear-leaning mantle. Its face sits above a narrow central crown. Four radial arm pairs lift different hooks around the body.

**Scale and clearance.** Authored neutral envelope 8.53 × 6.1 × 7.66 studs (width × height × length). Current recipe form `octopus` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** The final build closes the broad square core down to a low crown and collar. Twelve sloped facets per band fit eight changing sections around a short inner fill. The hood grows widest above the head, recedes toward the top, then finishes in a small cap and stud. Rose markings continue over the back.

**Construct and attach the appendages.** Eight individually drawn ten-point paths each carry nine runs. Subdivide ownership into three successive groups of three. A rolled underside carries staggered cup rims, inset wells and a small distal hook. Anterior tips project forward, lateral tips lift and the rear hooks rise behind the shell.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://123163531447140`. The iris overlay is `rbxassetid://90526777416931`. Seven stepped backing courses sit behind the original transparent expression. The registered transparent overprint colors the two irises gold on a second decal with matching coordinates. The siphon sits beside the cheek and clears both the mouth print and the leading arms.

**Apply the printed palette.** Use wine and plum on the dorsal mantle and arms, rose on the mottled high points, green on the rolled underside, ivory on sucker rims and dark green or tan in recesses. The iris pigment is gold on the face texture.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#662A4D` · `#5BA592` · `#3C162F` · `#DFC7AC` · `#FAE2C8`.

**Rig and moving release.** Body carries Mantle, Head and eight independent roots. Each arm root carries its middle and tip. Head carries FaceJaw, the cheek bend carries Emitter, and the moving barrel carries the bore and main and paired origins. PortraitAim follows Head. Root carries GroundFX and Label.

Current world passive targets to verify after the rebuild. Aura `Mantle/Hood shoulder stud@pair`. Trail `Tendril5Tip/Returning hook@back,Tendril6Tip/Returning hook@back,Tendril7Tip/Returning hook@back,Tendril8Tip/Returning hook@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | A three-second hood breath and slow head scan accompany eight phase-shifted probes. Each wrist follows its root through the bend. |
| Travel | Compress and thrust from the funnel, then glide. Lift alternating arms at the start of the fast stroke and let the wrist lag during the longer release. |
| Turn in both directions | Signed steering banks the hood and turns the head. Gather the inside arms and reach with the outside arms. The S28 filter settles over 0.125 seconds and resets on a snap. |
| Rest and recovery | Settle the crown, lower the head, tuck the arms under it and retain a quiet four-second breath through hood and wrists. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Siphon drop · `S28SiphonDrop` · 0.09 s | Disc · 13-stud radius. One ink bead opens into a broad patch of thick shadow at contact. | Compress the mantle, brace the two anterior arms and swing the cheek and barrel through the drop. Nudge the crown forward and absorb the stroke in the rear curls. |
| E | Brine curtain · `S28BrineCurtain` · 0.36 s | Lane · 18 × 36 studs. The siphon unfolds a moving shadow curtain with gaps between its folds. Each fold sweeps the lane. | Lift the left bank at load. Sweep the head and barrel sideways as the right bank lifts. Fan the hooks, then settle on the recorded repeat beats. |
| F | Undertint · `S28Undertint` · 0.26 s | Disc · 15-stud radius. The octopus draws eight dark arms of ink inward from the field edge, compressing the whole patch. | Open all eight arms, curl the elbows and wrists toward the center as the crown and outlet pull down and inward, then lighten the grip. |
| R | Negative tide · `S28NegativeTide` · 0.34 s | 120° fan · 20-stud radius. The siphon reverses flow and pulls a veil of darkness back through the fan. | Load forward and reverse into crown recoil. Draw the anterior pair back and let the posterior pair catch the body as the funnel turns against its initial direction. |
| Q | Midnight mantle · `S28MidnightMantle` · 0.49 s | Disc · 21-stud radius. A mantle-shaped shadow canopy descends and presses through every occupied part of the disc. | Gather the arms underneath a rising hood and crown. Descend while all four pairs open into a broad rim around the descending siphon, then return to the ordinary breath. |

**Lookalike comparison.** Compare S53 Glassrain with names and effects hidden. Count eight radiating floor-level arms on S28, and locate the side siphon. Glassrain’s bell and central underside source hang above a curtain of strands. [Compare S53 Glassrain](#S53)

**Play acceptance for this ID.** The six matched angles, load/release samples, field event record and main-place receipt are available in the S28 review. The front shelf disappeared, the mantle profile narrows at both ends, rear hooks have distinct heights, and the green underside reads at follower distance. Preserve v185 as the comparison for future changes.

[Six matched pairs and approval evidence](../../evidence/inkwake-rebuild/index.html) · [Recorded motion](../../evidence/inkwake-rebuild/motion.mp4)

<a id="S29"></a>

### S29 · Whiteout

*Canada Lynx · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S29) · [Animal reference · Lynx canadensis](https://www.inaturalist.org/photos/22782432) · [Illustrated sheet](pet-rebuild-handoff.html#S29)

**Starting condition.** The ear tips and pale coloring survive, but Whiteout shares Eclipsa’s rectangular cat body, thin legs and minimal tail. The cheek ruff barely changes the head outline.

**Target silhouette.** Set the Canada lynx high over its snow paws. A short deep flank, triangular cheek ruffs and a blunt, dark-ended bobtail should identify it in silhouette.

**Scale and clearance.** Authored neutral envelope 5.1 × 6.9 × 7.5 studs (width × height × length). Current recipe form `lynx` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build a deep front rib cage across five cross-sections. Pinch the waist to two-thirds of the rib width, then rise into round crouching thighs. Step white ruff wedges over frost-gray shoulders and leave a dark joint gap under the chest.

**Construct and attach the appendages.** Give each hock a backward bend before it meets the paw. Spread four blunt toe ends into a broad fan and cut grooves between the middle toes. Mount the icy wrist cuff behind the toe knuckles. The short tail ends before the rear hocks.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://105343141469003`. Paint the reference's narrowed dark-lined eyes, small nose and angled whisker flecks on the dedicated lynx decal. Mount the white cheek fringe outside its edges and the two navy ear tufts above the printed eye line.

**Apply the printed palette.** Use white and cool silver through the lynx ruff and back, charcoal at the ear tufts and a restrained icy-blue forepaw accent. Keep the visible ruff pale against the dark ear marks.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#F8F5ED` · `#C3BDC2` · `#6F6B7A` · `#110E1E` · `#323243`.

**Rig and moving release.** Branch ForeL/R through an elbow and wrist to each claw socket. Connect the cheek ruffs to Head, the bobtail to the pelvis and the ankle fur to the hock carrying it.

Current world passive targets to verify after the rebuild. Aura `Head/Head@pair`. Trail `Hind*/Lower Limb@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift weight from one snow pad to the other, let the whisker-side ruff settle, then turn one ear toward the sound before the head follows. |
| Travel | Walk with padded, deliberate forefoot placement. For a bound, compress both rear hocks, open the chest and land forepads first with toes spreading. |
| Turn in both directions | Plant the inside forepaw for the pivot, turn the nose first and let the outside hock step around. The little bobtail gives a single opposing flick. |
| Rest and recovery | In retreat flatten the ear tufts slightly and lower the shoulders between the wrists. Recover from a landing by taking weight through toes, then hock and hip. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Rime rake · `S29RimeRake` · 0.11 s | 120° fan · 18-stud radius. Two brief snow doubles flank the lynx and rake a single wide fan together. | Lift the leading cuff behind the cheek, rake diagonally through the release plane and bring the trailing paw down under the chest. |
| E | Whiteout rake · `S29WhiteoutRake` · 0.36 s | Disc · 16-stud radius. Four displaced silhouettes race across a white field and their rakes comb the entire patch. | Dip into the haunches while the four copies separate. Spring forward with both shoulders low, sweep the leading paw through the field and gather the pads under the belly. |
| F | False spoor · `S29FalseSpoor` · 0.26 s | Lane · 18 × 36 studs. Prints laid by the doubles flare from back to front through the lane. | Glance backward along the planted prints, roll weight heel-to-toe down the forepaw at release and step off that print facing forward. |
| R | Twin blind · `S29TwinBlind` · 0.31 s | 120° fan · 20-stud radius. Two snow copies spring from opposite fan edges and sweep toward the middle. | Draw the wrists to opposite sides, scissor their paths inward with the two copies and separate the cuffs before landing. |
| Q | Vanishing pride · `S29VanishingPride` · 0.5 s | Disc · 21-stud radius. A ring of snow doubles converges, dissolving into one broad whiteout at center. | Crouch inside the assembled pride, extend both forelegs on the convergence beat and bring the head back through its parted shoulder ruff. |

**Lookalike comparison.** F01 Vortexlynx has spiral wrists and larger forepaw silhouettes. Whiteout needs its paired tall black tufts, pale shoulder ruff and broad snowshoes in a rear view. [Compare F01 Vortexlynx](#F01)

**Play acceptance for this ID.** Cover the name and hide the snow effects. Capture the near paw at landing and maximum rake. Rebuild if the toes merge into one rectangular slab or the cuff clips the painted eyes.

<a id="S30"></a>

### S30 · Downburst

*Peregrine Falcon · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S30) · [Animal reference · Falco peregrinus](https://www.inaturalist.org/photos/17316283) · [Actual shop print · cell 3](../../../storefront/paid-pets/Weatherfront.png) · [Illustrated sheet](pet-rebuild-handoff.html#S30)

**Starting condition.** The falcon has a blunt square breast, tiny feet and flat wing ends. From behind its wings lie in the same short fan as several other birds.

**Target silhouette.** Build the peregrine around a compact wedge breast and pointed swept wings. The gold-armored bird in front of Weatherfront's towering spirit is the physical subject.

**Scale and clearance.** Authored neutral envelope 9.5 × 6.0 × 5.9 studs (width × height × length). Current recipe form `raptor` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Carve the sternum deepest immediately behind the neck. Step the belly narrower into the short fan tail. Layer gilt shoulder guards over dark navy wing roots, cream along throat and breast and warm brown under the secondaries.

**Construct and attach the appendages.** Join shoulder, elbow and wrist with overlapping short coverts. Fan five long outer primaries from each wrist into a pointed wingtip. Tuck the talons under the keel. The cere and short hooked bill project ahead of the forehead.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://129012628685060`. Use an individual falcon decal with the dark malar stripe, narrow alert eye and bright iris. The beak hinge sits beneath the painted eye band. Keep the pointed gold crown behind the brow even at full elbow lift.

**Apply the printed palette.** Weatherfront shows a small white and gold raptor with dark indigo wing sections beneath a giant golden spirit. Put the direct gold trim at the casting landmark, leaving white head planes and dark wing joints exposed.

Shop pigment source `Weatherfront.png`, cell 3, counting left to right across each row of three, asset `74492043385346`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. chest `#F2CDBC` (168, 246) · gold shoulder `#EAB33C` (104, 222) · talon `#43364A` (174, 330). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Body carries the keel. WingL/R carry elbows, then wrists and primary fans. Put paired emission points at the leading elbow plates. Keep the shoulder armor on the proximal wing and crown on Head.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold a shallow V in hovering flight, making a small elbow adjustment on alternating sides. Let the short tail widen once when the breast tips down. |
| Travel | Start the downstroke with the shoulder and extend the wrist near its widest reach. Fold the outer flight feathers on the return while feet stay drawn into the belly. |
| Turn in both directions | Bank breast and near elbow together, angle the short tail across the turn and open the outer wrist to stop the roll. |
| Rest and recovery | For a missed press, fold both elbows before lifting the head. Recover from a steep dive by opening the tail, spreading the primaries and leveling the sternum. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Elbow brace · `S30ElbowBrace` · 0.15 s | 120° fan · 18-stud radius. Both elbows pull air down into a wide pressure front. | Raise both elbows above the sternum, draw them down together on the pressure front and relax the wrists after the breast passes the release angle. |
| E | Downburst press · `S30DownburstPress` · 0.39 s | Disc · 17-stud radius. A descending air column flattens against the floor and spreads across its base. | Cup the wings around the descending column, drive both elbows beneath the keel and spread the primaries as the pressure reaches the floor. |
| F | Ceiling drop · `S30CeilingDrop` · 0.29 s | Lane · 18 × 36 studs. A long pocket of compressed air forms overhead and falls along the lane. | Flatten the body beneath the loaded overhead pocket, angle the elbows forward to tip it downrange and trail the feet as it falls. |
| R | Pressure reversal · `S30PressureReversal` · 0.38 s | Disc · 16-stud radius. Air lifts over the field and immediately slams back down through it. | Climb through an opening upstroke, roll the wrists over for the descending stroke and arrest the plunge with the tail. |
| Q | Collapsed sky · `S30CollapsedSky` · 0.49 s | Disc · 21-stud radius. Three stepped altitude layers descend one after another, each reaching the full ground footprint. | Ratchet the shoulders through three decreasing heights with distinct wrist checks on the accepted beats. Tuck the talons throughout and flare the short tail on the final arrest. |

**Lookalike comparison.** S54 Typhoon carries longer narrow wings with two curled tips per side. Downburst reads through a shorter, muscular arm and a triangular outer hand. [Compare S54 Typhoon](#S54)

**Play acceptance for this ID.** Frame both wing roots beside Typhoon and scrub the compression release. Reject a straight bar from neck to wingtip or the gold spirit incorporated as a second physical bird.

<a id="S31"></a>

### S31 · Blueflash

*Common Eastern Firefly · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S31) · [Animal reference · Photinus pyralis](https://www.inaturalist.org/photos/4202184) · [Actual shop print · cell 4](../../../storefront/paid-pets/Weatherfront.png) · [Illustrated sheet](pet-rebuild-handoff.html#S31)

**Starting condition.** The firefly reads as a box on six rods. Pale dorsal fins are prominent while the rear fails to show a separate lantern bulb.

**Target silhouette.** Read the firefly as a small thorax ahead of a long segmented abdomen with a conspicuous terminal lantern. Its two real wing pairs are rigid wing cases plus one pair of flight wings.

**Scale and clearance.** Authored neutral envelope 4.8 × 4.8 × 7.1 studs (width × height × length). Current recipe form `beetle` and release family `lantern`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Set a compact dark-blue thorax between bead head and abdomen. Build the rear lamp as a pear of five widening then narrowing rings around a bright cyan core. A dark hinge collar separates lamp and body. Carry Weatherfront's gold trim along the case edges and lilac across the pale flight membranes.

**Construct and attach the appendages.** Bind three pairs of fine legs at distinct thoracic positions. Rotate each case outward on its own shoulder hinge. A separate translucent flight wing unfolds underneath with a raised leading vein and a tapered outer cell. Split the antennae from two visible roots.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://81424417406652`. Carry the firefly's dark eye surrounds, tiny highlights and luminous blue face panel on its unique decal. Keep antenna roots above it and the gold brow behind its forward plane.

**Apply the printed palette.** Weatherfront shows a small dark indigo firefly with pale cyan face, translucent-looking blue/pink wings and gold collar and head hardware. Its violet giant belongs in the scenic/effect layer.

Shop pigment source `Weatherfront.png`, cell 4, counting left to right across each row of three, asset `74492043385346`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. face `#8DDCF8` (219, 242) · wing `#C0ADF8` (78, 202) · thorax `#483583` (142, 262). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent abdomen and rear lamp to Tail at the thoracic joint. Make WingCaseL/R and FlightWingL/R siblings under the thorax so the cases can hold open while the membranes beat. The socket belongs to the terminal lamp.

Current world passive targets to verify after the rebuild. Aura `Body/Dorsal Power Fin@top`. Trail `Body/Dorsal Power Fin@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock the lamp slightly below the abdomen while the wing cases stay parted. Probe with each antenna on a different beat and let the lamp brightness belong to the existing art layer. |
| Travel | Start the hover on vibrating membranes with fixed open cases, then shorten the beat during coasting. Trail all six feet without pairing them into three silhouettes. |
| Turn in both directions | Lead the yaw with the antennae, bank the thorax and swing the lantern around the outer radius until it clears the wing edge. |
| Rest and recovery | Fold the membranes under the cases in that order on landing. On interruption bring the lamp back under the rear hinge before the next flash. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Lantern snap · `S31LanternSnap` · 0.08 s | Disc · 13-stud radius. A single floating spark blooms into a large flash centered at its release point. | Pitch the abdomen up toward the flank, hold the rear lens clear of the cover and snap it forward on flash release before damping the recoil. |
| E | Beacon rail · `S31BeaconRail` · 0.3 s | Lane · 18 × 36 studs. The lantern leaves a row of suspended lights. They flare in sequence from rear to front across a broad strip. | Aim the lamp down the rail, hold a stable low sweep as its beacons seed and swing it level when the last exposure fires. |
| F | Blackout blink · `S31BlackoutBlink` · 0.19 s | Disc · 14-stud radius. The lantern cuts out. A single afterimage swells across the patch one beat later. | Lower the abdomen and fold the wings at the blackout beat. Reopen the membranes ahead of the delayed flash and let the lamp tip settle last. |
| R | Double exposure flash · `S31DoubleExposureFlash` · 0.29 s | 120° fan · 20-stud radius. Two staggered flash fans reveal successive silhouettes of the same moving area. | Yaw the lamp to the near side for the first exposure and across to the far side for the second, with one pause between the two bearings. |
| Q | Night display · `S31NightDisplay` · 0.48 s | Disc · 21-stud radius. Clusters of small light seeds burst at different heights over one shared large field. | Raise the lantern over the thorax while seeding the field, dip it through successive burst heights and close the cases only after the final cluster. |

**Lookalike comparison.** L16 Foilwing has four exposed long wings and a rod abdomen. Blueflash needs raised covers above two membranes and a lamp that visibly broadens at the rear. [Compare L16 Foilwing](#L16)

**Play acceptance for this ID.** Capture rear three-quarter with the lamp dark and effects hidden. Reject a lamp shaped as a small light tile or a membrane that disappears behind its cover at full spread.

<a id="S32"></a>

### S32 · Faultline

*European Mole · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S32) · [Animal reference · Talpa europaea](https://www.inaturalist.org/photos/79276172) · [Illustrated sheet](pet-rebuild-handoff.html#S32)

**Starting condition.** The forearm braces stand out, but their blunt rectangular ends suggest cuffs. The dark side hides the mole’s low rounded body.

**Target silhouette.** Set the European mole's short, velvety body behind a tapering snout. The broad digging palms face outward beyond the shoulders and are the widest feature in front.

**Scale and clearance.** Authored neutral envelope 5.9 × 4.4 × 7.2 studs (width × height × length). Current recipe form `mole` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step cocoa shoulder plates down to a low dark rump. Build a mound over the shoulder blades with a split amber seam between the two dorsal ridges. Taper the snout over three diminishing courses to a pink terminal pad.

**Construct and attach the appendages.** Build a short powerful humerus and an outward-turned wrist on each forearm. Fan five separate ivory claw tips across a slate palm. Rear feet remain small, narrow and tucked near the rump.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://97430669640214`. Keep the small dark mole eyes, pink muzzle markings and expression on its printed face. Put the anatomical nose projection below the printed eye line and carry the palm sweep outside the decal.

**Apply the printed palette.** Use mahogany and burgundy over the high mole back, lighter mauve on its nose and broad ivory digging claws. Leave a dark border between the paw and chest.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#7A3F3E` · `#20110E` · `#4A2B2B` · `#745D64` · `#F4CEB8`.

**Rig and moving release.** Articulate shoulder, elbow and outward wrist under each Fore group. Attach the socket to the striking palm center. Rear ankles and rump remain free of the shoulder mantle.

Current world passive targets to verify after the rebuild. Aura `Fore*/Braced Foreplate@out`. Trail `Fore*/Braced Foreplate@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Press one shovel into the floor then test the surface with the nose. The heavy shoulder ridge follows the pressure change after the wrist. |
| Travel | Shuffle with alternating short rear pushes as the forepaws paddle outward. Keep the belly low and the digging claws grazing the surface during the shove phase. |
| Turn in both directions | Brace the inside palm, rotate the nose beneath the shoulder ridge and sweep the outside shovel around the turn. |
| Rest and recovery | After a burrow rise, bring the nose up first, draw the palms back to the shoulders and set the claws widely before lifting the rump. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Shovel slap · `S32ShovelSlap` · 0.13 s | 120° fan · 18-stud radius. A spread palm shoves an underground fracture through the whole fan. | Cock the lead shovel outward, press its broad face through the fan on the ground beat and let the claws drag briefly before lifting. |
| E | Fault shove · `S32FaultShove` · 0.35 s | Lane · 18 × 36 studs. A fault travels downrange and raises both sides of the lane as it passes. | Bring both wrists against the chest, push the near claw forward to drive the fault and brace the opposite shoulder until the raised banks pass. |
| F | Blind tunnel · `S32BlindTunnel` · 0.24 s | Disc · 14-stud radius. A burrowing pressure trace travels unseen to the marked field and breaks the surface together. | Pull the head low between the palms, drive a compact digging stroke for the buried trace and open both shovels on emergence. |
| R | Offset fault · `S32OffsetFault` · 0.34 s | Lane · 20 × 40 studs. Two banks of ground slide in opposite directions, exposing a broad moving amber seam. | Load one shoulder higher than the other, shove the palms in opposite directions at the seam and recover with one staggered rear step. |
| Q | Epicenter · `S32Epicenter` · 0.48 s | Disc · 21-stud radius. The mole strikes with both palms and a buried rupture returns as three widening surface waves. | Spread both shovel faces to either side, strike the ground together and follow the three widening waves with small successive shoulder releases. |

**Lookalike comparison.** S21 Cragfist is a stockier wombat with square wrist shells. Faultline's outward palms, thin splayed digging blades and pointed nose must read beside it. [Compare S21 Cragfist](#S21)

**Play acceptance for this ID.** View a palm face-on at impact, then turn side-on. Rework if any neighboring claws fuse at follower distance or if the wrist stays vertical through the push.

<a id="S33"></a>

### S33 · Cairnshell

*Galápagos Giant Tortoise · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S33) · [Animal reference · Chelonoidis niger](https://www.inaturalist.org/photos/108080459) · [Actual shop print · cell 1](../../../storefront/paid-pets/CrownVault.png) · [Illustrated sheet](pet-rebuild-handoff.html#S33)

**Starting condition.** The cairn is recognizable as a stack. Its base sits on a square torso and the shell ends in a vertical side wall.

**Target silhouette.** Weight the giant tortoise through four elephantine legs under a broad dome. The Crown Vault portrait places real stone terraces, blue cloth and a low coronet on this living shell.

**Scale and clearance.** Authored neutral envelope 6.8 × 6.0 × 7.7 studs (width × height × length). Current recipe form `tortoise` and release family `shell`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Start with an oval shell skirt wider across the ribs than at either end. Stack broad keystone scutes above it. Offset three flattened stone tiers in alternate directions, the lowest spanning about 70% of the back. Carry sapphire cloth down the sides with a gilt border and leave room above the feet.

**Construct and attach the appendages.** Set bent forelegs and rear columns at four shell corners. End each foot in separate blunt toe plates. Build a short extending neck from overlapping rings, with the blunt beak beyond the shell rim.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://126958170288488`. Keep the steady dark eyes and mouth markings on the tortoise decal. Place the short beak support below its lower edge and the jeweled coronet above the forehead clear of the printed brows.

**Apply the printed palette.** Crown Vault shows warm limestone scutes, dark shell joints, royal-blue and gold cloth, blue gems and a gold crown. Keep the fountain’s green/blue water local to the upper basin or its effect.

Shop pigment source `CrownVault.png`, cell 1, counting left to right across each row of three, asset `112670737918003`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. shell stone `#AB989D` (136, 138) · cloak `#241C62` (110, 206) · neck `#AD6B1F` (210, 258). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent the shell skirt to Body and terrace pivots to the shell top. Locate the cast lip above the front shell edge. Neck and Head extend under that lip independently of the stack.

Current world passive targets to verify after the rebuild. Aura `Body/Stepped Carapace Band@top`. Trail `Body/Stepped Carapace Band@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift the shell through one slow breath while the head extends to look around. Settle the three terraces in order from bottom upward with very small angular changes. |
| Travel | Use deliberate alternating diagonal footfalls. Roll the mass a little toward the supporting pair and let the blue skirt graze the upper thighs. |
| Turn in both directions | Take the inside forefoot off the floor for a small step, swing the shell toward it and let the outside hind foot bring the terraces back over the center. |
| Rest and recovery | Retract the face partly beneath the shell under threat. Recover from a cast by leveling the lowest tier, then the middle and upper tier before the next step. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Scute drive · `S33ScuteDrive` · 0.17 s | 120° fan · 18-stud radius. The lowest cairn stone hovers forward and presses an invisible broad plane into the fan. | Set the forefeet wide, lift the front lip of the lowest scute into the fan and draw that edge home as the neck retracts. |
| E | Cairn circle · `S33CairnCircle` · 0.34 s | Disc · 17-stud radius. Three levitating scutes orbit a marked field, then settle to drive pressure through its interior. | Sink the four legs under the shell and cant each physical tier toward its orbit. Level all three as their projected scutes settle onto the field. |
| F | Counterweight · `S33Counterweight` · 0.29 s | Lane · 18 × 36 studs. Lifting the rear stone forces a matched broad stone plane down the lane. | Raise the rear tier, dip the front shell lip to press the matched plane and take weight back through the rear feet as it passes. |
| R | Stack collapse · `S33StackCollapse` · 0.37 s | Disc · 16-stud radius. The three stones fall in order through the same large area and return to the shell. | Shorten the neck, lower the upper, middle and lower scute in order on the fall and restack them from the base after the response. |
| Q | Unbalanced orbit · `S33UnbalancedOrbit` · 0.48 s | Disc · 21-stud radius. The cairn tilts, releasing three eccentric stone orbits that each cross the whole field. | Lean the shell onto one diagonal pair, tilt the three tiers on differing axes and correct the list with a deliberate outside step. |

**Lookalike comparison.** S12 Tideshell has a flatter overlapping skirt. Cairnshell should show a higher dome carrying three separate offset decks with clear side gaps. [Compare S12 Tideshell](#S12)

**Play acceptance for this ID.** Check in a populated pen at low angle and bow while walking. Fail the stack if it reads as one rectangular tower, or its bottom tier blocks the emerging face.

<a id="S34"></a>

### S34 · Beacorn

*Gemsbok · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S34) · [Animal reference · Oryx gazella](https://www.inaturalist.org/photos/150081877) · [Actual shop print · cell 3](../../../storefront/paid-pets/CanopySignal.png) · [Illustrated sheet](pet-rebuild-handoff.html#S34)

**Starting condition.** The short horn pegs and square body share Rainlope’s shape. The gemsbok’s long straight horns are missing from the outline.

**Target silhouette.** The gemsbok carries two very long nearly straight horns on a high head over a slim barrel. Its black-and-green canopy hood frames the horn bases and striped muzzle.

**Scale and clearance.** Authored neutral envelope 4.8 × 8.1 × 7.2 studs (width × height × length). Current recipe form `gazelle` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Use a deep sternum between the front legs, a flared shoulder above it, then reduce belly width by roughly a third before rebuilding the hips. Lay dark collar plates across the withers and narrow acid-green edging around the armor.

**Construct and attach the appendages.** Set ears horizontally outside the shafts. Build each horn in five tapering segments with broad lower collars, narrow upper bands and separate caps. Slim legs pass through distinct carpal and hock breaks to split hooves.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://74302216686408`. Paint the gemsbok's bold black-and-cream face stripes on its unique decal and set the eye seal high on the hood. Leave a clear opening between hood cheeks and the printed muzzle.

**Apply the printed palette.** Canopy Signal shows a sand-brown oryx with a pale muzzle, dark face stripes and dark horns. Preserve black shoulder armor, thin acid-green trim and one conspicuous green eye motif.

Shop pigment source `CanopySignal.png`, cell 3, counting left to right across each row of three, asset `73310586910334`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. flank `#6F544F` (75, 266) · face `#BDA49F` (216, 178) · shoulder armor `#313238` (117, 178). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Attach both horn chains to Head, route paired sockets to the caps and preserve an axial center between them. Let the hood armor follow the skull while shoulder panels rise with the foreleg.

Current world passive targets to verify after the rebuild. Aura `Horn*/Horn Root@top`. Trail `Horn*/Horn Tip@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold the long horns nearly still. Swivel one ear toward a sound, then tilt the muzzle a few degrees while the straight shafts describe parallel arcs. |
| Travel | Drive a high narrow trot through the shoulders. Keep the horn shafts aligned with the head as the forelegs reach into two independent hoof lanes. |
| Turn in both directions | Check the inside forefoot, look toward the new bearing and let the outer horn describe a larger arc while the hindquarters step around. |
| Rest and recovery | After recoil, bring the horns back above the shoulders in one measured lift and alternate ear positions before relaxing the stance. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Beacon tap · `S34BeaconTap` · 0.09 s | 120° fan · 18-stud radius. Twin horn transmitters sweep a bright radio front across the fan. | Pull the muzzle slightly inward, then sweep the two cap tips level through the broadcast fan and pause nose-forward. |
| E | Twin-mast arc · `S34TwinMastArc` · 0.37 s | Lane · 18 × 36 studs. The horns establish two reference masts. A standing electrical curtain sweeps the space between them. | Lift both shafts to establish the masts, turn the head broadside through their standing curtain and check the turn at the far bearing. |
| F | Signal loss · `S34SignalLoss` · 0.2 s | Disc · 14-stud radius. A beacon goes dark and its stored field collapses inward over the footprint. | Dip one horn while the opposite tip stays high. Freeze the dimmed bearing at collapse, then restore the pair to level together. |
| R | Bearing sweep · `S34BearingSweep` · 0.33 s | Disc · 17-stud radius. The horn tips counterrotate two broad scanning lobes across the marked disc. | Wind the head across one shoulder, reverse it across the other on the bearing change and let the two cap arcs settle in parallel. |
| Q | Beacon array · `S34BeaconArray` · 0.47 s | Disc · 21-stud radius. Four temporary masts surround the field. Their overlapping broadcasts pulse through its interior. | Set four distinct bearings with compact head changes, keep the forelegs planted for the array pulse and lower the horns only once the final bearing fixes. |

**Lookalike comparison.** S20 Rainlope has swept horns and a trailing scarf mane. View Beacorn from behind so its long straight banded pair and outspread ears identify it. [Compare S20 Rainlope](#S20)

**Play acceptance for this ID.** Turn the head twenty to thirty degrees and check both horn caps against the hood and two separate hooves. Reject a merged spear silhouette or a bell-shaped horn terminal.

<a id="S35"></a>

### S35 · Snowdial

*Alpine Ibex · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S35) · [Animal reference · Capra ibex](https://www.inaturalist.org/photos/169926747) · [Illustrated sheet](pet-rebuild-handoff.html#S35)

**Starting condition.** Snowdial’s two open horn arcs are readable from the side. The torso beneath is a square-sided box on slender poles.

**Target silhouette.** Build the Alpine ibex around a stocky sloping shoulder, compact body and two backward recurved horns. Keep daylight inside both horn arcs above the pale beard.

**Scale and clearance.** Authored neutral envelope 5.5 × 8.0 × 7.3 studs (width × height × length). Current recipe form `ibex` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Broaden the rib courses nearest the withers, step into a short loin and finish in strong rounded haunch plates. Use graphite for the coat, warm gray for the flanks and a pale beard dropping between shoulders.

**Construct and attach the appendages.** Give each horn a thick squared base, a curved run of narrowing wedges and three raised growth collars. Place the silver dial in the near hub. The distal horn sweeps away from its ear. Finish the strong ankles with split hooves.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://75369140472766`. Print the broad nasal stripe, alert eyes and stern expression on the ibex decal. The lower beard can project beneath the carrier. Keep the near horn hub behind the printed temple.

**Apply the printed palette.** Use dark warm-grey coat, cream beard, pale lower legs and grey-blue ridged horns. The two horn coils should hold distinct light and shadow through the rear view.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#594752` · `#F9E1D0` · `#8F757E` · `#2F252B` · `#110D10`.

**Rig and moving release.** Head drives both horn bases. Each anatomic arc stays rigid at the hub with indexed collar controls. Join paired horn sockets at the correct side of the head when aiming.

Current world passive targets to verify after the rebuild. Aura `Horn*/Ridge Dial@out`. Trail `Horn*/Ridge Dial@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rest unevenly as on a rock shelf, rotate the head to expose the near dial and stop with a deliberately quiet beard sway. |
| Travel | Bound in short arcs. Let the forefeet find the surface before unfolding the rear hocks, keeping both heavy horns stable through the landing. |
| Turn in both directions | Use one uphill forehoof as a pivot, move the chin across the chest and counter the heavy horn sweep by shifting the haunches outward. |
| Rest and recovery | Catch a missed strike on the front pair. Let the beard swing through before the recurved horns return to their resting angle. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Dial chip · `S35DialChip` · 0.12 s | 120° fan · 18-stud radius. One horn notch turns and sheds a wide fan of frost chips. | Dip the heavy horn past the near shoulder, click the foremost collar across the release angle and arrest the head on the far forehoof. |
| E | Snowclock · `S35Snowclock` · 0.35 s | Disc · 16-stud radius. The horn indexes a marked patch into three sectors. A cold hand sweeps each sector in order. | Square the front hooves, move the head through three indexed stops and let the dial hand complete each sector before the next stop. |
| F | Quarter turn · `S35QuarterTurn` · 0.26 s | Lane · 18 × 36 studs. A dial click sets a slab of cold on edge and rolls it through the lane. | Lower the horn shaft toward the lane, quarter-turn the hub and lift the head behind the released edge-on slab. |
| R | Paused winter · `S35PausedWinter` · 0.35 s | Disc · 17-stud radius. The ibex holds a frost front at the edge, then releases it through the field on a second click. | Hold the woolly brow low at the first click, maintain the suspended front, then snap the horn upward on the second click. |
| Q | Last hour · `S35LastHour` · 0.48 s | Disc · 21-stud radius. All horn notches align and three large cold fronts sweep the dial at different speeds. | Draw the three collars into alignment, bring the hub into profile and let the neck ease through the three differently paced sweeps. |

**Lookalike comparison.** S34 Beacorn has almost straight narrow masts. In a side silhouette, Snowdial needs a circular aperture inside a thick ridged arc and a projecting beard below. [Compare S34 Beacorn](#S34)

**Play acceptance for this ID.** Show the near hub in profile at maximum head yaw. Rebuild if a collar bridges the horn opening or if the tip cuts into an ear.

<a id="S36"></a>

### S36 · Sirocco

*Greater Roadrunner · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S36) · [Animal reference · Geococcyx californianus](https://www.inaturalist.org/photos/243403713) · [Actual shop print · cell 2](../../../storefront/paid-pets/Weatherfront.png) · [Illustrated sheet](pet-rebuild-handoff.html#S36)

**Starting condition.** The roadrunner stands upright like the perched birds. Its bill is a rectangular projection, and its shortened rear assembly gives little counterbalance.

**Target silhouette.** Give the greater roadrunner a nearly horizontal body between a straight thrusting bill and a fan tail carrying roughly two-fifths of its side length. Tall running legs should lift the body clear of the extended fan.

**Scale and clearance.** Authored neutral envelope 5.6 × 6.5 × 8.1 studs (width × height × length). Current recipe form `runner` and release family `heel`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Pitch the breast forward beneath a swept crest, inset the narrow ribs and slim the rump into a long shingled tail. Use sand and cream on the body, cobalt at the shoulder and vivid magenta crest and tail accents from the Weatherfront body.

**Construct and attach the appendages.** Build the leg from thigh, high hock, slender tarsus and long toes arranged two forward and two backward. Put the small spur on the outside of the heel. Fold the short wing at the elbow against the flank.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://75684732900026`. Give the bird a pointed, intent eye and dark mask on its decal. Set the long narrow bill below its eye line and the rose crest behind it so the running head remains legible side-on.

**Apply the printed palette.** Weatherfront shows a small cobalt running bird with cream breast, dark feet and scarlet/magenta cap and tail accents. Keep the large magenta echo separate from the physical crest.

Shop pigment source `Weatherfront.png`, cell 2, counting left to right across each row of three, asset `74492043385346`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. blue head `#33368B` (222, 190) · throat `#FACE97` (219, 238) · wing `#333787` (165, 230). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** LegR drives the striking heel through hock and toe roll. Attach Tail to the rump, split its fan and let Crest bend independently. The spur socket follows the outside heel.

Current world passive targets to verify after the rebuild. Aura `Leg*/Heel@out`. Trail `Leg*/Heel@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Pause with one toe lifted. Flick the crest back as the horizontal tail rises a little, then settle the toe without lifting the entire breast. |
| Travel | Push off through the rear toes, fold the recovering hock tightly under the body and reach the other foot forward. The long tail extends level through acceleration. |
| Turn in both directions | Tip the crest into the turn and swing the fan outward as a counterweight. Shorten the inside step and keep the outer spur clear of the tail. |
| Rest and recovery | After a long kick, extend the tail forward-relative to the pitched torso to brake the roll. Replace the striking foot under the hip before returning to a run. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Spur kick · `S36SpurKick` · 0.13 s | 120° fan · 18-stud radius. A heel spur shears a fan of loose sand into a low sheet. | Draw the striking heel high, shear it backward along the sand front and unfold the long toes after the spur passes the launch point. |
| E | Sirocco wheel · `S36SiroccoWheel` · 0.34 s | Lane · 18 × 36 studs. A rotating sand wheel travels down the lane, shedding broad ridges at ground level. | Kick a sand wheel free with a circular hock motion. Run two short recovery steps along its axis while the tail keeps the body level. |
| F | Granular sink · `S36GranularSink` · 0.25 s | Disc · 14-stud radius. Sand loosens across a marked patch and packs hard again under every occupant. | Brake over the marked patch, press the outer heel down to compact it and lift all four toes free as the ground tightens. |
| R | Dune exchange · `S36DuneExchange` · 0.34 s | Lane · 20 × 40 studs. Two low dunes trade places and sweep the entire corridor in opposite directions. | Swing the heel outward for the first dune, plant and reverse the torso to send the second pass back across the lane. |
| Q | Hourglass run · `S36HourglassRun` · 0.49 s | Disc · 21-stud radius. The bird drains a shallow sand basin and refills it through an overhead curtain. | Lengthen the running stride around the basin, draw the heel up against the falling curtain and spread the tail wide to leave the last pass balanced. |

**Lookalike comparison.** L08 Dawnchime carries a high chest, a comb and arched sickle feathers. Sirocco needs a horizontal running spine, higher exposed hocks, a long flat fan and a swept crest when both birds fold their wings. [Compare L08 Dawnchime](#L08)

**Play acceptance for this ID.** Trace all four toes at a side stepping pose and hold the passing foot under the lowest tail feather. Reject a kick that intersects the tail or a body pitched upright like a perched bird.

<a id="S37"></a>

### S37 · Atlasback

*Hercules beetle · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S37) · [Animal reference · Dynastes hercules](https://www.inaturalist.org/photos/18333696) · [Illustrated sheet](pet-rebuild-handoff.html#S37)

**Starting condition.** Atlasback shares the thin six-leg frame. Two small brow prongs and a flat back do little to suggest a Hercules beetle.

**Target silhouette.** Shape a Hercules beetle with tall paired wing cases behind a compact thorax and an unmistakable open pincer between a long upper thoracic horn and a shorter opposing head horn.

**Scale and clearance.** Authored neutral envelope 6.3 × 5.2 × 7.3 studs (width × height × length). Current recipe form `beetle` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Raise two warm bronze cases from a dark oval belly and leave an unbroken center seam. Crown the thorax just behind the head so the upper tine rises above the eye plane. Keep each horn's inner edge concave.

**Construct and attach the appendages.** Attach three pairs of legs to the thorax. Give each a short stout femur, a longer angled shin and a forked terminal foot. Use tapered wedge courses to curve the upper horn over the shorter lower tine.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://96896991304369`. Keep the small side-set eye and charcoal face markings printed on its own carrier. The lower horn begins under the printed face and the upper horn has an independent overhead root.

**Apply the printed palette.** Use warm bronze over the hard wing covers, almost black underbody and legs, and a dark reddish-brown horn with a lighter raised rim.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#473742` · `#C97826` · `#0E070A` · `#824A21` · `#2B1C20`.

**Rig and moving release.** Separate Body/Thorax/UpperHorn from Head/LowerHorn so the opposing tines can close. Keep the head family and leading socket working on the visible bite point. Split the two wing cases at their own hinges.

Current world passive targets to verify after the rebuild. Aura `Body/Species Panel spade@pair`. Trail `Body/Species Panel spade@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Test the jaws with a small open-and-close movement. Let the antennae tap the air as the two bronze shells remain tightly shut. |
| Travel | Advance in alternating insect tripods. Bring each near foot forward around the horn's shadow while the abdomen rides low and steady. |
| Turn in both directions | Keep the inner forefoot planted, swing the opposite middle foot wide and change direction before raising the horn tip over the new route. |
| Rest and recovery | Unbrace the front tripod, ease the upper tine away from the head horn and close the wing cases along their seam after a lift. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Spade nudge · `S37SpadeNudge` · 0.15 s | 120° fan · 18-stud radius. The head horn pries up linked bronze panels across a wide fan. | Wedge the lower tine under the first panel, clamp the upper tine toward it and lift with the neck before spreading the two surfaces again. |
| E | Atlas heave · `S37AtlasHeave` · 0.39 s | Lane · 18 × 36 studs. The wing cases split to deploy a broad lifting surface that rolls the length of the corridor. | Sink the thorax against six legs, open both cases, drive the upper horn upward under the moving load and close the covers as the lane clears. |
| F | False floor · `S37FalseFloor` · 0.27 s | Disc · 14-stud radius. A concealed plate spreads beneath the field and tilts upward in one motion. | Drop the horn flat over the concealed floor. Hold the jaws nearly closed, then rock them upward in one short lifting motion. |
| R | Cantilever · `S37Cantilever` · 0.37 s | 120° fan · 20-stud radius. Three linked armor sections unfold from the horn into a sweeping lever. | Brace the opposite tripod, arc the upper tine outward as three lever sections unfold and let the lower tine support the end of the sweep. |
| Q | Shoulder the sky · `S37ShoulderTheSky` · 0.49 s | Disc · 21-stud radius. Six supports brace around the field before a single roof plate descends across it. | Plant the six feet well apart, lower the horn under the overhead load and rise through the thorax at release before easing off the forelegs. |

**Lookalike comparison.** S31 Blueflash has a lantern and membrane wings. Atlasback must read through the long dark pincer opening even if the warm covers are seen edge-on. [Compare S31 Blueflash](#S31)

**Play acceptance for this ID.** Take a low side view with all deployed effects hidden. Reject if the tines form one solid ram, if the upper horn moves with the mandible, or if only four feet remain readable.

<a id="S38"></a>

### S38 · Chimecrest

*Red-crowned Crane · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S38) · [Animal reference · Grus japonensis](https://www.inaturalist.org/photos/102480851) · [Actual shop print · cell 4](../../../storefront/paid-pets/CanopySignal.png) · [Illustrated sheet](pet-rebuild-handoff.html#S38)

**Starting condition.** The crane’s head rises almost directly from a block breast. Its legs are thin, and the throat pendants disappear in profile.

**Target silhouette.** Build the red-crowned crane tall on two long straight legs, with an S-curved neck carrying three pendants below a long bill. The Canopy illustration spreads white and red wings around a separate green eye.

**Scale and clearance.** Authored neutral envelope 5.0 × 8.3 × 6.3 studs (width × height × length). Current recipe form `crane` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Lift a light oval torso well above the hocks and taper it into black rear flight feathers. Step the lower neck back before the upper neck extends to the bill. Mount gilt throat hardware on a dark chest opening.

**Construct and attach the appendages.** Stagger three freely hanging plates along the throat. Build each wing from a weighty white inner fan and long red-and-black outer feathers. Finish each long leg with slender spreading toes and a small hind toe.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://120368049553507`. Print the red crown patch, eye stripe and fine eye line on the crane decal. Extend the bill below the eye band. Place the golden crest behind the face and keep the suspended eye effect outside the physical head.

**Apply the printed palette.** Canopy Signal shows a white crane, red throat/wing ends, black feathers, a sun-gold crown and a dark tabard with lime-green tracery. Preserve the white and red when wings fold.

Shop pigment source `CanopySignal.png`, cell 4, counting left to right across each row of three, asset `73310586910334`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. near wing `#DED1E2` (82, 206) · gold crest `#ECBD40` (98, 106) · red throat `#CB2A27` (133, 166). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Rig three neck controls between chest and Head. FaceJaw drives the bill and throat release while individual pendant hinges follow the supported neck course. Separate the wings from the pendant rig.

Current world passive targets to verify after the rebuild. Aura `Body/Neck Step@front`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock one pendant with a small throat dip, let the other two settle at different rates and rest occasionally on one leg with the toes folded up. |
| Travel | Walk with long measured steps and a quiet head, opening the neck slightly as the foot takes weight. Use a deep slow wing stroke in the flight pose. |
| Turn in both directions | Turn the head first. Let an S-bend travel down the neck while the near leg steps across and the pendant bank swings to the outside. |
| Rest and recovery | Draw the neck back into its S in two stages. Dampen the pendants from shortest to longest and return the folded foot to the floor. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Pendant tap · `S38PendantTap` · 0.13 s | 120° fan · 18-stud radius. One throat plate swings and its note paints a wide pearl arc. | Retract the upper neck, dip the beak to swing the front pendant through the note and return the chin just above the settling plate. |
| E | Three-chime peal · `S38ThreeChimePeal` · 0.37 s | Disc · 16-stud radius. Three swinging pendants paint distinct arcs at different heights before they sweep the same ground patch. | Move the three neck links through a slow wave to set the pendants swinging in sequence. Extend the throat on the final sounding arc. |
| F | Silent brush · `S38SilentBrush` · 0.25 s | Lane · 18 × 36 studs. The crane traces a translucent stroke with its neck and makes it flash across the lane on the next note. | Draw the head along an S-stroke with the beak level. Hold the traced endpoint, then dip the nearest pendant for its delayed flash. |
| R | Bell crossing · `S38BellCrossing` · 0.34 s | 120° fan · 20-stud radius. Two different pitches paint transverse sheets that cross the fan one after another. | Tilt the throat bank to one side for the first tone, extend across the opposite angle for the second and separate the two trains in recovery. |
| Q | Calligraphy of sound · `S38CalligraphyOfSound` · 0.48 s | Disc · 21-stud radius. The neck draws a continuous luminous stroke around the field. The final pendant makes the whole surface ring. | Guide the bill around the outer curve of the field, keep the neck supple through the continuous stroke and finish by sharply checking the last swinging pendant. |

**Lookalike comparison.** S39 Reedveil tucks its neck deeply and carries reed plumes over each shoulder. Chimecrest's three hanging plates, red crown and lifted white breast identify the crane. [Compare S39 Reedveil](#S39)

**Play acceptance for this ID.** Capture a throat-level three-quarter shot while the bill opens. Reject any frame in which a swinging pendant crosses the printed face or all three pendants overlap edge-on.

<a id="S39"></a>

### S39 · Reedveil

*Grey Heron · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S39) · [Animal reference · Ardea cinerea](https://www.inaturalist.org/photos/105024965) · [Actual shop print · cell 1](../../../storefront/paid-pets/CanopySignal.png) · [Illustrated sheet](pet-rebuild-handoff.html#S39)

**Starting condition.** Reedveil resembles Chimecrest with a different head ornament. The rear view shows a short wing fan and no clear folded heron neck.

**Target silhouette.** Give the gray heron a low, hunched shoulder with a folded S-neck visible above it. The golden spear bill reaches well past the dark Canopy shoulder armor.

**Scale and clearance.** Authored neutral envelope 4.8 × 8.0 × 6.8 studs (width × height × length). Current recipe form `crane` and release family `head`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the torso as a narrow hull sloping back toward the tail. Draw the pale lower neck backward into the mantle, then step the thinner upper neck forward again. Keep the throat visible between black-and-green shoulder caps.

**Construct and attach the appendages.** Put one shoulder sac beneath three overlapping gray reed plumes on each side. Separate the long toes into three forward and one rear ray. The folded flight feathers should trail lower than the shoulder sac.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://83428982225995`. Keep the sharp eye, lateral facial stripe and fine bill-base markings printed on the heron decal. Seat the green-crested helm behind the eye and mount the long upper bill below the stripe.

**Apply the printed palette.** Canopy Signal shows a grey-violet and white heron, long ochre bill, black hood and thin chartreuse embroidery. The glowing green eye on the shoulder is separate from its actual facial expression.

Shop pigment source `CanopySignal.png`, cell 1, counting left to right across each row of three, asset `73310586910334`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. folded wing `#76738C` (82, 254) · neck `#A691B0` (184, 130) · bill `#CF882D` (219, 82). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Build chest, neck root, elbow bend and Head as a chain. Nest FaceJaw inside Head and put the cast point at the bill tip. Each sac and its three plumes follow the corresponding shoulder.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold the heel high, look down the bill, then telescope the neck a short distance as though sighting a fish. One sac can swell while the far shoulder stays quiet. |
| Travel | Wade in long steps with the toes opening just before contact. Let the body overtake a momentarily stationary head, then move the head to its next sightline. |
| Turn in both directions | Move the bill into the new heading first, fold the upper neck around the inside shoulder and follow with an outside step that clears the reed plumes. |
| Rest and recovery | After the stab, gather the neck into its sheltered S. Release pressure from both sacs before letting the shoulder plumes lie flat again. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Reed spit · `S39ReedSpit` · 0.09 s | Disc · 13-stud radius. A bead from the bill plants a broad patch of reeds that bow outward together. | Load the S-bend, extend the bill in a short stabbing release and retract through the middle neck after the seed leaves the tip. |
| E | Fen curtain · `S39FenCurtain` · 0.37 s | Lane · 18 × 36 studs. Shoulder sacs fill and the beak plants a moving reed screen. Each row snaps upright across the lane. | Inflate both sacs enough to lift the feather covers, extend the bill to plant the reed screen and lay the covers back down as the lane stands up. |
| F | Filter bed · `S39FilterBed` · 0.26 s | Disc · 14-stud radius. Reeds draw colored mist down through the patch and release a second pulse from their roots. | Tuck the beak into the upper S as mist draws inward. Uncoil the lower neck first to pulse the filter bed and let the chin settle last. |
| R | Marsh fan · `S39MarshFan` · 0.32 s | 120° fan · 20-stud radius. The heron extends its neck and fans wet reeds across every part of the arc. | Lean the breast over the forward leg, sweep the extended bill across the marsh fan and fold it around the opposite shoulder. |
| Q | Rising fen · `S39RisingFen` · 0.47 s | Disc · 21-stud radius. Reeds grow into tiers across the field, then bend in succession as a final pressure wave passes. | Lift alternate shoulder plumes as the tiers build, extend through both neck bends for the final pressure wave and return to the one-legged lookout pose. |

**Lookalike comparison.** S38 Chimecrest stands more upright with three hanging pendants. Reedveil must show a tucked neck, six long shoulder plumes and a straight gold spear. [Compare S38 Chimecrest](#S38)

**Play acceptance for this ID.** Film from the side as the neck reaches and folds back. Reject a rigid vertical neck, a shoulder plume over the eye or a bill that ends inside the folded wing contour.

<a id="S40"></a>

### S40 · Vanetail

*Indian Grey Mongoose · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S40) · [Animal reference · Urva edwardsii](https://www.inaturalist.org/photos/31256883) · [Actual shop print · cell 2](../../../storefront/paid-pets/CanopySignal.png) · [Illustrated sheet](pet-rebuild-handoff.html#S40)

**Starting condition.** The mongoose differs little from Skyrush behind the head. The side is a flat wall and the tail vane is a short upturned tile.

**Target silhouette.** Give the Indian grey mongoose a low arched back, long waist and long banded tail with a broad blade at the end. The Canopy portrait weights the nearer forelimb with black armor and green edging.

**Scale and clearance.** Authored neutral envelope 4.3 × 4.4 × 8.0 studs (width × height × length). Current recipe form `weasel` and release family `tail`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the ribs in four short courses, pull the middle inside both elbow lines and widen into small haunches. Use warm gray-cinnamon over a pale underside. Let the shoulder armor project above and to one side of the ribs.

**Construct and attach the appendages.** Build short bent arms with dark clawed paws. Step the tail through a thick root, striped flexible shaft and thin broad vane around twice the depth of the shaft. Preserve a pale edge on the blade.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://114369696075577`. Print the dark mask, alert eyes and narrow muzzle markings on its dedicated decal. Low rounded ears and the forward edge of the shoulder crest sit behind its painted outline.

**Apply the printed palette.** Canopy Signal shows a brown and cream mustelid beneath black equipment, with olive-lime edges and a luminous shoulder emblem. Keep the muzzle/forehead tan and expose the ringed tail.

Shop pigment source `CanopySignal.png`, cell 2, counting left to right across each row of three, asset `73310586910334`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. muzzle `#C3A69B` (254, 158) · forearm `#3F382D` (165, 226) · dark armor `#33363B` (139, 162). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Arrange two spine controls ahead of Tail with three tail links to the vane tip. Attach the emitter to that tip and the heavy bracer to the corresponding forearm. Keep the arm free when the trunk twists.

Current world passive targets to verify after the rebuild. Aura `Body/Stepped Shoulder@top`. Trail `Tail/Raised Tail Vane@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Stand with the near wrist slightly advanced under its armor. Test the air with the muzzle and rotate the vane to reveal its thin edge, then settle. |
| Travel | Run close to the ground with diagonal contacts. Send a shallow traveling arch from shoulder to rump and keep the long vane trailing beyond the hind paws. |
| Turn in both directions | Plant the outside forepaw and carry the tail across the old direction as a rudder. The last tail link reverses only after the hips reach the new bearing. |
| Rest and recovery | When a sweep misses, check the blade on its edge, take a short counterstep with the armored forearm and unwind the tail from the root outward. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Vane flick · `S40VaneFlick` · 0.08 s | 120° fan · 18-stud radius. The tail rudder yaws abruptly and sweeps the wake across the whole fan. | Draw the blade broadside behind the hip, flick it across the outgoing fan on release and catch it edge-on past the trailing ankle. |
| E | Crosscut gale · `S40CrosscutGale` · 0.36 s | Lane · 18 × 36 studs. A hard S-turn sends a broad wake through the lane twice from different bearings. | Wind the spine into a hard S, whip the vane across the lane from one bearing, then cross back from the second and settle at the opposite rear quarter. |
| F | Wake capture · `S40WakeCapture` · 0.25 s | Disc · 14-stud radius. The vane catches a returning wake and spins it once through the entire disc. | Open the blade to catch the returning wake, pull it around one lateral circle and let the wrist on the inside anchor the finish. |
| R | Rudder stall · `S40RudderStall` · 0.34 s | 120° fan · 20-stud radius. A broad sheet of moving air stalls in the fan and rolls back against its travel. | Flatten the blade into the moving sheet, plant both front feet to stall it and roll the vane over for its backward travel. |
| Q | Weaving squall · `S40WeavingSquall` · 0.48 s | Lane · 22 × 44 studs. A long figure-eight pass pushes three alternating wake fronts across the same broad corridor. | Carry the vane through a figure eight behind both hips, change edge on each of the three sweeps and land the last stroke outside the hind feet. |

**Lookalike comparison.** S14 Skyrush has a tall upright terminal blade. Vanetail's broader, flatter lateral blade, striped shaft and armored low forelimb should identify it from behind. [Compare S14 Skyrush](#S14)

**Play acceptance for this ID.** Hold the broad side of the vane toward the camera at maximum turn. Reject if it hides inside the body, or its bracer moves with the shoulder despite the elbow bending.

<a id="S41"></a>

### S41 · Moontide

*Oceanic Manta Ray · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S41) · [Animal reference · Mobula birostris](https://www.inaturalist.org/photos/33852153) · [Illustrated sheet](pet-rebuild-handoff.html#S41)

**Starting condition.** The flat, wide stance is a start. A projecting box head and short rear leave the manta without a broad diamond leading edge or trailing whip.

**Target silhouette.** Spread the oceanic manta as a continuous midnight-blue diamond around a compact head. Two rolled cephalic lobes reach forward from the mouth gap, and a slender whip tail exits behind the wing roots.

**Scale and clearance.** Authored neutral envelope 8.8 × 3.5 × 8.6 studs (width × height × length). Current recipe form `ray` and release family `nose`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Use five low transverse body stations from blunt nose through wide mid-disc to narrow pelvic base. Step pearl belly plates inward beneath a darker dorsal canopy. Carry silver along the leading nose edges.

**Construct and attach the appendages.** Build each pectoral fin as a broad shoulder fan, an outboard panel and a narrowing lifted tip. Keep both cephalic lobes rolled separately with a gap around half a stud at the reference envelope. Taper a long unbranched tail from the rear.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://73559241945875`. Paint the calm side-set eyes and high-contrast markings on the species decal. Mount it on the front bridge, leaving the two rolled feeding lobes outside its eye region and its lower mouth interval visible.

**Apply the printed palette.** Use navy on the ray’s dorsal surface, pale silver on its underside and a cream/cyan edge at the swept fins. Preserve a dark continuous leading outline.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#252A4D` · `#C7C1CE` · `#99A1B8` · `#F6EFE7` · `#8092B1`.

**Rig and moving release.** FinL/R each carry an outer hinge and tip. Give the two head lobes independent rolls and keep their central nose socket between them. Tail flex follows the narrow pelvic root.

Current world passive targets to verify after the rebuild. Aura `FaceJaw/Muzzle Plane@pair`. Trail `Fin*/Leading Spar@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Float the wide disc with one slow crest passing from the pectoral roots to the tips. Gently roll and unroll one cephalic lobe on the return. |
| Travel | Send a broad traveling wave across the fins with relatively little deformation of the central disc. Point the tail down the prior path and let it catch up after the wing stroke. |
| Turn in both directions | Lift the far edge, depress the near edge and bank the whole disc. Start yaw at the cephalic lobes and allow the tail to trail outside the bank. |
| Rest and recovery | Unroll the lobes after exertion. Level the gliding disc from the roots outward so tips finish last and remain clear of the floor. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Lobe press · `S41LobePress` · 0.14 s | 120° fan · 18-stud radius. The mouth lobes lift a curved water surface and roll it forward as a fan. | Curl both mouth lobes above the gap, press the FinR leading edge through the rising front and relax the tips outward after passage. |
| E | Moontide bulwark · `S41MoontideBulwark` · 0.38 s | Disc · 17-stud radius. A high tide rises around the whole field then recedes through the center. | Raise both pectoral shoulders to cup the incoming tide, roll the tips down as water recedes through the center and return to a neutral disc. |
| F | Neap pull · `S41NeapPull` · 0.25 s | Lane · 18 × 36 studs. A shallow tide retreats along the full lane before the high front returns. | Fold the near tip back in retreat, angle both lobes down the lane and drive the broad leading edge forward on the returning tide. |
| R | Tilted tide · `S41TiltedTide` · 0.34 s | Disc · 16-stud radius. Banking one fin tilts the local water level so the broad tide sweeps sideways. | Hold one fin high and one low, shift pressure through the central disc at the sideways sweep and unwind the roll through the two outer panels. |
| Q | Spring tide · `S41SpringTide` · 0.46 s | Disc · 21-stud radius. Two crescent tides meet from opposite rims and lift the entire area in one surge. | Curl the leading edges into opposing crescents, draw both inward as the fronts meet and spread the fins level to ride out the surge. |

**Lookalike comparison.** L01 Stormray has a raised back-spine silhouette. Moontide should retain an uninterrupted smooth diamond, pale belly edge and paired rolled mouth lobes. [Compare L01 Stormray](#L01)

**Play acceptance for this ID.** Frame the ray from above and at a grazing side angle. Fail if a seam disconnects the fin from the head silhouette or a tip clips the floor at the steepest bank.

<a id="S42"></a>

### S42 · Meridart

*Barn Swallow · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S42) · [Animal reference · Hirundo rustica](https://www.inaturalist.org/photos/122469139) · [Actual shop print · cell 1](../../../storefront/paid-pets/NightSky.png) · [Illustrated sheet](pet-rebuild-handoff.html#S42)

**Starting condition.** The swallow shares the falcon’s blunt head and wing panels. The rear split is short and wide, so the tail fork vanishes head-on.

**Target silhouette.** Set the barn swallow's tiny breast between long swept wings and two elongated fork streamers. The Night Sky art gives it a vivid rust-red throat, navy back and buff underparts against Mars.

**Scale and clearance.** Authored neutral envelope 9.0 × 5.1 × 6.7 studs (width × height × length). Current recipe form `raptor` and release family `tail`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Deepen the breast at the sternum and rapidly taper the trunk to the rump. Face the folded tail roots with two dark outer rails and narrow brass accents that diverge with the fork.

**Construct and attach the appendages.** Shape each wing from a bent inner arm into a narrow pointed hand. Extend the two outer tail feathers beyond the middle feathers by about one-third of body length. Tuck two fine feet under the belly.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://138859247535528`. Carry the glossy dark eye and fine swallow mask on the decal against the red throat. The tiny bill should sit below the eye and project only slightly beyond the face.

**Apply the printed palette.** Night Sky shows cobalt on the swallow’s back and wings, a red throat and warm cream underside. Keep the Mars-like orange field in the art, separate from the plumage.

Shop pigment source `NightSky.png`, cell 1, counting left to right across each row of three, asset `71318936549140`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. blue back `#3B2739` (165, 154) · red throat `#DA1413` (222, 162) · breast `#E9A479` (168, 214). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Give each tail streamer its own hinge beneath Tail. Keep the outer-tip origins on the physical streamers. Wing shoulders drive wrists independently so a bank does not close the tail fork.

Current world passive targets to verify after the rebuild. Aura `Tail/Tail Root@top`. Trail `Tail/Forked Tail Tip@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold a shallow glide and make one brief head check to either side. Change the fork width slightly while the wings make short corrections. |
| Travel | Alternate a few sharp wrist-led wingbeats with long glides. Bring the tips almost together on recovery, then reopen their long swept outline without meeting the tail. |
| Turn in both directions | Drive a steep bank from the inside wingtip. Fan the outside tail streamer and leave the inside streamer narrow until the breast points along the new route. |
| Rest and recovery | Catch the turn by bringing the opposite wing slightly forward, reduce the fork flare and lower the feet only when settling into a perch. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Fork sweep · `S42ForkSweep` · 0.1 s | 120° fan · 18-stud radius. The tail streamers draw two routes that briefly touch. Air jumps the gap as a wide fan. | Draw the streamers apart, then sweep their tips nearly together across the fan and separate past the stroke. |
| E | Meridian gyre · `S42MeridianGyre` · 0.34 s | Lane · 18 × 36 studs. The bird folds its outbound and return routes together, sweeping the whole lane on each passage. | Bank out along the route, cross the two tail bearings at the fold and re-open the fork for the returning pass. |
| F | Short latitude · `S42ShortLatitude` · 0.28 s | Disc · 14-stud radius. The two tail tips mark distant points in one disc and fold the ground image between them. | Splay the two tips around the distant marks, pull both inward at the disc fold and glide on with the breast level. |
| R | Cross meridian · `S42CrossMeridian` · 0.35 s | Lane · 20 × 40 studs. Two flight paths intersect and transfer a full-width wake from one to the other. | Set one streamer low over the first meridian, roll the tail root to cross the second and snap the opposite streamer through the wake transfer. |
| Q | Pole shift · `S42PoleShift` · 0.47 s | Disc · 21-stud radius. Four displaced flight paths rotate around the field, then close the distance across its entire interior. | Circle the field with the fork wide, mark each displaced heading with the outer tip and close the long streamers parallel at the final approach. |

**Lookalike comparison.** S58 Galecrown also forks the tail. Meridart needs much longer thin streamers, a small smooth head and a red throat beneath pointed narrow wings. [Compare S58 Galecrown](#S58)

**Play acceptance for this ID.** Turn directly away with both trail and planet disabled. Rebuild if the background cannot be seen between the streamers or a feather begins at a wingtip.

<a id="S43"></a>

### S43 · Eclipsa

*Ocelot · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S43) · [Animal reference · Leopardus pardalis](https://www.inaturalist.org/photos/608548210) · [Actual shop print · cell 3](../../../storefront/paid-pets/NightSky.png) · [Illustrated sheet](pet-rebuild-handoff.html#S43)

**Starting condition.** The ocelot has Whiteout’s upright ears, squared flank and stub tail. The thick balancing tail and shoulder ring do little to distinguish it in either view.

**Target silhouette.** The Night Sky ocelot bounds on a compact athletic body with rounded ears, a thick curved counterweight tail and bold dark rosettes on warm honey fur.

**Scale and clearance.** Authored neutral envelope 4.8 × 6.1 × 7.9 studs (width × height × length). Current recipe form `lynx` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Form a deep front rib section, narrowed loin and rounded haunch. Wrap the near shoulder crescent to the rib curvature. Match the Jupiter card's amber, cream and dark copper placements and leave a pale muzzle and belly.

**Construct and attach the appendages.** Fit the stocky forelegs close under the shoulders. Split each broad feline paw into offset toes. Carry the tail through five bending sections tapering toward a curled dark tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://97131519238004`. Use a dedicated decal for the ocelot's clear eye markings, fine whisker dots and cream muzzle. Build rounded ears with thick bases, outside of the printed face area.

**Apply the printed palette.** Night Sky shows honey and tawny fur, dark rosettes and creamy muzzle and paws. Keep the coat distinctly lighter than Longnight’s with the effects hidden.

Shop pigment source `NightSky.png`, cell 3, counting left to right across each row of three, asset `71318936549140`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. forehead `#D2892B` (200, 158) · muzzle `#EDD1C0` (222, 198) · forepaw `#C5A570` (165, 290). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent the crescent to the near shoulder girdle. ForeR carries the striking wrist and claw origin. Separate spine, hips and tail links so the tail counterbalances a reaching wrist.

Current world passive targets to verify after the rebuild. Aura `Body/Species Panel eclipse@pair`. Trail `Tail/Tail Taper@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Settle over the toes, rotate one rounded ear and draw the tail into a relaxed curve behind the haunch. The shoulder mark rotates with breathing. |
| Travel | Bound with the forequarters leading and the hips drawn forward under the spine. Extend the tail opposite the raised leading paw. |
| Turn in both directions | Reach the inside forefoot across its old lane, direct the ears into the turn and let the tail hold a broad outer arc until the hips realign. |
| Rest and recovery | Retract the claws after a missed rake. Replace the lifted forefoot beneath the cropped crescent and let the tail curl upward at the end of the weight shift. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Eclipse claw · `S43EclipseClaw` · 0.1 s | 120° fan · 18-stud radius. The wrist pulls a crescent of shadow across the broad fan. | Draw the right wrist across the chest, roll the crescent toward the viewer and pull a sweeping claw past the release plane before the tail rights the torso. |
| E | Crescent fall · `S43CrescentFall` · 0.35 s | Disc · 16-stud radius. The shoulder marking occludes an imagined light over the field. A moving penumbra sweeps the floor twice. | Turn the marked shoulder into the imagined light, bow through the first crescent sweep and rise across the second. |
| F | Umbra edge · `S43UmbraEdge` · 0.24 s | Lane · 18 × 36 studs. A long hard shadow cuts across the lane, followed by its softer trailing edge. | Lower the forequarters, extend the wrist hard down the lane and carry the shoulder softly on after the claw has stopped. |
| R | Ring contact · `S43RingContact` · 0.36 s | Disc · 17-stud radius. Two discs of shadow overlap, then diverge to sweep the full marked patch. | Set the near shoulder high for the overlap, roll it past the far shoulder's bearing for separation and reopen the stance. |
| Q | Totality · `S43Totality` · 0.47 s | Disc · 21-stud radius. The eclipse closes over the entire field. A bright return stroke traces outward as the light reappears. | Crouch until the crescent turns away, cover the chest through totality and rake outward as light returns with a long tail-led counterturn. |

**Lookalike comparison.** S56 Longnight has heavier climbing paws and a shoulder mantle. Eclipsa should show smaller round ears, chestnut rosette chains and the single fitted eclipse shoulder. [Compare S56 Longnight](#S56)

**Play acceptance for this ID.** Cover the name and lighting effects at follower distance. Reject lynx-like tall ear tufts, a bobtail, or a flat circular plate floating ahead of the foreleg.

<a id="S44"></a>

### S44 · Zenith

*Common Loon · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S44) · [Animal reference · Gavia immer](https://www.inaturalist.org/photos/401884218) · [Actual shop print · cell 4](../../../storefront/paid-pets/NightSky.png) · [Illustrated sheet](pet-rebuild-handoff.html#S44)

**Starting condition.** The loon has a high flat-sided body and oversized square head. The bill and wing tips project, but there is little neck between them.

**Target silhouette.** Float the common loon low on an oval hull, with a black head, straight dagger bill and bright white neck band carrying the outline above the waterline.

**Scale and clearance.** Authored neutral envelope 4.7 × 5.9 × 7.2 studs (width × height × length). Current recipe form `loon` and release family `head`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Use short low hull courses that widen through the ribs and pinch toward the tail. Lay cream underbody plates below a navy checker-backed mantle. In the Night Sky print, black-and-white collar marks remain brighter than the blue scene.

**Construct and attach the appendages.** Fix the legs toward the rear as on a diver. Build narrow webbed feet that fold along the tail when afloat. Give folded wings separate dark coverts, spotted upper tiles and a pale ventral edge when opened.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://123239372684312`. Keep the loon's ruby eye, dark face and slim pale bill boundary on its own decal. The independent lower bill pivots beneath the painted eye and clears all three neck bands.

**Apply the printed palette.** Night Sky shows a dark indigo loon neck and back with white collar bars, pale flank and discrete white back markings. Keep the blue wind field separate from the animal.

Shop pigment source `NightSky.png`, cell 4, counting left to right across each row of three, asset `71318936549140`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. neck `#1D1C2C` (226, 190) · light flank `#B09C9C` (184, 266) · wing `#373140` (120, 238). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Rig a lower neck that rises from the front of the hull, Head above it, and FaceJaw at the bill hinge. Set the release at the tip. Put each webbed foot on a separate aft leg.

Current world passive targets to verify after the rebuild. Aura `Body/Neck Step@front`. Trail `Tail/Tail Taper@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Let the planted hull ride a shallow bob while the neck stays upright to scan. Rotate the head over the shoulder to reveal white collar between head and back. |
| Travel | Alternate backward foot strokes below the body while the front remains quiet. Open and close the webbing through the return instead of walking on the water. |
| Turn in both directions | Skid the rear hull gently outward, spread the outside web and tuck the inside foot. Turn the bill level along the new waterline. |
| Rest and recovery | After a call, lower the bill and neck in sequence. Let the stream of motion leave through the tail and fold both feet near the stern. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Waterline call · `S44WaterlineCall` · 0.13 s | 120° fan · 18-stud radius. The level bill sends a shallow sound front skimming across the whole fan. | Lower the bill precisely level with the waterline, open it through the first shallow front and settle the throat without dipping the nose. |
| E | Zenith sounding · `S44ZenithSounding` · 0.35 s | Disc · 16-stud radius. The first call travels low and the reflected call returns overhead. Both sweep the occupied patch. | Aim the first call low, stretch the white-banded neck for the overhead reply and let the hull ride out the answering pulse. |
| F | Shore reply · `S44ShoreReply` · 0.22 s | Lane · 18 × 36 studs. A call reaches a projected far shore and the return travels back down the full lane. | Point the bill toward the far shore, hold the gullet open for the outgoing call and draw the head back along the returning lane. |
| R | Split horizon · `S44SplitHorizon` · 0.35 s | 120° fan · 20-stud radius. The loon lifts its neck midway through the call and two broad wave heights cross the fan. | Begin the first note with the neck compressed. Lift the upper neck midway through the second tone, keeping the lower jaw clear of the collar. |
| Q | Stillwater answer · `S44StillwaterAnswer` · 0.46 s | Disc · 21-stud radius. Water appears perfectly still until several reflected calls return as tall arcs through the disc. | Keep the hull almost motionless, raise the bill for successive reflected arcs and quietly fold the lower bill as the last ring dissipates. |

**Lookalike comparison.** S24 Floeglide is another black-and-white diving bird. From the side, Zenith has a longer low hull, a slim straight bill and white neck bands. Floeglide shows a deep triangular bill and compact belly. [Compare S24 Floeglide](#S24)

**Play acceptance for this ID.** Hold a low side angle through the loudest open-bill call. Reject if the lower bill clips the white bands or if the feet project like supporting land legs.

<a id="S45"></a>

### S45 · Starlace

*European Eel · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S45) · [Animal reference · Anguilla anguilla](https://www.inaturalist.org/photos/21512695) · [Actual shop print · cell 2](../../../storefront/paid-pets/NightSky.png) · [Illustrated sheet](pet-rebuild-handoff.html#S45)

**Starting condition.** Five dorsal accents identify Starlace’s power. In rear profile the eel is one straight slab ending in a tiny fork.

**Target silhouette.** Stretch the European eel into a continuous shallow S. A broad dark head tapers into a long flexible trunk, with a low dorsal ribbon following five distinct node stations.

**Scale and clearance.** Authored neutral envelope 4.6 × 4.1 × 10.4 studs (width × height × length). Current recipe form `eel` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Use a chain of overlapping short octagonal sections. Shift both centerline and thickness at each station, with the tail thinning to a ribbon over its last quarter. Match Night Sky's deep navy dorsum and warm yellow-gold belly, with gold node crowns and an unobstructed path through the Saturn ring.

**Construct and attach the appendages.** Add a small pectoral paddle behind each gill. Build the low dorsal and anal margins along the rod to converge into a single tapered tail. Put the five distinct nodes above the changing spine.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://140706538849867`. Print the alert side-set eye, jaw contour and dark cheek on the individual eel decal. Shape the mouth support underneath the face and leave the first dorsal node behind the skull.

**Apply the printed palette.** Night Sky shows a dark indigo eel above a bright yellow belly and lower jaw. Trace the long dorsal-to-ventral color break through all articulated sections.

Shop pigment source `NightSky.png`, cell 2, counting left to right across each row of three, asset `71318936549140`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. dorsum `#373F5D` (210, 166) · yellow jaw `#F6AF04` (226, 222) · flank `#42403A` (142, 218). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent four sequential spine controls between Head and Tail. Bind each node to its own carrying section. FaceJaw carries the release socket. Keep the far tail independent of the hinged jaw.

Current world passive targets to verify after the rebuild. Aura `Body/Torso Core@top`. Trail `Tail/Tail Taper@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Send a small side-to-side wave down the midbody while the jaw aims forward. Let the tail maintain a broader delayed arc and hold the node crowns apart. |
| Travel | Increase wave amplitude toward the tail. Advect the traveling bend from head to tail without translating each section out of its overlapping neighbor. |
| Turn in both directions | Start the turn at the nose and sharpen the first two spinal bends while the posterior wave continues along the previous heading. |
| Rest and recovery | Relax the tightest bend first, then let tension run rearward through the remaining spine. Restore the five node heights sequentially along the curve. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Node zap · `S45NodeZap` · 0.09 s | Lane · 16 × 32 studs. Five real dorsal nodes charge in order and a moving current sheet leaves the jaw. | Raise the five node stations successively along a shallow S, square the jaw toward the fan at the final node and let the last wave reach the tail. |
| E | Starlace relay · `S45StarlaceRelay` · 0.34 s | Disc · 16-stud radius. Nodes seed junctions around the field. A conducting mesh lights between them and energizes its whole interior. | Form a broad S while seeding junctions, turn the head toward each connection and open the jaw as the current sweeps the mesh. |
| F | Open circuit · `S45OpenCircuit` · 0.2 s | 120° fan · 18-stud radius. The eel disconnects its middle node and the released load spreads in a broad fan. | Pull the middle body into an outside bend, cant its node away from the other four and open the jaw on the released load. |
| R | Reverse polarity · `S45ReversePolarity` · 0.33 s | Lane · 20 × 40 studs. A pulse travels tail to jaw then reverses across the occupied lane. | Reverse the spine wave from tail to jaw, hold the head stable at arrival and send the bend back through the body as the current changes direction. |
| Q | Constellation circuit · `S45ConstellationCircuit` · 0.48 s | Disc · 21-stud radius. Five junctions describe a shifting network. Each reconnection discharges through the full field. | Write a changing five-point path with the spine and settle each node briefly into its junction, then drive the final discharge from the jaw before straightening the tip. |

**Lookalike comparison.** S51 Crownfang carries a planted coil and elevated hood. Starlace stays level in its serpentine swimming path so all five dorsal nodes trace a continuous S. [Compare S51 Crownfang](#S51)

**Play acceptance for this ID.** View from above and side during a full heading reversal. Reject a kink, daylight between vertebral plates, or a gold node detached over its original world position.

<a id="S46"></a>

### S46 · Prismotl

*Axolotl · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S46) · [Animal reference · Ambystoma mexicanum](https://www.inaturalist.org/photos/87949947) · [Illustrated sheet](pet-rebuild-handoff.html#S46)

**Starting condition.** The pink head and blue gills distinguish the axolotl by color. Its torso and short tail repeat the slab-bodied salamanders.

**Target silhouette.** Give the axolotl a broad flattened head, small splayed limbs and long deep paddle tail. Six fronded external gills frame its head with the middle branch the longest on each side.

**Scale and clearance.** Authored neutral envelope 5.6 × 4.3 × 8.1 studs (width × height × length). Current recipe form `newt` and release family `gills`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build a pale apricot belly in five gradually thinning cross-sections. Broaden the tail at its base beneath a continuous fin fold, then step its depth down toward a thin sideways-curved tip.

**Construct and attach the appendages.** Splay the elbows beyond the neck and articulate the short wrists. Give front feet four digits and rear feet five. Mount three separate branched gill stalks on each side with broad pink fronds and contrasting cyan along the print's edges.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://92006105827601`. Keep the broad smile and dark eyes entirely on the species decal. Gills begin behind the eye plane and retain a strip of exposed cheek when fully opened.

**Apply the printed palette.** Use warm pink and peach on the axolotl's core, cream ventral planes and vibrant pink gill branches edged with cool cyan. Keep the small feet in the body palette.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#FCC4A0` · `#6BDCDB` · `#FCDAC2` · `#D17F77` · `#F66F8D`.

**Rig and moving release.** Rig each gill from its own cheek root and split the distal fronds under the stalk. Keep paired origins at the front fans and the central FaceJaw release above the snout. Give the paddle three flex points behind the pelvis.

Current world passive targets to verify after the rebuild. Aura `Emitter*/Gill Blade@out`. Trail `Emitter*/Gill Blade@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Paddle the gills gently in alternate rows and let the head stay level while the tail waves near the floor. Keep a gap at each gill fork through the idle. |
| Travel | Advance belly low with diagonal pushes from the splayed feet. Start the stronger swimming bend in the rear trunk and drive it into the paddle tip. |
| Turn in both directions | Turn the snout first, open the outside fan and carry the rear body around in two soft bends while the inner toes brace. |
| Rest and recovery | After a wash, fold the shorter fans first and let the longest middle branches settle later. Plant the rear toes before the paddle relaxes. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Gill dew · `S46GillDew` · 0.09 s | Disc · 13-stud radius. Six gills gather light into one droplet that opens into a broad radiant patch. | Draw all six fans inward to load the droplet, open the outer branches from their roots on release and let the longest tips settle last. |
| E | Aurora wash · `S46AuroraWash` · 0.36 s | Lane · 18 × 36 studs. Opposite gill fans release cyan and rose curtains that overlap as they travel. | Pitch the left cyan fan forward and then the right rose fan through its overlapping curtain. Keep the snout above the convergence line. |
| F | Bleached band · `S46BleachedBand` · 0.23 s | 120° fan · 18-stud radius. The gills absorb the local color and return it as one bright sweeping fan. | Close the gills against the neck to absorb color, turn the head into the fan and flare all six branches together for the return. |
| R | Spectral molt · `S46SpectralMolt` · 0.34 s | Disc · 16-stud radius. Petal-thin layers of stored color shed from the gills and pass across the field in succession. | Peel separated banks open from anterior to posterior, rocking the jaw slightly through each released layer and regathering the fronds as the field clears. |
| Q | Polar daylight · `S46PolarDaylight` · 0.46 s | Disc · 21-stud radius. Six luminous curtains draw together overhead and release a bright wash over the whole field. | Open the three pairs to successively higher angles while craning the neck upward. Bring the fans forward together to release the wash and settle onto the forefeet. |

**Lookalike comparison.** S23 Cloudseed has rounded seed-pod gills. Prismotl needs three visibly branching pink fans per side and a deeper paddle while facing the same camera. [Compare S23 Cloudseed](#S23)

**Play acceptance for this ID.** At maximum head yaw, count six gill roots and distinguish each from the front leg. Reject if a frond crosses the smile or the paddle becomes a cylindrical rod.

<a id="S47"></a>

### S47 · Sunorbit

*American Bison · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S47) · [Animal reference · Bos bison](https://www.inaturalist.org/photos/23978310) · [Illustrated sheet](pet-rebuild-handoff.html#S47)

**Starting condition.** Sunorbit stands high on four similar legs. Short horns sit above a level back. The bison’s front-heavy shoulder hump is absent from profile.

**Target silhouette.** Place most of the American bison's weight over the shoulder hump, with a low head buried in a dark mane and a much lower, shorter-coated rump.

**Scale and clearance.** Authored neutral envelope 6.5 × 7.4 × 8.1 studs (width × height × length). Current recipe form `bison` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Widen the front ribs into the hump through six courses over the forelimbs. Drop the spine gradually toward the hips. Layer three russet and espresso mane fans around the brow and attach copper arcs on top of the fur.

**Construct and attach the appendages.** Root the short horns at the sides of the skull, turn each outward before lifting its tip. Build thick forelimbs and smaller hind hocks with two hoof toes each. Add a thin tail with a separate tuft.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://111673506416252`. Print the heavy-lidded eyes and broad dark muzzle markings on the bison decal. The mane splits around it and the copper horn tips sit well outside both corners.

**Apply the printed palette.** Use burnt umber to deep chocolate in the bison's head and shoulder ruff, warmer copper on the back, and warm gold accents around its short horns. Leave the cosmic sky off its hide.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#1F0D0D` · `#B84F2B` · `#3B1D1B` · `#643831` · `#782E1B`.

**Rig and moving release.** Parent hump to Chest and the horns to Head below its forward edge. Place the main cast point at the braced brow. Attach copper mane arcs to their separate mane pivots so they follow a real head dip.

Current world passive targets to verify after the rebuild. Aura `Body/Species Panel sunHump@top`. Trail `Body/Species Panel sunHump@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Let the high withers breathe above the stationary head. Sweep the muzzle slowly along the grass while the tail makes a small corrective flick. |
| Travel | Carry the heavy front end with short thudding forefoot contacts and a longer rear push. The hump rolls side to side above its planted legs. |
| Turn in both directions | Shorten the inside forestep, cant the shoulders into the heading change and swing the broad brow after the outer forehoof lands. |
| Rest and recovery | Let the front knees flex under the stopping mass, bring the hind legs closer under the belly and raise the brow from beneath the hump. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Brow jab · `S47BrowJab` · 0.13 s | 120° fan · 18-stud radius. The copper mane arcs rotate inward and the brow releases a heavy pressure fan. | Roll the mane arcs inward, tuck the brow and jab forward through the forelegs, then absorb the inertia under the front shoulder. |
| E | Perihelion surge · `S47PerihelionSurge` · 0.37 s | Lane · 18 × 36 studs. The outer mane completes one orbit and sends its stored speed down a wide corridor. | Bring the outer mane around its orbit while the hindquarters compress. Drive through the foreleg line down the lane and lift the brows to finish. |
| F | Aphelion brake · `S47AphelionBrake` · 0.27 s | Disc · 14-stud radius. A wide slow orbit collapses at the hooves, driving a low pulse through the disc. | Broaden the mane orbit as the bison brakes, dig the hooves in and sink the chest for the collapsing ground pulse. |
| R | Slingshot brow · `S47SlingshotBrow` · 0.38 s | 120° fan · 20-stud radius. The bison swings its head past the shoulder hump and throws the stored orbit forward. | Sweep the lowered head past one side of the hump, extend it across the front for the release and swing the hindquarters back under the stroke. |
| Q | Three-body pass · `S47ThreeBodyPass` · 0.48 s | Disc · 21-stud radius. Three differently sized orbital fronts sweep the arena patch, crossing only after each has reached the rim. | Trace three differently sized arcs with head and shoulder, retaining the planted inside hoof until the outer orbit passes the rim, then recover the rear stance. |

**Lookalike comparison.** L06 Belltusk also carries its weight forward. Sunorbit's high woolly hump, blunt brow and short lateral horns distinguish it beside the boar's wedge snout, upward tusks and brass shoulder saddle. [Compare L06 Belltusk](#L06)

**Play acceptance for this ID.** Freeze the charge at its lowest head pitch. Reject a horn tip buried below the ground or a level back hiding the shoulder-to-rump drop.

<a id="S48"></a>

### S48 · Cometrail

*Eurasian Stoat · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S48) · [Animal reference · Mustela erminea](https://www.inaturalist.org/photos/114544303) · [Illustrated sheet](pet-rebuild-handoff.html#S48)

**Starting condition.** The stoat shares Skyrush and Vanetail’s long flat flank. The supposed brush is a pale tile at the end of a short stub.

**Target silhouette.** Build the Eurasian stoat from a narrow waist and long tube-like rib cage between a pointed nose and large pale brush. The collection print shows a white underside and tail against a charcoal dorsal saddle.

**Scale and clearance.** Authored neutral envelope 4.1 × 4.7 × 8.2 studs (width × height × length). Current recipe form `weasel` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Narrow the rib courses rapidly behind the shoulder and raise the small hips a little above the loin. Carry the dark saddle along the back while leaving the lower flanks and throat pale. The brush should reach roughly the length of the ribs.

**Construct and attach the appendages.** Make small sharp forepaws under short flexed elbows and fit the pale-blue brace behind the striking paw. Build the tail around three narrowing links, with broader pale fur plates through the middle and a distinct dark terminal mark as shown in the print.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://78978150981281`. Print the eye mask, tiny nose and narrow whisker base on the stoat decal. Keep ears round and low and taper the snout support below the eye line. Check the face at full back flexion.

**Apply the printed palette.** Use dark charcoal over the mustelid's back, cream mask and breast, and a large pale tail tip. Keep the high-contrast tail readable even as it swings behind the body.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#211C24` · `#FDECDD` · `#4B414E` · `#DBE2F2` · `#D8C4B9`.

**Rig and moving release.** Connect the major flexion points under spine and Tail. The live Tail gesture and forepaw emitter both need deliberate tracks, with the frosted brush clearing the paw's line throughout.

Current world passive targets to verify after the rebuild. Aura `Tail/Raised Tail Vane@top`. Trail `Tail/Raised Tail Vane@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rise slightly on the forelegs to investigate, keeping the rump low and the pale brush wrapped along one rear flank. Let the ears orient independently. |
| Travel | Use bounding strides with strong extension through the narrow middle, forepaws reaching then collecting. Carry the brush airborne through the compressed phase. |
| Turn in both directions | Point the snout into the turn and cast the brush across the outside of the arc. Gather the outside hind paw under the belly as the shoulders finish. |
| Rest and recovery | After a sweep, carry the brush into a small counterarc, land the braced forepaw and ease the ribs back to their resting length. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Comet paw · `S48CometPaw` · 0.1 s | 120° fan · 18-stud radius. A swipe turns the tail's vapor trail into a wide fan of fine ice. | Load the braced paw under the chin while Tail counterwinds. Rake forward from the paw as the brush sweeps past the opposite flank, then retract the wrist. |
| E | Comet shower · `S48CometShower` · 0.38 s | Disc · 16-stud radius. Three heavy condensation trails fall over the field, each breaking into a broad frost patch. | Lift the brush to load the hanging trails, plant the leading paw in successive brace positions and lower the tail with the final shower. |
| F | Long tail · `S48LongTail` · 0.25 s | Lane · 18 × 36 studs. The stoat races ahead, leaving vapor that freezes progressively down the whole lane. | Stretch the body into a sustained straight bound, let the brush stream behind each paw strike and curl its tip away from the final lane imprint. |
| R | Perigee skip · `S48PerigeeSkip` · 0.29 s | 120° fan · 20-stud radius. A low tail sweep skips a sheet of ice twice across the fan. | Dip the tail to the near side and drive it low through two skipping contacts while the front brace catches each change in body pitch. |
| Q | Falling trail · `S48FallingTrail` · 0.49 s | Disc · 21-stud radius. A ring of vapor hangs overhead, then freezes into a descending curtain across the full field. | Lift the tail into a high arc as the vapor ring forms, compress the chest into the final front-paw plant and lower the brush through the descending curtain. |

**Lookalike comparison.** S14 Skyrush has a tall skinny airfoil. Cometrail needs the full pale brush, narrow dark saddle and shorter pointed face, recognizable even in an unlit rear pass. [Compare S14 Skyrush](#S14)

**Play acceptance for this ID.** Show both release joints in a running cast. Reject if the vapor originates at the forepaw while the paw stays inert, or if the brush folds through the striking wrist.

<a id="S49"></a>

### S49 · Highwater

*Common Hippopotamus · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S49) · [Animal reference · Hippopotamus amphibius](https://www.inaturalist.org/photos/10173120) · [Illustrated sheet](pet-rebuild-handoff.html#S49)

**Starting condition.** The wide face conveys mass, but the hippo has a thin projecting jaw shelf, ear-like side panels and slender legs beneath a level box.

**Target silhouette.** Set the hippopotamus broad and low, supported by four short weight-bearing limbs. The head flares into a deep jaw with the eye and nostril regions standing high above its waterline.

**Scale and clearance.** Authored neutral envelope 6.8 × 5.8 × 7.9 studs (width × height × length). Current recipe form `hippo` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step a lavender barrel outward through the ribs to a deep belly, then taper the back past the dark blue-violet shield toward small rounded hips. Cut broad shallow folds behind each shoulder.

**Construct and attach the appendages.** Build four stout ankles with four short splayed toe ends per foot. Construct the lower jaw as a deep hinged trough, the upper muzzle with raised nostril bridges and two small ears above the skull. Leave space for the lower tusks shown in the print.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://96885944573469`. Use the individual hippo decal for eyes, nostril shading and expression. Keep the jaw hinge below that face plane so the lower teeth and pink mouth interior remain clear of its printed features in a yawn.

**Apply the printed palette.** Use muted violet-grey on the hippo’s broad back, dusty mauve on the muzzle, and ivory on tusks and nails. Make the gape read through the print and jaw anatomy in shadow.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#876C8A` · `#C498AC` · `#56475E` · `#9D7F9A` · `#46384C`.

**Rig and moving release.** Hinge FaceJaw close to the rear of the skull. Place the cast origin just outside the mouth opening. Bind the dorsal shield separately to the barrel so it can flex before the jaw responds.

Current world passive targets to verify after the rebuild. Aura `FaceJaw/Muzzle Plane@pair`. Trail `FaceJaw/Muzzle Plane@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rest most weight on the short forelegs, swivel one small ear and part the heavy jaw slightly before breathing through the raised nostril area. |
| Travel | Waddle with a small lateral barrel shift. Bend the short legs at their actual joints and compress the toe pads as the belly passes over each contact. |
| Turn in both directions | Lead with the inside forefoot, swing the big muzzle slowly toward the new heading and step the far hind foot around the belly. |
| Rest and recovery | Let the lower jaw coast almost shut after a release, then raise the head and settle the shield before returning to the four-foot stance. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Jaw press · `S49JawPress` · 0.17 s | 120° fan · 18-stud radius. The hippo closes its jaw on a volume of water and forces a blunt front through the fan. | Load with a wide gape, close the lower jaw sharply through the pressure front and let the lip rebound slightly before it settles. |
| E | Highwater line · `S49HighwaterLine` · 0.37 s | Disc · 17-stud radius. A visible waterline climbs through the field. Dropping the jaw releases the entire stored head of water. | Raise the head along the climbing waterline, pause with the jaw shut and drop the mandible as the stored water leaves the mouth. |
| F | Spillway · `S49Spillway` · 0.28 s | Lane · 18 × 36 studs. The mouth opens sideways and a broad overflow pours through the lane. | Brace the near shoulder, yaw the open muzzle toward the spillway and lower the far lip, then return the jaw under the snout as the overflow clears. |
| R | Flood mark · `S49FloodMark` · 0.35 s | Disc · 16-stud radius. Two high-water marks appear and the moving surface pulses once at each height. | Lift the muzzle to the first water mark, check it visibly at the second and deliver two distinct jaw actions while keeping all four feet planted. |
| Q | Reservoir breach · `S49ReservoirBreach` · 0.49 s | Lane · 22 × 44 studs. The back shield flexes like a dam wall before the jaw releases a rolling flood across the lane. | Flex the rear shield forward, shift the stored weight through the barrel and throw the jaw open on the rolling breach before sinking onto the forelegs. |

**Lookalike comparison.** S17 Breakwater has flippers and pendant tusks. Highwater must read through stout land feet, a distinct upper nostril shelf and a much deeper opening jaw. [Compare S17 Breakwater](#S17)

**Play acceptance for this ID.** Open the jaw fully in profile beside a human avatar. Reject if the head reads as two equally deep boxes or the lower jaw sweeps through a forefoot.

<a id="S50"></a>

### S50 · Sevenbell

*Wapiti (elk) · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S50) · [Animal reference · Cervus canadensis](https://www.inaturalist.org/photos/394812167) · [Actual shop print · cell 5](../../../storefront/paid-pets/CanopySignal.png) · [Illustrated sheet](pet-rebuild-handoff.html#S50)

**Starting condition.** The gold antler tips survive as a small bright cluster. A square torso on thin legs gives the wapiti little chest depth or stance.

**Target silhouette.** Weight the wapiti through a deep brisket on long legs. Its open antler crown, carrying seven individually suspended bells, should frame clear sky above the richly layered head and neck.

**Scale and clearance.** Authored neutral envelope 6.3 × 8.8 × 7.5 studs (width × height × length). Current recipe form `gazelle` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the cedar ribs broader near the chest, slip inward behind the elbows and round the haunches above the hocks. Layer pale throat tufts, black Canopy armor and narrow green edging with clear space under the brisket.

**Construct and attach the appendages.** Sweep two dark antler beams outward from the skull and branch upward from staggered points. Hang four green-and-bronze bells on the left and three on the right. Give each its own mouth, narrow hanger and swing clearance. Split the hooves into two toes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://80491285307394`. Print the calm elk eye, broad nose and warm cheek on its own decal. Keep its black armor and the green insignia behind the jaw angle. The antler roots sit above and behind the ears.

**Apply the printed palette.** Canopy Signal shows warm tan and brown fur, darker antler beams, gold bells and black/green ceremonial cloth with lime eye motifs. Put the bright motifs on the cloth and fittings.

Shop pigment source `CanopySignal.png`, cell 5, counting left to right across each row of three, asset `73310586910334`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. neck `#B58555` (187, 190) · bell `#95AD1E` (146, 114) · mantle `#262A28` (117, 246). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Head carries two independent antler groups. Each terminal holds its own bell pivot and the inner crown carries the shared release. Bind the neck ruff lower than the jaw so the head can bow.

Current world passive targets to verify after the rebuild. Aura `Horn*/Resonance Bell@out`. Trail `Horn*/Antler Fork@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Set one bell gently rocking, then let a neighboring one respond. Rotate one ear under the crown with all four hooves planted. |
| Travel | Place the hooves in deliberate high steps. Let the antlers follow the neck mass, with the bells lagging under their hangers and settling at different rates. |
| Turn in both directions | Turn the inside ear and muzzle toward the new route, then shift the chest around the inside front hoof. The outer beam's bells swing farther across their roots. |
| Rest and recovery | After ringing, lift the skull slowly so the pendulum strokes diminish. Separate the final inner two bells visibly before the next movement. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Crown note · `S50CrownNote` · 0.13 s | 120° fan · 18-stud radius. One antler tip excites the other six and a wide bronze wave leaves the inner crown. | Dip one beam to start its terminal bell, lift the inner crown through the emission and let the remaining six hangers answer with smaller swings. |
| E | Sevenbell toll · `S50SevenbellToll` · 0.37 s | Disc · 17-stud radius. Seven physical resonators sound around one marked field. Stagger the seven visible ridges within the shared pulse sequence. | Set the seven mounts moving in countable succession within the accepted pulse. Hold the head forward at the seventh stroke and let the bells pass their low points. |
| F | Partial peal · `S50PartialPeal` · 0.24 s | Lane · 18 × 36 studs. Four left tips start the wave and the three right tips return it along the lane. | Lean the head left to ring four bells, then rotate it right so three return the wave. Finish with the crown centered above the brisket. |
| R | Overtone ladder · `S50OvertoneLadder` · 0.36 s | 120° fan · 20-stud radius. Each successive overtone raises the pressure front higher while its ground fan stays full width. | Begin a low nod and extend the neck higher with each overtone. Keep the bell mouths facing downward as the last pressure front rises. |
| Q | Seventh interval · `S50SeventhInterval` · 0.51 s | Disc · 21-stud radius. Six soft pre-rings cross the field and the seventh releases a broad resonant downbeat. | Use six small individual hanger taps with a restrained neck, then deliver one clear seventh nod through the full crown and brace the legs for the downbeat. |

**Lookalike comparison.** S34 Beacorn has straight, unbranched masts. Sevenbell should show spreading beams and seven countable bells in a three-quarter view, even with the green aura disabled. [Compare S34 Beacorn](#S34)

**Play acceptance for this ID.** Count four left and three right at rest and maximum shake. Reject an extra center bell, a shared rigid strip masquerading as hangers, or a bell crossing the face decal.

<a id="S51"></a>

### S51 · Crownfang

*Indian Cobra · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S51) · [Animal reference · Naja naja](https://www.inaturalist.org/photos/553532776) · [Actual shop print · cell 5](../../../storefront/paid-pets/CrownVault.png) · [Illustrated sheet](pet-rebuild-handoff.html#S51)

**Starting condition.** Crownfang’s raised front and hood plates sit on a straight rectangular base. From the rear the Indian cobra reads as a right angle.

**Target silhouette.** Plant the Indian cobra on a shallow open coil and carry a continuous rising neck into a flared hood. Crown Vault's emerald-and-gold crown and cobalt-lined hood frame a small head above a pale segmented belly.

**Scale and clearance.** Authored neutral envelope 5.8 × 7.3 × 7.9 studs (width × height × length). Current recipe form `cobra` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Lay a broad curved trunk through about one and a quarter turns, overlapping each short section so an inner opening remains. Narrow it before the neck rises, broaden the hood laterally and leave a notch under the jeweled crown.

**Construct and attach the appendages.** Bind the tail taper through the last arc. Build paired hood ribs radiating from the neck and two forward fangs under the upper jaw with an unobstructed interval between their tips. Jade outer scales and gold belly panels must follow the curve.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://106483506119322`. Use a species decal with the cobra's slit pupils, alert eye markings and mouth contours. Keep the physical fangs under the printed upper jaw, with crown points clear of the decal at full hood spread.

**Apply the printed palette.** Crown Vault shows emerald crown gems above a tan and gold ventral hood, dark green scaling and royal-blue caping edged in gold. Preserve the snake’s pale throat under the crown.

Shop pigment source `CrownVault.png`, cell 5, counting left to right across each row of three, asset `112670737918003`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. ventral hood `#CA9D59` (162, 234) · cape `#431E66` (101, 230) · gem `#45A458` (152, 110). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Connect the planted loop to sequential ascending spine links, then Head and FaceJaw. Give the hood two spread hinges and the fang pair distinct socket positions around their shared release.

Current world passive targets to verify after the rebuild. Aura `Head/Hood Edge@pair`. Trail `Tail/Tail Taper@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold the coil against the floor, sway the upper neck slowly and let the two sides of the hood respond with slightly different phase. Leave the coil opening visible. |
| Travel | Move a bending wave through the ground-contacting trunk, keeping one planted section while another advances. Maintain the neck's elevation as the base changes shape. |
| Turn in both directions | Aim the head first, transfer weight around the outside of the coil and follow with a traveling bend rather than revolving the entire base on one center. |
| Rest and recovery | Drop the head into a protected S after a lunge, refold the hood partway and widen the planted loop again before the next strike. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Fang spark · `S51FangSpark` · 0.08 s | 120° fan · 18-stud radius. The spread hood sets the angle while the fangs draw a broad discharge fan. | Narrow the hood, track the target with the neck and lunge through the two-fang release before folding the head back over the coil. |
| E | Crown circuit · `S51CrownCircuit` · 0.34 s | Lane · 18 × 36 studs. Charge climbs both sides of the hood and closes across the fangs, sending a conductive curtain down the lane. | Raise the hood one side at a time to load its two outer paths. Bring the fangs into alignment on the closing curtain and hold the base anchored. |
| F | Coil capacitor · `S51CoilCapacitor` · 0.26 s | Disc · 14-stud radius. A tightening body loop stores charge then opens a radial discharge. | Tighten the planted body loop while keeping a visible central hole. Open the loop suddenly into the discharge and let the tail tip settle against the floor. |
| R | Hood shutter · `S51HoodShutter` · 0.33 s | 120° fan · 20-stud radius. The hood opens in two stages, redirecting a full fan of current with each change in angle. | Open the left and right hood ribs in two distinct angular steps with a matching turn of the jaw. Gather the hood after the second fan clears. |
| Q | Crowned induction · `S51CrownedInduction` · 0.47 s | Disc · 21-stud radius. The cobra raises its coil to feed a rotating disc of current from its paired fangs. | Lift the front turn of the coil beneath the upright neck, sweep the fang pair around the rotating field and lower the lifted section back onto its original contact. |

**Lookalike comparison.** S45 Starlace is an unhooded swimming eel. Crownfang must retain a grounded loop and broad raised hood from the rear, with a clean notch at the top. [Compare S45 Starlace](#S45)

**Play acceptance for this ID.** Frame the coil hole and fang interval in one oblique view. Reject a coil filled by a box core, a hood that collides with the crown or contacting fangs during the lunge.

<a id="S52"></a>

### S52 · Orbithorn

*Narwhal · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S52) · [Animal reference · Monodon monoceros](https://www.inaturalist.org/photos/66927345) · [Actual shop print · cell 2](../../../storefront/paid-pets/CrownVault.png) · [Illustrated sheet](pet-rebuild-handoff.html#S52)

**Starting condition.** The orbit rings obscure a very short tusk against the face. The narwhal shares the whale’s broad rectangle and abrupt tail end.

**Target silhouette.** Build the narwhal as a rounded cetacean hull tapering to a narrow tail stock. A single long pearl tusk projects along the body axis through two separated brass orbit bands.

**Scale and clearance.** Authored neutral envelope 5.2 × 5.0 × 10.0 studs (width × height × length). Current recipe form `narwhal` and release family `tusks`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step the rounded blue-gray melon forward over a dark muzzle, curve the ivory belly into the flippers and taper the rear stations rapidly into the tail stalk. Keep the blue velvet and gilt of Crown Vault across the back, clear of the fluke notch.

**Construct and attach the appendages.** Build two short broad pectoral fins and horizontal flukes with a deep central notch. Taper the horn in several offset spiral courses. Give both thin orbit rings a genuine opening and a distinct pitch.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://108585390942799`. Print the little narwhal eye, cheek and smile on its individual face. Slip the crown behind the tusk root and keep both rings outboard of the face plane, even when they turn edge-on.

**Apply the printed palette.** Crown Vault shows a slate-blue narwhal with pale belly, gold horn and gold/royal-blue fittings with pearl-like beads. Keep a visible blue-grey animal on both sides of the harness.

Shop pigment source `CrownVault.png`, cell 2, counting left to right across each row of three, asset `112670737918003`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. forehead `#5D658D` (194, 150) · ventral jaw `#CAA9A2` (206, 206) · gold harness `#CFB15B` (94, 218). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Head drives the tusk and its tip socket. Mount each ring on a separate axial pivot. Two tail articulations carry the flukes, and the chest drives the pectoral hinges.

Current world passive targets to verify after the rebuild. Aura `FaceJaw/Tusk Orbit Band@top`. Trail `Tail/Forked Tail Tip@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold the melon level while the body floats and the two rings move slowly out of alignment. Let both fluke lobes lift and fall together. |
| Travel | Propel the hull through a shallow up-and-down tail stroke. Use the pectorals for trim and keep the long tusk steady as the flukes flex. |
| Turn in both directions | Bank from the near pectoral, draw the tail around in a wider radius and tilt the rings with the head. The tusk tip traces the outer aim line. |
| Rest and recovery | Settle the ring axes separately after a cast, lift the bowed tail stock to neutral and level the tusk before the next approach. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Tusk shard · `S52TuskShard` · 0.12 s | 120° fan · 18-stud radius. The two physical bands aim an orbit of bright fragments through a broad fan. | Tip the horn toward its first orbital plane, align the two bands on the tusk and pitch the head through the fragment release before leveling. |
| E | Armillary winter · `S52ArmillaryWinter` · 0.38 s | Disc · 17-stud radius. Crossed orbital planes carry frost around the aimed patch, then tip through its interior. | Cross the rings above the lowered melon, rotate them toward the field as the orbit sweeps through it and ease each onto its original axis. |
| F | Inclination · `S52Inclination` · 0.26 s | Lane · 18 × 36 studs. A moving orbit turns edge-on and sweeps a wide corridor along its tilted axis. | Roll the horn until the near ring presents an edge, pitch the tusk down the corridor and flatten the flukes to steady the pass. |
| R | Precession · `S52Precession` · 0.36 s | Disc · 17-stud radius. A frost ring changes its axis between sweeps, covering the marked disc from two orientations. | Keep the tusk tip planted in its aim direction while one ring precesses across the other. Rebank the head for the second orientation and then square the muzzle. |
| Q | Grand conjunction · `S52GrandConjunction` · 0.49 s | Disc · 21-stud radius. Both bands momentarily align with three projected orbits and pull all three through the field. | Bring both physical bands momentarily onto the same sightline as the projected orbits. Drive the horn through the conjunction and separate their planes after release. |

**Lookalike comparison.** S27 Hollowbell has long pectorals and a blowhole release. Orbithorn carries shorter fins, a single straight axial tusk and two open rings beyond the melon. [Compare S27 Hollowbell](#S27)

**Play acceptance for this ID.** Scrub the rings at maximum independent rotation. Reject interlocking rings, a tusk passing over the printed eye or vertical fish-style flukes.

<a id="S53"></a>

### S53 · Glassrain

*Common Moon Jelly · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S53) · [Animal reference · Aurelia aurita](https://www.inaturalist.org/photos/492583365) · [Illustrated sheet](pet-rebuild-handoff.html#S53)

**Starting condition.** Glassrain shares Inkwake’s jaw shelf and box head. Four short appendages beneath it resemble legs. The bell has straight sides and a flat roof.

**Target silhouette.** Let the common moon jelly hang four unequal folded oral arms under a scalloped bell. Its milky dome occupies just over half the total height and remains readable against pale terrain.

**Scale and clearance.** Authored neutral envelope 6.2 × 6.4 × 6.4 studs (width × height × length). Current recipe form `jelly` and release family `underbell`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Start the bell with a compact opaque pale-violet inner cap. Surround it with five expanding milky-blue plate rings ending in a wide shallow rim. Scallop that rim into overlapping translucent-looking lobes with gaps for trailing filaments.

**Construct and attach the appendages.** Hang precisely four tapering oral-arm bundles from the underside. Fold each around its own offset centers and add short finer frills along the inside bends. Make the four tips end at different heights above the ground.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://83109397171674`. Place the species' soft eyes and calm expression on its own forward-facing decal with the inner cap as backing. Carry the four-lobed jelly marking across the bell art. Keep all hanging bundles below the face plane.

**Apply the printed palette.** Use cool periwinkle/lilac on the bell, a pale blue rim and light violet internal lobes. Separate the darker hanging tendrils from the lighter bell even with transparency reduced.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#CBD5FB` · `#7D7BDB` · `#AEB8F0` · `#84B5ED` · `#658DD7`.

**Rig and moving release.** Body drives the inner cap and two radial bell compression groups. Each oral arm has a proximal fold and distal tip. Keep the origin just below the underbell, pointing through the open front gap.

Current world passive targets to verify after the rebuild. Aura `Head/Head@pair`. Trail `Tendril1/Curl@back,Tendril2/Curl@back,Tendril3/Curl@back,Tendril4/Curl@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Pulse the rim inward, let the inner cap rise slightly and draw the four arms behind the contraction at differing delays. Let the longest bundle unfurl last. |
| Travel | Propel the jelly with discrete bell contractions and glide between them. Its four oral arms trail below and behind, with the shorter folds catching up first. |
| Turn in both directions | Tilt the bell toward the new heading before contracting. Let the bundles describe wider curves underneath and delay the final tip change of direction. |
| Rest and recovery | Open the rim after a release, pause in a glide and let the four uneven folds regain their hanging shapes without hitting the floor. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Bell drop · `S53BellDrop` · 0.09 s | Disc · 13-stud radius. A bell contraction releases liquid that vitrifies into a brittle sheet across the landing patch. | Flatten the rim to load the bell, contract it upward as the underbell releases the droplet and allow the lower folds to trail behind the rebound. |
| E | Glassrain bank · `S53GlassrainBank` · 0.35 s | Lane · 18 × 36 studs. A broad curtain of droplets changes from fluid to glass as it crosses the lane, then falls in tiny fragments. | Lean the bell into the lane, squeeze its forward rim first and allow the far rim and oral arms to follow as the vitrifying curtain moves away. |
| F | Anneal · `S53Anneal` · 0.29 s | Disc · 14-stud radius. A glass film warms, bends and springs flat through the marked disc. | Gather the lower folds around the center, compress and release the cap like a spring and let the scallops open level over the warmed field. |
| R | Viscosity fall · `S53ViscosityFall` · 0.36 s | 120° fan · 20-stud radius. Thick hanging streams abruptly thin and sweep a broad fan in a fast downpour. | Hang the bundles deep during the load, contract the bell sharply as the streams thin and flick the distal folds up after the release. |
| Q | Rain kiln · `S53RainKiln` · 0.47 s | Disc · 21-stud radius. Liquid, molten and brittle phases traverse the same patch, each with a different weight and speed. | Mark liquid with a long soft compression, molten with a slower held rim and brittle with a short final contraction. Restore the four folds to separate neutral lengths afterward. |

**Lookalike comparison.** S28 Inkwake has eight broad curling, sucker-bearing arms around a crown. Glassrain's domed scalloped bell and four hanging ribbon clusters must be distinct underneath. [Compare S28 Inkwake](#S28)

**Play acceptance for this ID.** Show bottom and grazing side views. Reject a square roof, four stiff supporting legs, an underside with no visible release gap or a finial touching the ground.

<a id="S54"></a>

### S54 · Typhoon

*Wandering albatross · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S54) · [Animal reference · Diomedea exulans](https://www.inaturalist.org/photos/279903914) · [Actual shop print · cell 5](../../../storefront/paid-pets/Weatherfront.png) · [Illustrated sheet](pet-rebuild-handoff.html#S54)

**Starting condition.** The albatross has the same flat wing fan and block breast as the shorter-winged raptors. Its defining long narrow wing is lost.

**Target silhouette.** Give the wandering albatross a broad chest supporting exceptionally long, narrow wings. The Weatherfront body is ivory with blue outer wings, gold accents and a hooked yellow bill beneath the separate gilded spirit.

**Scale and clearance.** Authored neutral envelope 10.4 × 5.6 × 6.7 studs (width × height × length). Current recipe form `raptor` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Shape the breast in a long shallow taper from the full front keel to the rump. Let shoulder coverts overlap into a distinct elbow before the narrow wrist extends. Stop the gold collar behind the throat.

**Construct and attach the appendages.** Give each wing two separately curled outer primaries beyond a long bank of narrow flight feathers. Build a short hooked bill from an upper shell and smaller lower jaw. Set the webbed feet back under the tail.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://120240477680011`. Use a dedicated albatross decal with purposeful dark eye markings on the pale head. The bill root sits below the eye stripe and the inside wing at full bank stays behind the printed face.

**Apply the printed palette.** Weatherfront shows a white-headed albatross with deep navy upper wings, cream underwings, yellow bill and a gold chest dial. Keep the larger gold echo behind the card subject.

Shop pigment source `Weatherfront.png`, cell 5, counting left to right across each row of three, asset `74492043385346`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. head `#EFDEE3` (203, 174) · wing `#3C3341` (98, 214) · chest dial `#E5AB41` (178, 254). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Rig shoulder, elbow, wrist and the two curled primary controls in sequence. Preserve the WingR strike and paired outboard emission points. The bill and neck remain stable while the wings bank.

Current world passive targets to verify after the rebuild. Aura `Wing*/Stepped Flight Panel@out`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Glide on almost level wings, making small opposing wrist rotations rather than repeated full flaps. Let one curled tip lift slightly as the other relaxes. |
| Travel | Build speed through long shallow banks, lift the body on the strong outward phase and let it glide down between corrections. Draw the feet tight under the rear belly. |
| Turn in both directions | Dip the inside wing into the lower air layer while the outer primaries remain high, then roll the bird smoothly out with the broad chest leading. |
| Rest and recovery | Use a long opposing bank to arrest the turn, spread the two outside primary tips and level the body without collapsing the long span. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Primary sweep · `S54PrimarySweep` · 0.15 s | 120° fan · 18-stud radius. Curled outer primaries skim a broad layer of air into an ascending fan. | Cock the outer primaries downward, skim their curled tips along the low layer and lift them through the ascending front before leveling the wrists. |
| E | Typhoon turn · `S54TyphoonTurn` · 0.34 s | Lane · 18 × 36 studs. The albatross banks through two wind layers and sheds a rolling wall along the lane. | Wind into a steep bank between the two layers, reverse the near wrist as the rolling wall leaves and hold the far wing long through the turn. |
| F | Wind shear · `S54WindShear` · 0.25 s | Disc · 14-stud radius. Opposing sheets at two heights slide across the whole field. | Hold the wings on opposed planes, slide their leading edges in opposite directions and bring them back toward level only when both sheets pass. |
| R | Dynamic soar · `S54DynamicSoar` · 0.34 s | 120° fan · 20-stud radius. The bird trades height for speed and drags a full fan of wind up on the climb. | Dive with elbows tucked slightly, gain extension at the bottom and climb through the fan with the curled primaries stretched wide. |
| Q | Eye crossing · `S54EyeCrossing` · 0.47 s | Disc · 21-stud radius. The still eye travels over the field between two distinct sweeping eyewalls. | Enter with a committed bank for the first eyewall, hold the broad span steady through the quiet eye and turn the opposite wrist through the second wall. |

**Lookalike comparison.** S30 Downburst has a deeper, compact arm and triangular pointed hand. Typhoon needs an extended narrow wrist and two separately curled tip feathers per side. [Compare S30 Downburst](#S30)

**Play acceptance for this ID.** Compare the wing spans at the same avatar scale and full bank. Reject an elbow hidden in a flat continuous wing slab or two curls merging into one finger.

<a id="S55"></a>

### S55 · Lodestar

*Western Gorilla · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S55) · [Animal reference · Gorilla gorilla](https://www.inaturalist.org/photos/86526064) · [Actual shop print · cell 3](../../../storefront/paid-pets/CrownVault.png) · [Illustrated sheet](pet-rebuild-handoff.html#S55)

**Starting condition.** Lodestar has enlarged front limbs, but the back is nearly level and all four feet point forward alike. It reads as a bulky quadruped.

**Target silhouette.** Place the western gorilla's broad inverted-triangle chest over long weight-bearing forearms and low compact hips. Its Crown Vault image sets a jeweled crown and gold-trimmed blue cape above two armored fists.

**Scale and clearance.** Authored neutral envelope 7.0 × 7.1 × 7.2 studs (width × height × length). Current recipe form `ape` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the upper rib cage and deltoids separately, deepen the sternum and step inward by about a third at the waist. Leave a clear inset for the bronze chest star. Run the cape across the back with clearance between arms.

**Construct and attach the appendages.** Build shoulder, upper arm, oversized forearm and bent wrist through to a row of grounded knuckles. The forearm should have about one and a half times the depth of the upper arm. Give each short hind leg a bent knee and broad foot.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://106036440484531`. Paint the dark eyes, heavy brow lines and mouth expression on a unique gorilla decal. Shape the bony crown behind the forehead and mount the regal crown comfortably above it. Check the painted face between both raised bracers.

**Apply the printed palette.** Crown Vault shows charcoal gorilla anatomy beneath navy-and-gold shoulders, a red-and-gold crown and warm red accents on the two hand mechanisms. Keep the knuckles separable from the forearms.

Shop pigment source `CrownVault.png`, cell 3, counting left to right across each row of three, asset `112670737918003`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. upper arm `#5A403D` (104, 182) · mantle `#37323D` (82, 138) · crown `#92440B` (184, 54). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Attach each shoulder to the chest, each elbow to its own arm and the paired fist sockets to real braced knuckles. The chest star belongs to the sternum, the cape to the shoulder yoke.

Current world passive targets to verify after the rebuild. Aura `Fore*/Paw@out,Body/Stepped Shoulder@front`. Trail `Fore*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lean on one fist while the opposite fingers loosen, breathe through the wide chest and shift the head toward the free shoulder without sliding the planted wrist. |
| Travel | Walk in short hind steps between longer forearm placements. Roll weight across the knuckle row and lift the rear-side fist only after its diagonal foot has landed. |
| Turn in both directions | Pivot on the planted near knuckles, swing the opposite forearm into the new path and bring the low hips around beneath the cape. |
| Rest and recovery | After a heavy strike, lower the free fist in front of the shoulder and carry the weight back into both hind feet. Let the bracer stop with the wrist. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Lodestar jab · `S55LodestarJab` · 0.13 s | 120° fan · 18-stud radius. A planted knuckle pins iron dust as the other fist pushes its broad face forward. | Plant one knuckle row, draw the opposite fist alongside the chest star and drive the broad striking face forward before resetting on the free hand. |
| E | Anchor press · `S55AnchorPress` · 0.39 s | Lane · 18 × 36 studs. Two magnetic anchors squeeze a suspended metal plane down the lane. | Brace both fists outside the shoulders, draw them inward through the two magnetic anchors and settle the chest over the forward knuckles. |
| F | Iron fall · `S55IronFall` · 0.27 s | Disc · 14-stud radius. The gorilla lets go of a levitated mass and a broad circle of iron grains drops together. | Raise one forearm under the suspended load, open the curled fingers at release and flex the planted elbow to absorb the falling mass. |
| R | Pole swap · `S55PoleSwap` · 0.33 s | Lane · 20 × 40 studs. The fists exchange polarity and a wide metallic field reverses along the corridor. | Turn the bracers to opposing bearings, exchange facing directions across the chest and brace the formerly mobile fist as the field reverses. |
| Q | Load bearing · `S55LoadBearing` · 0.49 s | Disc · 21-stud radius. Both knuckles hold a heavy lattice overhead before its whole area drops and rebounds. | Raise both knuckles beneath the overhead lattice from a squat, extend through hips and forearms, then drop into the planted low stance as the lattice rebounds. |

**Lookalike comparison.** E06 Cindermimic is the other primate. Compare its long-tailed, lightly built macaque to Lodestar's tailless gorilla, massive shoulders, lower hips and two weight-bearing knuckle rows. Use the E06 shop print until its rig exists. [Compare E06 Cindermimic](#E06)

**Play acceptance for this ID.** Inspect the bracers from the side during a cross-body jab. Reject both fists leaving the ground during the braced strike, a cape clipped through a wrist or a star hidden by forearm at rest.

<a id="S56"></a>

### S56 · Longnight

*Leopard · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S56) · [Animal reference · Panthera pardus](https://www.inaturalist.org/photos/90399697) · [Actual shop print · cell 5](../../../storefront/paid-pets/NightSky.png) · [Illustrated sheet](pet-rebuild-handoff.html#S56)

**Starting condition.** The leopard can be confused with Whiteout and Eclipsa in profile. The back is straight, the paws are narrow and there is little visible tail.

**Target silhouette.** Stretch the leopard's long low spine between powerful shoulder blades and heavy climbing paws. Give the tail a muscular sweeping curve. The Night Sky card uses a near-black coat with hot golden rosettes and rim light.

**Scale and clearance.** Authored neutral envelope 5.0 × 6.5 × 8.3 studs (width × height × length). Current recipe form `lynx` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step the flank inward behind a deep front rib cage, rebuild width over the rear thighs and overlap the dark mantle down the first third of the ribs. Use warm golden edging within the rosettes and keep the fur underneath dark even with the corona hidden.

**Construct and attach the appendages.** Build a low articulated hock, broad metacarpal pad and thick individual toe ends. Separate each near paw's pale claw tips. Taper the long tail through five shifting sections clear of the mantle.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://78766168612069`. Print the deep eye rims, whisker pads and muzzle expression on the leopard decal. Keep the round ears clear above the forehead. The mantle edges can flank the skull without covering the eyes on a swipe.

**Apply the printed palette.** Night Sky shows a black feline with bright solar-orange and gold rosettes, warm yellow muzzle and dark paws. Watch how the rosettes turn around the volumes and remain visible at follower distance.

Shop pigment source `NightSky.png`, cell 5, counting left to right across each row of three, asset `71318936549140`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. forehead `#AB6F2C` (194, 154) · muzzle `#EEB16A` (213, 206) · forepaw `#36211E` (152, 274). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent the mantle tufts to the actual shoulder girdles with distal followers for delayed motion. Drive the claw source from ForeR at the paw. Root the heavy tail in the pelvic mass.

Current world passive targets to verify after the rebuild. Aura `Body/Species Panel rosettes@pair`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Slide a shoulder blade forward under the mantle as the head lowers to stalk. Sweep only the last third of the heavy tail before resting it. |
| Travel | Move with a long low stalking stride, compress the spine through the gather and place each broad hind paw near the departing forepaw's print. |
| Turn in both directions | Commit the head and near shoulder to the turn, delay the heavier tail and let the outer mantle tufts follow behind the wrist sweep. |
| Rest and recovery | Recover weight through a soft forepaw plant and a hindquarter gather. The shoulder mantle finishes after the claw retracts, followed by the tail. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Frost claw · `S56FrostClaw` · 0.09 s | 120° fan · 18-stud radius. The dark mantle follows a claw sweep a beat late, carrying a colder shadow across the fan. | Draw the right wrist below the mantle, rake the foreclaws through the fan and let the shoulder fringe clear the paw a beat later. |
| E | Longnight fall · `S56LongnightFall` · 0.37 s | Disc · 16-stud radius. The mantle expands into an overhead shadow, then falls across the entire patch in successive folds. | Hunch until the mantle rises above the withers, lift the near shoulder through the overhead cast and sink onto both pads as the folds fall. |
| F | Stolen outline · `S56StolenOutline` · 0.24 s | Lane · 18 × 36 studs. A flattened silhouette slips out of the mantle and stretches to fill the corridor. | Flatten the mantle against the long flank, extend the near wrist down the corridor and release the trailing outline past the toes. |
| R | Night double · `S56NightDouble` · 0.33 s | 120° fan · 20-stud radius. The shadow leaves the shoulder and rakes the same wide fan from the opposite side. | Turn the near shoulder away to shed the double, swipe back across the original fan and let the tail hold its direction until the opposite rake resolves. |
| Q | Long eclipse · `S56LongEclipse` · 0.5 s | Disc · 21-stud radius. The mantle wraps over the field, pauses with its edge visible, and draws back through every occupant. | Pull the mantle over both shoulders in a crouch, hold the outer fringe still at the eclipse edge and open it through the return with the claw emerging last. |

**Lookalike comparison.** S43 Eclipsa has a smaller compact body and fitted crescent. Longnight needs heavier paws, a longer shoulder mantle and a muscular dark tail that remains visible in silhouette. [Compare S43 Eclipsa](#S43)

**Play acceptance for this ID.** At full swipe, freeze the pale claw clear of the dark mantle and view the same pose beside Eclipsa. Reject a bobtail or a mantle fixed rigidly to the elbow.

<a id="S57"></a>

### S57 · Sunwheel

*Cheetah · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S57) · [Animal reference · Acinonyx jubatus](https://www.inaturalist.org/photos/57582224) · [Actual shop print · cell 4](../../../storefront/paid-pets/CrownVault.png) · [Illustrated sheet](pet-rebuild-handoff.html#S57)

**Starting condition.** The cheetah stands on short straight supports under a deep rectangular flank. The dark wrist blocks dominate the front.

**Target silhouette.** The cheetah should look lighter and longer-legged than either spotted cat beside it. A deep narrow chest, visibly tucked waist, raised hip and long balancing tail carry the sprint even with the crown removed.

**Scale and clearance.** Authored neutral envelope 4.7 × 7.0 × 8.2 studs (width × height × length). Current recipe form `gazelleCat` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the chest in a narrow vertical section and reduce flank width to roughly half the rib width before returning to slim hips. Fit three concentric shoulder bands to a curved disc. Match the royal print's gold coat, solid dark spots, blue sash and purple jewels.

**Construct and attach the appendages.** Keep the shins long and the feet more compact than the leopard's. Separate the heel and toe contacts on the braced wrist. Build the tail with a thin taper, banded toward the tip and held outside the running legs.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://132578891385256`. Print the tear streaks from eye corners toward the muzzle, short whisker dots and sharp sprint expression. Place the open crown behind the brow and keep the shoulder disc below the eye line at full reach.

**Apply the printed palette.** Crown Vault shows a golden spotted cheetah, white throat and cuffs, royal-blue cape with gold piping and a violet-gem crown. Keep the spots visible between costume sections.

Shop pigment source `CrownVault.png`, cell 4, counting left to right across each row of three, asset `112670737918003`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. cheek `#D8892D` (200, 182) · cape `#1D1B3C` (91, 166) · leaping foreleg `#F9B542` (130, 246). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Use separate shoulder girdle, foreleg, wrist and paw so the disc rotates with the shoulder while the strike originates at the planted forepaw. Rig lumbar spine and a three-link balancing tail for extension.

Current world passive targets to verify after the rebuild. Aura `Fore*/Braced Foreplate@out`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Stand with the hips slightly higher than the shoulders, flex the long rear hock and let the near shoulder disc turn a small amount as body weight shifts. |
| Travel | Show both suspended phases of a gallop. Fold the long legs close beneath the tucked waist, then extend fore- and hindlimbs in opposite directions with a broad tail counterarc. |
| Turn in both directions | Shorten the inside stride, flick the long tail outside the turn and keep the leading paw below its disc on contact. Re-open the spine once the heading settles. |
| Rest and recovery | Decelerate by placing the leading paw farther forward, compressing through shoulder and spine and letting the tail swing around last. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Sunstep · `S57Sunstep` · 0.13 s | 120° fan · 18-stud radius. A forepaw strike lights its shoulder disc and paints a warm pressure fan across the ground. | Load the near shoulder high, strike the forepaw downward on the fan release and let the physical disc follow the dropping girdle. |
| E | Sunwheel peal · `S57SunwheelPeal` · 0.35 s | Disc · 16-stud radius. The three physical shoulder rings convert a running rhythm into three visible broad pulses. | Lift the same shoulder into three progressively firmer running contacts. Rotate the concentric marks through the peal and release the wrist on the last contact. |
| F | Stride exposure · `S57StrideExposure` · 0.2 s | Lane · 18 × 36 studs. Successive footprints expose bands of daylight across the length of a wide lane. | Open the spine into the lane, set the forepaws on distinct successive marks and lift cleanly from each print as its daylight band appears. |
| R | Golden cadence · `S57GoldenCadence` · 0.35 s | 120° fan · 20-stud radius. The cheetah changes stride and the spacing between three illuminated fronts changes with it. | Begin at a short gathered pace, lengthen the stride to widen pulse spacing and contract it cleanly on the third cadence. |
| Q | Noon sprint · `S57NoonSprint` · 0.48 s | Disc · 21-stud radius. A full circuit charges the shoulder disc until the stored cadence becomes a broad radiant field. | Run the circuit with the disc turning in phase with each shoulder plant. On stored-cadence release, push from the last paw into one long collected-to-extended bound. |

**Lookalike comparison.** S56 Longnight has broad climbing paws and a mantle. Sunwheel should retain longer thin shins, a much deeper tuck, smaller feet and a shoulder sun disc. [Compare S56 Longnight](#S56)

**Play acceptance for this ID.** Shoot both cats in side-on suspension at the same camera distance. Reject a straight belly line, a disc detached in stride or a sash covering the whole rib taper.

<a id="S58"></a>

### S58 · Galecrown

*Red Kite · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#S58) · [Animal reference · Milvus milvus](https://www.inaturalist.org/photos/27653798) · [Illustrated sheet](pet-rebuild-handoff.html#S58)

**Starting condition.** Three gold crown elements distinguish the head. The red kite’s body and wing plan closely repeat Downburst and Typhoon.

**Target silhouette.** Shape the red kite around long angular wings, three distinct swept crown feathers and an open fork in the tail. The collection art contrasts a teal-gray body with warm amber inner feathers and a pale crest.

**Scale and clearance.** Authored neutral envelope 9.7 × 6.1 × 6.5 studs (width × height × length). Current recipe form `raptor` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build a small tapered breast below the high shoulder line. Step the inner wing slightly forward from the shoulder, bend at the wrist and extend separate tapered outer primaries. Finish the shorter tail coverts above the two longer lobes.

**Construct and attach the appendages.** Anchor all three crest feathers separately behind the brow. Give both fork lobes their own hinges. Tuck paired feet beneath the hips with distinguishable toes even when the outer wings extend.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://114778027596812`. Use the kite's own decal for its focused eye, pale facial marks and bill boundary. The physical hooked bill projects below the eye line and all three crown tips remain above it at maximum pitch.

**Apply the printed palette.** Use deep teal and umber on the eagle's back, white/cream in head and chest feathers, gold on feet and inner flight feathers. Give the pale crown a separate color break from the wing shoulders.

Frequent opaque hues sampled from the original animal illustration, in approximate order of coverage. `#FB9820` · `#4A686F` · `#131619` · `#A75D1F` · `#FADFBC`.

**Rig and moving release.** Crest carries the live cast pose. Add child controls for the three vanes and route the physical release along the posed leading wing edge. Give both tail lobes their independent yaw so the fork can steer beneath the crown.

Current world passive targets to verify after the rebuild. Aura `Crest/Crest Lobe@top`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold the fork slightly open, trim its two lobes independently and let each crest tip follow a head adjustment at a slightly different rate. |
| Travel | Use long gliding passes with occasional deep downstrokes. The amber inner fingers spread under load while the outer primary tips retain their angular silhouette. |
| Turn in both directions | Set the inside fork lobe against the turn like a rudder, lower the near wing and point the crown into the new airflow. Recenter the two tail lobes on successive beats. |
| Rest and recovery | After a dive, flare the fork, open the wings and return the crest to three visible resting tips without snapping them into one line. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Crown sweep · `S58CrownSweep` · 0.11 s | 120° fan · 18-stud radius. Three crown feathers steer the leading-wing wake into a wide divided fan. | Draw the three vanes backward to load, drive the leading wing down to release the divided fan and reopen the crest in staggered order. |
| E | Kite gyre · `S58KiteGyre` · 0.35 s | Lane · 18 × 36 studs. The forked tail steers two wind streams down one broad corridor and brings them together at its end. | Yaw both fork lobes toward the lane, bank the wings to guide the separated air streams and close the fork to steer them together. |
| F | Tail rudder · `S58TailRudder` · 0.25 s | Disc · 14-stud radius. The fork turns in opposite directions and spins a crosswind through the whole disc. | Pitch the two tail lobes in opposite directions, roll the crown toward the rotating crosswind and unwind the fork after the disc passes. |
| R | Feather vane · `S58FeatherVane` · 0.35 s | 120° fan · 20-stud radius. Each crown feather changes pitch and sends a broad gust across the fan from a different side. | Set each crest feather to a separate pitch, sweep the leading wing through each accepted gust and restore the vanes from the rear forward. |
| Q | Split storm · `S58SplitStorm` · 0.49 s | Disc · 21-stud radius. Two traveling air masses open a quiet seam then close it, sweeping the entire field on both passes. | Hold the two wings on opposed bearings to open the seam. Pull the outer fork lobes inward on the closing pass and flare them again to steady the exit. |

**Lookalike comparison.** S42 Meridart has thin streamers and a red throat. Galecrown should display a wider fork, angular fingered wings and three separate ivory-tipped crown feathers. [Compare S42 Meridart](#S42)

**Play acceptance for this ID.** Look down the fork toward the crest from behind at maximum dive. Reject a feature that reads as a single square tail or a crown that merges into the near leading edge.

<a id="L01"></a>

### L01 · Stormray

*Spotted Eagle Ray · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L01) · [Animal reference · Aetobatus narinari](https://www.inaturalist.org/photos/195315918) · [Actual shop print](../../../storefront/paid-pets/L01.png) · [Illustrated sheet](pet-rebuild-handoff.html#L01)

**Starting condition.** Stormray already has a broad, low spread and three bright spines. Its blunt head and short tail interrupt the eagle ray’s diamond outline.

**Target silhouette.** A flattened eagle-ray diamond carries a raised gilt saddle and three separate spines. The tip of the whip extends behind the folded trailing edge.

**Scale and clearance.** Authored neutral envelope 9.5 × 3.3 × 9.6 studs (width × height × length). Current recipe form `ray` and release family `back`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Replace the old broad blunt head with two short projecting rostral lobes. Build a pearl keel under the head, then short onyx courses widening to the shoulder and narrowing behind it. Set gilt chevrons and spotted cream tiles into the upper wing.

**Construct and attach the appendages.** Fan forward wing wedges from a thick, joined root into pointed corners. Cut back the trailing edge toward the waist. Narrow the tail base through flexible overlapping sections to a fine striped tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://89309328970446`. Keep the ray’s printed low eyes, pupils and alert markings on shallow cheek planes. Recess the red forehead jewel and curve the gold head fittings around the eye line.

**Apply the printed palette.** Use ivory on the underside, midnight and gold patterning above, gold dorsal armor and one red spiral accent near the wing. Preserve the eyes as a painted face and the weapon halo as its own effect.

Shop pigment source `L01.png`, individual portrait, asset `137199137788475`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. dark dorsal marking `#382931` (120, 285) · gold fin trim `#FAC959` (182, 278) · ventral lip `#FCAF4C` (243, 400). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Hinge both wings at their roots and outer thirds, and the whip in at least two places. Seat three spine mounts behind one another. Bind the primary outlet to the foremost posed spine and check the other spine accents at full bank.

Current world passive targets to verify after the rebuild. Aura `Body/Dorsal Power Fin@top`. Trail `Fin*/Leading Spar@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Pulse one low ripple outward along the wings. Raise the spines out of phase while the tail tip drifts behind the body. |
| Travel | Drive a wave from the chest to both outer tips. The long tail trails the wake with a delay through the narrow stock. |
| Turn in both directions | Dip the inner wing, flare the opposite corner and delay the tail as the body banks. Reveal the pearl underside during the change of heading. |
| Rest and recovery | Level the saddle first. Let the outer wing and last tail joint finish their oscillation separately. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Spine zap · `L01SpineZap` · 0.09 s | 120° fan · 18-stud radius. The three gold spines lift in sequence and shed a broad fan of charged wake behind the bank. | Lead the bank with the snout. Raise the three ridges in a short sequence, release the charged fan and lower the trailing ridge last. |
| E | Gilded tempest · `L01GildedTempest` · 0.37 s | Lane · 18 × 36 studs. Opposite wing edges lay down two charged wakes. A gold crosscurrent sweeps the entire corridor between them. | Spread both outer wings to tension the two lane edges. Press the tips down as the crosscurrent leaves and flatten the saddle behind it. |
| F | Bank reversal · `L01BankReversal` · 0.29 s | Disc · 14-stud radius. The ray rolls over its own wake, releasing a broad upward discharge from the water surface. | Flex the near wing and roll over the former wake. Expose the pale keel at the upward pulse, then use the opposite tip to level. |
| R | Spine relay · `L01SpineRelay` · 0.3 s | 120° fan · 20-stud radius. Charge moves through the three physical ridges, steering three successive full-width sweeps. | Transfer the load along the dorsal ridges. Each spine tilts toward the next full-width pulse, then returns separately into the saddle. |
| Q | Storm inversion · `L01StormInversion` · 0.5 s | Disc · 21-stud radius. The ray dives beneath a suspended charge sheet and rolls it inside out across the whole field. | Gather both wings high, dive under the suspended sheet and invert the bank at release. Let the whip finish the roll after the wing corners open. |

**Lookalike comparison.** Compare Moontide S41. Stormray should show angular gilt wing patterning, a raised three-spine saddle and a long whip against Moontide’s crescent disc. [Compare S41 Moontide](#S41)

**Play acceptance for this ID.** Hide titles and effects. Count all three spines from behind and distinguish the pointed near wing from the trailing tail at follower distance. Freeze at peak bank to check the spine socket.

<a id="L02"></a>

### L02 · Squallfin

*Sailfish · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L02) · [Animal reference · Istiophorus platypterus](https://www.inaturalist.org/photos/152543) · [Actual shop print](../../../storefront/paid-pets/L02.png) · [Illustrated sheet](pet-rebuild-handoff.html#L02)

**Starting condition.** The sail rises above a box body, but the sailfish has a blunt mammal-like muzzle with a small nose tile. Its rear is as deep as its middle.

**Target silhouette.** A long silver bill leads a narrow white spindle, tall serrated pink sail and deeply forked tail. Leave air between sail, blade and upper tail lobe.

**Scale and clearance.** Authored neutral envelope 4.6 × 6.0 × 10.2 studs (width × height × length). Current recipe form `sailfish` and release family `nose`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build behind the cheek with alternating deep and narrow courses. Widen across the pectoral girdle, draw the lower belly up into a narrow tail stock and run black slashes diagonally over silver flanks.

**Construct and attach the appendages.** Construct the bill in tapering steps from the upper jaw. Use individual pink membrane panels between swept rays, short pectoral fins at distinct roots and two unequal sickle-shaped caudal lobes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://78839206716376`. Print the red eye, pupil, slash markings and jaw-line expression across the cheek. Fit the long pale bill under the eye and keep black face lines clear of its socket.

**Apply the printed palette.** Use cool silver-white on the flank and bill, bold dark slash marks on cheek and body, and saturated pink/crimson on the dorsal sail. Keep the dark fin rays visible inside the colored sail.

Shop pigment source `L02.png`, individual portrait, asset `88431328604537`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. silver cheek `#D0BDD5` (300, 202) · pink sail `#E43071` (177, 170) · flank marking `#2D202B` (192, 317). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Hinge the sail at its base, the pectorals separately, and the tail at stock and fin. Set CastOrigin at the posed bill tip facing its axis.

Current world passive targets to verify after the rebuild. Aura `Body/Sail Ray@back`. Trail `Tail/Forked Tail Tip@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Flutter the posterior rays while the gill covers close. A small tail-stock wave holds the spindle in place. |
| Travel | Push with the whole caudal fork. Feed the bend forward through the stock, keeping the bill steady and the sail stretched above it. |
| Turn in both directions | Set the inside pectoral and sweep the fork outward. Lead the new heading with the bill before the tall sail banks. |
| Rest and recovery | Let the tail overshoot once as the bill levels. Lower posterior sail rays after the fork settles. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Bill sweep · `L02BillSweep` · 0.1 s | 120° fan · 18-stud radius. The bill cuts a broad fan out of a standing water sheet. | Draw the bill across the shoulder, then carve the fan laterally. Let the fork counter-sweep after the tip exits. |
| E | Squall spindle · `L02SquallSpindle` · 0.38 s | Lane · 18 × 36 studs. The sail catches a crosswind and rolls its broad water sheet into a traveling spindle. | Open the sail into the crosswind and brace the far pectoral. Roll the silver flank under the sail as the spindle releases, then ease the pitch. |
| F | Reef tack · `L02ReefTack` · 0.26 s | Disc · 14-stud radius. The fish changes tack inside a circular patch and folds the wake back across it. | Curl tightly inside the disc, kick the tail through the tack and lay the wake back over itself. Return the bill first. |
| R | Full sail · `L02FullSail` · 0.37 s | 120° fan · 20-stud radius. A raised dorsal sail casts three consecutive water blades across the fan. | Raise the leading sail rays, then work the middle and rear rays through the three existing releases. Drop the sail aft after the final blade. |
| Q | Breaking reach · `L02BreakingReach` · 0.47 s | Lane · 22 × 44 studs. Two long tacks fold a broad wake together, then the bill splits it down the lane. | Use two opposing tacks to gather the wake. Align the bill along the seam, thrust through on the lane release and arc the caudal fork behind it. |

**Lookalike comparison.** Compare Orbithorn S52. The sailfish has a broad-based bill, pink sail and vertical fork, distinct from the narwhal’s spiralled tusk and horizontal flukes. [Compare S52 Orbithorn](#S52)

**Play acceptance for this ID.** Check side silhouette with the card hidden, then compare the pink ridge and black cheek slashes against L02.png. Track the tip through both sides of a tack.

<a id="L03"></a>

### L03 · Stillwind

*Northern Harrier · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L03) · [Animal reference · Circus hudsonius](https://www.inaturalist.org/photos/134615032) · [Actual shop print](../../../storefront/paid-pets/L03.png) · [Illustrated sheet](pet-rebuild-handoff.html#L03)

**Starting condition.** The pale harrier shares the raptors’ slab wings and broad chest panel. The raised collar feathers on the print barely affect the model’s outline.

**Target silhouette.** A pinched harrier waist balances long, narrow wings and a banded tail. Three white ruff feathers rise behind the eye band into a pointed crown.

**Scale and clearance.** Authored neutral envelope 10.1 × 5.9 × 6.7 studs (width × height × length). Current recipe form `raptor` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Replace the old chest panel with a low, projecting keel above tapered belly plates. Pack ivory and lavender courses around the neck. Step charcoal violet coverts over the back and leave the tail root exposed.

**Construct and attach the appendages.** Articulate carpal bends and build separated pale-tipped outer primaries at different reaches. Fold feather layers in nesting order. Terminate slim legs in curved gripping talons.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://121108573164873`. Retain the raptor eye print below the black band. Sculpt the cere, a small hooked beak and raised white collar points, leaving room between crown, face and folded wrists.

**Apply the printed palette.** Use pale lavender-white for crest and lower body, ink black on the eye band and charcoal-violet on wing and collar. Converging blue/pink spell light stays separate from the plumage.

Shop pigment source `L03.png`, individual portrait, asset `86137210470481`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. pale crest `#DFC2EC` (253, 182) · violet wing `#20173D` (438, 240) · dark throat wrap `#1F0E4C` (269, 272). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Give left and right wing roots, elbows and wrists separate pivots. Anchor the near release to its actual outer primary and paired emitters to the corresponding wing joints. Set shoulders behind the skull.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Leading Spar@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Keep talons planted at rest. Ruffle one of the three collar feathers and ease a wrist open before tucking it under the coverts. |
| Travel | Glide in a shallow V interrupted by a long harrier downstroke. Open fingertip primaries in sequence at the end of the stroke. |
| Turn in both directions | Raise the outer elbow, roll over the low inside wrist and spread the tail to arrest yaw. |
| Rest and recovery | Brake with both wings cupped. Fold primaries past the tail edges before closing the upper shoulder feathers. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Stillfeather · `L03Stillfeather` · 0.11 s | 120° fan · 18-stud radius. The outer primaries draw heat from moving air and sweep a wide frozen wake. | Close the wing tips under a small load. Snap the near primaries across the fan and recoil at the wrist. |
| E | Quiet squall · `L03QuietSquall` · 0.37 s | Disc · 16-stud radius. A pocket of air stops moving over the disc, then its rime falls across the full patch. | Cup the air between both wings, hold over the disc and roll the primaries outward as the rime falls. |
| F | Thermal theft · `L03ThermalTheft` · 0.24 s | Lane · 18 × 36 studs. The harrier draws a broad rising thermal out of the corridor and leaves a descending frost sheet. | Lift with a rising paired stroke, then pitch forward and drive a descending sheet down the lane. Tail fan balances the dive. |
| R | Hover hush · `L03HoverHush` · 0.35 s | Disc · 17-stud radius. A stationary hover chills the field in successive outward passes. | Spread to a stationary hover, alternately flatten the outer wrist on each outward pass, then bring both wings level. |
| Q | Dead calm · `L03DeadCalm` · 0.48 s | Disc · 21-stud radius. The bird removes lift from a bank of cold air and drops it in one continuous curtain across the area. | Load both wings overhead, briefly remove lift and sweep the whole canopy downward. Recover through spread primaries after the curtain falls. |

**Lookalike comparison.** Compare Spearwing P02. Stillwind’s narrow wrists, white ruff and dark eye band distinguish it from the broad white-and-gold gyrfalcon. [Compare P02 Spearwing Gyrfalcon](#P02)

**Play acceptance for this ID.** From the rear count the long outer primaries and the three collar points. Run a folded pose and a full spread to check that the eye band and bill remain visible.

<a id="L04"></a>

### L04 · Ashbell

*American Toad · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L04) · [Animal reference · Anaxyrus americanus](https://www.inaturalist.org/photos/130773208) · [Actual shop print](../../../storefront/paid-pets/L04.png) · [Illustrated sheet](pet-rebuild-handoff.html#L04)

**Starting condition.** The toad stands with extended legs and a level flat back. Its cheek gills resemble small fins, leaving little of the crouch or bell pouches.

**Target silhouette.** A crouched toad sits wide and low between folded thighs. Two broad, round cheek pouches project beneath a red pointed cowl.

**Scale and clearance.** Authored neutral envelope 6.4 × 4.2 × 6.4 studs (width × height × length). Current recipe form `toad` and release family `gills`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Raise the shoulder just above the eye line, taper the belly between the hips, then widen into the folded thighs. Step charcoal, hot-red and russet plates into the dorsal hood. Stack copper rims around paler inflated pouch centers.

**Construct and attach the appendages.** Fold the hind knee forward and the long ankle back beside the belly. Overlap the tibia with a separate foot. Spread toes from a palm block on each forefoot.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://117050141905378`. Carry the toad’s printed yellow eyes, low pupils and open croak expression on the head. Shape the eye hoods and adjacent pouches without covering the cheek print at peak inflation.

**Apply the printed palette.** The actual toad print has a warm tan muzzle and belly below a black-and-red hood, dark limbs and ember highlights. Keep the red hood, hot cheek rims and light throat distinguishable.

Shop pigment source `L04.png`, individual portrait, asset `114399977569515`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. warm muzzle `#B96028` (269, 317) · red hood `#B1181C` (223, 144) · forefoot `#C32129` (161, 464). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Give both pouch rims articulated volume leaves, hinge each folded hind leg independently and set paired outlet locators at their real lips. The cowl belongs to the skull.

Current world passive targets to verify after the rebuild. Aura `Emitter*/Gill Blade@out`. Trail `Hind*/Toe@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Pulse the throat centrally, then expand alternate pouches. Keep the toes resting and the belly low enough to show a crouch. |
| Travel | Lead a short hop with forefeet lifting. Extend the folded hind limbs together and receive the landing with the hands spread. |
| Turn in both directions | Keep one planted hand as the body pivots. Draw the inside hind foot closer and let the opposite pouch lag. |
| Rest and recovery | Absorb the landing into the thighs and slowly unroll the pouch lips. Set forefeet before the next inflation. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Ash pouch · `L04AshPouch` · 0.1 s | Disc · 13-stud radius. A cheekful of ash foams outward into a broad landing patch. | Inflate the near cheek against a planted forefoot. Squeeze the rim forward into the ash patch, then fold its side leaves inward. |
| E | Bellows bank · `L04BellowsBank` · 0.35 s | Lane · 18 × 36 studs. Copper-rimmed pouches pump a low bank of expanding ash foam along the lane. | Pump the pouches in alternating strokes over a low lane. Lead each pulse with the copper lip, keeping the shoulders below the eye line. |
| F | Cinder raft · `L04CinderRaft` · 0.29 s | Disc · 14-stud radius. A floating crust forms over the field then breaks under a second breath. | Exhale a low crust, settle over the haunches, then break it with a second stronger cheek compression. |
| R | Ash lift · `L04AshLift` · 0.35 s | 120° fan · 20-stud radius. The cheeks alternate pressure and lift fan-wide sheets of ash from the floor. | Shift pressure left to right while lifting each rim off its forefoot. Sweep the rising ash fan and set both cheeks low again. |
| Q | Caldera foam · `L04CalderaFoam` · 0.49 s | Disc · 21-stud radius. A bubbling ash bed rises across the marked disc and collapses in broad overlapping blisters. | Spread both pouches to their fullest width, hold the low crouch and collapse them in an overlapping sequence as the caldera settles. |

**Lookalike comparison.** Compare Fogglass S11. Ashbell has a broad pear-shaped stance, two copper bell rims below a peaked red cowl and heavy grounded hindquarters. [Compare S11 Fogglass](#S11)

**Play acceptance for this ID.** Use a low pen camera. Resolve both bell openings apart from the front toes, including when the near cheek is fully expanded. Trace the near outlet through a turning cast.

<a id="L05"></a>

### L05 · Duskbell

*Grey-headed Flying-fox · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L05) · [Animal reference · Pteropus poliocephalus](https://www.inaturalist.org/photos/187227977) · [Actual shop print](../../../storefront/paid-pets/L05.png) · [Illustrated sheet](pet-rebuild-handoff.html#L05)

**Starting condition.** Duskbell has a flat wing edge, small feet and a gold crest above the head. Its throat bell and fox-like muzzle disappear in the front view.

**Target silhouette.** A russet flying-fox muzzle projects from a deep black hood. Violet fingered wings cup around an open bronze throat bell.

**Scale and clearance.** Authored neutral envelope 9.9 × 5.5 × 4.4 studs (width × height × length). Current recipe form `bat` and release family `jaw`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build a tapered fur collar and short rib cage, narrowing toward the pelvis. Stack a dark rim around a hollow bell beneath the chin, with clearance for its lime-edged hood tie and small clapper.

**Construct and attach the appendages.** Angle long finger spars out from the wrists. Step violet membranes between spars with scalloped trailing edges. Give each small hanging foot its own ankle and hooked toes.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://115066491871607`. Print the fox’s narrowed lime-lit eyes and slanting muzzle marks. Build broad cupped ears, cheeks and snout around the printed expression and leave space beneath the muzzle.

**Apply the printed palette.** Keep the black hood around the orange/brown flying-fox face, plum-violet membranes, lime piping and warm gold throat bell. Show the pinkish inner ears above the hood.

Shop pigment source `L05.png`, individual portrait, asset `80824065494474`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. wing membrane `#6A0F66` (110, 221) · inner ear `#7041A4` (305, 163) · throat `#973E15` (233, 336). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent spar roots to the wrist, bell body to the throat and clapper to its own swing pivot. Align CastOrigin on the near rim. Check cupped wings against the clapper at full closure.

Current world passive targets to verify after the rebuild. Aura `Crest/Crest Lobe@front`. Trail `Wing*/Leading Spar@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Float on shallow alternating strokes. Let the clapper trail each bob under the chin while the ears track independently. |
| Travel | Draw the wings forward on the upstroke and spread the fingers at the downstroke. Keep the russet snout ahead of the cowl. |
| Turn in both directions | Bank from one shoulder, fold its outer fingers inward and let the bell swing toward the outside of the turn. |
| Rest and recovery | Open both cuffs to brake, tuck the feet and damp the clapper over a shorter arc after the wingbeat settles. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Clapper pulse · `L05ClapperPulse` · 0.09 s | 120° fan · 18-stud radius. The physical throat clapper rings once as the wings cup its broad forward pressure fan. | Draw the clapper back as the wings cup the face. Send it across the rim with a single stroke, then catch it under the jaw. |
| E | Dusk toll · `L05DuskToll` · 0.36 s | Disc · 16-stud radius. The throat bell launches a low note and a softer overtone that sweep the same large landing patch at different heights. | Lower the body to set a deep toll. Ring it low and let the bell rebound through a higher overtone while the feet remain tucked. |
| F | Belfry return · `L05BelfryReturn` · 0.22 s | Lane · 18 × 36 studs. The wing membranes reflect the outgoing note back through the lane in one broad curtain. | Throw the note forward through open wings, rotate both wrists to catch the returning front and draw it back toward the bell. |
| R | Muted bronze · `L05MutedBronze` · 0.34 s | 120° fan · 20-stud radius. The bat damps the bell mid-swing and releases the trapped note sideways across the fan. | Stop the swinging clapper with one wrist-side membrane, then uncover the mouth sideways to spill the trapped note across the fan. |
| Q | Night carillon · `L05NightCarillon` · 0.47 s | Disc · 21-stud radius. Successive wingbeats open and close the throat bell's aperture, pumping an entire field of low pressure waves. | Open and close the finger frame around the bell with successive downbeats. On the last pulse widen the span and let the bell swing freely. |

**Lookalike comparison.** Compare Echowing S02. Duskbell has a long fox-like muzzle, aubergine membranes and a suspended bell beneath its chin. [Compare S02 Echowing](#S02)

**Play acceptance for this ID.** View from beneath the wing and from the front. See daylight around the clapper in both the folded pose and release. Compare the purple membranes and lime hood rim to L05.png.

<a id="L06"></a>

### L06 · Belltusk

*Wild Boar · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L06) · [Animal reference · Sus scrofa](https://www.inaturalist.org/photos/30500419) · [Actual shop print](../../../storefront/paid-pets/L06.png) · [Illustrated sheet](pet-rebuild-handoff.html#L06)

**Starting condition.** The two ivory tusks are visible but point outward and down in straight segments. The back runs level across the boar.

**Target silhouette.** Drive the silhouette forward from a high bristled shoulder to a low rump, short snout and two upturned ivory tusks.

**Scale and clearance.** Authored neutral envelope 5.7 × 5.5 × 7.8 studs (width × height × length). Current recipe form `boar` and release family `tusks`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step a deep brown breast into a narrow neck beneath the black-and-gold cowl. Arch honey-gold shoulder plates in short overlapping courses and step each bristle down toward the hip.

**Construct and attach the appendages.** Place four short, stout legs under the barrel. Split the hooves at the toe and change the hind angle at the hock. Turn each tusk outward from its broad jaw socket and up into an ivory point.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://78918739471602`. Print the close-set boar eyes, pupils, nose markings and stubborn expression. Fit the pink snout, cheek pads and cowl rim around the print so the tusk roots clear the cheeks.

**Apply the printed palette.** Use chestnut-brown hide, rose snout and pale ivory/gold tusks beneath black hood and gold armor. Keep the tusks visible against the surrounding gilt fittings.

Shop pigment source `L06.png`, individual portrait, asset `125266603557608`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. snout `#D76E4C` (320, 310) · gold armor `#F2AC29` (151, 266) · hoof `#2D282D` (253, 509). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Drive tusks from the jaw with paired tip locators and the saddle from the shoulder. Keep the main attack origin between them on a posed jaw frame. Bind each forehoof under its shoulder.

Current world passive targets to verify after the rebuild. Aura `Horn*/Horn Tip@out`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift weight forward onto one hoof. Let the nose root around and the shoulder bristles rock after it. |
| Travel | Use a front-heavy trot. Land the forehooves firmly, then bring the rump and paired hind hooves under the barrel. |
| Turn in both directions | Plant the inside forehoof, sweep the low snout across and push the shoulder around with the outside hind leg. |
| Rest and recovery | Brace both forehooves and roll the shoulder load back onto the hind feet. Let the bristles settle in order. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Tusk knock · `L06TuskKnock` · 0.13 s | 120° fan · 18-stud radius. A shoulder dip loads the saddle and the paired tusks direct its released pressure through a fan. | Dip one shoulder for the load. Knock upward with both tusks and check the rebound with the rear foot. |
| E | Gilt ram · `L06GiltRam` · 0.39 s | Lane · 18 × 36 studs. The boar drives a buckling brass-colored impulse down the lane with its full shoulder mass. | Drive the full front quarter through the lane and send the brass-colored impulse from the braced jaw. Let the hind feet run up beneath it. |
| F | Shoulder check · `L06ShoulderCheck` · 0.29 s | Disc · 14-stud radius. The plate takes a false impact, then rebounds into a circular shock field. | Take the false impact on one plate, swing the chest sideways at the rebound and redistribute the weight across both forehooves. |
| R | Load transfer · `L06LoadTransfer` · 0.32 s | 120° fan · 20-stud radius. The boar rolls weight from the outer tusk to the inner one and sweeps the stored impulse across the fan. | Load the outer tusk first and turn the jaw toward the inner tusk. Carry the sweep across the fan before the rim clears the shoulder. |
| Q | Last buttress · `L06LastButtress` · 0.49 s | Lane · 22 × 44 studs. The shoulder holds a wide pressure front still, then lets it run the entire lane in one release. | Drop the shoulder and hold the pressure front between the tusks. Straighten through all four feet as the held front leaves down the lane. |

**Lookalike comparison.** Compare Sunbastion L17. The boar carries two curved lateral teeth, a pink snout and bristled back. The rhino carries a central nose horn and a wraparound collar. [Compare L17 Sunbastion](#L17)

**Play acceptance for this ID.** From the front, count two distinct upturned tips. Freeze the deepest jaw dip to ensure the gold shoulder and cowl clear both. Match the ivory tusks and pink nose against the print.

<a id="L07"></a>

### L07 · Reapjack

*Brown Hare · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L07) · [Animal reference · Lepus europaeus](https://www.inaturalist.org/photos/1843520) · [Actual shop print](../../../storefront/paid-pets/L07.png) · [Illustrated sheet](pet-rebuild-handoff.html#L07)

**Starting condition.** Reapjack’s straight ears and small equal feet make a four-post silhouette. The side lacks the brown hare’s folded hock or long rear foot.

**Target silhouette.** A brown hare crouches on two deep haunches and long folded rear feet. One wheat-fringed ear rises above the other through the green hood.

**Scale and clearance.** Authored neutral envelope 4.3 × 7.4 × 6.0 studs (width × height × length). Current recipe form `hare` and release family `heel`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Narrow the rib cage behind the front shoulders, raise the rump with inset oval courses and inset a small tail button. Split the forest-green cowl at the ear roots and lay the black cape between the haunches.

**Construct and attach the appendages.** Overlap the short forelegs at the elbows. Tuck long rear feet lengthwise below the folded hocks. Build each ear from a round root, broad pale blade and tapering fringed tip.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://105415799971719`. Retain a printed pale hare muzzle and narrow red-lit eyes. Deep green hood plates shade the print from above and angle outward beside the cheeks.

**Apply the printed palette.** Use a cool grey/pale muzzle and pink ear interiors, dark green hood, red eye detail in the face texture and emerald hardware. The green blade and crimson moon provide scene accents.

Shop pigment source `L07.png`, individual portrait, asset `97764742318379`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. cheek `#C6A4A0` (320, 278) · inner ear `#A36E75` (279, 118) · hood `#1A3D2A` (274, 227). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Pivot the ears separately at their true roots and hinge thigh, shin and long heel. Bind the release to the posed hind heel, clear of the wheat fringe.

Current world passive targets to verify after the rebuild. Aura `Ear*/Outer Ear@back`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Tuck one long foot closer, twitch the near ear forward and hold the far ear against the cowl. |
| Travel | Push off from the hind toes. Let forefeet take the landing before gathering the long rear feet beneath the body again. |
| Turn in both directions | Drop the inside ear and plant the outside hind foot obliquely. Bring the tucked body around it before pushing off. |
| Rest and recovery | Sink into both haunches, set the long heels down, then allow the wheat-fringed ear to rise after the other. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Harvest kick · `L07HarvestKick` · 0.13 s | 120° fan · 18-stud radius. A hind kick raises ripe stalks in a fan. The swept seed heads strike the whole marked area. | Gather one hind leg tightly. Snap the heel outward through the fan, then fold the long foot back beneath its thigh. |
| E | Threshing turn · `L07ThreshingTurn` · 0.35 s | Lane · 18 × 36 studs. The hare runs beside a row of stalks and bends it into a rolling wave across the corridor. | Bound beside the row as ear and cowl stream backward. Each passing heel drives another section of the rolling wave. |
| F | Lodged crop · `L07LodgedCrop` · 0.27 s | Disc · 14-stud radius. A ring of wheat lies flat, then springs upright throughout the marked patch. | Sink the belly low and pin the circular stalk bed with both long feet. Extend the back and lift the heels as it springs upright. |
| R | Second harvest · `L07SecondHarvest` · 0.3 s | 120° fan · 20-stud radius. Seed from the first sweep germinates into a second broad fan on the return kick. | Sweep with one heel and recoil over the supporting foot. Drive a distinct return kick as the second fan germinates. |
| Q | Golden field · `L07GoldenField` · 0.49 s | Disc · 21-stud radius. Stalks grow in concentric swaths and bow toward the center before shedding their seed together. | Set both heels wide, rise through the haunches as the swaths grow, then draw the feet together under the body at the central release. |

**Lookalike comparison.** Compare Zipjack S04. The deep folded haunches, trailing wheat fringe, crimson eyes and dark green hood identify Reapjack beside the runner. [Compare S04 Zipjack](#S04)

**Play acceptance for this ID.** Compare from a low side camera and directly behind. The two feet must extend under their haunches at rest, then separate after kick release without clipping the cowl.

<a id="L08"></a>

### L08 · Dawnchime

*Red Junglefowl · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L08) · [Animal reference · Gallus gallus](https://www.inaturalist.org/photos/3784873) · [Actual shop print](../../../storefront/paid-pets/L08.png) · [Illustrated sheet](pet-rebuild-handoff.html#L08)

**Starting condition.** The comb and tail give a junglefowl cue. The breast remains a vertical panel and the tail forks into short chunky bars.

**Target silhouette.** An upright ivory junglefowl balances a deep breast against a tall, arched sickle-feather fan. Talons and comb lobes break the outline at opposite ends.

**Scale and clearance.** Authored neutral envelope 5.6 × 7.6 × 6.8 studs (width × height × length). Current recipe form `bird` and release family `crest`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Expand the lower chest in short courses before pulling it into the hips. Layer cream coverts over warm white flanks. Fit two gold clasps and a hollow ivory hood around the upper neck.

**Construct and attach the appendages.** Fan the tail from a narrow rump root. Carry two long sickle feathers over in staggered tapering curves with daylight underneath. Build the small wings from coverts and gold-edged flight feathers. Separate forward toes and rear spur.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://125129047805224`. Use the bird’s printed eyes, pupils and wattled expression under a gold comb. Shape the beak profile and build pendant wattles under its hinge without covering the expression.

**Apply the printed palette.** Use ivory and cream wing and mantle faces, warm gold trim and clasps, a warm ochre beak and feet. Separate pale gold crest against the brighter white crown cloth.

Shop pigment source `L08.png`, individual portrait, asset `134134399187112`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. wing `#CBA89D` (136, 298) · mantle `#E9CCC5` (274, 355) · foot `#F9A003` (279, 534). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Give the crest, jaw, wings, sickles, hocks and talons independent carriers. Align CastOrigin to the crest. Keep the tail attached behind the hips through a rising crow pose.

Current world passive targets to verify after the rebuild. Aura `Crest/Crest Lobe@back`. Trail `Tail/Forked Tail Tip@pair`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Lift the breast with a breath. Let the two curved tail tips wobble with different amounts of lag. |
| Travel | Step heel-to-toe in a quick upright strut. Counterbalance each footfall with a small backwards sweep of the sickle fan. |
| Turn in both directions | Plant the inside toes and cant the tail away from the turn. Lift the opposite wing enough to clear the mantle clasp. |
| Rest and recovery | Fold the gold-edged wings, lower the wattles and let the longer sickle settle behind the shorter one. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Comb spark · `L08CombSpark` · 0.08 s | 120° fan · 18-stud radius. Three comb lobes brighten in order and release a warm sunrise fan from the brow. | Brace the feet and advance the comb lobe by lobe. Lead the forward glow with the brow, then lower the neck. |
| E | Dawn peal · `L08DawnPeal` · 0.37 s | Disc · 16-stud radius. A crow frees stored daylight. The leading edge sweeps a disc like a sunrise over a hill. | Inflate the chest into a crow, tip the beak up and open the sunrise front from the crest. Fold the wrist after release. |
| F | Day line · `L08DayLine` · 0.25 s | Lane · 18 × 36 studs. A bright horizon travels down the lane, lifting from ankle height to head height. | Crouch to drop the comb near ankle height, then rise into a full neck extension as the horizon lifts down the lane. |
| R | First light · `L08FirstLight` · 0.31 s | 120° fan · 20-stud radius. A small dawn glint becomes a broad moving sheet when the rooster opens its wings. | Charge with wings tight to the breast. Open the near wing first and sweep the gold edge through the broad dawn sheet. |
| Q | High morning · `L08HighMorning` · 0.48 s | Disc · 21-stud radius. Three sunlit horizons sweep the area from different bearings and disappear overhead. | Turn the breast toward three successive bearings. Carry each horizon with a separate wing and crest stroke, then tuck both sickles clear. |

**Lookalike comparison.** Compare Coilcrest S15. Dawnchime has a deep rooster breast, separate comb lobes and long curved sickles, framed by ivory and gold. [Compare S15 Coilcrest](#S15)

**Play acceptance for this ID.** Inspect a side silhouette with a human avatar. The deep breast should balance the fan. Check crown-to-cowl and gold-wing-to-tail clearance at full spread.

<a id="L09"></a>

### L09 · Floecrest

*Harbor Seal · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L09) · [Animal reference · Phoca vitulina](https://www.inaturalist.org/photos/190781270) · [Actual shop print](../../../storefront/paid-pets/L09.png) · [Illustrated sheet](pet-rebuild-handoff.html#L09)

**Starting condition.** Floecrest uses the same rectangular body and narrow flipper strips as the whales. Its rear fork reads as a fish tail.

**Target silhouette.** A bellied harbor seal rests on wide shoulders and flared foreflippers. Two separate webbed hind feet trail behind a tiny tail.

**Scale and clearance.** Authored neutral envelope 4.9 × 4.2 × 7.8 studs (width × height × length). Current recipe form `seal` and release family `breast`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step pearl and blue-gray courses down from the shoulder girdle into a narrowing waist. Lay ice-blue plates over the breast and forehead and mount the cool steel crown clear of the eyes.

**Construct and attach the appendages.** Fan the near and far foreflippers from broad axillary roots into distinct digit plates. Split the rear into two flattened webbed feet with a gap around the tiny tail.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://111222688762631`. Paint seal eyes, pupils, whisker pads and blunt muzzle markings as one species decal. Frame the whiskers with short cheeks and keep the frost blade away from the face.

**Apply the printed palette.** Use pale slate and ice-grey skin, charcoal and steel-blue armor and cyan seams. Keep the frost blade distinct from the near-side foreflipper.

Shop pigment source `L09.png`, individual portrait, asset `116664468972790`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. flank `#AFB1C5` (279, 413) · foreflipper `#C1C6E0` (182, 490) · steel armor `#385E81` (197, 266). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Hinge foreflippers at the shoulders and let the hind feet angle independently. Ground the belly in pen rest. Place CastOrigin at the posed chest plate, with clearance for the near flipper.

Current world passive targets to verify after the rebuild. Aura `Body/Species Panel glacierPlate@front`. Trail `Fin*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Raise the head over the shoulder and settle onto one foreflipper. Open the opposite webbing slightly. |
| Travel | Land travel uses coordinated belly undulation, with the shoulder and hips alternately rising. Keep rear webbing together during the forward pull. |
| Turn in both directions | Pull the near flipper in and plant the far webbing to guide a broad pivot. The rear feet trail rather than steering from a fish-like fork. |
| Rest and recovery | Spread both foreflippers and settle the breast onto them. Let the rear webbing fan apart as the body stops. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Chest brace · `L09ChestBrace` · 0.15 s | 120° fan · 18-stud radius. Pressure from the chest lifts a broad floating slab and tips its edge into the fan. | Load the breast between the foreflippers, lift the prow of the slab and drive its edge forward with a chest thrust. |
| E | Floe plate · `L09FloePlate` · 0.38 s | Disc · 17-stud radius. The seal rears over one large disc of water and a buoyant floe rocks across the whole surface. | Rear from the foreflipper brace, sink onto the belly and tip the floe under the marked disc. Roll the near shoulder down after the rock. |
| F | Underfloater · `L09Underfloater` · 0.27 s | Lane · 18 × 36 studs. A submerged slab travels down the lane and breaches across its full width. | Flatten the chin against the breast and sweep the flippers behind to drive the hidden slab. Lift the shoulder on the breaching beat. |
| R | Ice raft roll · `L09IceRaftRoll` · 0.36 s | Disc · 16-stud radius. Opposite foreflippers rock a circular floe until both faces have crossed the field. | Use alternating left and right foreflipper pushes to rock the circular raft. Keep the torso rolling through both faces of the move. |
| Q | Pack-ice swell · `L09PackIceSwell` · 0.48 s | Disc · 21-stud radius. Several broad rafts rise on one swell, tilt together and roll force through the full patch. | Raise the breast and spread both webbed feet with the swell. Lean through the raft train in one connected wave and settle. |

**Lookalike comparison.** Compare Berguga L12. The seal bears weight on foreflippers and has paired hind feet. The beluga tapers into a narrow stock and horizontal flukes. [Compare L12 Berguga](#L12)

**Play acceptance for this ID.** From behind count two hind feet and the tiny central tail. View the chest source during a fully braced pose and compare the blue armor under neutral light to L09.png.

<a id="L10"></a>

### L10 · Sleetcoat

*Alpine Marmot · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L10) · [Animal reference · Marmota marmota](https://www.inaturalist.org/photos/281597745) · [Actual shop print](../../../storefront/paid-pets/L10.png) · [Illustrated sheet](pet-rebuild-handoff.html#L10)

**Starting condition.** The marmot stands on four similar pillars under a flat flank. Its short upright haunch and slanted coat plates are hard to find.

**Target silhouette.** The marmot sits on a deep rounded rump with short raised hands, tucked hind feet and a rounded muzzle inside the pointed blue hood.

**Scale and clearance.** Authored neutral envelope 4.7 × 5.7 × 5.6 studs (width × height × length). Current recipe form `marmot` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the hips from wide low courses, narrow the waist and widen the chest just under the chin. Stack three diagonal indigo slats over the shoulders, exposing dark fur and violet-blue garment shadow between layers.

**Construct and attach the appendages.** Set the hind feet forward along the seated haunch. Break the wrists and elbows distinctly, make the near raised palm broad enough to support the painted orb pose and add separate blunt claws.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://99502411582723`. Keep the marmot’s printed eyes, pale buck-tooth grin, cheeks and whiskers above the hood opening. Make the muzzle a short protruding wedge. Leave the brim clear when it looks down.

**Apply the printed palette.** Use warm brown coat, cream muzzle and paws, deep violet-blue robe and hood, bright ice-blue gem and orb. Preserve the animal's light cheek under the dark hood.

Shop pigment source `L10.png`, individual portrait, asset `131083625353173`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. cheek `#EBD4BC` (223, 240) · mantle `#313D5A` (243, 368) · forefoot `#AF7170` (356, 502). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent three coat rows to articulated back plates, with forearm and paw pivots independent of the mantle. Install the outlet on the raised pad. Hood follows the skull.

Current world passive targets to verify after the rebuild. Aura `Fore*/Paw@top`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock on the haunches, lift a paw toward the snout and let the shoulder slats fan slightly with the breath. |
| Travel | Pitch forward out of the seat into short alternating bounds. Close the back plates for the landing, then open the upper shoulder again. |
| Turn in both directions | Place the outer forepaw ahead of the haunch and pivot across it. The diagonal slats should overlap naturally with either side nearer the camera. |
| Rest and recovery | Bring both hind feet back in front, lower the abdomen onto its seat and lift the near palm back into its resting position. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Sleet pad · `L10SleetPad` · 0.12 s | 120° fan · 18-stud radius. The raised pad tips the first coat plate and sheds a fan of fine sleet. | Lift the forward pad beneath the lowest coat plate. Flick it upward to shed the sleet fan and return the wrist under the shoulder. |
| E | Shingle fall · `L10ShingleFall` · 0.38 s | Disc · 16-stud radius. Three dorsal layers rise above the marked field and slip down in successive sheets. | Compress all three rows, then let top, middle and lower layers slip separately as their sheets fall. |
| F | Slab release · `L10SlabRelease` · 0.26 s | Lane · 18 × 36 studs. A broad strip peels off the armored back and skates downrange at floor height. | Arch the back, run the raised paw along the coat edge and peel one long strip forward. Drop the shoulder toward the low lane. |
| R | Second coat · `L10SecondCoat` · 0.31 s | 120° fan · 20-stud radius. An outer coat lifts to reveal a fresh layer. Each release sweeps the full fan. | Open the outside coat with a half-turn, expose the fresh second layer and sweep the reverse shoulder back across the fan. |
| Q | Avalanche molt · `L10AvalancheMolt` · 0.49 s | Disc · 21-stud radius. All coat layers rise, refreeze overhead and fall across the field in a staggered avalanche. | Gather the layers overhead with both paws. Sink onto the broad haunches under their sequential fall, closing the coat last. |

**Lookalike comparison.** Compare Cragfist S21. Sleetcoat is upright, round-cheeked and carries a light paw inside layered indigo cloth. The wombat is broad and digs from low shoulders. [Compare S21 Cragfist](#S21)

**Play acceptance for this ID.** Hide the staff and orb while checking the seated silhouette. Watch all three slats clear each other during the raised-arm load, then inspect claws against the hood.

<a id="L11"></a>

### L11 · Icewire

*White-necked Puffbird · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L11) · [Animal reference · Notharchus hyperrhynchus](https://www.inaturalist.org/photos/60395189) · [Actual shop print](../../../storefront/paid-pets/L11.png) · [Illustrated sheet](pet-rebuild-handoff.html#L11)

**Starting condition.** Two open crest loops read clearly. The puffbird has the same square head and upright rectangular bib as other perched birds.

**Target silhouette.** A compact puffbird has a deep rounded breast, short stout bill and broad blue shoulder armor under two tall open cyan crest loops.

**Scale and clearance.** Authored neutral envelope 7.0 × 5.2 × 4.7 studs (width × height × length). Current recipe form `bird` and release family `crest`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step a pale neck band into a deep cream breast that pinches over the feet. Shingle short dark-blue folded wings over the rear flank and place the silver shoulder plates in separate offset rows.

**Construct and attach the appendages.** Keep the wing wrist close to the body at rest, with three short outer feathers visible behind the elbow. Build two small gripping feet and bend each crown loop from a distinct base around a real opening.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://74726144681989`. Print the sharp blue eyes and dark brow bars. Fit the compact amber bill below them. Break the crest and cheek plates around the eyes so the print remains legible in profile.

**Apply the printed palette.** Keep the pale owl-like cheek patches and warm gold beak of the depicted puffbird, deep navy mantle and cyan runes/crown. Separate its short bill and compact feet from Winterglass's round disc.

Shop pigment source `L11.png`, individual portrait, asset `108802843517806`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. cheek `#E5E4F4` (274, 278) · breast `#C3C6DD` (248, 394) · mantle `#01378E` (166, 342). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Hinge the paired loops separately from the crown and put the main outlet between them. Parent shoulders to the thorax, wrists to the wings and feet to short hocks.

Current world passive targets to verify after the rebuild. Aura `Crest/Open Crest Wire@pair`. Trail `Wing*/Leading Spar@mid`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Alternate a small head tilt and a twitch of one loop. Raise the breast without spreading the compact wings. |
| Travel | Use a few short rapid wing strokes followed by a level glide. The stiff shoulder armor moves with the wing root while loop tips lag. |
| Turn in both directions | Cant the receiver-side loop and drop its wing. Bring the outer folded tail around without covering the opposite loop. |
| Rest and recovery | Set the gripping feet, tuck the wings in overlapping order and let the near loop oscillate once. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Loop zap · `L11LoopZap` · 0.09 s | 120° fan · 18-stud radius. Twin antenna loops pick up noise, then project it as a wide comb-shaped front. | Aim both loops outward to pick up the signal. Cross their planes briefly and return them apart as the comb front leaves. |
| E | Icewire rail · `L11IcewireRail` · 0.34 s | Lane · 18 × 36 studs. One loop transmits and the other receives. The interference curtain travels down a broad lane. | Push one loop forward as transmitter, hold its partner back to receive, then swap the tilt as the curtain travels the lane. |
| F | Open channel · `L11OpenChannel` · 0.2 s | Disc · 14-stud radius. A resonant dead zone forms over the field and collapses on the receiver's retune. | Flatten the shoulders and hold both loops still over the patch. Snap the receiving loop to a new angle at collapse. |
| R | Frequency hop · `L11FrequencyHop` · 0.3 s | 120° fan · 20-stud radius. The bird hops three carrier frequencies, each producing a broad sweep at a different height. | Hop once through each of three frequency changes, indexing the two loops to different heights and replanting the short toes. |
| Q | Wideband · `L11Wideband` · 0.47 s | Disc · 21-stud radius. Both loops sweep the full spectrum and move an interference maximum through the entire disc. | Open both loops to their widest separation. Roll the head through the spectral sweep, cross the shoulders and return to a compact perch. |

**Lookalike comparison.** Compare Snowlens S19. Icewire has a stout bill, tucked wings, white neck and two open wire loops, while the owl is framed by facial discs. [Compare S19 Snowlens](#S19)

**Play acceptance for this ID.** At 48-pixel card scale see two loop holes around the crown. Check the gap between the paired emitters in profile and beneath the open shoulder armor.

<a id="L12"></a>

### L12 · Berguga

*Beluga · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L12) · [Animal reference · Delphinapterus leucas](https://www.inaturalist.org/photos/212179651) · [Actual shop print](../../../storefront/paid-pets/L12.png) · [Illustrated sheet](pet-rebuild-handoff.html#L12)

**Starting condition.** The white color separates Berguga from Hollowbell, but the front remains square and the little muzzle projects like a nose tile. The melon is absent in profile.

**Target silhouette.** A rounded white forehead projects ahead of the eyes over a short beak. Full shoulders narrow continuously toward a thin stock and broad paired flukes.

**Scale and clearance.** Authored neutral envelope 4.7 × 4.3 × 10.1 studs (width × height × length). Current recipe form `whale` and release family `head`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Build the melon in offset domed courses that overhang the face. Continue the full neck into a white and icy gray spindle, laying blue crystal trim on dorsal facets and leaving the top smooth behind the melon.

**Construct and attach the appendages.** Fan each pectoral from an actual shoulder root, with rounded leading edge and narrower tip. Stack short tail blocks to form a flexible stock leading to two horizontally flaring flukes with a central notch.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://115692159897029`. Print the small dark beluga eyes, pupils and open friendly mouth. Use curved cheek and beak courses to frame the forehead, clearing the eye when the head pitches down.

**Apply the printed palette.** Use pale blue-white on the whale, cool grey in the joints, black-blue harness pieces and small cyan fittings. The translucent blue wyrm is the spell layer.

Shop pigment source `L12.png`, individual portrait, asset `101583067008478`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. melon `#B4C9EF` (346, 259) · ventral cheek `#9FAACF` (335, 317) · harness `#1C3150` (197, 330). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Drive the emitter from the curved face of the melon on the skull. Articulate spine, stock and flukes in a vertical flex. Hinge the pectorals separately for bank control.

Current world passive targets to verify after the rebuild. Aura `Head/Head@top`. Trail `Tail/Forked Tail Tip@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Float in a slow vertical undulation. Lift the melon a little before the stock follows, then settle with pectorals angled out. |
| Travel | Thrust from the flukes in the vertical plane. Let the full body follow from the stock into the narrow neck. |
| Turn in both directions | Drop the inside pectoral and arch the long tapered tail behind the head. Keep the bulbous melon leading the turn. |
| Rest and recovery | Open the pectorals to brake, decrease fluke amplitude and level the head as the last tail bend unwinds. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Melon note · `L12MelonNote` · 0.13 s | 120° fan · 18-stud radius. The forehead bends a broad outgoing click fan downward into the floor. | Tip the melon down while sweeping the tail upward. Send the broad click from beneath the forehead, then lift the nose. |
| E | Iceberg sounding · `L12IcebergSounding` · 0.34 s | Disc · 16-stud radius. A narrow pilot click finds the landing patch. Its return opens a broad vertical field through that patch. | Aim a narrow pilot nod at the patch, pause for the return and drive a second deeper nod through the vertical field. |
| F | Subsurface bounce · `L12SubsurfaceBounce` · 0.25 s | Lane · 18 × 36 studs. A click reflects below the floor and sweeps up through the full corridor. | Point the head low along the corridor, flex the body underneath and lift the melon through the returning floor-bounce. |
| R | Focal shift · `L12FocalShift` · 0.32 s | 120° fan · 20-stud radius. Changing head pitch moves the strongest part of a broad forward pressure fan from near to far. | Keep the flukes steady as the skull pivots from near aim to far aim. Let the strongest front travel down the fan as the head rises. |
| Q | Deep return · `L12DeepReturn` · 0.46 s | Disc · 21-stud radius. Several deep echoes arrive at different angles and each sweeps the entire marked field. | Brace with pectorals open and turn the melon across successive deep returns. Finish in a level hover as the last echo clears. |

**Lookalike comparison.** Compare Hollowbell S27. Berguga’s white overhanging melon, short beak and notched flukes stand apart from the darker bell-tailed whale. [Compare S27 Hollowbell](#S27)

**Play acceptance for this ID.** From a side camera expose the brow overhang beyond the beak. Check the melon socket through the steepest downstroke, and separate flukes from the adjacent pale armor.

<a id="L13"></a>

### L13 · Winterglass

*Snowy Owl · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L13) · [Animal reference · Bubo scandiacus](https://www.inaturalist.org/photos/597055401) · [Actual shop print](../../../storefront/paid-pets/L13.png) · [Illustrated sheet](pet-rebuild-handoff.html#L13)

**Starting condition.** Winterglass shares Snowlens’s box head and flat eye print. Wider wing panels supply span, but the rim of a snowy owl’s facial disc is missing.

**Target silhouette.** A hovering snowy owl spreads long white wings around a broad facial disc, a short hooked bill and a dark crystal collar. Its talons hang clear beneath the belly.

**Scale and clearance.** Authored neutral envelope 10.0 × 6.2 × 5.0 studs (width × height × length). Current recipe form `owl` and release family `eyes`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Stack two shallow stepped facial fans toward a central bill saddle. Build a deep shoulder mantle in three overlapping midnight and ice-blue rows. Pinch the belly above feathered legs.

**Construct and attach the appendages.** Layer a thick inner wing through a distinct carpal joint and terminate it in separated white primaries tipped with ice blue. Split talons into toes and hooks, leaving dark gaps around their bases.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://107678639447000`. Print a symmetrical owl stare, dark pupil shapes and the small markings between the eyes. The contour feather rows belong around the outer disc. Keep the high crystal collar below the printed face.

**Apply the printed palette.** Use snow white face and breast, dark navy outlines and mantle, pale ice-blue flight planes and bright cyan talon and chest accents beneath its white, dark-flecked crown. Keep the printed eye surrounds dark.

Shop pigment source `L13.png`, individual portrait, asset `118137404988716`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. white forehead `#D7CCDA` (248, 246) · cape `#333962` (381, 330) · inner wing `#56BAF8` (125, 298). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Articulate each mantle shutter independently, attach the eye origin to the head and pair sockets with the correct sides. Give the legs and outer wrists independent folds below the wings.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Stepped Flight Panel@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold a shallow hover with slow wing coverts lifting and falling. A small head swivel should clear both mantle shutters. |
| Travel | Use a deep quiet downstroke opening the outer primaries. Curl the wrist and tuck the talons under the belly on recovery. |
| Turn in both directions | Sweep the head around to find the heading, followed by asymmetric wrist pitch and a delayed swing of the lower feet. |
| Rest and recovery | Raise the shoulders to brake, settle the crystal rows in sequence and tuck the talons before returning to a quiet hover. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Glass gaze · `L13GlassGaze` · 0.1 s | 120° fan · 18-stud radius. The eye ring directs one shoulder shutter across a wide fan of refracted cold. | Raise the shoulder nearest the directing eye. Send one shutter across the fan, keeping the hooked bill visible as the shoulder retracts. |
| E | Winterglass fall · `L13WinterglassFall` · 0.37 s | Disc · 16-stud radius. Three mantle plates project a canopy over the aimed disc and close it in overlapping sweeps. | Open all three mantle layers above the head and close the projected canopy in overlapping strokes. Finish with clear separation under the chin. |
| F | Shutter sweep · `L13ShutterSweep` · 0.27 s | Lane · 18 × 36 studs. A glass panel pivots like a shutter through a wide corridor. | Load one wing sideways and pivot a single long shutter through the corridor. Let the opposite wrist counterbalance. |
| R | Polar aperture · `L13PolarAperture` · 0.31 s | 120° fan · 20-stud radius. The owl changes the spacing of its mantle plates and opens two broad windows of cold in succession. | Change the spacing between the raised plates to open one window, tuck, and open the second at a different angle. |
| Q | Full occlusion · `L13FullOcclusion` · 0.47 s | Disc · 21-stud radius. A dome of interlocking shutters closes, then reopens in a single expanding wave across the field. | Gather the shutters together into a dome. Close its top from both shoulders, then flare the outer wings on the expanding wave. |

**Lookalike comparison.** Compare Snowlens S19. Winterglass should show long spread pale primaries, suspended claw silhouette and three dark crystal mantle rows around the face. [Compare S19 Snowlens](#S19)

**Play acceptance for this ID.** View the original L13 card beside a frontal close-up. Check both printed eyes through the fully closed shutter pose and count the mantle rows from behind.

<a id="L14"></a>

### L14 · Foilroll

*Southern Long-nosed Armadillo · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L14) · [Animal reference · Dasypus novemcinctus](https://www.inaturalist.org/photos/528221418) · [Actual shop print](../../../storefront/paid-pets/L14.png) · [Illustrated sheet](pet-rebuild-handoff.html#L14)

**Starting condition.** Foilroll uses the tortoise body construction. Layers pile on a square back and a short tail leaves little of the long-nosed armadillo.

**Target silhouette.** A low long-nosed armadillo carries a rounded gold barrel on short clawed legs. Its bare pointed face and long ringed tail project beyond the shields.

**Scale and clearance.** Authored neutral envelope 4.8 × 4.3 × 7.8 studs (width × height × length). Current recipe form `tortoise` and release family `shell`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Reduce the square core to a narrow underbody. Arch the shoulder shield, then three separate encircling bands and a tapered rump cap. Use warm gold overlap ridges with skin-colored gaps and brown belly below.

**Construct and attach the appendages.** Construct short legs with strong forearm roots and long digging nails. Step down the tail diameter through many overlapping rings and leave the last several free of the rump.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://70627556813442`. Print the small alert eyes, pink nose markings and smiling jaw on a narrowed face. Extend the pointed rostrum beneath the eye plane and set two ears apart behind the gold brow.

**Apply the printed palette.** Keep the cast-facing fist and back bands gold with amber recesses. Expose brown armadillo skin and pale muzzle/claws between the metal pieces.

Shop pigment source `L14.png`, individual portrait, asset `139945880747820`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. shell band `#C78846` (177, 234) · muzzle `#D28F50` (330, 349) · fist `#F2A031` (259, 445). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Bind the three moving bands to successive spinal hinges, both shields to their body masses and the tail rings to a bending chain. Put CastOrigin on the leading shoulder plate.

Current world passive targets to verify after the rebuild. Aura `Body/Stepped Carapace Band@top`. Trail `Body/Stepped Carapace Band@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Take a shallow breath under the middle band. Let the long nose sniff the floor as the tail tip draws a short arc. |
| Travel | Use a low, quick shovel-foot walk. Transfer the slight spine flex from front shield to rear bands, then trail the tail. |
| Turn in both directions | Curl along the inside shoulder. Rotate the rump around and let the long tail cut a wider curve. |
| Rest and recovery | Open the tucked vertebrae one after another, set the foreclaws down and allow the last ring to settle behind the rump. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Foil bump · `L14FoilBump` · 0.17 s | 120° fan · 18-stud radius. A shoulder panel unfolds like stiff foil and presses a broad crease through the fan. | Lower the shoulder, tilt the leading plate outward and stamp the crease across the fan. Let the nose follow the plate back in. |
| E | Sunfold press · `L14SunfoldPress` · 0.35 s | Lane · 18 × 36 studs. The three middle shell bands unroll in a row and project a broad folded plane downrange. | Curl tightly through all three bands. Extend them shoulder to hip at the lane release and let the tail straighten last. |
| F | Reverse crease · `L14ReverseCrease` · 0.27 s | Disc · 14-stud radius. An embossed field flexes up, reverses the fold, and flattens under its occupants. | Compress the back into a shallow arch, reverse the fold under the rump and press the belly toward the marked disc. |
| R | Concertina · `L14Concertina` · 0.36 s | Lane · 20 × 40 studs. Three linked folds compress and expand along a wide corridor. | Pass three sequential compressions down the spine. Drive each expansion with the following shield so the folds visibly progress downrange. |
| Q | Uncreased sun · `L14UncreasedSun` · 0.49 s | Disc · 21-stud radius. A fully folded disc opens from the middle, sending each fold outward before the whole field lies flat. | Roll into the tightest supported tuck, then unfold outward from the middle band. Set foreclaws wide as the last field fold flattens. |

**Lookalike comparison.** Compare Cairnshell S33. Foilroll has a separate shoulder shield, three mobile bands and a long ringed tail. The tortoise carries a deeper, continuous shell. [Compare S33 Cairnshell](#S33)

**Play acceptance for this ID.** Film the three-quarter tuck. Count three band gaps at neutral, show the gold front lip exposed through the curl and separate the tail from the back foot in rear view.

<a id="L15"></a>

### L15 · Sunstreak

*Caracal · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L15) · [Animal reference · Caracal caracal](https://www.inaturalist.org/photos/29894444) · [Actual shop print](../../../storefront/paid-pets/L15.png) · [Illustrated sheet](pet-rebuild-handoff.html#L15)

**Starting condition.** Sunstreak’s ear tips identify a cat, but it shares Whiteout’s slab sides and short tail. Its long-legged caracal profile is missing.

**Target silhouette.** A long-legged caracal has deep haunches above slender hocks, a narrow warm muzzle, swept ear tassels and a long balancing tail.

**Scale and clearance.** Authored neutral envelope 4.2 × 6.6 × 7.7 studs (width × height × length). Current recipe form `lynx` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Widen the shoulder and upper thigh on either side of a tight waist. Step russet fur into a pale muzzle and belly. Split the ornate gold shoulder and flank plates at the waist so the narrow silhouette can flex.

**Construct and attach the appendages.** Hinge the long lower legs under oval thigh masses and build pale paws from offset toe blocks. Wrap each front ankle closely with gold. Taper the tail away from the hind feet and feather the long dark tassels backward.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://73025366718958`. Print the long almond eyes, pupils, nose stripe and muzzle markings. Fit the gold forehead crest between the ears and leave furry cheek and ear margins visible.

**Apply the printed palette.** Use warm tan/cream coat, dark ear tassels, gold armor and collar, and discrete red ties. The curved bright slash belongs to the action.

Shop pigment source `L15.png`, individual portrait, asset `136653662596028`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. ear `#B03D37` (340, 189) · cheek `#E6B193` (346, 310) · gold armor `#E89B2E` (223, 368). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Parent each tassel to its ear, wraps to the lower leg, CastOrigin to the striking front wrap’s back edge and the tapering tail to successive caudal pivots.

Current world passive targets to verify after the rebuild. Aura `Ear*/Outer Ear@top`. Trail `Fore*/Lower Limb@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift the weight onto the rear legs and lift one front paw clear of the floor. Let each tassel tip sway independently. |
| Travel | Use a long feline stride with hind paws tracking the leads. Keep shoulder armor riding the shoulder while the wrist bands turn with each step. |
| Turn in both directions | Plant the near forepaw on a diagonal and swing the haunches around it, with the long tail counterbalancing outside the turn. |
| Rest and recovery | Lower the raised forepaw, straighten the wrists and let the tassel tips and tail tip finish separately. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Ankle cut · `L15AnkleCut` · 0.1 s | 120° fan · 18-stud radius. The front wrap lays a broad light ribbon and the paw sweeps it across the fan. | Draw a ribbon from the striking wrap as the paw extends. Sweep it sideways with the wrist and let the toes close after the fan clears. |
| E | Tassel gale · `L15TasselGale` · 0.34 s | Lane · 18 × 36 studs. The caracal runs over its own ribbon. Each contact sends a wide ripple down the suspended track. | Lower and lengthen the gait along the suspended ribbon. Mark the existing ripple contacts with distinct front-paw strikes, then slow the tail. |
| F | Air tread · `L15AirTread` · 0.28 s | Disc · 14-stud radius. The animal plants one paw above the ground and transfers the landing across a circular light surface. | Raise the front paw and hold it above the floor, drop the wrist onto the circular plane and absorb the landing into the elbow. |
| R | Ribbon switch · `L15RibbonSwitch` · 0.33 s | Lane · 20 × 40 studs. Two luminous tracks cross and a running pulse transfers between their full-width lanes. | Cross-step between the tracks. Redirect the pulse by transferring load from one wrap to the other, then uncross the forelegs. |
| Q | Sun circuit · `L15SunCircuit` · 0.48 s | Disc · 21-stud radius. A looped light track surrounds the patch, then unwinds inward across its entire area. | Orbit the patch with the tail held out for balance. Bring the leading paw inward to guide the final coil and stop on a tucked hind leg. |

**Lookalike comparison.** Compare Vortexlynx F01 and Whiteout S29. Sunstreak’s long tapering tail, thin hocks, swept black tassels and close gold wraps should read from behind. [Compare F01 Vortexlynx](#F01) · [Compare S29 Whiteout](#S29)

**Play acceptance for this ID.** See a stripe of background between both tassels during a full turn. Freeze the striking ankle in extension and check the wrap, paw and socket move together.

<a id="L16"></a>

### L16 · Foilwing

*Common Green Darner · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L16) · [Animal reference · Anax junius](https://www.inaturalist.org/photos/374837307) · [Actual shop print](../../../storefront/paid-pets/L16.png) · [Illustrated sheet](pet-rebuild-handoff.html#L16)

**Starting condition.** Foilwing’s near and far wing panels merge into paddles over a rectangular body. The broad head nearly hides the eyes, and the abdomen stops short.

**Target silhouette.** A darner balances four extended amber wings around a compact thorax, paired emerald eyes and an abdomen visibly longer than the body.

**Scale and clearance.** Authored neutral envelope 10.4 × 3.0 × 8.3 studs (width × height × length). Current recipe form `dragonfly` and release family `wings`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Sculpt two opposed eye surrounds around a narrow face. Widen the thorax between the four root sockets. Step down yellow and charcoal abdomen segments toward a pointed rear cap. Place teal sparsely under the bright gold fittings.

**Construct and attach the appendages.** Place forewing roots forward and higher, hindwings aft and wider. Make each thin membrane from a few shaped panels under a brass leading rib. Give each of six short legs its own bent knee and hooked tarsus.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://115522048838644`. Wrap the dragonfly’s printed emerald facets and pupil detail around the raised eye carriers. Keep the small amber face clear between both eyes. Wings and antennae attach behind it.

**Apply the printed palette.** Use amber membrane, copper-gold ribs, dark striped abdomen and turquoise compound-eye pigment. Keep the four gold wings readable when electrical light is disabled.

Shop pigment source `L16.png`, individual portrait, asset `133159376444588`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. upper membrane `#F7BE15` (115, 202) · eye `#00AE7E` (284, 227) · dark abdomen `#332724` (223, 426). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Use four independent leading-edge hinges. Preserve the original wing-family control and paired posed emitters, with the principal charge between the forward joints.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Flight Membrane@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Hold a stationary hover with separate fore- and hindwing phases. Let the fine abdomen tip correct small drift. |
| Travel | Lean the thorax into translation. Increase the stroke of the aft pair to drive forward while the front pair holds lift. |
| Turn in both directions | Offset right and left phases to pivot almost in place. Countersteer with a slight opposite bend at the tip of the abdomen. |
| Rest and recovery | Level the eyes, restore the forewing pair first and let the wider hindwings come back into their hover cycle. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Wing spark · `L16WingSpark` · 0.08 s | 120° fan · 18-stud radius. Four wings beat out of phase and the lit veins project a broad moiré fan. | Lead with one diagonal wing pair and bring the second pair through on the next phase. Release the moiré front as the ribs cross in view. |
| E | Four-wing relay · `L16FourWingRelay` · 0.37 s | Lane · 18 × 36 studs. Forewing and hindwing pairs overlap, sending a moving light lattice through a wide lane. | Close the fore/hind separation on the relay beat, then spread the rear wings lower as the gold lattice travels away. |
| F | Hover fringe · `L16HoverFringe` · 0.24 s | Disc · 14-stud radius. A sustained hover draws a circular interference fringe that sweeps inward. | Hold the abdomen level in a tight hover and roll the outer tips inward while the circular fringe converges. |
| R | Beat offset · `L16BeatOffset` · 0.33 s | 120° fan · 20-stud radius. The forewing pair changes phase halfway through a sweep, reversing the bright stripes across the fan. | Start with all four wings open. Reverse the forewing phase halfway through the sweep while the hind pair continues its original stroke. |
| Q | Sunfoil exposure · `L16SunfoilExposure` · 0.46 s | Disc · 21-stud radius. Four independent wing rhythms synchronize for one field-wide flash and separate into traveling fringes. | Gather four separate rhythms into one spread at the field-wide flash. Let each pair leave the matched phase in a visible sequence. |

**Lookalike comparison.** Compare Goldchirr L18 and Blueflash S31. The long yellow-black abdomen and four flat, separate amber blades distinguish this darner from a roof-wing cicada or a beetle with cases. [Compare L18 Goldchirr](#L18) · [Compare S31 Blueflash](#S31)

**Play acceptance for this ID.** From high three-quarter, trace all four wings to separate roots at neutral and at release. At card size verify that the green eyes and long segmented abdomen remain distinct.

<a id="L17"></a>

### L17 · Sunbastion

*White Rhinoceros · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L17) · [Animal reference · Ceratotherium simum](https://www.inaturalist.org/photos/57287523) · [Actual shop print](../../../storefront/paid-pets/L17.png) · [Illustrated sheet](pet-rebuild-handoff.html#L17)

**Starting condition.** Sunbastion has two raised brow prongs instead of a clear nose horn. Slim legs and a straight topline undermine the mass of a white rhinoceros.

**Target silhouette.** A slate-white rhino sets a low sloping head ahead of a huge shoulder hump, three gold collar plates and wide three-toed feet. A single dominant ivory nose horn leads.

**Scale and clearance.** Authored neutral envelope 5.4 × 5.5 × 8.5 studs (width × height × length). Current recipe form `rhino` and release family `horns`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Stack hefty short shoulder courses behind a narrower neck. Rise into a rounded hump and taper to a lower rump. Wrap honey-gold armor over the shoulder with dark seams exposing the gray hide.

**Construct and attach the appendages.** Give each leg a thick proximal mass, slightly flexed knee and broad foot with three blunt toe pads. Narrow the short tail to a dark tuft. Build a deep muzzle and broad horn base that steps into a single upturned point.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://108666725425664`. Use the printed determined eye, nostrils and jaw crease on the muzzle surround. Distinct small ear cups sit behind the head and clear the plated neck.

**Apply the printed palette.** Keep dark slate-purple hide, pale ivory horn tips and heavy honey-gold armor. Leave a dark neck gap ahead of the plate collar.

Shop pigment source `L17.png`, individual portrait, asset `104424006622118`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. hide `#846059` (305, 278) · armor `#EC982D` (131, 310) · horn `#FCD9B3` (417, 189). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Bind the nose horn to the skull, the three folding collar leaves to the chest and the outlet to the horn base pointing up its scoop. Preserve leg clearance during the lowest head dip.

Current world passive targets to verify after the rebuild. Aura `Head/Banded Hood Plate@pair`. Trail `Hind*/Paw@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Settle from one shoulder to the other, nose close to the ground. Move the small ears while the broad feet remain planted. |
| Travel | Use a deliberate, heavy four-beat walk. Shoulders roll under the armor and toes bear load before the hind feet advance. |
| Turn in both directions | Keep the inside forefoot planted. Swing the horn in a low arc while the far forefoot steps across and the collar follows the chest. |
| Rest and recovery | Lift the heavy head, straighten the front knees and settle collar leaves from lower to upper without touching the horn. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Horn brace · `L17HornBrace` · 0.18 s | 120° fan · 18-stud radius. The horn scoops a broad hinged barrier upright and tips it through the fan. | Lower the horn beneath the barrier, extend the forelegs and tip the scoop forward through the fan. Brace the landing through the broad toes. |
| E | Sunfoil bulwark · `L17SunfoilBulwark` · 0.38 s | Disc · 17-stud radius. Three collar plates open linked shield panels around a disc. The panels swing across the interior. | Spread the three collar plates around the disc while holding the low horn forward. Return each leaf after the connected shield sweep. |
| F | Rampart roll · `L17RampartRoll` · 0.27 s | Lane · 18 × 36 studs. A broad barrier tips into the next one down the lane like a row of gates. | Drive the near shoulder under the first barrier. Continue the nod down the lane and take the return load in the front legs. |
| R | Gate swing · `L17GateSwing` · 0.34 s | 120° fan · 20-stud radius. Two heavy panels pivot from the horn in opposite directions across the same fan. | Align the horn with the hinge, shift the head left then right as the two panels pivot, and stabilize the chest ahead of the rump. |
| Q | Citadel fold · `L17CitadelFold` · 0.49 s | Disc · 21-stud radius. A complete enclosure of hinged panels folds flat toward the center in a single ordered sweep. | Brace between the front feet as the collar opens around the area. Fold the front leaves down toward the center, then raise the head through the opening. |

**Lookalike comparison.** Compare Belltusk L06. Sunbastion’s central horn, three collar leaves and broad toe pads distinguish the rhino from the boar’s separate lateral tusks. [Compare L06 Belltusk](#L06)

**Play acceptance for this ID.** Check a low frontal camera and the deepest brace. Preserve daylight between horn, collar and brow, and match gold armor coverage against the slate flanks in L17.png.

<a id="L18"></a>

### L18 · Goldchirr

*Swamp Cicada · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#L18) · [Animal reference · Neotibicen tibicen](https://www.inaturalist.org/photos/248452) · [Actual shop print](../../../storefront/paid-pets/L18.png) · [Illustrated sheet](pet-rebuild-handoff.html#L18)

**Starting condition.** Goldchirr’s broad flat side panels and rod feet resemble Foilwing. In profile the cicada lacks a steep roof over a compact abdomen.

**Target silhouette.** A squat cicada sets a steep amber roof over its short tapered abdomen. Side-set eyes, six bent legs and the tented wing ridge read from a rear camera.

**Scale and clearance.** Authored neutral envelope 8.8 × 3.7 × 6.1 studs (width × height × length). Current recipe form `cicada` and release family `back`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Widen the head beyond the compact thorax, then taper the abdomen into the roof opening. Expose a ribbed tymbal on each side below the wing roots and carry gold clockwork trim along the thorax.

**Construct and attach the appendages.** Hinge two long forewings at the roof ridge, setting narrow amber plates over smaller folded hindwings. Fan copper veins along each slope. Give the front pair of legs strong bent femora and taper all six feet.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://119392385877498`. Print the side-facing eyes and teal highlights on fitted surfaces over the lateral head masses. Leave visible space beneath the antennae for the dark facial print.

**Apply the printed palette.** Use amber and copper clock-veined wings, warm brown/gold shell and a small turquoise gem against a dark face. Keep open membrane cells distinguishable from the clock backdrop.

Shop pigment source `L18.png`, individual portrait, asset `122041384235006`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. wing `#CA6A1F` (407, 253) · shell `#B0833B` (259, 355) · thorax gem `#24978A` (259, 342). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Drive separate left/right shutters, hindwings and two tymbals from the thorax. Place CastOrigin between the ribbed sound plates facing the head.

Current world passive targets to verify after the rebuild. Aura `Wing*/Leading Spar@mid`. Trail `Wing*/Stepped Flight Panel@back`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Open the near wing fractionally to expose one tymbal, pulse it, then close it over the folded hindwing. |
| Travel | Open the tent on launch and unfold the short hindwings. In a landing cycle restore the roof apex before settling onto the legs. |
| Turn in both directions | Bank on the near forewing and fan the opposite hindwing. The short abdomen follows immediately behind the thorax. |
| Rest and recovery | Tuck hindwings beneath the gold forewings, then seat the two ridge edges with daylight under the tail. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Tymbal note · `L18TymbalNote` · 0.09 s | 120° fan · 18-stud radius. Two ribbed sound plates stiffen a broad pressure sheet in front of the head. | Stiffen the pair of tymbals under a small roof opening, then release the pressure sheet forward. Let the ridge close after the pulse. |
| E | Foil chorus · `L18FoilChorus` · 0.36 s | Disc · 16-stud radius. Raised forewings reveal both vibrating plates. Their overlapping fields form ribs that sweep the full disc. | Spread both roof leaves high to expose the full rib faces. Alternate their flexes into the broad chorus, then bring the wings down. |
| F | Sound trellis · `L18SoundTrellis` · 0.3 s | Lane · 18 × 36 studs. A scaffold of solid sound rises down the lane and folds across its width. | Hold one raised wing stationary while rib waves march forward along the thorax. Fold the supporting wing across when the trellis closes. |
| R | Resonant roof · `L18ResonantRoof` · 0.37 s | 120° fan · 20-stud radius. The roof-shaped wings release a broad tent of sound which collapses through the fan. | Pull both forewings together into a tall sound tent, then flatten them outward as the acoustic roof collapses. |
| Q | Choir vault · `L18ChoirVault` · 0.47 s | Disc · 21-stud radius. Rigid acoustic ribs close above the field and then unfurl across its entire floor. | Bring the ribbed plates to their closest spacing beneath an elevated roof. Unfurl the wing leaves and ribs outward in succession as the vault expands. |

**Lookalike comparison.** Compare Foilwing L16. Goldchirr’s short abdomen, clock veins and roof ridge should remain visible beside the darner’s four horizontal wings and long tail. [Compare L16 Foilwing](#L16)

**Play acceptance for this ID.** Use rear and side images to inspect roof pitch. Raise only one wing and verify its tymbal and the opposite closed wing remain visible. Compare cyan and amber against L18.png.

<a id="F01"></a>

### F01 · Vortexlynx

*Eurasian Lynx · Atlas-built body · Full rebuild · implementation open*

[Audit views and original finding](../../evidence/pet-model-audit.html#F01) · [Animal reference · Lynx lynx](https://www.inaturalist.org/photos/186702089) · [Actual shop print](../../../storefront/paid-pets/F01.png) · [Illustrated sheet](pet-rebuild-handoff.html#F01)

**Starting condition.** The open wrist rings are readable. Behind them the featured lynx is another straight-sided cat with little cheek volume and very small paws compared with its print.

**Target silhouette.** A shoulder-heavy bobtailed lynx has gold cheek and crown tufts, a pale face, oversized striking paws and open blue wrist coils. Orange gi panels sit over a narrow waist.

**Scale and clearance.** Authored neutral envelope 4.8 × 6.8 × 7.1 studs (width × height × length). Current recipe form `lynx` and release family `fore`. Measure the new standing and fully posed bounds in Play.

**Build the major masses.** Step the pale ribs inward behind raised shoulders, widen the rump and narrow abruptly into a short dark-tipped tail. Separate the bright orange chest panels at the cobalt sash and step individual tufts around the cheek and neck.

**Construct and attach the appendages.** Build each leading paw from a wide palm, distinct knuckles and separate toes. Keep clear space inside the cobalt coils. Fold the hind leg into a high thigh, angled hock and smaller foot.

**Archived face design (translate to geometry).** Keep the species base decal `rbxassetid://132536000200374`. Keep the lynx’s printed narrow gaze, pupils, nose and cheek marks. Fit swept gold crown and side ruff around the face, leaving both printed eyes visible as the forward paw rises.

**Apply the printed palette.** Give the lynx grey/cream cheek fur and dark tufts, stepped gold crest, orange gi and blue wrap/belt. Use cyan for a source accent. The bright power sphere is a cast effect.

Shop pigment source `F01.png`, individual portrait, asset `103705548398638`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 512 × 640 portrait or cropped cell. ear tuft `#FECA38` (274, 106) · orange gi `#EE9A21` (366, 406) · cobalt waist wrap `#303091` (305, 387). Use the marked region’s material as well as the sampled value when lighting the rig.

**Featured naming decision remains open.** The shop advertises Comet Paw Flurry and Spiral Ki Wave. The live M1 and E are Coil jab and Cyclone press. Preserve the registered IDs, timing, outcomes and the poses below during this body pass. Any replacement of the advertised pair needs a separate gameplay decision.

**Rig and moving release.** Open the coils from separate left and right wrist pivots. Place CastOrigin on the front of the striking coil and paired sources on the corresponding wrists. Keep the orange torso free to twist.

Current world passive targets to verify after the rebuild. Aura `Head/Head@pair`. Trail `Fore*/Wrist Coil@out`.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Brace the broad paws under the chest. Alternate a small shoulder roll so one coil faces the viewer. Twitch the bobtail without extending its silhouette. |
| Travel | Lead with the broad paws in a low feline lope. Let the orange gi panels turn with the shoulders and the sash follow the waist. |
| Turn in both directions | Plant a broad outer paw and step the inside hock around. The two coil openings should remain separate during the direction change. |
| Rest and recovery | Draw the striking paw to its side, open the opposite coil slightly and return to a two-paw stance with a final cheek-ruff settle. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five production actions (old kit)** · Configured release delay in seconds. The footprint column records the animal atlas design. Runtime event data governs accepted releases and actual collision.

| Input | Registered move and delay | Atlas footprint and action intent | Pose through release and recovery |
| --- | --- | --- | --- |
| M1 | Coil jab · `F01CoilJab` · 0.13 s | 120° fan · 18-stud radius. One wrist draws air clockwise and the striking paw sweeps its stored torque through a broad fan. | Load the clockwise striking wrist, step forward and jab through the fan. Retract across the chest with the other coil open. |
| E | Cyclone press · `F01CyclonePress` · 0.39 s | Lane · 18 × 36 studs. Opposed wrist coils launch a traveling pressure wall. A corkscrew inside its face makes the direction legible. | Turn the two forepaws against one another and compress the air between the coils. Extend both wrists together into the lane and let the elbows take the recoil. |
| F | Eye pin · `F01EyePin` · 0.26 s | Disc · 15-stud radius. One paw holds the eye of a vortex stationary while the surrounding disc sweeps outward. | Set one broad paw above the vortex eye. Hold its wrist steady as the opposite shoulder shifts out and the disc sweeps. |
| R | Torque exchange · `F01TorqueExchange` · 0.33 s | 120° fan · 20-stud radius. The lynx swaps the direction of its two wrist coils and sends a broad side-to-side sweep. | Twist one coil into the other wrist’s former direction. Carry the exchange with a side-to-side shoulder and paw stroke. |
| Q | Double eyewall · `F01DoubleEyewall` · 0.48 s | Disc · 21-stud radius. The two coils open into concentric counterrotating walls that traverse the entire disc before unwinding. | Open both coils to their widest separated stance. Rotate the wrists in opposing directions, then release them together as the two walls unwind. |

**Lookalike comparison.** Compare Whiteout S29 and Sunstreak L15. The short tail and swept ruff identify a lynx. Paired open gauntlets and the orange-and-cobalt garment identify F01. [Compare S29 Whiteout](#S29) · [Compare L15 Sunstreak](#L15)

**Play acceptance for this ID.** At normal combat range hide the names and wrist light. Verify bobtail, ruff and paw weight, then test both wrists across all moves. Confirm the advertised M1/E naming conflict separately.

<a id="P01"></a>

### P01 · Quasar Red Panda

*Red panda · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#P01) · [Smithsonian National Zoo · red panda](https://nationalzoo.si.edu/animals/red-panda) · [Actual shop print](../../../storefront/paid-pets/QuasarRedPanda.png) · [Illustrated sheet](pet-rebuild-handoff.html#P01)

**Starting condition.** Quasar Red Panda has shop artwork. A body does not resolve through the follower’s production sources.

**Target silhouette.** A red panda sits on low, wide haunches behind two cupped forepaws. A long ringed tail arcs above one shoulder and leaves an opening between the wrists.

**Scale and clearance.** Proposed neutral study, 5.3 × 6.2 × 7.2 studs W × H × L including the raised ringed tail. Tune from the pass print and an avatar lineup.

**Build the major masses.** Build a squat rust-red rib cage over a dark belly, close in the waist and widen the seated rump. Step pale cheeks outward and cup white rims around the triangular ears. Split the violet mantle at the shoulders so the elbows can reach inward.

**Construct and attach the appendages.** Deepen the front wrists into dark soft-looking hands with individual curved digits. Taper the tail through alternating rust and cream ring segments. Bend each ring across the curve and keep its tip distinct behind the ears.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Author a transparent P01 face print with the cream mask, inward eyebrows, dark pupils, white catchlights, little black nose and cheerful open mouth from QuasarRedPanda.png. The orange muzzle and ear rims frame that expression.

**Apply the printed palette.** Use russet and cream on the ringed tail and face, black forearms, a deep violet/navy mantle with gold trim and orange highlights. Keep the star orb separate from the paws.

Shop pigment source `QuasarRedPanda.png`, individual portrait, asset `107134223815114`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 768 × 960 portrait or cropped cell. russet tail ring `#CA4420` (111, 130) · pale brow `#F2D3DD` (442, 264) · navy mantle `#27114E` (157, 446). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Add an exact P01 factory entry, original face asset, bounds and pose bindings. Place paired sockets at the two inner palms and a midpoint guide between them. Give tail and mantle separate pivots. The permanent pass restore must resolve P01 without assigning a different species.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** A tilted violet orbit circles the ringed tail. One white-orange star disappears behind the fur and warms the next cream band.

**Travel trail placement.** The turning tail paints a violet spiral with one bright bead inside it. The outer curve tears into three diminishing points.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Let the panda sit upright, bring its palms toward the chest and breathe through the opening. The banded tail moves in a slow, off-center arc behind the violet shoulder. |
| Travel | Unfold from sitting onto four feet in a short bound. Keep the tail aloft as counterweight and allow the divided mantle to clear each working elbow. |
| Turn in both directions | Plant the inside forepaw and sweep the banded tail toward the outside. Open the near wrist to keep it separate from the chest in side view. |
| Rest and recovery | Land on both hind paws, lower the hips into a seated brace and reopen the space between the hands. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Palm Spark | Roll one wrist inward to gather a pin of light in the palm. Tap it forward with the opposite paw and let the forearms uncross after the fan. |
| E | Quasar Core | Cup both paws beneath the printed white-orange nucleus and curve the tail around the outer shoulder. Extend the wrists together at release. The core continues alone while the panda absorbs recoil in its haunches. |
| F | Tail Orbit | Draw the arm on the tail side backward into an orbit. Roll the ringed tail through its arc to cast the orbit across the disc, then uncurl the tail tip. |
| R | Binary Crossing | Stand from the seat, split the palms to opposing sides and sweep their bead paths inward across the lane. Keep the head between the arcs during the crossed follow-through. |
| Q | Quasar Corona | Gather around the open core, rise through the hips and spread both palms above the face. Settle back onto the haunches as the outer corona crosses the field. |

**Lookalike comparison.** Compare Skyrush S14. The red panda is compact with broad cream eye masks, dark paws, a raised ringed tail and violet mantle, while the European polecat has an elongated trunk and narrow head. [Compare S14 Skyrush](#S14)

**Play acceptance for this ID.** Stage the reusable P01 body with the effect hidden and count the tail bands on both sides of a turn. Place a test point between the wrists, release it and verify the palms return independently.

<a id="P02"></a>

### P02 · Spearwing Gyrfalcon

*Gyrfalcon · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#P02) · [Cornell Lab · gyrfalcon proportions](https://www.allaboutbirds.org/guide/gyrfalcon/id) · [Actual shop print](../../../storefront/paid-pets/SpearwingGyrfalcon.png) · [Illustrated sheet](pet-rebuild-handoff.html#P02)

**Starting condition.** Spearwing Gyrfalcon has shop artwork. A body does not resolve through the follower’s production sources.

**Target silhouette.** A stocky white gyrfalcon has a strong brow, deep keeled breast and broad swept wings. Gold cheek fins and dark talons stand clear beneath the folded primaries.

**Scale and clearance.** Proposed 10.6 × 5.7 × 6.8 studs W × H × L, measured with wings open and talons beneath the breast. Check the apparent span beside Stillwind.

**Build the major masses.** Step the pale breast from a deep front ridge toward a narrow pelvis. Use blue-gray underwing shadows and smaller overlapping white coverts. Carry the gold headpiece behind the brow and down the cheek without merging it into the beak.

**Construct and attach the appendages.** Place shoulders high on the thorax, turn the elbow aft, then fan primary feathers from the carpal bend. Separate the distal blades and construct hooked talons at the end of flexed, scaled tarsi.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Author a P02-only print with the concentrated dark eye, angular lid, bright pupil catchlight and pale facial markings from the pass painting. Stand the yellow cere and hooked beak profile clear of the painted face.

**Apply the printed palette.** Use ivory and silver-grey for feathers, stagger dark flight marks, warm gold on beak, cuffs and feet, and black on the hooked talon tips. Preserve the white head against the arch of gold spear light.

Shop pigment source `SpearwingGyrfalcon.png`, individual portrait, asset `118582005169131`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 768 × 960 portrait or cropped cell. crown feathers `#EBD4D5` (449, 418) · gold wing edging `#F9B33E` (227, 350) · gold foot `#D97D07` (257, 715). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Register P02, texture, flight profile and articulated wings. Install left/right sockets at the outer posed primaries and a forward aim guide under the brow. The named pass entitlement must restore this exact ID when playable.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** Small gold chevrons stand above the falcon’s outer wing coverts. They incline with its breathing like feathers catching the sun.

**Travel trail placement.** The two wing tips draw parallel gold shafts along a glide. Each ends in a hollow spearhead that closes rearward on the downbeat.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Perch high on the talons. The chest lifts, the eyes face forward and one shoulder slides a covert back beneath the gold headpiece. |
| Travel | Power the launch from both feet, then alternate full wing extensions and shallow glides. Spread the tail for the transition between them. |
| Turn in both directions | Bank with the far elbow high and inside primaries partially folded. Aim the beak toward the turn and allow the trailing feather tips to close behind it. |
| Rest and recovery | Flare both wings and tail over the landing, extend the talons and close the wrists only after the feet take weight. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Primary Cut | Draw one wrist across the breast, open its outer primaries in a cutting arc and use the tail to resist the turn. |
| E | Gilded Spearfall | Hoist both wings into a wide rack over the shoulder. Release the diagonal spear rain from the lifted pose. The spears travel independently while the wings fold back from the tips. |
| F | Wingguard Fan | Cup the wings at unequal heights, bank through a golden fan and level the beak as the far primary finishes the sweep. |
| R | Talon Cross | Fold the wings into a short dive and open the talons to split a planted cross of strikes. Catch the dive with the far wrist fanned. |
| Q | Golden Phalanx | Sweep both wing tips into a high arch. Send the outer spear formations down in order and bring the spread tail through the braking flare. |

**Lookalike comparison.** Compare Stillwind L03. The broad gyrfalcon, gold side headpiece and dark talons contrast with the slim white-crested harrier, purple collar and black eye band. [Compare L03 Stillwind](#L03)

**Play acceptance for this ID.** Show four clearly separated wing phases at the pass portrait angle. Check both posed wing-tip sockets at extension, launch and fold, then look below the spears for both talons. All slots proposed. Gilded Spearfall is the advertised name.

<a id="E01"></a>

### E01 · Hollowhoof

*Horse · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E01) · [Animal Diversity Web · horse](https://animaldiversity.org/accounts/Equus_caballus/) · [Actual shop print · cell 1](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E01)

**Starting condition.** Hollowhoof has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A black horse carries a glowing empty collar beneath a detached jack-o’-lantern. Shoulder, withers and strong hindquarters make the equine outline readable even when the pumpkin is occluded.

**Scale and clearance.** Proposed 5.0 × 8.1 × 8.9 studs W × H × L, including the floating pumpkin. Measure the horse and lantern separately before deriving the label and shadow.

**Build the major masses.** Stack narrow sloped courses along the withers, widen the barrel behind the front legs and draw in the flank ahead of the haunches. Cut an actual dark opening above the collar. Follow the retail print’s green fittings and spectral light around charcoal armor.

**Construct and attach the appendages.** Build four weight-bearing knees, hocks, fetlocks and blunt hoof blocks with flared toes. Layer the mane along the crest behind the open collar and fan a long black tail from the croup. Carve the pumpkin from orange lobes with a green stem.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. The lantern alone carries a distinct E01 decal with angular yellow-green eye cuts, a nose cut and jagged glowing grin. Keep the collar center hollow and unlit apart from green trim around the rim.

**Apply the printed palette.** Use coal-black hide and armor with green light limited to collar opening, cuff gaps and hooves. In the print the pumpkin lantern floats above the empty collar. Keep its warm orange pigment separate from the dark horse.

Shop pigment source `CollectorEditions.png`, cell 1, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. dark flank `#241F22` (171, 206) · green hoof glow `#599A4A` (270, 342) · orange lantern `#C86402` (261, 86). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Give E01 a reusable factory entry, lantern face asset, horse locomotion and four hoof contacts. Anchor the planted strike to the near hoof, add a detached lantern orbit pivot, and mask it from hoof shadow bounds. A direct-edition grant must resolve this exact body.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** Green foxfire turns under the floating pumpkin. Each breath pulls two wisps through the collar and leaves the hollow neck visible.

**Travel trail placement.** Each hoof lifts from a green horseshoe print. Flame runs heel to toe, then folds into a single pumpkin ember.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Shift from one hind hoof to the other, twitch the dark tail and drift the pumpkin around one side of the collar opening. |
| Travel | Begin with an equine walk and extend into a canter. Let the rear legs drive under the barrel, followed by the mane and floating lantern. |
| Turn in both directions | Shorten the inside foreleg step, push the croup around with the outside hind leg and let the lantern continue on its old arc briefly. |
| Rest and recovery | Take a bracing forehoof step, lower the barrel and slide the pumpkin back above the green rim while keeping the gap visible. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Ember Hoof | Load the front shoulder over the near hoof, lift the toe and stamp a spreading horseshoe front. Straighten the fetlock to recover. |
| E | Lantern Stampede | Paw the lane with the near hoof, then break into a stride as the lantern clears the collar. Release marching spectral hoof fronts independently and collect the rear legs on recovery. |
| F | Hollow Collar | Expose the empty collar to one side, roll the pumpkin around its rim and cast a ring down to the disc. Reverse the orbit above the opening. |
| R | Lantern Reins | Brace with the front pair. Swing the lantern across the shoulder, then guide it independently through a broad arc. Gather it into orbit only after the visible return. |
| Q | Midnight Cavalcade | Rear on the hind hooves and raise the unoccupied collar above the mane. Bring both forehooves down in a staggered field stamp with the lantern held clear. |

**Lookalike comparison.** Compare Sevenbell S50. Hollowhoof has an empty collar and detached pumpkin above four equine hooves. The stag’s head joins the neck beneath its branching antlers. [Compare S50 Sevenbell](#S50)

**Play acceptance for this ID.** Inspect the first retail tile from front and profile. Check unobstructed sight through the collar at two orbit angles and four plausible hoof contacts through a turn. Slots proposed. Lantern Stampede is advertised.

<a id="E02"></a>

### E02 · Brickwright Beaver

*Beaver · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E02) · [Smithsonian National Zoo · beaver](https://nationalzoo.si.edu/animals/beaver) · [Actual shop print · cell 2](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E02)

**Starting condition.** Brickwright Beaver has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A round-bodied brown beaver stands behind broad front paws, a square muzzle and a low, flat paddle tail. Yellow hard hat, white-striped orange vest and red brick match the second retail tile.

**Scale and clearance.** Proposed 5.4 × 5.9 × 7.1 studs W × H × L including the hat and extended paddle. Compare the paddle’s thickness and width against the diameter of the rump.

**Build the major masses.** Step the chest out from a tucked waist and low rounded hips. Keep the tan belly clear between two vest panels. Stack shallow helmet courses above a projecting brim and leave a dark fur line between helmet and muzzle.

**Construct and attach the appendages.** Build splayed digging palms, finger groups, compact hind feet and a distinct webbed rear pad. Bring the tail through a narrow root into a broad flattened oval paddle. Set inset diagonal scale marks into its upper surface.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Author E02’s squinting black eye curves, joyful open mouth, cream incisor shapes and muzzle markings in the face print. Sculpt cheek pads and whisker roots around the texture. Keep the hardhat brim above the eyes.

**Apply the printed palette.** Use brown fur and crosshatched paddle, ivory incisors, yellow hard hat and orange hi-vis vest with silver stripes. The cast brick is red.

Shop pigment source `CollectorEditions.png`, cell 2, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. brown cheek `#9E5B1B` (146, 166) · yellow hard hat `#FBCA21` (142, 102) · orange vest `#FA8B24` (187, 258). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Register E02 and its face, model bounds and five poses. Hinge the passive jaw support, both palms and the paddle. Put brick guides on the palms and a strike source at the tail tip. Resolve the direct-edition ID in render, pen and equip paths.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** A red ghost brick hovers a stud above the paddle tail. On each tail lift its four studs light in sequence.

**Travel trail placement.** The paddle tip leaves a dashed construction line. Every third dash briefly folds up into the outline of a red two-stud brick.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock the paddle gently onto one edge and raise a free paw to check its position above the chest. Keep the printed grin visible beneath the brim. |
| Travel | Use short, broad steps, with the paddle carried low behind the hips. Let the helmet tilt with the head while the vest separates at the waist. |
| Turn in both directions | Plant one broad rear foot and swing the paddle clear of the inside ankle. Bring the inside palm in to prevent it clipping the vest. |
| Rest and recovery | Lower the paddle flat, set the hind feet wide and return the two palms to the construction pose. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Stud Tap | Lift the near palm over the chest, tap a small stud forward and reset the fingers against the palm. |
| E | Brickfall | Align the hanging red brick between both forepaws, raise it above the hardhat and let it go. Follow its independent fall with the head while the feet stay planted. |
| F | Paddle Grade | Rock back on the haunches, lift the broad paddle and slap a flat seam across the marked disc. Bounce the tip once after contact. |
| R | Course Setter | Reach the two palms alternately down the lane like laying courses. Complete the sequence with the raised paw extended beyond the vest. |
| Q | Keystone Drop | Expose the paddle edge, gather the palms beneath a broad arch and tip the final brick into position. Brace the belly against the field-wide collapse. |

**Lookalike comparison.** Compare Vanetail S40 and Cragfist S21. E02’s flat scaly paddle, broad orange-vested belly and yellow hardhat distinguish it from their fur tails and forearm armor. [Compare S40 Vanetail](#S40) · [Compare S21 Cragfist](#S21)

**Play acceptance for this ID.** Remove the hovering prop and check the broad paddle and beaver silhouette from behind. Place a test brick between the palms and verify it clears the hat and fingers when released. Slots proposed. Brickfall is advertised.

<a id="E03"></a>

### E03 · Fission Newt

*Newt · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E03) · [USGS · newt anatomy study](https://armi.usgs.gov/gallery/species.php?genus=Taricha) · [Actual shop print · cell 3](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E03)

**Starting condition.** Fission Newt has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A bright yellow newt sprawls low over four widely splayed feet, with a broad blunt head, orange dorsal markings and a flexible crested tail. Two small suns sit high enough to clear the body.

**Scale and clearance.** Proposed 5.7 × 4.1 × 8.4 studs W × H × L including the natural tail ridge. Keep the two charge sockets outside the resting body bounds.

**Build the major masses.** Lay a wide flat skull over a narrow shoulder bridge and a plump yellow belly that tapers toward the pelvis. Use short curved flank courses and irregular orange spots across the back, with a low orange ridge continuing along the tail.

**Construct and attach the appendages.** Bend each upper leg outward and return the forearm toward the foot. Give the forefeet four separate digits and the hindfeet five, each flatter and narrower toward the tip. Carry the tail through a thick root into a long upward-curving blade.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Paint E03’s bright black-and-gold radiation-marked eyes, dark pupils, wide grin and warm pink inner mouth on its original face decal. Leave the raised-cheek silhouette broad and low.

**Apply the printed palette.** Give the broad newt yellow/gold skin, orange joints and dark spotted markings with the radiation motif carried in the print. Its twin orange suns are separate from the shoulder/body color.

Shop pigment source `CollectorEditions.png`, cell 3, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. yellow cheek `#FCEA1D` (130, 158) · gold thigh `#E4B703` (146, 258) · orange sun `#FDAD05` (245, 74). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Register E03, a decal, movement profile and armature. Place independent left/right charge sockets above the shoulders. Use at least two tail hinges to keep the orange tip following through both turns. Keep the two energy heads independent at release.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** Two orange satellites trace offset paths over the newt’s shoulders. Their soft amber cores alternately pass behind its spotted back.

**Travel trail placement.** The tapering tail draws two orange sine waves. A pinhead spark sits at each crossing, then gutters out as the curves unwind.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Push gently up on one forefoot, turn the face toward the nearer shoulder socket and curl the tail tip outward while the belly remains low. |
| Travel | Advance the diagonally opposed limbs and bend the spine with each stride. Lay the toes flat in succession while the tail trails in a shallow S. |
| Turn in both directions | Tighten the inside limbs and bend the tail away from the turn. Keep the shoulder sockets on opposite sides of the crest. |
| Rest and recovery | Draw the rear legs beneath the belly, spread all four feet and let the tail tip continue through a final small bend. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Solar Spit | Lift one shoulder and open the near toes. Flick a small solar bead off that side, then let the forefoot return flat. |
| E | Twin Suns | Lift the two shoulders out of phase as the paired suns charge. Extend the chest to send them away independently and plant all four feet as their fronts meet. |
| F | Thermal Tail | Draw the tail into an S behind the orange ridge. Unwind one flowing bend through the tip and lower the hips at the spreading lane. |
| R | Cross Orbit | Plant the forefeet wide, rotate toward the nearer shoulder and cross the two orb tracks above the body. Uncross the sockets as the arc travels away. |
| Q | Fission Bloom | Curl the tail around the hindquarter to gather both orbits over the crest. Open the chest and release them apart before they converge over the field. |

**Lookalike comparison.** Compare Verdigris S16 and Prismotl S46. Fission Newt has a broad yellow head, orange spots and a tail ridge. The axolotl has external gills and Verdigris has a tall green sail. [Compare S16 Verdigris](#S16) · [Compare S46 Prismotl](#S46)

**Play acceptance for this ID.** Inspect the third collector tile beside a neutral turn. Count toes at close range, separate both shoulder sources at follow distance and verify the moving tail clears the hind foot. Slots proposed. Twin Suns is advertised.

<a id="E04"></a>

### E04 · Fracture Hound

*Hound · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E04) · [American Kennel Club · hound limb study](https://www.akc.org/dog-breeds/beagle/pictures/) · [Actual shop print · cell 4](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E04)

**Starting condition.** Fracture Hound has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A friendly yellow hound carries one heavy corrupted foreleg beneath a bright blue backpack. The clean pale forepaw, raised tail and warm muzzle keep its canine identity readable.

**Scale and clearance.** Proposed 5.7 × 5.6 × 7.7 studs W × H × L across the single enlarged foreleg and curled tail. Measure each side of the stance separately.

**Build the major masses.** Step a strong yellow rib cage into a tucked belly and narrower hips. Build the backpack as two small blue side panels joined over the withers. Preserve the waist opening behind the corrupted shoulder.

**Construct and attach the appendages.** Use normal overlapping elbow, wrist and paw joints on the clean side. On the corrupted side enlarge the same structural chain with angular black plates, open crimson seam lines and projecting claw tips. Keep toe gaps and the wrist bend visible.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Author a face decal with the print’s friendly closed eye, red damaged eye marking, black nose and open pink tongue. Swing the ears independently around the marked cheek. Avoid repeating the corrupted motif on the opposite eye.

**Apply the printed palette.** Keep the depicted dog golden-yellow with cream muzzle, pink tongue, blue cape and one conspicuous black/crimson fractured forelimb. Preserve the friendly printed expression against the asymmetric arm.

Shop pigment source `CollectorEditions.png`, cell 4, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. gold haunch `#F8A129` (82, 286) · blue cape `#2966C8` (104, 174) · fracture seam `#8F0E1B` (222, 330). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Add E04 exact-ID model/face, asymmetrical limb pose and nonmirrored strike binding. Use a claw-tip outlet on the affected forepaw, a clean-paw support pivot, and bound the shadow for the real asymmetric stance.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** Crimson light leaks through the corrupted foreleg in three angular seams. A loose black facet settles back onto the wrist each breath.

**Travel trail placement.** Only the corrupted forepaw leaves a broken red chevron on its backward swing. The black center separates sideways and disappears.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rest weight away from the corrupted paw, flex its digits one by one and wag the yellow tail. Let the blue pack settle between the shoulders. |
| Travel | Let the clean forepaw land first and the heavier black paw touch down with a delayed wrist rotation. Keep the rear stride long enough to clear both. |
| Turn in both directions | Lead a turn with the clean side. On the opposite turn plant the heavy paw and step the rump around it. Preserve the same corrupted anatomical side in both views. |
| Rest and recovery | Drag the black claws briefly behind the wrist, roll the broad pad down and return to the lopsided standing stance. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Shard Jab | Cock the outer black claw, jab forward and reset the fingers against the thick pad while the clean paw bears weight. |
| E | Fracture Claw | Pull the corrupted shoulder back and open the jagged plates along its wrist. Cut forward down the lane so the red fracture leaves from the real claw. Arrest the follow-through with the clean foot. |
| F | Seam Stamp | Brace a black knuckle on the ground, roll the plates out along their bent seam and spring the paw free as the circular crack opens. |
| R | Fault Cross | Turn sideways behind the clean foreleg, sweep the corrupted paw back across the chest and drive a second crossing facet into the lane. |
| Q | Riftbreaker | Raise the heavy leg with the shoulder fully exposed, hold the black plates apart and hammer down. Pull the claw free as the field fragments settle. |

**Lookalike comparison.** Compare Frostveil S09. E04 has a dog’s blocky chest, upright curled tail, blue pack and one black-crimson limb. The pale arctic fox carries a heavy brush and symmetrical feet. [Compare S09 Frostveil](#S09)

**Play acceptance for this ID.** Compare the fourth tile from both sides. Record a mirrored camera angle and verify the corruption remains on the same model limb. Track the frontmost physical claw through release. Slots proposed. Fracture Claw is advertised.

<a id="E05"></a>

### E05 · Nullcrow

*Crow · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E05) · [Cornell Lab · crow outline and flight](https://www.allaboutbirds.org/guide/American_crow/id) · [Actual shop print · cell 5](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E05)

**Starting condition.** Nullcrow has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A charcoal crow glides with an angular black beak, outstretched fingered primaries and long hooked talons. A low cap shades the pale printed eye lights.

**Scale and clearance.** Proposed 8.8 × 5.2 × 6.1 studs W × H × L, measured at full wing spread with toes hanging below the keel.

**Build the major masses.** Pinch the neck behind a narrow corvid skull, expand the keel under layered slate coverts and taper the flank into a short wedge-shaped tail. Vary near-black values across the cap, throat and far wing to preserve their edges.

**Construct and attach the appendages.** Turn each wing through shoulder, elbow and wrist before separating its pointed outer primaries. Construct a scaled ankle, three forward toes and a rear toe with a curved black claw on each foot. Leave real space inside the claw hooks.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Make E05’s new decal express the pale pinlit eyes, their dim surrounds and angular beak-line markings from the fifth tile. Keep the beak projecting sharply in profile and lift the dark cap rim enough to reveal both lights.

**Apply the printed palette.** Keep the crow near-black across the hood and layered primaries, graphite on feather ridges and talons, and very small pale eye accents. Use value differences where the wings cross the body.

Shop pigment source `CollectorEditions.png`, cell 5, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. near wing `#27272B` (69, 198) · crown `#252428` (171, 118) · talon `#342A25` (181, 298). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Add E05 rig and unique facial texture, register flight and a talon-source combat profile, give the striking ankle and each toe articulated pivots. Mount its primary cast outlet at the leading toe. Keep the two wrists available for the established trail design.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** Slate smoke folds under the crow’s wrists into hooked feather barbs. Pale pinlights travel toward the tips, leaving the face in silhouette.

**Travel trail placement.** Trailing primaries drag two bands of charcoal hatching through the air. Each band thins into three hooked silver scratches.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Perch low on the toes and tip the skull to one side. Let one wing wrist settle under the cap silhouette, with a small pause before its primaries close. |
| Travel | Alternate purposeful corvid downbeats and a short glide. Keep the ankles tucked on the upstroke and fan the tail when slowing. |
| Turn in both directions | Lift the outer wrist and lead with the beak, letting the near talons swing briefly beneath the chest. |
| Rest and recovery | Extend the toes, flex at contact, then fold the far wing before the near one. Let the beak and brow remain separate above the feet. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Rook Scratch | Draw the near ankle toward the belly, open one toe and flick a broad scratch forward. Retuck the foot under the wing. |
| E | Shadow Talons | Drop into a low glide and draw all three striking claws inward. Open them through the accepted stroke so the three shadow cuts leave the leading talon. Spread the tail to brake. |
| F | Barbed Glide | Bank low and trail the far wrist. Draw a dark wing stroke along the lane, rolling the outer primaries clear at the end. |
| R | Gloam Perch | Raise both feet, lift the near wing briefly to reveal the pale gaze and stamp alternating talons into the marked disc. |
| Q | Nightfall Pinions | Gather both wings tight around the body, open the entire span overhead and dive through the gap with talons spread. Recover upward after the field of cuts lands. |

**Lookalike comparison.** Compare Galecrown S58 and Stillwind L03. Nullcrow has a straight, powerful black corvid beak, pale eye lights under its cap and long grasping toes. The other birds have swept raptor profiles and brighter crests. [Compare S58 Galecrown](#S58) · [Compare L03 Stillwind](#L03)

**Play acceptance for this ID.** At normal exposure check that the beak and far wing remain legible against one another. Land on both feet, then trigger a leading-talon cast to examine the hooked toes in motion. Slots proposed. Shadow Talons is advertised.

<a id="E06"></a>

### E06 · Cindermimic

*Macaque · Shop artwork only · First body planned*

[Audit views and original finding](../../evidence/pet-model-audit.html#E06) · [NParks · long-tailed macaque anatomy study](https://biodiversitysg.nparks.gov.sg/our-biodiversity/mammals/primates/long-tailed-macaque/) · [Actual shop print · cell 6](../../../storefront/paid-pets/CollectorEditions.png) · [Illustrated sheet](pet-rebuild-handoff.html#E06)

**Starting condition.** Cindermimic has a direct-edition illustration. A body does not resolve through the follower’s production sources.

**Target silhouette.** A lean scarlet macaque leans into a reaching hand, with a blocky brow, broad ears and a long curling tail. Its forearms, fingers and tail remain distinct against the dark red retail artwork.

**Scale and clearance.** Proposed 5.7 × 6.6 × 7.6 studs W × H × L, including the forward hand and curled tail. Check that a human-sized avatar fits beside both endpoints.

**Build the major masses.** Shape a narrow red shoulder girdle above a tapered belly and seated hips. Step the orange-red cheek planes out around the grin and break the crown into low swept fur wedges. Leave a real notch between neck and shoulder.

**Construct and attach the appendages.** Lengthen the upper arms into bent elbows, narrow wrists and broad hands with opposing thumbs and separate fingers. Build the hind feet as grasping pads. Taper the long segmented tail around a free loop behind the hip.

**Archived face design (translate to geometry).** Create and register a unique transparent texture for this exact ID. Author the printed red-lidded stare, dark pupils, rectangular cream grin, individual tooth divisions and dark mouth corners from collector cell six. Keep the ear rims and brow supports outside the expression.

**Apply the printed palette.** Use crimson and scarlet on the blocky macaque, dark-red recesses and pale warm muzzle. Keep the tail and forearms readable before adding red claw afterimages.

Shop pigment source `CollectorEditions.png`, cell 6, counting left to right across each row of three, asset `109500503799548`. Sample the named animal regions on this print before assigning final part colors.

**Shop color checkpoints.** Median RGB from 5 × 5 source pixels centered at each (X, Y), measured from the upper left of the 320 × 400 portrait or cropped cell. head `#E73C42` (184, 142) · muzzle `#D58279` (171, 178) · forearm `#FC4E52` (130, 250). Use the marked region’s material as well as the sampled value when lighting the rig.

**Rig and moving release.** Register E06 factory, decal, bounds and unique pose bindings. Put CastOrigin on the reaching palm, pair locators at the fingertips where needed and drive the long tail independently of the arm. Keep the direct edition separate from the gorilla.

The passive sheet already exists. Both world attachment selectors are empty. Bind the aura and trail to the new moving parts and test each selector in the world.

**Moving aura placement.** A red offset outline trails the macaque’s brow and shoulder by one slow beat. It slides back into register at rest.

**Travel trail placement.** The tail tip leaves alternating scarlet right angles. Each step offsets the oldest corner sideways by one block before it fades.

**Individual movement set**

| State | Physical performance |
| --- | --- |
| Idle or pen | Rock over the haunches, drum two fingers against the palm and slowly open the tail loop behind the near ear. |
| Travel | Bound with the long arms reaching ahead of the feet. Rotate the rear hips under the torso and feed the counterweight wave through the tail. |
| Turn in both directions | Set the outside hand down on its knuckles, swing the hips around it and let the looping tail overshoot the new heading. |
| Rest and recovery | Bring the hands under the chest, shift the weight back onto the feet and close the tail loop only after the reaching fingers relax. |

> **Superseded on 28 November 2026.** The owner moved every ability, including each move's cast animation, to the [pet ability overhaul](pet-ability-overhaul.md). Do not author the table below. It records the old kit for reference. This pet's power, move names and possibly its name may have changed: see its kit in the [overhaul rosters](pet-ability-overhaul/).

**Five proposed actions (old kit)** · The E name is advertised. Its slot and the four other moves are design proposals. Author distinct physical poses now. Production IDs, timings, footprints, damage, ownership and unlocks require their own implementation record.

| Proposed input | Working move name | Pose through release and recovery |
| --- | --- | --- |
| M1 | Palm Trace | Roll the near elbow out, sweep two fingers past the cheek and release the first crimson trace from the palm. Return the hand below the chin. |
| E | Glitch Echo | Draw the striking arm back under the brow, lead three red traces with the visible hand and let the copies separate downrange. Collapse the echoes at contact while the real hand follows through. |
| F | Tail Offset | Swing the free arm across the chest and hook the long tail behind the hips. Open the tail loop into a low sweep and return it above the rear foot. |
| R | Mirror Swipe | Cross the two hands before the face, then send them apart through alternate forehand and backhand strikes. The red echo stays on the gesture that generated it. |
| Q | Scarlet Recursion | Crouch behind both open hands, stand from the haunches and reach through a sequence of offset silhouettes. Recover the fingers in reverse order as the last trace closes. |

**Lookalike comparison.** Compare Lodestar S55. The macaque has a lighter trunk, exposed ears, long curved tail and open striking hand. Lodestar has heavy ape shoulders and no projecting balancing tail. [Compare S55 Lodestar](#S55)

**Play acceptance for this ID.** Hide the red afterimages and check the hand, grin and long tail at gameplay distance against the sixth tile. Track the leading palm on a moving cast and verify the tip of the tail follows another path. Slots proposed. Glitch Echo is advertised.
