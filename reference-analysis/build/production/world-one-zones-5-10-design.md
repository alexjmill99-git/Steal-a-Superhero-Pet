# World 1 · Zones 5–10 design brief

[World 1 content ledger](world-one-content-ledger.md) · [Production manual](README.md)

**Owner decision, 28 November 2026.** The owner directed the team to finish the World 1 map and to design the remaining zones, mobs, bosses and abilities as the work proceeds, without waiting for approval at each step. Zones 5–7 keep their recorded biomes and fights and get our own art at the build quality of zones 1–4. Zones 8–10 have no footage beyond the boss index, so the designs below are **authored** under this decision. They replace the earlier "fixture" greyboxes and stock rigs. Their reference parity stays **Open**, and they are reviewed against the targets on this page. Stable IDs, zone keys and guardian clear IDs do not change. [Recorded ladder](../../17-fresh-world-one-progression.md) · [Late encounters](../../17c-fresh-late.md)

## What every zone must reach

Each zone is finished when it matches zones 1–4 at the same camera views and reads as its own place with the title hidden.

- **Three distances.** The foreground floor carries a readable repeat at 0.15–0.25 avatar heights. The middle distance leaves clear fighting floor around the three pockets and a centre lane at least 20 studs wide. The far silhouette identifies the biome. [Surface rules](../phases/README.md#matching-a-world-surface)
- **Painted geometry.** Cliffs, landmarks, gates and signature props use a painted Blender family, built and exported the same way as `BlockTerrain`, `BiomePaint` and `BlockGates`. Use studded, squared masses with bevelled tops, as in zones 1–4. Native parts remain for floors, hulls, trims, inlays and small emissive details.
- **Warnings stay readable.** Keep the fighting floor mid-tone or dark. Do not use rose-red (`E8475F` family) anywhere in permanent dressing. Keep emissive seams, inlays and decals out of pockets and the centre lane, where warnings land.
- **The route reads forward.** From the entrance you can see the court landmark. From the cleared court, the home beacon and the onward gate read together, and the gate frames the next biome's colour.
- **Budgets.** Each mesh is at most 10,000 triangles. Use 8–14 distinct meshes per zone family and reuse them through placement. Keep the existing pocket centres, the zone lengths and widths in `build_review_world.ZONES`, and the court reward, guardian mark and return portal positions.
- **No ambient particles without Niagara.** Smoke, embers, sparks and motes are standalone effects and go through the [game-vfx skill](../../../.agents/skills/game-vfx/SKILL.md). The environment pass uses emissive geometry only.

## Zones 5–7 · recorded biomes, our art

| Zone | Recorded cues | Our design |
| --- | --- | --- |
| **5 · Cinder Works** (Volcano, Dominus Infernus). Fresh 20:45, 25:46–25:54, 27:18–27:36, 34:54.5 | Charcoal repeat paving runs to a far orange arch. Orange bands divide dark pillars at the edges. The green of the next region shows through the opening. | A geothermal foundry cut into basalt. Stepped basalt cliffs carry glowing magma seams in their **upper** courses only, with lava falls behind the far ridges. Vent housings, banded pillars and slag carts line the margins. Two exhaust stacks frame the forward arch. The landmark is a banded furnace stack near the court. In the court, banded piers ring charcoal paving around a cooled-slag inlay at the margins. |
| **6 · Reclamation Yard** (Toxic Wasteland, Dominus Vespertilio). Fresh 26:44–27:25, 35:03–36:52, 39:39–39:45 | A broad red disc lands on a gray studded court between near columns. Green-lit bands, rusty wall panels and a green barrier sit beyond it. At 36:52 the reward and opened gate share the frame. | A chemical reclamation plant. Rusted corrugated wall panels, filter tanks with green gauges, pipe racks, drum stacks and edge sumps line two continuous kiting loops around the pockets. The landmark is a purge tower. The court is gray studded paving inside green-banded columns, with a green energy barrier along the rear walls. |
| **7 · Conductor Terrace** (Thunder Peaks, Dominus Aureus). Fresh 36:58, 38:30–38:45, 39:16–39:30 | Winged shields on short bases stand beside gray paving and a lightning pylon at arrival. In the court, cyan-banded columns flank the fight, with a warm closed gate behind the guardian. | A storm relay on slate peaks. Winged relay shields screen the entrance. Lightning conductor masts with brass insulators run along both edges. Storm-dark peaks with pale strike scars form the far silhouette. The landmark is a relay crown. In the court, cyan-banded columns stand either side and a warm brass gate stands behind the guardian. |

The zone 5–7 mobs and guardians keep their recorded families and current catalog looks. [Mob wardrobe review](../phases/15-mob-wardrobe-review.md)

## Zones 8–10 · authored designs

The three later zones climb from earth to sky. Zone 8 is a fortress over a gorge, zone 9 is a starlit observatory above the clouds, and zone 10 is a floating sanctum at the summit.

### 8 · Bulwark Span · guardian clear `W1.Formidulosus`

- **Place.** A besieged stone causeway crossing a misty gorge. Slate flagstones form the floor, with darker mortar bands at the margins. Crenellated battlement walls step down toward the gorge. Buttress towers carry iron braziers that glow amber, and navy banners with amber trim hang between them. Arched viaduct spans recede through the far silhouette. The landmark is a gatehouse keep with twin drum towers beside the court end. The court is a round bastion yard with buttress piers, shield racks and braziers. Its forward gate is a portcullis arch that frames violet crystal beyond.
- **Palette.** Slate floor `756F67`, iron `3E3B3A`, mortar `58534D`, amber glow `F5C04F`, banner navy `2E4A7A`.
- **Field mob · Brace Warden.** A fortress sentry in full textured plate armour, with a great helm topped by an amber plume and a tower shield. Its moves are **Brace Ram**, a shield charge along a dashed lane, and **Plate Rebound**, a shield slam around itself.
- **Guardian · Buttress Colossus.** A Brace Warden scaled up into a siege knight. Its rank item is an iron Dominus-style helm with an amber visor, worn with buttress pauldrons and a pair of tower shields. **Buttress Drive** pushes a shield wall along a 12×34 lane. **Counterweight** drops a trebuchet counterweight on a 13-stud target disc. **Twin Press** drives two parallel 7×32 ram lanes that leave a 7-stud safe corridor between them.

### 9 · Meridian Reach · guardian clear `W1.Astra`

- **Place.** A twilight observatory plateau above the clouds, where starlight has crystallised. Indigo-violet mesas carry pale lavender caps, with clusters of luminous amethyst crystal on the ledges. Brass armillary spheres and telescope domes stand on side terraces. Star-chart rings are inlaid at the floor margins, and floating shard rocks drift in the far silhouette. The landmark is a brass orrery tower whose rings can turn on the client. The court is a circular observatory platform with a brass meridian strip at its margins and armillaries on pedestals. Its gate frames the pale gold spire beyond.
- **Palette.** Dusk-violet floor `696C7B`, mesa `4E4D5F`, lavender cap `C8C5DA`, brass `C9A35A`, crystal glow `B9A6FF`.
- **Field mob · Sight Surveyor.** An astral cartographer in a navy hooded robe printed with gold stars, wearing brass goggles and carrying a telescope or star chart. Its moves are **Pointer Cast**, a 5×26 beam lane, and **Survey Ring**, a ring from 4 to 12 studs with a safe hole in the middle.
- **Guardian · Meridian Seer.** A towering celestial oracle in a flowing starry robe. Its rank item is a Dominus-style astral crown circled by orbiting rings, and it carries an orb staff. **Meridian Sight** fires a 7×50 beam lane. **Stepped Orbit** fills a ring from 7 to 17 studs. **Falling Markers** drops two star shards at 16 studs forward, at +0 and +0.30 s.

### 10 · Seal Spire · guardian clear `W1.Empyreus`

- **Place.** The empyreal sanctum at World 1's summit. White marble and gold terraces float on a cloud sea. Tall spires wear golden seal rings with sun-disc motifs, and pale gold banners hang between them. Small floating temples drift in the far silhouette. The field edges are cloud banks over invisible collision hulls instead of cliffs. The floor is smoke marble, mid-tone so warnings read, with pale gold inlay at the margins. White and gold surfaces stay above eye level. The landmark is the Seal Spire, the tallest structure in World 1, behind the court. The court is a sanctum rotunda with a seal-ring inlay at its margins and gold braziers.
- **Ascension Gate.** The forward gate is the World 1 exit. A golden seal closes it until all ten distinct clears are held. With 10/10 the seal opens and the gate shows the departure state. World 2 does not exist yet, so travel stays **reserved**: the open gate hands off to the Worlds menu, and the actual crossing, carried-loot settlement and arrival remain Open. A menu-only ending or an empty corridor does not count as finishing the encounter, so the court must show the gate's sealed and opened states physically.
- **Palette.** Smoke-marble floor `6A6470`, marble `E9E4EC`, gold `D8B65C`, seal glow `F6E7A8`, sky haze `CFE3F5`.
- **Field mob · Seal Bearer.** A winged temple guard in textured white-and-gold armour, with a gold winged helm, feathered wings and a seal shield. Its moves are **Seal Thrust**, a lance charge along a 7×20 dashed lane, and **Twin Stamps**, two 5-stud seal marks at ±7 studs with a 4-stud gap between them.
- **Guardian · Spire Sealkeeper.** A towering seraph warden in white-gold armour, with six wings. Its rank item is a radiant Dominus-style crown and halo. **Seal Cleave** strikes along an 11×48 lane. **Receding Crown** fills a ring from 6 to 18 studs. **Closing Seal** stamps a 12-stud disc, then 0.40 s later strikes along an 8×38 lane.

## Abilities for zones 8–10

The move footprints, timings and damage in [Roster.luau](../../../src/shared/Enemies/Roster.luau) already pass the [verification log](../phases/14-enemy-verification-log.md). The authored pass keeps those footprints, unless a change makes a fight more readable, and gives each move its own effects. Each cast pairs temporary, non-colliding 3D geometry that has a recognisable silhouette with Niagara layers for the source, path and contact. The two layers follow the server cast clock and never hide the ground warning. Silhouettes per family: shield walls and counterweights for zone 8, beams, rings and falling star shards for zone 9, and seal discs, lances and crowns for zone 10. [Runtime contract](../phases/12-enemy-runtime-contract.md) · [game-vfx skill](../../../.agents/skills/game-vfx/SKILL.md)

## Ownership while the zones are built

The late-zone generators live in `tools/world_zones/<zone>.py`, and each zone's painted family is `tools/blender_<zone>_assets.py`, registered as `CinderPaint`, `ReclaimPaint`, `ConductorPaint`, `BulwarkPaint`, `MeridianPaint` and `SealPaint`. Shared outputs (`world/WorldReview.rbxmx`, `world/art/*.json`) and Studio turns are reserved through the [Agent Bridge](../../../tools/agent_bridge/README.md).

## Build status

Agents first checked each build in a private duplicate. It was then saved to the cloud place. Field and court times were measured at walk speed 80. The recorded late-zone brackets are 4.5–5.5 s per field and 2–3 s per court.

| Zone | Painted family | Field / court | Saved | Evidence |
| --- | --- | --- | --- | --- |
| 5 · Cinder Works | `CinderPaint`, 10 meshes | 5.27 s / 2.70 s | v187 | [Court beside Fresh](../../evidence/w1-cinder-works-court-pair.jpg) |
| 6 · Reclamation Yard | `ReclaimPaint`, 12 meshes | 5.33 s / 2.75 s | v187 | [Court beside Fresh](../../evidence/w1-reclamation-yard-court-pair.jpg) |
| 7 · Conductor Terrace | `ConductorPaint`, 11 meshes | 5.35 s / 2.76 s | v188 | [Court beside Fresh 39:26](../../evidence/w1-zone7-court-vs-fresh-39m26.jpg) · [Standard views](../../evidence/w1-zones-7-8-standard-views.jpg) |
| 8 · Bulwark Span | `BulwarkPaint`, 14 meshes | 5.40 s / 2.80 s | v188 | [Standard views](../../evidence/w1-zones-7-8-standard-views.jpg) |
| 9 · Meridian Reach | `MeridianPaint`, 11 meshes | 5.40 s / 2.83 s | v165 | [Standard views](../../evidence/w1-zones-9-10-standard-views.jpg) |
| 10 · Seal Spire | `SealPaint`, 11 meshes | 5.43 s / 2.88 s | v165 | [Standard views](../../evidence/w1-zones-9-10-standard-views.jpg) · [Ascension Gate states](../../evidence/w1-ascension-gate-states.jpg) |

The zone 8–10 mob and guardian looks were applied and saved in cloud place version 167. [Lineup](../../evidence/mob-wardrobe-zones-8-10.jpg) · [Live captures](../../evidence/mob-wardrobe-zones-8-10-live.jpg) · [Wardrobe review](../phases/15-mob-wardrobe-review.md#zones-810-authored-looks-2026-11-28)

The Meridian orrery rings carry a `SpinDegreesPerSecond` attribute, and `OrreryController` turns them on the client. The Ascension Gate's sealed and opened states follow `WorldComplete` through `AscensionGateController`.

All 15 zone 8–10 moves have their own effect family. Each pairs temporary non-colliding geometry with four layered Niagara systems (source, crest, ground and impact), baked to flipbooks: 61 systems with 381 emitters. [Peaks](../../evidence/w1-zone8-10-cast-peaks.jpg) · [Wind-ups](../../evidence/w1-zone8-10-cast-windups.jpg) · [Verification log](../phases/14-enemy-verification-log.md)

**Integration check, 28 November 2026.** This ran in Play on the cloud place, through an in-game server probe that called `EncounterRewards.Studio("Clears", player, n)`.

| Check | Result |
| --- | --- |
| Unlock chain | Pass. From 0 to 9 distinct clears, `NextZoneUnlocked` advanced through all ten zone keys in order. At 10 clears, `WorldComplete` became true. |
| Enemy population | Pass. Every zone has its ordinary actors and the correct guardian: Yard 10, Rime 13, and 12 in each other zone. |
| Orrery rings | Pass. They turned at 9.17, 6.12 and 4.08 °/s with no drift. |
| Cleanup | The place is a Team Create session, so its edits persist without a save. No probes remain. |

## Open after this pass

- Footage for zones 8–10, the Card Shrine interaction, and the World 2 crossing and arrival.
- Two-player credit, low-detail warning boundaries, and zone 5–10 tuning on a clean profile.
- Ambient Niagara effects for the late biomes: smoke, embers, storm sparks and cloud motes.
- **Exporter stud tiling.** `export_world_art.py` applies world-unit stud tiling to only three families: BlockTerrain, BlockGates and BlockShops. `blender_cinder_assets.stud_tiling()` works around this by wrapping the exporter in-process. Replace the workaround with a supported per-family flag before the next re-export. Uploaded names are frozen, so a re-export needs new asset names.
- **Floor contrast.** Bare-floor luma spread, against 8–13% in the reference crops:

  | Zone | Spread |
  | --- | --- |
  | Cinder Works | 15.0% |
  | Reclamation Yard | 10.9% |
  | Meridian Reach and Seal Spire | 16–26% |

  The brief's mid-tone floors make the native stud shading proportionally stronger. Review the zones at low detail and against a live warning.
- **Neon overlays.** Cinder Works has about 720 Neon overlay parts and Reclamation Yard about 250. Merge them if the instance budget tightens.
- Reverse-route views and a low-detail graphics pass for every late zone.
- **Zone 8–10 cast checks still open.** Tails for 12 of the 15 moves, a Play measurement of the Buttress Colossus shield sources, and observer, mobile and multi-client views. At shallow camera angles the lane floor prints read faintly.
- A clean-profile run through all ten zones in real play, without Studio clears, and the Card Shrine unlock at the first Volcano clear.
