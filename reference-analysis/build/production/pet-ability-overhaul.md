# Pet ability overhaul: design direction

This is the VFX designer's direction for rebuilding all 425 pet moves (85 pets × 5 inputs: the 77 atlas species and eight paid and event pets). It replaces the footprints, timing, mechanics and visual construction in the current move tables. Animals and bodies stay. Twenty-seven species get a new power and new move names, and 21 of those get a new name; the other fifty are unchanged. Workers build from this document and the five roster files beside it. The owner approved the mechanics on November 28. The rest is a design proposal until the owner approves the pilot in [Work packages](#work-packages); nothing has been built or tested.

| Roster file | Power group | Species |
| --- | --- | --- |
| [Roster 1](pet-ability-overhaul/roster-1-might-and-motion.md) | Might and motion: strength, speed, armour, claws, weapons, flyers | 20 |
| [Roster 2](pet-ability-overhaul/roster-2-mind-magic-and-reality.md) | Mind, magic and reality: psychics, sorcery, luck, time, space, gravity, illusion, shadow | 18 |
| [Roster 3](pet-ability-overhaul/roster-3-energy-and-blasts.md) | Energy and blasts: screams, beams, fire, lightning, light, constructs, force, magnetism | 18 |
| [Roster 4](pet-ability-overhaul/roster-4-creatures-craft-and-elements.md) | Creatures, craft and elements: summoners, shapeshifters, inventors, tricksters, elementals | 21 |
| [Roster 5](pet-ability-overhaul/roster-5-paid-and-event.md) | Paid and event pets: singularity, spear armoury, headless rider, master builder, atomic energy, cursed arm, nullification, mimic | 8 |

**Owner direction, November 28: powers span the whole comic-book catalogue.** The roster is cast by what a hero does, the way the reference game casts Slugger, Puncher, Kicker and Outlaw beside Frostbite and Sparky. Elemental types are one small corner of it. See [Power classes](#power-classes).

## Why the current abilities read as the same move

These numbers come from the live move tables and effect code, read on November 28.

| Cause | Measured today |
| --- | --- |
| Three footprints, fixed by slot | 68 of 77 Q moves are a 21-stud disc. 63 of 77 basics are a 120° fan of 18 studs. Lane 18 × 36, fan 18 and disc 21 cover 55% of all moves. |
| One clock | Every generated kit uses E 18 s, F 7.8 s, R 11.8 s, Q 30 s. Wind-ups differ by under 0.1 s. Damage budgets are identical per slot. |
| No mechanics | No slow, stun, pull, knockback, launch, mark or damage over time exists. The caster never moves. Dashes and teleports exist only in move names. |
| One layout rule | 320 moves are N small parts on a row or a ring, plus the same rim, bound ring and lane edge lines. |
| Scale | Footprints are 36–44 studs across. Geometry is 1.4 studs tall on a basic and averages 4.85 on a Q. The sprite billboard is 3–7 studs, about 1–3% of the damage area. Nothing is taller than the 5-stud avatar. |
| The Niagara layer | 320 systems are copies of one single-sprite system with a swapped procedural material. Each bakes a 0.16-second simulation into 16 cells of 128 px. It plays on one camera-facing image with no additive blend and no light. |
| No impact language | 74 of 77 species have no camera response, hit-stop, light, cast audio, ground mark, debris or enemy displacement. |

The fix is structural. Recolouring or enlarging the current rows will not produce the look the owner asked for.

## The quality bar

The reference game's early casts are modest, and its strongest recorded cast is the bar for our weakest pet.

| Frame | What it sets |
| --- | --- |
| Fresh 25:15.0, E cast in the Volcano | A helix fire column 2–3 avatars tall, a dome of white arcs, gold ground rings 7–10 avatars wide, radial speed lines to the screen edge. It covers 60–80% of the screen for about 0.1 s and totals 1.2 s. Seven visible layers. **This is the floor for every E in our game.** |
| C 02:32.2, Slugger E | Nested crescents 3–4 avatars across with a camera swing. 25–35% of the screen. This is the floor for our F and R. |
| C 02:36.4, Slugger R | A ground sigil wider than the screen with arcs landing into it. 40–50% of the screen, and the print outlives the arcs by a second. |
| Fresh 38:30–38:58 | Repeated beams 8–15 avatars long with a flash at both ends. Length reads as power when a beam has a hot core. |

Saved frames are under `D:\Roblox\SuperheroPets\ref\fresh\` and `D:\Roblox\SuperheroPets\ref\c\`. The reference shows no impact frames, launches or craters. Those come from the wider anime-game genre the owner named, and they are owner-direction additions here.

**Open.** No recording shows a fifth-slot move or a top-rarity ultimate in the reference. To calibrate the Q ceiling, the owner can record one Level 5 card casting its fifth move in an empty lane, from the default camera, held through the tail. Two or three named anime games or clips the owner considers the target would also settle the ceiling faster than any description.

## Eleven laws

1. **Taller than the player.** Every damaging move has a hero shape at least as tall as the minimum in the [scale table](#scale-by-slot). Flat floor art alone fails.
2. **One hero shape per move.** A viewer names the move from a greyscale still at peak: a beam, a falling bell, a tornado wall. Supporting layers are thinner and dimmer than the hero.
3. **One power class per pet, and no pet is a type.** Each species has its own comic-book power from [Power classes](#power-classes). At most two species share a class, and they differ in hook and set piece. True elementals stay under ten of the 85.
4. **Different deliveries within a kit.** A kit uses at least four different [archetypes](#delivery-archetypes) and mixes groups. No two moves in a kit share both an archetype and a footprint token. S29 Whiteout and S31 Blueflash repeat one archetype three times because it is their hook; their repeats differ by footprint and staging.
5. **Three values.** Each effect has a white-hot core, a saturated colour from the species' palette and a dark accent. The dark accent is real alpha-blended material (smoke, debris, outline shell), never an additive layer.
6. **Slow in, instant out, long tail.** Anticipation is at least 25% of the cast. Release peaks within 0.1 s. The tail lasts at least as long as anticipation and release together.
7. **The world reacts.** Every E, R and Q marks the ground, moves the enemy, lights the scene and moves the camera. See [the spectacle stack](#the-spectacle-stack).
8. **The caster performs.** The pet or avatar leaves the ground, dashes, spins or braces during the cast. A standing caster with an effect in front of it fails.
9. **Brick world, anime energy.** Summoned objects, debris and constructs are studded brick. Energy is smooth, glowing and outlined. This pairing is the game's own look.
10. **Damage matches the picture.** The server footprint and the visible front cover the same area on the first damaging frame. Art extends at most 10% past it. Tails add no hits.
11. **Enemy warnings win.** Inside an active enemy warning footprint, player ground layers fade to 35% opacity and nothing opaque sits below 4 studs.

## Scale by slot

The avatar is 5 studs tall. Screen coverage is measured at the default follow camera on a manual cast.

| Slot | Role | Hero height | Reach | Peak screen cover | Time on screen | Juice tier |
| --- | --- | --- | --- | --- | --- | --- |
| M1 | Three- or four-beat combo. The last beat is a finisher. | 8+ studs, finisher 12+ | 22–30 | 10–15%, finisher 20% | 0.45 s per beat | Light |
| F | Fast move, usually with caster movement | 12+ | up to 70 | 20–30% | 0.9–1.2 s | Medium |
| R | Control or set-up move | 16+ | up to 70 | 25–40% | 1.4–2.0 s | Medium |
| E | The big hit | 24+ | up to 95 | 40–60% | 1.8–2.4 s | Heavy |
| Q | Ultimate set piece | 45+, and it uses the sky | up to 130 | 60–85% | 3.0–5.5 s | Ultimate |

### Footprint tokens

The roster files use these tokens. A move may scale a token by up to ±15%.

| Token | Shape | Token | Shape |
| --- | --- | --- | --- |
| `L-S` | Lane 16 × 50 | `D-S` | Disc radius 16 |
| `L-M` | Lane 20 × 70 | `D-M` | Disc radius 22 |
| `L-L` | Lane 26 × 95 | `D-L` | Disc radius 30 |
| `L-XL` | Lane 34 × 130 | `D-XL` | Disc radius 40 |
| `F-S` | Fan 120°, radius 24 | `RING` | Annulus, stated radii |
| `F-M` | Fan 140°, radius 32 | `MULTI` | Several stated shapes |
| `F-L` | Fan 160°, radius 42 | `PATH` | Swept along the caster's stated route |

**Open.** These sizes are about 1.5–3× today's. A gameplay worker checks them against field dimensions, enemy spacing and aggro ranges before the pilot, and retunes damage so clear speed stays where the owner wants it.

## Mechanics

**Owner decision, November 28: approved.** The eight verbs, real caster movement, M1 combos, tempo classes and kit hooks below are part of the new game. Their numbers are starting values for tuning.

These give kits different play, and each one has a visual the player can read.

| Verb | Rule | Visual it must show |
| --- | --- | --- |
| **Launch** | Mobs rise 8–20 studs and fall in 0.6–1.0 s. | The body tumbles with a white rim flash. Bricks follow it up. |
| **Pull** | Mobs slide up to 14 studs toward a point over 0.4 s. | Inward wind lines and a ground drag streak under each mob. |
| **Push** | Mobs slide up to 18 studs along the hit direction. | A dust skid and a speed streak behind each mob. |
| **Slow** | 40% slower movement and wind-ups for 3 s. | The power's residue clings to the feet. |
| **Freeze / Stun** | Mobs stop acting for 1.2–2 s. | A shell of the power's material encases the body, then shatters. |
| **Mark** | A tag on the enemy or ground that a later move detonates. | A floating glyph in the species' colours, at most one per target. |
| **Burn** | A lingering field that ticks for 3–5 s. | The ground residue stays lit for exactly the field's lifetime. |
| **Guard** | The caster and nearby pets take reduced damage briefly. | A visible construct between the caster and the threat. |

- **Bosses and guardians** ignore displacement, Freeze and Stun. They show a heavy flinch, a plate shake and a larger hit burst, and they take a short Stagger (wind-up delayed 0.3 s) at most once per 8 s.
- **Caster movement** is real. A dash, blink, leap or dive moves the avatar on a manual cast and the pet on an autonomous cast. The server validates the end point against walls and zone bounds. The avatar is immune to enemy hits only while the move states it.
- **M1 combos.** Each basic is a three- or four-beat string with a different shape per beat and a finisher. A 0.9-second gap resets the string. Pets use the same string as filler.
- **Tempo classes** keep damage per minute equal while changing the feel. `Rapid` multiplies cooldowns and damage by 0.7. `Standard` uses today's values. `Heavy` multiplies both by 1.4 and adds 0.15 s of wind-up. Each species lists its class.
- **Kit hook.** Each species has one rule that links its moves, listed in the roster. It is the reason to learn that pet.

## The spectacle stack

One shared client system, the **Cast Director**, provides these to every move. A move's data picks a juice tier and passes positions and colours. Timings assume 60 fps.

| Layer | Light | Medium | Heavy | Ultimate |
| --- | --- | --- | --- | --- |
| Caster aura flare at wind-up (ground ring, rising wind lines, inward motes) | finisher only | 0.2 s | 0.35 s | 0.6–1.2 s |
| World dim during wind-up (exposure down, tint toward the palette's complement) | none | none | −0.3 exposure | −0.6 exposure, sky tint |
| Impact frame at release or contact (2–3 frames of high-contrast monochrome, white Highlight on caster and targets, speed-line overlay) | none | none | 2 frames | 3 frames, plus one per phase |
| Hit-stop on confirmed hit (caster, targets and effect clocks pause) | 40 ms, finisher only | 50 ms | 70 ms | 90 ms |
| Camera shake (decaying, directional on lanes) | 0.15 studs | 0.3 | 0.6 | 1.0 |
| Field-of-view punch | none | +4° | +8° | +14° |
| Light at release and contact (range 40–60, brightness 6–10, 0.15 s) | one | one | two | two, plus a sustained glow |
| Shockwave ring and dust skirt | finisher only | yes | yes, two rings | yes, three rings |
| Ground mark (cracks, scorch, the power's residue) | none | 1.5 s | 3 s | 5 s |
| Brick debris (studs and plates in the floor's own colour) | none | 6 pieces | 14 | 30, with a raised crater rim |
| Enemy reaction (flash, squash, displacement, larger numbers) | flash | flash and verb | all | all, with a K.O. launch |
| Audio (riser, release crack with sub thump, tail) | crack | all three | all three | all three, plus a signature sting |
| Move-name banner, lower third, 0.8 s | none | none | none | owner view only |

### Who sees what

Five pets cast on their own clocks, so camera effects are rationed.

| Cast | Camera, exposure, impact frame | World layers |
| --- | --- | --- |
| The owner's manual cast | Full tier | Full |
| The owner's own pets, autonomous | Shake at 35%. No field-of-view punch, world dim or impact frame. A pet Q gets one 2-frame impact frame. | Full |
| Other players' casts | None | Full within 90 studs, hero shape and ground mark beyond |

The Cast Director also staggers the owner's pets so two Q peaks never land within 1.2 s of each other.

### Comfort and reduced effects

- A **Reduce flashes** setting replaces impact frames and exposure changes with a mild vignette pulse and halves shake. It is on by default when the platform reports reduced motion.
- Full-screen brightness changes never repeat faster than three per second. No full-white screen lasts longer than two frames.
- **Reduced Effects** keeps the hero shape, the ground mark, one flipbook layer and the enemy reaction. It drops debris, secondary rings, screen overlays and half the particles. Every stage keeps its silhouette.

## How each effect is built

The current build puts one small sprite in front of small parts. The new build is a stack of large layers. Each layer has one job.

| # | Layer | Built from | Job |
| --- | --- | --- | --- |
| 0 | Caster performance | The species' own cast animation plus body trails | Sells the wind-up and the release direction |
| 1 | Hero mesh | Authored VFX meshes from the shared kit, neon or glass, with a dark outline shell | The silhouette and the scale |
| 2 | Energy ribbons | Beams with scrolling Niagara-baked textures | Motion along the hero shape |
| 3 | Niagara volume | ParticleEmitter flipbooks baked from real Niagara simulations, emitted in bursts | Fire, smoke, spray, sparks, shards: the organic detail |
| 4 | Dark layer | Alpha-blended smoke flipbooks and debris | Value contrast on bright ground |
| 5 | Ground | Crack and scorch decals, the power's residue, brick debris | The world reacting, and the tail |
| 6 | Light | Point and spot lights, bloom pulse | Colour thrown onto the scene |
| 7 | Screen | Cast Director overlays | Punch |

### Engine notes for workers

- **Hero meshes need an authored kit.** About 45 meshes cover the roster: crescents, cones, beam cylinders, tornado funnels, domes, shockwave discs, helix ribbons, spike clusters, bolt strips, wind-line bundles, crack planes and shards. Each has an inverted-hull outline copy in a dark colour for the drawn look.
- **Texture motion.** Roblox has no texture-scroll property on a MeshPart. Use these instead:
  - Spin a radially symmetric mesh on its axis. For a funnel, dome or ring this looks identical to scrolling.
  - Stack two or three shells and counter-rotate or scale them.
  - Use Beams for anything ribbon-like. `TextureSpeed` scrolls natively.
  - Reserve EditableMesh UV animation for at most four hero meshes per cast. It costs CPU every frame. It is enabled on the cloud place.
- **Flipbooks play on ParticleEmitters**, with `LightEmission` for additive layers, `Emit()` bursts, size over lifetime and `VelocityParallel` streaks. This replaces the ImageLabel billboard. A single emitter is capped at 400 particles per second on desktop and 100 on mobile, so use fewer, larger, longer-lived particles.
- **Check low graphics early.** Forum reports say flipbooks may not render below graphics level 5 and that Beam segments drop at low quality. Neither is confirmed. The pilot tests levels 1, 3, 5 and 10. Layers 1 and 5 must carry the move alone if particles vanish.
- **Highlights** are capped at 255 and each costs a draw call. Budget 12 per cast.

### Niagara, done as real simulations

Niagara stays mandatory. The change is what gets authored and baked.

| | Today | New standard |
| --- | --- | --- |
| System | One sprite emitter with a procedural material | Multi-emitter simulations: GPU sprites, ribbons, mesh particles and lit smoke with dark values |
| Simulated time | 0.16 s | The real duration of the layer, 0.4–2.0 s |
| Sheet | 16 cells of 128 px | 8 × 8 at 1024 px for volumes (64 frames). 4 × 4 at 1024 px for hero bursts that need 256 px cells, chained across two sheets when needed. |
| Passes | One RGBA | Emissive and dark passes baked separately, so the dark layer stays alpha-blended |
| Ownership | One system per move | Shared effect libraries of about 12 reusable systems each, plus one or two hero systems per species for its Q and E |

Shared libraries make 85 pets affordable. A library is a material, such as fire or smoke, and any power may draw on several. A species' identity comes from its power, hero mesh, choreography, hook and Q set piece. The shared simulation supports it.

### Per-cast budget

| Resource | Full | Reduced |
| --- | --- | --- |
| Pooled parts and meshes | 120 | 50 |
| Emitters | 24 | 8 |
| Live particles, desktop / mobile | 600 / 200 | 250 / 90 |
| Beams | 40 | 14 |
| Lights | 2 | 1 |
| Highlights | 12 | 6 |

At most three casts run at Full for one client: the owner's manual cast and two others chosen by distance. The rest run Reduced.

## Delivery archetypes

Roster lines tag every move with one of these. Sizes are defaults.

| Tag | Group | Picture |
| --- | --- | --- |
| `BEAM` | Lane | A sustained beam 8–14 wide with a hot core, held 0.8–2.5 s, with flashes at both ends |
| `WAVE` | Lane | A flying crescent or wave front 20–34 wide that pierces everything |
| `RUSH` | Lane | The caster dashes the line. Afterimages hang, then a cut line detonates along the path. |
| `FISSURE` | Lane | The ground ruptures along a line and throws up spikes or slabs 15–25 tall |
| `BARRAGE` | Lane | A fast volley of 12–40 projectiles filling a cone or lane |
| `WALL` | Lane | A wall 20–40 tall that sweeps across the field |
| `RETURN` | Lane | An out-and-back path that hits both ways |
| `CHAIN` | Lane | Arcs jump between enemies, with a 10-radius blast at each node |
| `METEOR` | Area | A large object falls from the sky and leaves a crater |
| `PILLAR` | Area | A column erupts 40–80 studs up, or slams down from the sky |
| `RAIN` | Area | Dozens of small falls across a zone for 2–3 s |
| `DOMAIN` | Area | A dome closes over the field and changes the look inside, then ends with a finisher |
| `VORTEX` | Area | Enemies are pulled to a centre, which detonates |
| `NOVA` | Area | A sphere or ring expands from the caster |
| `ERUPT` | Area | Geysers or spikes pop in sequence across the area |
| `MARK` | Area | Tags are placed, then all detonate at once |
| `ORBIT` | Area | Objects circle the caster, then fire outward |
| `STAMP` | Area | A giant summoned object or limb slams down |
| `SPIN` | Area | A 360° sweep with a blade ring 25+ in radius |
| `CAGE` | Area | Walls or bars enclose the area and crush inward |
| `BLINK` | Movement | The caster teleports into the pack for a flurry of cuts, then returns |
| `LEAP` | Movement | The caster jumps 30 studs and crashes down |
| `DIVE` | Movement | The caster climbs and strafes a line from the air |
| `CLONES` | Movement | Afterimage copies strike from several angles at once |
| `TOTEM` | Persistent | A planted construct pulses for 4–6 s |
| `ROAMER` | Persistent | A hazard travels on its own for about 5 s |
| `COLOSSUS` | Set piece | A giant spectral or brick version of the pet, 30–50 studs tall, performs the attack |
| `SKY` | Set piece | The sky and lighting change (eclipse, moon, constellation), then strike |
| `TIME` | Set piece | The world freezes or desaturates, and stored hits land together |
| `CHARGE` | Set piece | A visible charge grows in tiers, then releases |

`COLOSSUS`, `SKY` and `TIME` are for E and Q only. No Q archetype is used by more than seven species.

## Rarity adds spectacle on top of the floor

Every pet meets the scale table. Rarity adds to it and never excuses a pet from it. Tiers use the coefficient in `world-one-balance.json`.

| Tier | Coefficient | Added on top |
| --- | --- | --- |
| 1 | up to 1.5 | The floor. Two-hue palette plus the dark accent. |
| 2 | 2 to 5.5 | A second set piece on E. Ground residue lasts 4 s. |
| 3 | 8 to 21 | A third accent hue. World dim on E as well as Q. The Q gains a second phase. |
| 4 | 24 to 70 | The Q changes the sky. R gains an impact frame. Residue from each move visibly feeds the next. |
| 5 | 117 and up | The Q runs 5–6 s in three phases with a unique banner and sting. Idle body trails show the power between casts. |

Evolution rank adds 8% scale per rank to every hero shape and one extra after-echo layer at ranks 3 and 5. This matches the rule that card ability art intensifies with evolution.

## Power classes

The cast below is by power, not by element. Classes marked **new** replace an elemental kit from the atlas, so those species have new move names. The other species keep their atlas names.

| Group | Power classes (species) |
| --- | --- |
| Might and motion | Super speed (S04, S57) · rock-skinned strength (S21) · super strength (S37) · **rage growth (S49)** · unstoppable momentum (L06) · elastic body (S14) · **living steel (L10)** · **feral claws (F01)** · energy blades (S18) · **master duelist (L02)** · **winged mace warrior (S30)** · **thrown shield (S12)** · **trick archer (S34)** · **chi martial arts (S39)** · **radar sense (S06)** · **the paragon (S44)** · human rocket (S48) · scythe reaper (L07) · light-ribbon acrobat (L15) |
| Mind, magic and reality | Telekinesis (S33) · **mega-mind psionics (L12)** · **hypnosis (S51)** · sorcery (S52) · living calligraphy (S38) · **luck (S35)** · time (S22) · stasis (L03) · portals (S07) · folded space (S42) · gravity (S26) · illusion (S11) · **mirrors (L13)** · **intangibility (S41)** · **invisibility (S53)** · living shadow (S56) · light and dark (S43) · duplication (S29) |
| Energy and blasts | Sonic scream (S02) · optic beams (S19) · stellar energy (S45) · solar fire (S47) · **phoenix rebirth (L08)** · living lightning (L01) · **thunder weapon (S50)** · light show (S15) · delayed fireworks (S31) · strobe (L16) · kinetic charge (S01) · absorption (S08) · hard-light constructs (S03) · **force fields (S17)** · magnetism (S55) · **cosmic surfer (S24)** · shockwaves (S13) · quill launcher (S10) |
| Paid and event | Singularity (P01) · spear armoury (P02) · headless rider (E01) · master builder (E02) · atomic energy (E03) · cursed arm (E04) · nullification (E05) · mimic (E06) |
| Creatures, craft and elements | **Sea-beast summoner (S27)** · **wing-suit and drones (S58)** · plants (S23) · ink symbiote (S28) · **vampiric drain (L05)** · **regeneration (S46)** · **beast forms (S40)** · folding shapeshifter (L14) · sand body (S36) · transmutation (S16) · **golden touch (L18)** · toxin (S05) · technopath (L11) · siege engineer (L17) · **gag props (L09)** · web-slinger (S25) · ice (S09) · weather (S20) · wind (S54) · earth (S32) · magma (L04) |

### What the recast changes outside this document

- **27 species are re-themed and 134 of their moves are renamed.** The atlas (`designs.json` and its README), the cast poses and profiles, card ability art and the Index text for those species need updating to match. This is its own work package.
- **Bodies stay.** Every new power was chosen to fire from anatomy the built model already has: Bowhorn's long horns are a bow's limbs, Rapierfin's bill is a rapier, Shellsling throws its shell, Melonmind's melon is the big brain. No model rebuild is required.
- **Props are cast geometry.** Sevenbell's hammer, Macewing's mace, Starglide's board and Bigtop's circus props appear for the cast and expire with it, like any other temporary effect geometry. A species whose prop should be worn all the time needs an owner decision and a model change.
- **21 species are renamed to fit their new power.** The owner approved these names on November 28. See [New names](#new-names).
- **Kept kits still carry elemental dressing in places.** Snowlens fires cold light and Starlace's starbolts arc like current. That dressing is flavour on a non-elemental power and can be pushed further in the pilot review.

### New names

IDs do not change. Six re-themed species keep their names because they still fit: Fennecho, Breakwater, Zenith, Sevenbell, Crownfang and Goldchirr. The roster files use the new names with the old one in brackets.

| ID | Was | Now | Power |
| --- | --- | --- | --- |
| S12 | Tideshell | **Shellsling** | Thrown shield |
| S24 | Floeglide | **Starglide** | Cosmic surfer |
| S27 | Hollowbell | **Deepcall** | Sea-beast summoner |
| S30 | Downburst | **Macewing** | Winged warrior with a mace |
| S34 | Beacorn | **Bowhorn** | Trick archer |
| S35 | Snowdial | **Luckdial** | Luck and probability |
| S39 | Reedveil | **Jadestance** | Chi martial artist |
| S40 | Vanetail | **Shifttail** | Beast forms |
| S41 | Moontide | **Moonphase** | Intangibility |
| S46 | Prismotl | **Mendgill** | Regeneration and adaptation |
| S49 | Highwater | **Wrathjaw** | Rage that grows the body |
| S53 | Glassrain | **Clearbell** | Invisibility |
| S58 | Galecrown | **Dronecrown** | Jet wing-suit and drones |
| F01 | Vortexlynx | **Razorlynx** | Feral claws and fast healing |
| L02 | Squallfin | **Rapierfin** | Master duelist |
| L05 | Duskbell | **Duskfang** | Vampiric drain |
| L08 | Dawnchime | **Dawnpyre** | Phoenix fire and rebirth |
| L09 | Floecrest | **Bigtop** | Gag props |
| L10 | Sleetcoat | **Steelcoat** | Living steel skin |
| L12 | Berguga | **Melonmind** | Mega-mind psionics |
| L13 | Winterglass | **Silverglass** | Mirror magic |

The atlas recast package applies these wherever the player reads a name: the atlas, `Names.luau`, cards, the Index, nameplates and pack art. Saved player data is keyed by ID, which the package confirms before renaming.

## Shared effect libraries

Niagara simulations and meshes are shared by material, and any power draws on whichever it needs. A strength pet uses Impact and Debris. A sorcerer uses Sigils, Energy and Smoke.

| Library | Contents | Value note |
| --- | --- | --- |
| Impact and debris | Dust skirts, shock rings, brick and rubble bursts, crater rims, speed cones | The backbone of every physical power |
| Energy | Beams, bolts, charge orbs, plasma shells, starbursts | White core, saturated rim |
| Fire and magma | Flame tongues, fireballs, embers, lava spatter, black smoke | Needs its own dark smoke |
| Smoke and vapour | Billows, fog banks, steam, toxic haze, ash | The main dark layer for other libraries |
| Lightning | Angular bolts, arcs, cages, crawling ground arcs | Near-black accent, very short frames |
| Light and flash | God rays, flares, prisms, strobes, fireworks | Needs a dimmed world or it washes out |
| Hard light and force | Panes, facets, domes, shields, constructs | Refraction lines inside, hard edges |
| Psychic | Ripple rings, warped air, spirals, thought sparks | Thin and strange, never fiery |
| Sigils and magic | Spell circles, runes, ink strokes, cards, dice, coins | Flat graphic shapes that hang in the air |
| Shadow and ink | Solid black forms with a lit rim, tendrils, pools | The hero is dark, so rim and ground must be lit |
| Metal and tech | Sparks, rivets, missiles, lasers, drones, chrome | Hard specular highlights |
| Organic | Vines, petals, spores, webs, coral, sand, feathers | Soft shapes and falling tails |
| Water and ice | Splashes, wave walls, spray, crystals, frost | Foam or frost gives the white |
| Wind and motion | Streak bundles, funnels, afterimages, slash lines | Almost all shape, little colour |
| Space and time | Portals, gridlines, clock parts, frozen copies, starfields | Void black against white lines |

## Work packages

The [coordinator prompt](pet-ability-overhaul-orchestrator-prompt.md) turns these packages into a phased plan with gates and worker tickets.

Each package has one writable area. Packages 1–5 and 7 can run in parallel. Package 6 needs 1–5.

| # | Package | Writes | Done when |
| --- | --- | --- | --- |
| 1 | **Cast Director** | New client controller, called from the three existing effect controllers | Each juice tier plays from a test command. The who-sees-what table, budgets, Reduce flashes and Reduced Effects are verified in Play. |
| 2 | **Combat mechanics** | Server combat manager and move tables | Footprint tokens, combos, tempo classes, the eight verbs, boss rules and validated caster movement run on fixtures with before and after values. |
| 3 | **VFX mesh kit** | New mesh assets and a client mesh pool | About 45 meshes with outline shells are uploaded, pooled and shown on a review board at avatar scale. |
| 4 | **Niagara effect libraries and playback** | Niagara project, bake and pack scripts, a new flipbook player | One effect library is baked as real simulations with split passes and plays through ParticleEmitters and Beams. Low-graphics behaviour is recorded. |
| 5 | **Ground and enemy reaction** | Client ground-mark and debris module, enemy plate reactions | Cracks, residue and brick debris sample the floor colour. Mobs show every verb. Bosses show flinch and Stagger. |
| 6 | **Pilot: three species end to end** | Those species' data, art and animation | S13 Haildrum, S50 Sevenbell and S02 Echowing pass the acceptance run below and the owner approves them. |
| 7 | **Atlas recast** | The atlas data and README, cast poses and profiles, card ability art | The 27 re-themed species carry their new powers, move names and the 21 new species names everywhere the player reads them. Can run alongside packages 1–5. |
| 8 | **Fan-out by power group** | One roster file per worker | Each species passes the same run. Start with the three starters, then the remaining Tier 1 pets. |

The pilot covers three different power classes. Haildrum (shockwaves) and Sevenbell (thunder weapon, re-themed) have the weakest current captures. Echowing (sonic scream) already has the most juice and proves the new stack beats the best existing work.

Each species also needs its own cast animation per move (project rule). The roster lines state the caster's performance. The animator derives joints from the rig.

## Acceptance run for every species

Record these in native Play at the default follow camera, at full and Reduced Effects.

1. **Greyscale peak stills** of all five moves side by side. A reviewer who has not read the kit names five different shapes.
2. **Scale.** Each hero shape meets the slot's minimum height against the 5-stud avatar. Peak screen cover is measured from the frame.
3. **Stages.** First visible, peak and last frame are logged for anticipation, release, travel, contact and tail. The tail outlasts the release.
4. **World reaction.** Ground mark, debris, light, enemy verb and camera response are each visible in at least one frame of E, R and Q.
5. **Footprint.** Enemies just inside and just outside the edge are hit and missed as drawn.
6. **Moving casts.** A strafing manual cast and an orbiting autonomous cast keep attached layers on the hand or pet socket.
7. **Crowd.** Five pets and the owner cast in one boss fight. The enemy warning, target health and escape edge stay readable, and frame time stays within budget on the low-end test device.
8. **Neighbour check.** The Q is filmed beside another species' Q from the same roster file at the same camera. They read as different moves.
9. **Reference pair.** The E peak is paired with Fresh 25:15.0 and the R with C 02:36.4 at matching avatar size.

## Open questions for the owner

**Paid and event pets.** [Roster 5](pet-ability-overhaul/roster-5-paid-and-event.md) covers P01–P02 and E01–E06. Their advertised E names are kept. Their rarity, coefficient, unlock levels and whether they are playable are still open, so they are built to Tier 4 spectacle until the owner sets them. Their bodies do not exist yet, which the model rebuild owns.

**Who owns what.** Owner decision, November 28: this overhaul owns every pet's abilities, including the cast animation for each move. The pet rebuild effort owns models, rigs, faces and locomotion only. Its earlier ability and cast-animation work is superseded by this design.

1. **Mechanics.** Settled: the owner approved them on November 28. See [Mechanics](#mechanics).
2. **Footprint growth.** The new sizes clear more ground per cast. Decide whether clear speed should rise or damage should drop to compensate.
3. **Camera effects.** Impact frames and world dimming are strong. Confirm they are wanted on by default.
4. **Move-name banner.** Decide whether the ultimate shows its name on screen.
5. **The recast.** Review the [power classes](#power-classes). The owner approved the 21 [new names](#new-names) on November 28. The 27 new powers were shown with them and drew no objection; treat them as accepted unless the owner says otherwise at the pilot.
