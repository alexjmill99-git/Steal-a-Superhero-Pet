# Special pet auras

Design spec  /  65 pets  /  planning only, nothing built  /  29 November 2026

This is the handoff for whoever builds the ambient auras on special pets. It lists which pets get one, defines a shared framework so the work is repeatable, and then designs each pet's aura individually. Read sections 1 to 5 once, then build pets from section 7 one at a time.

Build it with: [implementation plan](special-pet-auras-plan.md) · [prompt for the build session](special-pet-auras-prompt.md)

Related: [shop aura layer stack](../phases/16-economy-and-vendors.md#cosmetic-visual-stack) · [shop aura code](../../../src/client/controllers/GearFx.luau) · [current pet passives](../../../src/client/controllers/PetPassives.luau) · [earlier aura and trail direction](pet-aura-and-trail-direction.md) · [paid pet handoff](paid-pet-build-handoff.md) · [game-vfx skill](../../../.agents/skills/game-vfx/SKILL.md) · [species atlas](../pet-atlas/README.md)

## 1. Owner direction (29 November)

- Every special pet has its own aura. The quality bar is the shop auras players buy for their avatar.
- Each aura is fitted to the pet's size and theme. Shared building blocks are fine. Two pets that look like the same effect in a different colour are a failure.
- Special means: any paid pet, any limited or event pet, and any very hard to get pet.
- The rarer the pet, the more spectacular the aura.
- Paid pets follow their real source character. The lynx is Goku, so it gets Goku's aura. The Three Tempests are Gilgamesh, Sukuna and Gojo.
- Ordinary pets below the cutoff are out of scope and keep what they have today.

**Cutoff for "very hard to get" (owner answer, 29 November):** Mythic and above. Per-pet odds cannot draw the line, because every pet except the four Commons is under 15% per draw in every pack. Mythic is the first band the packs mark as a starred jackpot.

## 2. Why a new system

Pets already have a passive effect ([PetPassives.luau](../../../src/client/controllers/PetPassives.luau)). It draws one 128 px billboard sprite per socket from a 16-frame sheet, about a fifth of a torso wide. That is the same thin single-sprite approach the shop auras started with and abandoned, as [the phase 16 notes](../phases/16-economy-and-vendors.md#cosmetic-visual-stack) record. The shop auras now stack ten layers of small simulated elements around the whole body, each with one job.

The special pet aura takes the shop stack as its floor and adds pet-specific set pieces above it.

| | Current pet passive | Shop avatar aura | Special pet aura (this spec) |
| --- | --- | --- | --- |
| Coverage | One or two sockets | Whole body, ground to head | Whole body, plus set pieces behind and above |
| Layers | 1 sprite, plus 1 echo from Legendary | 10 | 6 at tier I, up to 14 at tier VI |
| Instruments | BillboardGui image | ParticleEmitter flipbooks, Trail, PointLight | The same, plus Beam and noncolliding MeshParts |
| Unique per item | Sprite art | Body lick, ring and accent | Body, ground, signature set piece and beat |
| Change over time | 4 s loop | Steady | A timed beat from tier IV, state reactions at tier VI |

The existing movement trails (wake marks planted in world space) stay as they are for now. This spec covers the idle aura and how it behaves while moving. Upgrading the trails to the same standard is a follow-up.

## 3. Roster

65 pets: 47 paid, 5 Tideglass and 13 ordinary.

The aura tier comes from the art band already in use: the printed rarity where there is one, otherwise the base coefficient threshold from the earlier direction (Legendary 3, Mythic 5, God 8, Secret 12, Cosmic 24, Ancient 40).

| Tier | Art band | Pets | Count |
| --- | --- | --- | ---: |
| I | Epic and Legendary | L14 Foilroll · L04 Ashbell · L09 Bigtop · L15 Sunstreak · S24 Starglide | 5 |
| II | Mythic | S21 Cragfist · S22 Clocktide · S23 Cloudseed · L05 Duskfang · L10 Steelcoat · L16 Foilwing · S26 Zephyroo | 7 |
| III | God | S47 Sunorbit · S25 Stormnet · S32 Faultline · L06 Belltusk · L11 Icewire · L17 Sunbastion · S39 Jadestance · S40 Shifttail · S36 Sirocco · S42 Meridart · S35 Luckdial | 11 |
| IV | Secret | S27 Deepcall · S28 Inkwake · S29 Whiteout · L07 Reapjack · L12 Melonmind · L18 Goldchirr · S33 Cairnshell · S52 Orbithorn · S34 Bowhorn · S38 Chimecrest · S30 Macewing · S45 Starlace · S43 Eclipsa · S44 Zenith · S46 Mendgill · S53 Clearbell | 16 |
| IV (provisional) | Rarity open | P01 Quasar Red Panda · P02 Spearwing Gyrfalcon · E01 Hollowhoof · E02 Brickwright Beaver · E03 Fission Newt · E04 Fracture Hound · E05 Nullcrow · E06 Cindermimic | 8 |
| V | Cosmic | S41 Moonphase · S48 Cometrail · L13 Silverglass · S55 Lodestar · S50 Sevenbell · S31 Blueflash · S56 Longnight · S49 Wrathjaw | 8 |
| VI | Ancient | S37 Atlasback · S58 Dronecrown · L08 Dawnpyre · S57 Sunwheel · S51 Crownfang · S54 Typhoon · F01 Razorlynx · L01 Stormray · L02 Rapierfin · L03 Stillwind | 10 |

Notes on the list:

- **Names changed on 28 November.** The ability overhaul renamed 21 species. This spec uses the current names from [designs.json](../pet-atlas/designs.json). The earlier aura direction still uses the old ones (Vortexlynx, Squallfin, Dawnchime and so on). IDs never change, so match on ID.
- **The eight P and E pets have no body yet and no approved rarity.** They are placed at tier IV because they are limited editions priced R$499 to R$899. Retime them when their rarity is approved. Their auras cannot be built on a rig until the bodies exist.
- **Two identities per paid pet.** Each paid pet has a source character from its shop print and a comic power from the overhaul, and they sometimes differ (Razorlynx is Goku in print and a feral healer in combat). Per the owner, the aura follows the source character. Where the power fits naturally, one accent or state reaction nods to it.
- **Ordinary and Tideglass pets have no source character.** Their auras follow their power.
- **Not included:** Common to Legendary ordinary pets (S01 to S20). They keep today's passive.

## 4. Framework

### 4.1 Layer slots

Every aura is described by filling these slots. A slot left empty is deliberate, not forgotten. The first seven are the shop aura's layers ported to a pet rig.

| Slot | Job | Instrument | Notes |
| --- | --- | --- | --- |
| Ground | A print under the pet that states the theme and anchors it to the floor | Flat flipbook emitter (`VelocityPerpendicular`), two overlapping | Follows the ground under a flyer. See 4.4 |
| Under | Dark normal-blend backing so bright layers hold on grass, sand and snow | Smoke flipbook tinted to the deep colour, `ZOffset` behind | Every aura has one. Never skip it |
| Bloom | Soft coloured glow behind the body | One additive glow emitter, transparency 0.7 | |
| Body | The main motif rising from the torso volume | Flipbook emitter, box volume, behind the body | The largest layer. Defines the silhouette |
| Limbs | Smaller copies on moving parts so the aura follows the animation | One emitter per named bone or socket | Tier II and up |
| Front | A few small translucent pieces in front for depth | Same art as Body, 35% transparent or more, low rate | Tier III and up. The face stays clear |
| Shed | Pieces left behind in world space when the pet moves | Unlocked emitter, enabled above walking speed | Tier II and up |
| Accent | The identity element: sparks, flakes, glyphs, bubbles | Small flipbook emitter | Every aura |
| Orbit | One to three things circling the body on tilted paths | Moving attachment pair with a short Trail, or a small MeshPart | Tier II and up |
| Signature | The set piece that makes this pet unmistakable | Noncolliding MeshParts, Beams, large cards | Tier III and up. Section 7 designs each one |
| Back figure | A large shape behind the pet: a spirit, a disc, a gate | Large flipbook card or mesh, up to the tier's height cap | Tier IV and up, where the design calls for it |
| Beat | A timed surge with anticipation, peak and decay | A scripted sequence across the other layers | Tier IV and up. See 4.3 |
| Environment | The ground reacts: cracks, frost, growth, lifted debris | Ground print variants and small meshes | Tier V and up |
| Light | Tints the pet and floor | One PointLight, no shadows | Keep brightness modest. The shop aura's Cosmic tier tinted avatars solid pink at 0.12 per tier |

### 4.2 Tier ladder

Each tier keeps everything below it. The jump between tiers must be visible with names and rarity colours hidden.

| Tier | Adds | Height cap | Beat | Particle budget (desktop, full) |
| --- | --- | --- | --- | ---: |
| I | Ground, Under, Bloom, Body, Accent, Light | 1.15 H | None | 30 /s |
| II | Limbs, Shed, one Orbit element | 1.25 H | None | 45 /s |
| III | Signature set piece, Front | 1.4 H | None | 60 /s |
| IV | Beat, optional Back figure | 1.6 H | Single stage, every 7 to 9 s | 80 /s |
| V | Environment reaction, Signature with moving parts | 1.8 H | Two stages | 100 /s |
| VI | Showpiece: three-stage beat, an entrance on spawn, state reactions (moving, low health, idle for long) | 2.2 H | Three stages, plus a rare variant | 130 /s |

H is the pet's rig height. Budgets are starting values to tune in Play.

### 4.3 The beat

From tier IV the aura is not a steady loop. Every 7 to 10 seconds it performs a short event, 1.5 to 3 seconds long:

1. **Anticipation.** Something gathers or goes quiet (0.3 to 0.6 s).
2. **Peak.** The signature does its move, with the brightest frame of the cycle (0.3 to 1.2 s).
3. **Decay.** A remnant outlives the peak and settles (0.8 to 1.5 s).

Rules:

- Offset beat phases between pets in a pen so they never fire together.
- No sound louder than a soft cue, no camera shake and no full-screen flash.
- A beat never plays during a cast or near an enemy warning.
- With Reduce Flashes on, the peak brightens no more than 30% over the idle level.

### 4.4 Fitting the pet's size

Measure the rig once at bind time, in studs:

- **H** height, **L** length, **W** width (wingspan closed).
- **R** = 0.55 × the larger of L and W. This is the ground print radius and the reference for orbits.

| Quantity | Value |
| --- | --- |
| Ground print radius | R, up to 1.15 R for tier V and VI |
| Body particle size | 0.55 H at tier I, rising to 0.8 H at tier VI |
| Limb particle size | 0.3 H |
| Orbit radius | 1.0 R to 1.3 R |
| Accent size | 0.08 H to 0.18 H |
| Light range | 1.6 R + 0.3 per tier |

Size classes:

- **Small (longest side under 4 studs).** Use the values above. Keep at least 0.12 studs between layers or they merge at follow distance.
- **Medium (4 to 9 studs).** Use the values above.
- **Large and giant (over 9 studs, S27 Deepcall is 20).** Cap any single particle at 9 studs. Make up the coverage with more emitters spaced along the spine bones, not bigger sprites. Slow every cycle by 30% so the mass reads. Keep the aura off the line between camera and avatar.

Body plans:

- **Flyers and hoverers.** Cast a ray down each half second and put the Ground print on the floor below. Fade it to 50% and shrink it to 0.7 R when the pet is more than 0.6 H up. The Body layer for a flyer hangs or streams from the wings instead of rising from a torso box.
- **Swimmers** (rays, whale, eel, beluga, narwhal, sailfish). Treat the floor as the water surface: prints are ripples, tide lines and shadows.
- **Low sprawlers** (toad, newt, salamander, tortoise). Widen the Body box to the full footprint and lower the height cap by 15%, so the aura reads as a dome.

Rebuilt pets are a single skinned mesh on bones, so the shop aura's "emitter per body part" approach needs a bone or socket to parent to. **Check in Studio that a ParticleEmitter parented to a rig Bone emits and follows it** before building on that. If it does not, add named Attachments driven from the bones each frame. This is unverified.

### 4.5 Shared parts and the uniqueness rule

Shared, baked once, tinted per pet:

- **Body families:** flame (stepped, spiky), plume (soft feather flame), ember, mist, frost, bolt, strand, smoke, dust and flake, petal, glass, glitch block, water, star mote.
- **Ground families:** crater, sigil, ripple, frost, scorch, shadow pool, orbit track, grid, growth, tide.
- **Common elements** from the shop bake: glow, sparkle, smoke, wisp, bolt, shard, bubble, comet strip.

Unique to each pet, never shared:

- Its **Signature** set piece.
- Its **Beat**.
- At least one custom baked element (a body variant, a ground print or an accent shape).

Uniqueness rules:

- No two pets share the same body family, ground family and signature kind together.
- No two pets in one pack share a body family. Sunfoil Guild is all gold, so its five differ by material: foil sheet, blade line, lightning, masonry and frozen flake.
- **Lineup test.** Put any five auras in a row with pets hidden and tinted grey. A reviewer must tell them apart by shape and motion alone.

### 4.6 Readability, combat and crowds

- The pet's face, eyes and silhouette stay readable at follow distance. Front layer at 35% transparency or more. Nothing opaque crosses the head.
- During a cast wind-up, and within 7 studs of any `EchowingCombatWarning` part, drop the aura to about 20% strength and suspend the Beat and Back figure. This matches the existing passive's behaviour. Restore through recovery.
- Signature meshes are `CanCollide`, `CanQuery` and `CanTouch` off, cast no shadow, and are destroyed with the pet.
- **Reduced Effects and low quality:** cut particle rates to 40%, never layers. Keep Ground, Body, Signature and a held version of the Beat. Drop Front, Shed and extra orbiters.
- **Other players' pets:** follow "Others' Trails & Auras". Half rate beyond 44 studs, off beyond 92 studs (the existing passive's cutoff).
- **Pens:** only the three residents nearest the camera run full. The rest hold Ground, Under, Body and Signature with no Beat.
- **Client cap:** about 350 particles per second across all pet auras on desktop, 100 on mobile. Roblox caps a client at 400 and 100.
- Clear everything on unequip, despawn, teleport and role transfer.
- Any billboard used keeps a stud-sized root and a finite `MaxDistance`, per the world UI rule.

### 4.7 Authoring

Unreal Niagara is mandatory for every baked element, as for any standalone effect. Follow the shop aura pipeline: multi-emitter Niagara systems, 64-frame 8×8 sheets at 1024², contact sheets over grass, sand and dark, then pack and upload.

Proposed names (the implementer may adjust to fit the tools):

- Niagara: `/Game/PetAuras/Shared/NS_<family>` and `/Game/PetAuras/<ID>/NS_<ID>_<Slot>`
- Art: `world/art/PetAuras/`
- Data: `src/shared/Pets/PetAuraCatalog.luau`, one entry per pet
- Runtime: `src/client/controllers/PetAura.luau`, bound where `PetPassives.bind` is called today

A catalog entry should carry: tier, palette (light, deep, accent), anchor names for each slot, body and ground family or custom sheet, accent element, orbit list, signature builder name, beat sequence name and period, and any state hooks. The pet-specific code lives in one signature builder and one beat function per pet. Everything else is data.

## 5. Build order

1. **Canary: F01 Razorlynx.** It exercises every slot, the three-stage beat and state reactions. Finish it end to end before anything else, and compare it beside an avatar wearing the Cosmic shop aura.
2. **Three Tempests** (L01, L02, L03). Same tier, same camera, three plainly different auras. This proves the uniqueness rule.
3. **One pet per tier:** L04 (I), S22 (II), S35 (III), S29 (IV), S55 (V). This proves the ladder reads.
4. The rest, one pack at a time, so pack-mates are compared together.
5. P and E pets when their bodies exist.

## 6. Acceptance

For each pet, in native Play, at follow distance beside a human-sized avatar:

- Idle for two full beat cycles, a straight run, a right-angle turn, a stop, a cast, a teleport and a pen transfer.
- Repeat with Reduced Effects.
- Over grass, sand, snow and a dark floor.
- With the pet's shop print or source reference beside the capture. A viewer who knows the source should name it from the aura.

For the set:

- The lineup test in 4.5, per pack and per tier.
- A ladder shot: one pet from each tier at the same camera, ranked correctly with labels hidden.
- A full pen of ten and a crowded guardian fight, with frame rate recorded on desktop and a low-end mobile profile.

Record what was not checked as open. Final art approval is the owner's.

## 7. Pet designs

Each entry gives the tell (the one thing a viewer should notice first), a palette, then the slots. Colours are starting hex values to tune against the shop print. Sizes use H and R from 4.4. "Power nod" is the optional link to the combat kit.

### 7.1 Featured: F01 Razorlynx

**F01 Razorlynx** · Eurasian lynx · source: Goku · tier VI showpiece

- **Tell:** a tall, spiky golden flame hugging the body, redrawn in steps like hand-drawn animation, with pebbles floating up off cracked ground.
- **Palette:** gold `#FFD23A`, core `#FFF8D0`, base orange `#FFAA1E`, arcs `#9FE8FF`, wrist cobalt `#2B5BFF`, orb cyan `#6FD3FF`.
- **Ground:** hairline cracks radiating to 1.1 R with warm light in them. A dust skirt blows outward along the floor in gusts.
- **Environment:** 6 to 10 small rock meshes lift slowly from the cracks, rise to between 0.2 H and 0.9 H, then fade and restart. This and the flame shape are the two things that say Dragon Ball.
- **Body:** stepped flame. Bake three or four distinct spiky silhouettes and play them at 10 to 12 frames per second, not as smooth noise. Wide at the base, tips flicking straight up, reaching 1.7 H behind the body. A near-white inner lick sits close to the fur.
- **Limbs:** small licks on all four legs and the tail. The cheek tufts and ear tufts each carry a short upward lick, standing in for the raised hair.
- **Front:** three or four thin tongues low on the chest, 40% transparent.
- **Signature 1, lightning:** thin jagged blue-white arcs crawl over the body for 2 or 3 frames, every 0.8 to 1.6 s.
- **Signature 2, orb:** when it sits idle, a cyan sphere with a white core hangs between the forepaws, with fine streamers pulled into it. This matches the shop print.
- **Light:** warm gold, flickering slightly with the flame steps.
- **Beat, every 8 s (power-up):**
  1. Pull in for 0.4 s. Flames shrink to 0.8 H, pebbles drop, the dust skirt reverses toward the feet.
  2. Burst. A white flash at the core, flames jump to 2.2 H, a dust ring races outward, the pebbles leap, lightning triples for 1.2 s.
  3. Settle over 1.5 s back to the idle height.
- **Rare variant, every fourth beat:** for 3 s the flame turns silver-white `#E8EEF5` with a thin blue-violet edge `#7A8CFF`, stops stepping and wavers slowly with a heat-haze shimmer. The calm look is the opposite of the gold flame.
- **Moving:** flames lean back 25 degrees and shed tongues into the wake. Paws leave short gold scuffs.
- **Power nod:** below half health the claws glow gold and the lightning stays on.
- **Entrance:** on spawn, a crouch, a flash and the first burst.
- **Custom bakes:** stepped flame body, crack ground, arc accent.

### 7.2 Three Tempests

All tier VI. These three must look nothing alike: one is ornate gold stillness, one is ragged red violence, one is clean and nearly empty.

**L01 Stormray** · spotted eagle ray · source: Gilgamesh

- **Tell:** an arc of golden ripples hanging in the air behind it like disturbed water, with blade tips nosing out.
- **Palette:** gold `#E8C050`, white-gold `#FFF1A8`, crimson `#C0102A`, black accents.
- **Ground:** a gold water-ripple print on the floor below the hovering ray. A ripple leaves the centre each time a gate opens.
- **Body:** deliberately calm. Fine gold dust falls slowly around it. No flames.
- **Signature, gates:** 5 to 7 flat disc meshes at 1.2 H to 1.8 H in an arc behind the dorsal spines. Each plays a ripple flipbook (bright mirror centre, rippling rim). One at a time, a gate opens, a gilt blade shaped like the ray's own dorsal spine noses out a third of a stud, glints, and withdraws.
- **Accent:** a slow red-and-black helix turns around the whip tail tip, like a drill. This is the print's red spiral point.
- **Orbit:** one gold chain arc sags between two gates and swings.
- **Beat, every 9 s:**
  1. Every gate dims and the dust hangs still.
  2. All gates open together, every blade extends fully and points forward, the red helix runs the length of the tail, gold flash.
  3. Gates close one by one from the outside in.
- **Moving:** the gates follow in formation with a slight lag. The whip tail draws a red-gold spiral.
- **Power nod:** static. A thin gold arc jumps between the three dorsal spines in order.
- **Custom bakes:** gate ripple, falling gilt dust, drill helix.

**L02 Rapierfin** · sailfish · source: Sukuna

- **Tell:** thin white slash lines keep appearing in the air around it, over a red-black ground with bone ribs.
- **Palette:** blood red `#C01020`, black `#101010`, bone `#F0E8D8`, fire `#FF5A10` and `#FFD060`.
- **Ground:** a black-red shadow pool. Pale rib arcs rise a little way out of it, like the frame of a shrine. Each slash scars the pool with a thin white line that fades.
- **Under and Body:** ragged dark red smoke with a rough red rim, kept low at 1.2 H. It should look torn, not flowing.
- **Signature, slashes:** single-frame white-edged lines at random angles within 1.4 R, three to five a second. Each leaves a dark red afterline for a quarter second. Use Beams flashed for 2 or 3 frames.
- **Accent:** the black cheek and sail markings pulse. A second pair of eye slits glows under the real eyes.
- **Back figure:** during the beat only, a tall gate silhouette with a horned roof and rib arch fades up behind the sail.
- **Beat, every 8 s:**
  1. Slashes stop. Silence for 0.4 s.
  2. The bill ignites along its length as an arrow of orange fire. Slashes return at triple rate in a crossed grid. The gate silhouette stands behind for 2 s.
  3. Everything cuts off at once. The fire goes out last.
- **Moving:** the forked tail shears a scarlet ribbon into black-edged strips.
- **Power nod:** duelist. The last three slashes of the beat land as a fencing flourish, three clean strokes in sequence from the bill tip.
- **Custom bakes:** slash line, rib ground, ragged smoke.

**L03 Stillwind** · northern harrier · source: Gojo

- **Tell:** a blue orb and a red orb circling opposite wings, and drifting dust that slows and stops before it can touch the bird.
- **Palette:** blue `#2A7BFF` with cyan core `#99FFFF`, red `#E8202A`, violet `#B040FF`, void navy `#050818`.
- **Ground and Environment:** no print. Instead, dust motes and leaf specks drift in from 1.8 R, slow down more and more, and hang at an invisible shell 1.1 R out. Thin white-blue refraction lines flicker where they stall. This is the whole aura's foundation: emptiness with a boundary.
- **Body:** almost nothing. A fine white-blue sparkle near the feathers. This is the cleanest aura in the game on purpose.
- **Accent:** the eyes glow electric blue with tiny sparkles behind the black eye band.
- **Signature, orbs:** at the left wrist, a deep blue sphere that pulls: spiral streamers and tiny debris fall inward. At the right wrist, a red sphere that pushes: radial streaks and short black-edged red arcs fly outward.
- **Beat, every 9 s:**
  1. Both orbs leave the wrists and circle each other in front of the chest. Every other layer goes silent.
  2. They merge into a violet sphere half of H across, white at the core with a dark rim. It hangs for 1.2 s and gives off one slow violet ring.
  3. It splits back into blue and red, and the stalled dust resumes.
- **Rare variant, every third beat:** a dome of dark starfield with streaming white bars opens to 1.6 R for 1.5 s at 40% opacity. Full for the owner, faint for others.
- **Moving:** the wingtips draw blue and magenta filaments. The orbs trail slightly.
- **Power nod:** stilled air. The silence in step 1 is the power.
- **Custom bakes:** attract orb, repel orb, merged sphere, stall-line accent.

### 7.3 Bell Tower Court

Source: the Dominus hoods. Shared trait: two round ornament discs flank the head, as on the prints. Each pet carries its hood's colour and motif.

**L04 Ashbell** · American toad · source: Dominus Infernus · tier I

- **Tell:** a coal-black toad on cracked lava, with an ember ring swelling around each cheek.
- **Palette:** charcoal `#2A1010`, ember `#FF6A1A`, red `#B01818`, foam `#E8E2D8`.
- **Ground:** a cracked lava plate. Light creeps through the cracks from one side to the other and cools to charcoal behind it.
- **Body:** embers and heat shimmer rising from the back in a low dome.
- **Accent:** ash flakes that swell into pale foam bubbles as they rise, then pop. This is its power, ash into foam.
- **Cheeks:** a broken ember ring around each pouch, swelling with the breath.
- **Light:** low orange from below.
- **Custom bakes:** lava ground, ash-to-foam accent.

**L05 Duskfang** · flying fox · source: Dominus Vespertilio · tier II

- **Tell:** violet vapour hanging down from the wings, and three small bats circling.
- **Palette:** plum `#2A1040`, violet `#8B4FE0`, lime `#A8FF3A`, life orange `#FF8A2A`.
- **Ground:** a plum shadow disc with echo ripples spreading from the centre in time with the throat bell.
- **Body:** dusk mist that falls from the wing membranes instead of rising. A hanging bat's aura drapes.
- **Limbs:** violet drips from each wing finger.
- **Orbit:** three tiny bat silhouettes at different radii, each with a short trail.
- **Accent:** orange motes appear at 1.5 R and drift inward to the chest. This is the vampiric drain.
- **Shed:** a few bats peel off and scatter when it moves.
- **Custom bakes:** falling mist body, bat orbiters.

**L06 Belltusk** · wild boar · source: Dominus Aureus · tier III

- **Tell:** a slow storm of gold leaf, with a ring of gold spikes hovering over the shoulders.
- **Palette:** gold `#F0C020`, amber `#E08A1A`, black `#15120C`.
- **Ground:** a hammered gold disc. Dent ripples cross it when the hooves shift.
- **Body:** tumbling gold leaf flakes that flash as they turn. Bake the flake rotating with one glint frame.
- **Front:** a few flakes passing in front.
- **Signature:** five gold spike shards hover in a ring over the shoulders, turning slowly, like the points of the hood.
- **Accent:** every 3 s the brass shoulder plate shows a bright dent ring, as if struck. This is the stored collision energy.
- **Limbs:** gold leaf hangs in the curve of each tusk.
- **Custom bakes:** gold leaf flake, hammered ground.

**L07 Reapjack** · brown hare · source: Dominus Messor · tier IV

- **Tell:** a thin crimson crescent moon behind the long ears, and a ring of grain that a pale blade keeps cutting.
- **Palette:** forest green `#1E4A2A`, crimson `#C8102E`, wheat `#D8C070`, black.
- **Ground:** a ring of wheat stalks a quarter of H tall around the feet. A bend travels around the ring like wind.
- **Under and Body:** dark green-black hood smoke, low.
- **Back figure:** a crimson crescent 0.8 H across behind the ears, slowly waxing and waning.
- **Signature:** a pale crescent blade mesh sweeps a horizontal circle at waist height every 4 s. Where it passes, the stalk tops fly off as chaff, then regrow.
- **Accent:** two red pinlights for eyes inside the hood.
- **Beat, every 8 s:**
  1. The moon waxes to full and the grain stands straight.
  2. The eyes flare, the blade makes two fast full circles, and all the grain falls gold.
  3. New shoots come up green and ripen to gold over 3 s.
- **Custom bakes:** grain ring, chaff accent.

**L08 Dawnpyre** · red junglefowl · source: Dominus Empyreus · tier VI

- **Tell:** a sunrise fan of rays behind the crest, a halo above it, and flame feathers streaming from the wings.
- **Palette:** ivory `#FFF6E0`, sky `#8FD8FF`, gold `#FFD86A`, phoenix orange `#FF8A3A`.
- **Ground:** a cloud-top print: ivory curls drifting, with a gold sunrise arc across the rear half.
- **Body:** plume flame. Long, soft, feather-shaped tongues that move smoothly, ivory at the base through gold to pale blue tips. It must not resemble the lynx's spiky stepped flame.
- **Limbs:** flame feathers trail from the wing bones and the tail plumes.
- **Signature:** a thin gold halo ring above the crest, turning slowly. Seven rays fan out behind from the mantle clasps.
- **Accent:** ash feathers fall and reignite before they reach the ground.
- **Beat, every 10 s (rebirth):**
  1. The flames gutter to grey ash for 1 s and the body dims.
  2. Sunrise. The ray fan sweeps open to a half circle, the halo flares, the flame wings spread to 1.8 times the span, and one ring leaves the chest.
  3. Embers drift down as the flames return to idle.
- **State:** the flames run hotter (toward white-blue) the lower its health.
- **Entrance:** it rises out of a small ash pile.
- **Custom bakes:** plume flame, cloud ground, ash feather.

### 7.4 Polar Soundings

Source: the Korblox set. Shared palette: midnight steel `#101018`, ice cyan `#3FE0D0`, bone white `#E0DCCB`.

**L09 Bigtop** · harbor seal · source: Frost Knight · tier I

- **Tell:** a frost rosette growing and shrinking under a low seal, with cold breath.
- **Ground:** a frost rosette. Crystals grow outward to R, then retreat.
- **Body:** low rime mist hugging the belly. The seal lies low, so the aura is a shallow dome.
- **Accent:** small snowflakes, one in eight shaped as a little star. This is the nod to its gag props.
- **Chest:** a sheet of pale rime slides diagonally across the breast armour every few seconds.
- **Breath:** a cold puff from the nose on each exhale.
- **Custom bakes:** rosette ground, star flake.

**L10 Steelcoat** · alpine marmot · source: Korblox Mage · tier II

- **Tell:** a glacial orb over one raised paw with snow grains knitting a cage around it.
- **Ground:** a six-armed snowflake sigil, turning slowly.
- **Body:** thin cold mist.
- **Orbit:** an orb 0.18 H across hovers over the forepaw. Six snow grains circle it and briefly lock into a hollow hexagonal shell.
- **Limbs:** frost on the paws.
- **Accent, power nod:** every 4 s a chrome highlight sweeps across the whole body from head to tail, with tiny metallic glints. This is the steel skin.
- **Custom bakes:** hex shell, chrome sweep.

**L11 Icewire** · puffbird · source: Korblox General · tier III

- **Tell:** thin cyan rings broadcasting upward from the crown, over a sweeping radar print.
- **Ground:** a dark print with a cyan radar wedge rotating around it.
- **Body:** fine static. Micro arcs run along the shoulder armour.
- **Signature:** thin torus rings leave each crown loop, rise and widen, three at a time. Where the two ring sets cross, a moiré flicker appears.
- **Accent:** a cyan spark jumps the gap between the crown loops.
- **Front:** sparse static specks.
- **Custom bakes:** radar ground, broadcast ring.

**L12 Melonmind** · beluga · source: Wyrmcaller · tier IV

- **Tell:** a translucent wyrm made of cold breath coiling around the whale.
- **Ground:** pale sonar rings on the floor beneath.
- **Body:** cold breath mist.
- **Accent, power nod:** the melon pulses with a soft glow, and faint thought rings leave the forehead.
- **Signature:** a serpentine ribbon follows a helix around the body, once every 6 s. It has a head card with two eye glints, and glassy scale cards along its length.
- **Beat, every 8 s:**
  1. The wyrm tightens its coil.
  2. It rears above the head, opens its jaws and breathes a frost fan forward. The melon flashes and three faint rings fan out.
  3. It breaks into snow and re-forms from the blowhole.
- **Custom bakes:** wyrm head, scale card, breath ribbon strip.

**L13 Silverglass** · snowy owl · source: Deathspeaker · tier V

- **Tell:** floating mirror panes circling the owl, each showing a feather or a pair of eyes.
- **Ground:** a black-ice mirror disc with a cyan rim. Frost creeps in from the edge.
- **Environment:** small ice spikes ring the disc. Frost spreads to 1.6 R on the beat and recedes.
- **Body:** cyan rim light and slow snowfall in a column one R wide.
- **Signature 1:** six thin mirror panes orbit at 1.3 R in two tiers turning opposite ways. Each periodically turns edge-on and vanishes for a moment.
- **Signature 2:** three hooked ice claws hang around each shoulder.
- **Back figure:** a pair of cold cyan eyes appears in one pane, a beat behind the owl's own.
- **Beat, every 8 s:**
  1. The panes align into one ring facing outward.
  2. They flash. A ghost owl appears in a single pane for 1 s.
  3. The panes shatter into snow and re-form.
- **Custom bakes:** pane with feather reflection, ice claw, mirror ground.

### 7.5 Sunfoil Guild

All gold, so each differs by material and motion.

**L14 Foilroll** · armadillo · source: Gold Puncher · tier I

- **Tell:** strips of gold foil peeling off the shell bands and curling.
- **Ground:** a crinkled foil disc with one crease highlight travelling across.
- **Body:** foil strips lift from the shell seams, curl upward, then flatten and vanish.
- **Accent:** a small gold impact ring pops at the shoulder every 3 s.
- **Custom bakes:** foil strip, crinkle ground.

**L15 Sunstreak** · caracal · source: Gold Samurai · tier I

- **Tell:** fine vertical gold hairlines rising, and two curved blade arcs that draw and hold.
- **Ground:** a gold brush circle that redraws itself as one stroke every 5 s.
- **Body:** thin vertical lines of light. No flames. It should feel like a drawn sword.
- **Accent:** two crescent arcs draw beside the forelegs, hold, and fade. Gold leaves drift sideways.
- **Ears:** a hairline of gold slides down each ear tassel.
- **Custom bakes:** brush circle, hairline body.

**L16 Foilwing** · green darner dragonfly · source: Gold Sparky · tier II

- **Tell:** forked amber lightning hopping between the four wing roots.
- **Ground:** a forked scorch star on the floor below, flashing with each fork.
- **Body:** amber forks stepping around the wing hinges in order.
- **Limbs, power nod:** an iridescent thin-film sheet shimmers between the front and rear wing pairs in gold, magenta and teal.
- **Orbit:** one spark bead runs a figure-eight around the hinges.
- **Custom bakes:** fork, thin-film sheet.

**L17 Sunbastion** · white rhinoceros · source: Gold Titan · tier III

- **Tell:** blocks of honey-gold masonry assembling into a battlement around the shoulders.
- **Ground:** six to eight paving slab meshes, lifted and tilted in a ring, with honey light in the gaps.
- **Body:** heavy dust falling slowly. The weight should be felt.
- **Signature:** three to five blocks of light orbit the collar, settle into a crenellated wall segment, hold, and come apart.
- **Accent:** a glow at the horn base, the hinge.
- **Shed:** each step while moving drops a slab that tips over and dissolves.
- **Custom bakes:** parapet block, slab ground.

**L18 Goldchirr** · swamp cicada · source: Gold Chrono · tier IV

- **Tell:** a translucent clock dial behind the wing, and gold flakes that stop dead in the air.
- **Ground:** a clock face with tick marks. A shadow hand sweeps around.
- **Body:** gilt flakes rise, freeze completely for 0.8 s, then continue.
- **Signature:** a dial ring 1.1 H across with two hands behind the wing hinge.
- **Accent, power nod:** a patch of the ground print turns solid gold, spreads, then flakes away. This is the golden touch.
- **Beat, every 7 s:**
  1. A single tick. The hands twitch.
  2. Everything stops for 0.9 s. Every particle holds in place and the dial hand snaps back.
  3. Time resumes at double speed for half a second, then normal.
- **Note:** `ParticleEmitter.TimeScale` set to 0 holds particles. Confirm in Studio.
- **Custom bakes:** dial, clock ground.

### 7.6 Crown Vault

Source: the Federation crowns. Shared palette: royal blue `#1F3FA8`, gold `#E8C050`, jewel accents. Each wears a different crown profile.

**S33 Cairnshell** · giant tortoise · source: Viscount · tier IV

- **Tell:** stone tiers floating above the shell in a balanced stack.
- **Ground:** a blue shadow with a ring of pebbles hovering a finger's width up.
- **Body:** faint vertical blue shimmer lines.
- **Signature:** four stone slab meshes hover above the shell as a cairn. When one tilts, the opposite one rises to balance. Three thin sapphire and gilt rims circle the stack.
- **Beat, every 9 s:**
  1. The stack wobbles.
  2. It comes apart, and the slabs hang frozen in a ring around the tortoise.
  3. They restack in a new order with a blue pulse.
- **Custom bakes:** shimmer body, rim strip.

**S52 Orbithorn** · narwhal · source: Earl · tier IV

- **Tell:** brass rings crossing around the tusk like an armillary sphere.
- **Ground:** an astrolabe engraving, rotating slowly.
- **Body:** pearl mist with tiny stars.
- **Signature:** three brass ring meshes around the tusk on different planes. A blue jewel bead runs along one.
- **Beat, every 8 s:**
  1. The rings slow.
  2. They line up into one plane. A beam of pearl light runs up the tusk and stars burst from the tip.
  3. The rings spin off to new tilts.
- **Custom bakes:** astrolabe ground, pearl beam.

**S55 Lodestar** · western gorilla · source: Archduke · tier V

- **Tell:** iron filings standing in curved lines between the fists and the chest star, with two heavy lumps of metal floating over the fists.
- **Ground:** a field-line pattern in iron filings. It re-orients as the gorilla turns.
- **Environment:** on the beat, the filings rise into spikes like ferrofluid. Small metal scraps lift off the ground.
- **Body:** filings bristle along the forearms.
- **Signature:** two dark iron polyhedra, each 0.35 H, hover over the fists and bob. Curved Beams link them to the chest star.
- **Accent:** the crown floats a little above the head and tilts.
- **Beat, every 8 s:**
  1. The masses rise overhead and strain toward each other.
  2. They slam together with a blue-white flash. The ground filings spike.
  3. They repel apart and drift back to the fists.
- **Custom bakes:** field-line ground, filing bristle.

**S57 Sunwheel** · cheetah · source: Duke · tier VI

- **Tell:** a great spoked wheel of light turning behind the shoulders, with streaks rushing past even while it stands still.
- **Palette:** warm gold `#FFC83A`, cream `#FFF3C8`, umber `#5A3A1A`.
- **Ground:** a sundial print whose shadow moves. Each idle paw tap rings a light ripple.
- **Body:** thin vertical shafts of daylight and heat shimmer. No flames.
- **Accent:** short horizontal streaks pass backward at shoulder height. It always looks as if it is running.
- **Signature:** a gilt wheel mesh 1.5 H across with eight spokes, turning behind it. The spokes light in sequence. The two shoulder discs spin.
- **Beat, every 9 s:**
  1. The wheel spins up until the spokes blur.
  2. It becomes a solid sun disc. Long shadows of the cheetah fan across the ground print and rotate.
  3. The wheel slows and the spokes reappear.
- **Moving:** the wheel leans back and leaves half-turn arcs behind. At a full sprint, two afterimage outlines trail it.
- **State:** the wheel turns faster the faster the pet moves.
- **Entrance:** the wheel rolls in from behind and stands up.
- **Custom bakes:** sundial ground, daylight shaft, speed streak.

**S51 Crownfang** · Indian cobra · source: Lord of the Federation · tier VI

- **Tell:** a hypnotic spiral turning inside each side of the hood, with jade smoke crawling along the floor in spiral arms.
- **Palette:** jade `#2FD08A`, gold `#E8C050`, near black `#0C1410`, royal blue `#1F3FA8`.
- **Ground:** a coiled serpent sigil. Low jade smoke winds outward in spiral arms.
- **Body:** gold arcs light the hood ribs alternately from the fang electrodes.
- **Signature:** a spiral disc turns inside each half of the hood. A crown floats upright above the head.
- **Back figure:** a tall arched throne back in blue light.
- **Orbit:** two jade beads circle opposite ways.
- **Beat, every 9 s:**
  1. The hood flares wide and every layer begins swaying in the same slow rhythm.
  2. The spirals speed up and leave the hood as three expanding spiral rings. The eyes flash.
  3. Small spiral motes drift away and the sway dies down.
- **Moving:** the smoke arms stretch into a winding track behind the tail.
- **State:** the hood spirals slow almost to a stop when it has stood idle for long, then snap fast when anything comes near.
- **Entrance:** it rises from the coiled sigil.
- **Custom bakes:** hood spiral, serpent ground, throne card.

### 7.7 Canopy Signal

Source: the Overseer set. Shared palette: near black `#10141A` and acid green `#40FF70`. Each carries an eye emblem somewhere different.

**S39 Jadestance** · grey heron · source: Overseer Guardia · tier III

- **Tell:** a jade aura that fills from the feet upward while the heron holds still.
- **Ground:** two reed-leaf swirls chasing each other in jade and black.
- **Body:** a smooth, calm jade column. It starts at ankle height and climbs to full over 4 s of standing still. This is its power shown directly: chi builds while it holds a stance.
- **Signature:** six translucent reed blades stand in a fan behind. An acid-green eye opens in the helm crest once the aura is full.
- **Front:** a few slow jade wisps.
- **Moving:** the column drops back to ankle height.
- **Custom bakes:** swirl ground, column body.

**S40 Shifttail** · mongoose · source: Major Overseer · tier III

- **Tell:** a green ghost of a different animal flickering behind it each time.
- **Ground:** a ring of prints that change species as they appear around the circle: paw, hoof, talon, pad.
- **Body:** thin green wind lines curling around the shoulder crest.
- **Signature:** a translucent green beast silhouette, 1.3 H tall, fades in behind every 3 s. Bake four: a wolf shape, a hawk, a bear and a serpent. Every one keeps the mongoose's tail vane.
- **Accent:** the eye emblem sits on the shoulder crest and blinks at each change.
- **Custom bakes:** four beast silhouettes, print ring.

**S34 Bowhorn** · gemsbok · source: Hooded Overseer · tier IV

- **Tell:** a string of light between the horn tips, and arrowheads of light circling behind the shoulders.
- **Ground:** a target print of rings and crosshair.
- **Under and Body:** dark hood smoke with a green rim.
- **Signature:** a Beam strung between the horn tips, humming. Five different arrowheads of light (broad, split, hooked, bulb, spiral) circle behind the shoulders like a turning quiver.
- **Beat, every 8 s:**
  1. The string draws back and one arrowhead nocks.
  2. It looses straight up and bursts at 2 H into an eye-shaped flare.
  3. Green dashes rain down inside the print.
- **Custom bakes:** arrowhead set, target ground, flare.

**S38 Chimecrest** · red-crowned crane · source: Overseer's Eye · tier IV

- **Tell:** brush strokes writing themselves in the air around a suspended jade eye.
- **Ground:** an ink wash pool. A ripple leaves the centre with each chime.
- **Body:** ink flecks.
- **Signature 1:** a jade eye orb hangs in the curve of the neck. Eyelid rings open and close around it.
- **Signature 2:** each of the three throat pendants writes a jade stroke of a different width. The strokes hold for 1.5 s and break into flecks.
- **Beat, every 8 s:**
  1. The three pendants swing together.
  2. Three strokes land in sequence and form one abstract seal behind the crane. It flashes brass.
  3. The seal runs like wet ink and drips away.
- **Custom bakes:** three stroke widths, ink ground.

**S50 Sevenbell** · wapiti · source: Overseer Overlord · tier V

- **Tell:** a small thundercloud caught in the antlers, with lightning forking down to seven bell lights.
- **Ground:** a scorched storm ring with bell-mouth marks lit green. Static crawls across it.
- **Environment:** on the beat the print holds an afterglow and small debris jumps.
- **Body:** dark cloud wisps with green underlight around the antlers.
- **Signature:** seven bell lights, four on one antler and three on the other, with one large eye above them. Lightning forks from the cloud to an antler tip every 2 to 3 s.
- **Beat, every 8 s:**
  1. The seven bells light in order. Each sends out a ring.
  2. A bolt strikes down from above into the antlers for three bright frames. A bronze hammer shape flickers inside the bolt.
  3. The ground print glows and fades. Sparks skitter outward.
- **Custom bakes:** storm ground, bell ring, bolt column.

### 7.8 Weatherfront

Source: JoJo Stands. Shared trait, and the pack's whole point: each pet has a larger spirit standing behind it, drawn as a flat colour with a wavering bright outline. Floating around them are heavy brush glyphs. Design original glyph shapes for these rather than copying real characters.

**S26 Zephyroo** · jerboa · source: Hierophant Green · tier II

- **Tell:** an emerald spirit woven from threads behind it, and a net of threads on the ground.
- **Ground:** emerald threads radiating like a tripwire net. A plucked vibration runs along one at a time.
- **Body:** thin threads rising and weaving together.
- **Back figure (small for tier II):** a long-eared spirit made of thread lattice, 1.25 H, folding in and out.
- **Orbit:** three emerald gems circle. Now and then they spray a short splash of smaller gems.
- **Accent:** two small glyphs.
- **Custom bakes:** thread net, lattice spirit, gem.

**S36 Sirocco** · roadrunner · source: Killer Queen · tier III

- **Tell:** a rose spirit with an hourglass waist, and a blinking marker on the ground that pops.
- **Ground:** rose sand dune ripples.
- **Body:** rose sand grains rising.
- **Back figure:** an upright spirit echoing the bird's crest, narrow at the waist like an hourglass.
- **Signature:** a small bright dot sits on the ground print. It blinks faster and faster, pops as a pink shock with an orange core, then appears somewhere else. Two translucent pink bubbles drift nearby and pop on their own timers.
- **Accent:** two or three glyphs.
- **Custom bakes:** hourglass spirit, pop burst, dune ground.

**S30 Macewing** · peregrine falcon · source: Gold Experience · tier IV

- **Tell:** vines and small flowers growing out of the ground under gold spirit wings.
- **Ground:** vines and blooms spread outward in gold-green, wilt and regrow.
- **Body:** gold feather licks.
- **Back figure:** a gold-winged spirit opening behind the elbows.
- **Accent:** round spotted beetle motes crawl in an orbit, then lift off as butterflies.
- **Beat, every 8 s:**
  1. The mace head glows and the growth pauses.
  2. A gold ring hits the ground. The whole print blooms at once and a sapling shoots up to one H.
  3. The sapling comes apart into drifting feathers.
- **Custom bakes:** vine ground, beetle and butterfly, winged spirit.

**S31 Blueflash** · firefly · source: Star Platinum · tier V

- **Tell:** a huge violet spirit looming behind a small blue light, and a moment when everything stops.
- **Ground:** a violet shadow print with a clock-like ring.
- **Environment:** blue star flashes are placed around at 1.3 R. Each starts dim and matures on its own delay. This is its power.
- **Body:** the blue lantern glow, with a violet outline around the firefly.
- **Back figure:** an outsized violet beetle spirit, 1.6 H, with star points on its shoulders.
- **Signature:** every few seconds the spirit throws a flurry: twelve afterimage streaks fan forward for 0.6 s.
- **Accent:** three or four heavy glyphs.
- **Beat, every 8 s:**
  1. The lantern dims and a grey ring starts to spread.
  2. Stop. Every particle freezes. The ring reaches 1.8 R and drains the colour inside it for 1 s.
  3. Everything resumes and all the placed flashes pop at once.
- **Custom bakes:** beetle spirit, flurry streak, drain ring.

**S54 Typhoon** · wandering albatross · source: Gold Experience Requiem · tier VI

- **Tell:** a gilded spirit wingspan mirrored behind it inside two broken halo arcs, and a burst of feathers that plays backward.
- **Palette:** rose gold `#E8A878`, gold `#C09020`, storm blue `#22365A`, black marks.
- **Ground:** on the floor below, two wind rings turning opposite ways at different heights. This is its power: lift from two wind layers.
- **Body:** a smooth rose-gold contour around the bird.
- **Back figure:** a gilded spirit albatross at twice the span.
- **Signature:** two broken halo arcs at different heights, rotating opposite ways.
- **Accent:** arrowhead-shaped motes.
- **Beat, every 10 s (return to zero):**
  1. The arcs slow and close toward each other.
  2. Feathers burst outward from the bird. They stop, then the whole burst runs in reverse back into the body. Bake a reversed flipbook for this. For one moment the arcs join into a full ring and flash.
  3. The ring breaks back into two arcs.
- **Moving:** the wingtip curls draw two rose-gold corkscrews.
- **State:** in a banking turn, the lower wind ring tightens and the upper one opens.
- **Entrance:** the feather burst in reverse: feathers fly in and assemble the spirit.
- **Custom bakes:** spirit, halo arc, forward and reversed feather burst.

### 7.9 Night Sky

Source: planets. Each carries a body in space, told apart by surface, ring, storm or corona.

**S42 Meridart** · barn swallow · source: Mars · tier III

- **Tell:** a rust-red planet with two tiny moons between the tail roots.
- **Ground:** a red dust-devil swirl on the floor below.
- **Body:** red dust streamers.
- **Signature:** a sphere mesh 0.3 H across with a scrolling surface, and a brass meridian ring around it. Two tiny moons orbit.
- **Accent, power nod:** every 4 s a moon skips part of its orbit. It blinks from one point to another with a small crease flash. This is the folded distance.
- **Custom bakes:** planet surface, dust swirl.

**S45 Starlace** · European eel · source: Saturn · tier IV

- **Tell:** a broad tilted ring of golden grains around the eel's middle, with a dark gap in it.
- **Ground:** the ring's elliptical shadow.
- **Body:** small violet sparks. The five dorsal nodes light in sequence.
- **Signature:** three concentric particle bands with one dark gap, tilted about 26 degrees and slowly wobbling. When the fifth node lights, a pulse runs once around the ring.
- **Beat, every 8 s:**
  1. The ring tips up to vertical.
  2. It spins fast like a dynamo. Arcs jump from the ring to each dorsal node.
  3. It tilts back and slows.
- **Custom bakes:** ring band strip, node arc.

**S43 Eclipsa** · ocelot · source: Jupiter · tier IV

- **Tell:** cloud bands sliding sideways around the body in alternating directions, with a red storm eye.
- **Ground:** a cream and copper banded swirl with a red oval storm turning in it.
- **Body:** horizontal cloud bands circling the torso, each band moving opposite to its neighbour. Almost every other aura rises, so the sideways motion sets this one apart.
- **Signature:** four small moons orbit in one flat plane. Their shadow dots cross the body.
- **Beat, every 9 s (eclipse):**
  1. A dark disc slides in front of the bloom behind the ocelot.
  2. Everything dims to a copper rim for 1.2 s, leaving a thin crescent.
  3. One bright point flares on the rim as the disc moves off.
- **Custom bakes:** cloud band, banded ground.

**S44 Zenith** · common loon · source: Neptune · tier IV

- **Tell:** a cobalt cape of cloud streaming back from the shoulders, and a chest emblem filling in four parts.
- **Ground:** cobalt ripple rings on a water sheen.
- **Body:** a cape of cloud band flowing backward, with a steady upward shimmer.
- **Signature, power nod:** an original diamond emblem on the chest fills in four quadrants, one per power: red for heat, pale blue for frost, gold for strength, sky for flight. The eyes glint red and a frost puff leaves the bill in turn.
- **Accent:** thin faint ring arcs.
- **Beat, every 8 s:**
  1. The fourth quadrant fills.
  2. The loon lifts 0.3 H, the cape snaps straight, and a cobalt and white ring bursts out with one streak upward.
  3. It settles and the emblem empties.
- **Custom bakes:** cape band, emblem.

**S56 Longnight** · leopard · source: the Sun · tier V

- **Tell:** a black sun behind the shoulders with gold loops arcing off it, and a shadow on the ground that moves on its own.
- **Ground and Environment:** the leopard's shadow is alive. A shadow pool stretches away from the feet and a second leopard shadow prowls around the ring independently.
- **Under and Body:** plum mantle smoke with a gold rim light.
- **Signature:** a black disc 1.2 H across with a gold corona. Curved Beams arc off the rim as loops. Dark spots drift across the face.
- **Beat, every 9 s:**
  1. The corona brightens on one side.
  2. A flare whips out to 2 R and curls back. The shadow leopard rises off the ground and stands beside the pet for 1 s.
  3. The shadow pours back into the floor.
- **Custom bakes:** corona, prowling shadow, flare loop.

### 7.10 Passes and direct editions

Tier IV, provisional. No bodies yet. Anchors are named for the proposed rigs in the paid pet handoff.

**P01 Quasar Red Panda** · source: Galaxy Lord

- **Tell:** a small quasar held between the paws: a bright core, a tilted disc and two thin jets.
- **Palette:** violet `#3A1A7A`, magenta `#FF4FD0`, cyan `#4FC8FF`, core `#FFE8C0`.
- **Ground:** spiral galaxy arms turning, with star specks.
- **Body:** magenta and cyan nebula mist with star motes inside it.
- **Signature:** a white-orange core between the paws, a tilted violet accretion disc and two thin jets along its axis.
- **Orbit:** one star circles the ringed tail, warming each cream band as it passes.
- **Beat:**
  1. The core shrinks to a point and a lensing ring pulls in.
  2. The jets fire to 2 H for 1 s and the disc flares.
  3. The disc relaxes and the mist drifts back.

**P02 Spearwing Gyrfalcon** · source: Valkyrie

- **Tell:** a fan of gold spears hovering behind the wings like a second pair.
- **Palette:** white, gold `#E8C860`, blue shadow `#6A8ACF`.
- **Ground:** a gilded winged-shield sigil. Feathers of light fall onto it.
- **Body:** a calm white-gold radiance.
- **Signature:** eight spears of light fanned behind the wings, slowly tilting. Small wings of light at the helm.
- **Beat:**
  1. The spears rise and tilt downward.
  2. They drop into the ground print one after another and stand glowing.
  3. They dissolve and re-form above.

**E01 Hollowhoof** · source: Headless Horseman

- **Tell:** a jack-o'-lantern floating where the head should be, over green ground fog. The print uses green flame, so match it.
- **Palette:** foxfire green `#5CFF8A`, deep green `#0E3A22`, pumpkin `#FF8A1E`, black.
- **Ground:** a green fog bank to 1.4 R, hugging the floor, with glowing hoof-print burns.
- **Body:** green foxfire from the collar. Keep the neck opening empty and visible.
- **Limbs:** all four hooves burn green.
- **Signature:** the pumpkin drifts on a slow figure-eight under the collar. Its face throws a moving patch of green light onto the ground. Three will-o'-wisps circle.
- **Beat:**
  1. The wisps swirl in.
  2. The lantern's face flares, a mane of green fire runs down the neck and the hooves stamp sparks.
  3. The fog erupts outward in a ring and settles.

**E02 Brickwright Beaver** · source: Builderman

- **Tell:** ghost bricks snapping together into small builds over a blueprint.
- **Palette:** brick red `#D8302A`, hard-hat yellow `#FFC81E`, blueprint blue `#2A6FD8`.
- **Ground:** a blueprint grid with a hazard-stripe border.
- **Body:** sawdust motes. Dashed lines sketch outlines in the air.
- **Signature:** red ghost brick meshes snap together above the paddle tail into a small build, then come apart. A different build each cycle: an arch, a tower, a stair.
- **Beat:**
  1. A wireframe of a small house draws around the beaver.
  2. It fills with bricks from the bottom up in 1.5 s and flashes solid.
  3. It pops into loose studs that rain down.

**E03 Fission Newt** · source: Nuclear

- **Tell:** three electron orbits circling the body and two orange suns over the shoulders.
- **Palette:** yellow `#FFE23A`, orange `#FF8A1E`, glow green `#B8FF4A`.
- **Ground:** a three-lobed warm glow with heat distortion.
- **Body:** a yellow-green glow and rising shimmer.
- **Accent:** tiny random pops, like a counter clicking.
- **Signature:** three thin elliptical ring trails at different tilts, each with a bead. Two orange suns over the shoulders.
- **Beat:**
  1. The suns circle closer together.
  2. A flash, then a small stylised cap cloud rises to 1.2 H with a ring at its base.
  3. The cloud thins and the suns drift apart.

**E04 Fracture Hound** · source: John Doe

- **Tell:** the aura exists on one side only. The corrupted foreleg leaks black and red shards. The rest of the dog is clean.
- **Palette:** black `#0C0C0C`, crimson `#C8102A`, warm yellow `#FFD45A`.
- **Ground:** split down the middle. The corrupted side is cracked into black angular facets with red seams and blocks lifting. The clean side is a plain soft warm glow.
- **Body:** black facets float off the foreleg. Red light leaks from three seams. Every few seconds a slice of the aura jumps sideways for two frames.
- **Signature:** a larger jagged phantom claw hovers over the corrupted paw and slowly clenches.
- **Beat:**
  1. The red seams creep up the shoulder toward the face.
  2. The corrupted half tears: it splits into offset colour copies for 0.3 s with a burst of red spikes.
  3. The seams are pulled back down to the wrist. The friendly dog wins.

**E05 Nullcrow** · source: Guest 666

- **Tell:** charcoal smoke with pale eye lights, and shadow talons reaching up from a black pool.
- **Palette:** charcoal `#2A2C30`, slate `#5A606A`, pale light `#E8ECF0`, red `#C81018` on the beat only.
- **Ground:** a black void pool with fine static grain. Shadow talons reach up at the rim and sink back.
- **Body:** slate smoke that falls off the wings.
- **Back figure:** a shadow crow perched just behind, moving a moment late.
- **Signature:** three hooked silver scratch marks appear in the air behind it, hang, and fade.
- **Beat:**
  1. The smoke thickens and the pinlights dim.
  2. Lights out for 0.6 s. Only eyes show, and there are six pairs of them in the smoke.
  3. Three scratches rip across with a red edge and the smoke thins.

**E06 Cindermimic** · source: c00lkidd

- **Tell:** red outline copies of the macaque standing behind it, repeating its last pose a moment late, over blocky pixel fire.
- **Palette:** scarlet `#E8202A`, dark red `#6A0C12`, white.
- **Ground:** nested red square frames pulsing outward, like a hall of doorways.
- **Body:** pixel-block flames. Squares rise in steps at about 8 frames per second.
- **Signature:** two or three red outline copies offset behind. A squared grin shape flickers in the fire.
- **Beat:**
  1. Horizontal tear bars start sweeping through the aura.
  2. The copies and the pet appear to swap places in a flash.
  3. The bars clear and the copies drift back into line.

### 7.11 Tideglass

No source character. Auras follow the power.

**S24 Starglide** · Atlantic puffin · power: cosmic surfer · tier I

- **Tell:** a wave of star dust curling up behind a silver board.
- **Ground:** a starry wave crest on the floor under the board, rippling forward.
- **Body:** a silver sheen with star motes streaming past.
- **Accent:** behind the board, star dust rises and curls over like a barrel wave.
- **Moving:** the curl grows with speed.
- **Custom bakes:** wave curl, starry ground.

**S35 Luckdial** · alpine ibex · power: luck · tier III

- **Tell:** a roulette dial spinning between the horns, and an aura that changes with what it lands on.
- **Ground:** a wheel print. A ball of light circles and lands on a wedge, which lights up.
- **Body:** silver frost glitter.
- **Signature:** the dial spins and stops every 6 s. The result changes the aura for a moment: a low number gives a grey puff, a high one a bright surge, and a seven a short gold shower. Use a real random roll so players watch for it.
- **Accent:** digit cards from 1 to 7 drift up.
- **Custom bakes:** wheel ground, digit cards.

**S46 Mendgill** · axolotl · power: regeneration · tier IV

- **Tell:** a double helix of cyan and rose beads winding around the body.
- **Ground:** a tide pool. Small frond growths sprout around the rim, cyan through rose.
- **Body:** soft healing motes rising.
- **Signature:** two bead strands twist around the body as a helix, slowly climbing.
- **Beat, every 8 s:**
  1. One gill frond brightens.
  2. It breaks off as a piece of light and drifts away. A larger one unfurls in its place with a bloom ring.
  3. A green and rose pulse spreads across the ground.
- **Custom bakes:** helix bead strip, frond growth.

**S53 Clearbell** · moon jelly · power: invisibility · tier IV

- **Tell:** an aura made of refraction. Light ripples on the ground as if through water, and sometimes the jelly is only an outline.
- **Ground:** caustic light ripples.
- **Body:** almost none. A thin shimmering outline.
- **Signature:** four curtains of violet glass beads hang from the bell rim and catch the light.
- **Back figure:** a faint outline double, slightly offset.
- **Beat, every 8 s (vanish):**
  1. The beads round off into liquid drops.
  2. The aura and the pet's outline fade to about 15% for 1.2 s. Only the ground ripples and a faint contour remain.
  3. It comes back with a glassy burst and the drops turn faceted.
- **Custom bakes:** caustic ground, bead curtain.

**S49 Wrathjaw** · hippopotamus · power: rage that grows the body · tier V

- **Tell:** steam venting, red veins pulsing like a heartbeat, and a pair of ghost jaws slowly opening around the head.
- **Ground:** a mud crater. The cracks widen as the rage builds.
- **Environment:** on the beat, ground slabs jump.
- **Body:** steam jets from the nostrils and ears. Red heat veins pulse in a heartbeat rhythm, shifting from slate-violet toward magenta-red.
- **Signature:** two tusked ghost jaw arcs hover around the head and open wider as the rage builds.
- **State:** the whole aura scales with the rage meter. In a pen it cycles from empty to full over 12 s.
- **Beat, at full rage:**
  1. The heartbeat doubles and the jaws reach their widest.
  2. The jaws snap shut with a ring. Steam blasts out.
  3. It deflates to calm and the veins dim.
- **Custom bakes:** vein pulse, ghost jaw, steam jet.

### 7.12 Ordinary Mythic and above

No source character. Auras follow the power.

**S21 Cragfist** · wombat · power: rock stress · tier II

- **Tell:** stone slices circling the knuckles over ground cracks that glow amber.
- **Ground:** a fracture web. Amber stress lines brighten toward breaking, then relax.
- **Body:** dust falling and basalt flakes lifting.
- **Limbs:** an amber glow in the knuckles.
- **Orbit:** two stone slices circle the forelimbs.
- **Shed:** flakes left behind on each step.
- **Custom bakes:** fracture ground, stone slice.

**S22 Clocktide** · field cricket · power: time offsets · tier II

- **Tell:** a ghost copy of the cricket standing half a second ahead of or behind it.
- **Ground:** a dial print with two hands out of phase.
- **Body:** bronze tick marks rising in steps.
- **Orbit:** one echo silhouette, offset, drifting ahead then behind.
- **Limbs:** a blue enamel shimmer on the wing covers.
- **Shed:** dial impressions that catch up with newer ones.
- **Custom bakes:** dial ground, tick body.

**S23 Cloudseed** · spotted salamander · power: seed-cloud growth · tier II

- **Tell:** small white clouds that sprout two leaves each.
- **Ground:** a ring of moss and sprouts.
- **Body:** cloud puffs rise from the gill pods. Each opens two tiny leaves, then folds back into a seed.
- **Orbit:** one seed kernel circles and drops shoots.
- **Limbs:** small puffs from each pod pair.
- **Custom bakes:** sprouting cloudlet, moss ground.

**S47 Sunorbit** · American bison · power: orbital energy in its mane · tier III

- **Tell:** gold seeds circling the mane on loops within loops, like a gyroscope.
- **Ground:** copper orbit tracks. Dust kicks up at the hooves.
- **Body:** heat dust around the hump.
- **Signature:** three gold seeds on epicycles (an orbit riding on an orbit) around the mane, each with a comet trail.
- **Accent:** a snort puff.
- **Moving:** when the bison stops, the seeds keep going for a moment.
- **Custom bakes:** orbit ground, seed trail strip.

**S25 Stormnet** · garden spider · power: conducting web · tier III

- **Tell:** a dome of brass threads strung through the air around it, with a pulse running along them.
- **Ground:** a web print with sparks at the junctions.
- **Body:** light static.
- **Signature:** six Beams run from the dorsal crest to anchor points floating at 1.3 R. One thread is plucked at a time and a pulse travels its length.
- **Front:** one thread crosses in front, thin.
- **Custom bakes:** web ground, thread strip.

**S32 Faultline** · European mole · power: fault lines · tier III

- **Tell:** the ground print is cut in two, and the halves slide past each other.
- **Ground:** a seam crosses the print. The two halves slip opposite ways by a fifth of a stud, with amber light in the gap.
- **Body:** dust pouring from the seam.
- **Signature:** four thin slate slabs hover beside the palms, offset from each other like displaced strata.
- **Custom bakes:** split ground, slate slab.

**S27 Deepcall** · humpback whale, 20 studs · power: sea-beast summoner · tier IV, giant

- **Tell:** the floor under it has become a patch of sea, with dark shapes swimming below the surface.
- **Ground:** a water surface print with caustics, 0.7 times the body length in radius. Dark silhouettes circle beneath: a fish school, a ray, a serpent coil.
- **Body:** bubble streams rising along the flanks. Use several emitters along the spine bones.
- **Accent:** indigo song rings leave the flukes.
- **Signature:** a mist plume from the blowhole now and then. A school of tiny light-fish circles the body.
- **Beat, every 10 s:**
  1. One of the shapes below grows larger.
  2. A serpentine arc of water breaches beside the whale to half of H and dives back.
  3. A splash ring spreads across the print.
- **Variety:** rotate three different breaching shapes.
- **Giant rules:** cap particles at 9 studs. Slow every cycle. Keep the aura clear of the line from camera to avatar.
- **Custom bakes:** sea ground with shapes, breach arc.

**S28 Inkwake** · common octopus · power: ink shadows · tier IV

- **Tell:** an ink curtain rising behind it, and eight shadow tendrils on the ground moving on their own.
- **Ground:** an ink pool. Eight shadow tendrils writhe across it independently of the real arms.
- **Body:** plum ink clouds billowing slowly, as if underwater, with a sea-green underglow.
- **Back figure:** an ink curtain 1.3 H tall. Sucker-shaped holes open in it.
- **Beat, every 8 s:**
  1. All the ink is drawn to a point at the siphon.
  2. It jets out as a ring. The ground tendrils stand up off the floor for a moment.
  3. The curtain re-forms.
- **Custom bakes:** ink cloud, tendril ground, curtain.

**S29 Whiteout** · Canada lynx · power: snow afterimages · tier IV

- **Tell:** snow copies of the lynx sitting where it stood a moment ago.
- **Ground:** a snow drift ring. Paw prints appear in it.
- **Body:** a spiral of powder at the feet.
- **Signature:** two snow lynx copies form at 1.2 R from falling snow, hold for 3 s, then blow away.
- **Beat, every 8 s:**
  1. The snowfall thickens.
  2. Whiteout. The flurry hides all but the eyes for 0.8 s, at no more than 60% opacity.
  3. It clears, and the copies have changed places.
- **Custom bakes:** snow copy, powder spiral.

**S41 Moonphase** · manta ray · power: intangibility · tier V

- **Tell:** a moon gliding above its back through all its phases, while the ray turns to silver mist.
- **Ground:** a moonlit tide pool. Eight small moons around the rim light in sequence.
- **Environment:** on the beat, the print rises as a ring wave.
- **Body:** silver mist. Every few seconds the layer order flips, so the mist passes in front of the body and then behind it.
- **Signature:** a moon disc above the back cycling through its phases. Two water ribbons at different heights.
- **Beat, every 9 s:**
  1. The moon fills.
  2. Full moon. The ray goes mist-silver for 1.5 s inside a moonbeam column.
  3. New moon. Everything darkens briefly, then returns.
- **Custom bakes:** moon phase sheet, tide ground.

**S48 Cometrail** · stoat · power: comet ice · tier V

- **Tell:** a small comet orbiting the stoat with two tails, one curved and one straight.
- **Ground:** a frost streak fan pointing away from the comet.
- **Environment:** ice needles grow along the fan and melt back.
- **Body:** snow dust.
- **Signature:** an icy rock mesh orbits the body on a stretched ellipse, once every 6 s. It has a curved white dust tail and a straight blue one. Both lengthen and brighten as it passes close to the head, and fade at the far end.
- **Beat, every 9 s:**
  1. The comet swings in close.
  2. Outburst. A jet sprays, the tails double, and five short meteor streaks cross behind.
  3. The comet swings wide and dims.
- **Custom bakes:** comet tails, frost fan.

**S37 Atlasback** · Hercules beetle · power: load-bearing armour · tier VI

- **Tell:** bronze arch ribs unfolding over it into a vault, holding up a heavy slab of night sky.
- **Palette:** bronze `#B07A3A`, patina `#3FA890`, ink `#14181E`, stress amber `#FFB03A`.
- **Ground:** a tiled plinth with compass and draughting lines.
- **Body:** bronze dust. Green patina creeps along the ribs and is rubbed off again.
- **Signature:** six bronze arch ribs unfold from the wing cases and meet at a keystone 1.7 H up. A dark, starry slab rests on top and presses down. The ribs flex slightly.
- **Beat, every 10 s:**
  1. The slab sinks. Amber light shows at the stress points.
  2. Buttresses snap out one after another, each taking weight. The beetle heaves and the slab lifts with a ring.
  3. Dust falls from above and the ribs settle.
- **Moving:** the vault folds half shut and the slab rides lower.
- **State:** the longer it stands still, the more ribs deploy, from two up to six.
- **Entrance:** the ribs build one at a time.
- **Custom bakes:** plinth ground, starry slab, patina creep.

**S58 Dronecrown** · red kite · power: jet suit and six drones · tier VI

- **Tell:** six small drones flying in formation around it, linked by thin beams into a crown.
- **Palette:** teal `#3FC8C0`, amber `#FFA83A`, jet white-blue `#CFEFFF`, navy `#16223A`.
- **Ground:** six small light cones from the drones sweep the floor. A ring of dust blows outward under the jets.
- **Body:** two jet exhaust cones from the harness, white-blue at the core with an amber rim and a row of bright shock points. Heat shimmer behind.
- **Signature:** six drone meshes change formation: a crown ring over the head, a V, an orbit, a hexagon. Thin teal Beams link them.
- **Beat, every 9 s:**
  1. The drones break formation.
  2. They snap into the crown, the beams draw a six-pointed figure, and a scan ring sweeps downward over the bird. The jets flare.
  3. They ease into the next formation.
- **Moving:** eight thin contrails, two from the jets and one from each drone.
- **State:** in combat, the drones face the target.
- **Entrance:** the drones fly in one by one and take station.
- **Custom bakes:** jet cone, scan ring, light cone.

## 8. Open items

- **Movement trails** for these 65 pets still use the old sprite wake. Bringing them up to this standard is separate work.
- **P and E pets** need bodies, sockets and an approved rarity before their auras can be built or retimed.
- **Emitters on bones** (4.4) and **`TimeScale` freeze** (L18, S31) are unverified. Check both in Studio first, because several designs depend on them.
- **Performance** numbers in 4.2 and 4.6 are starting values. None has been measured.
- **Shop previews and cards.** The paid Details stage and card art currently show the old passive. Decide whether they show the new aura.
- **Research.** The source character notes were written from general knowledge and the shop prints. A web search for frame-level references returned little. Before building F01 and the Three Tempests, pull reference frames for each source and pair them with the Studio captures.
- **Earlier direction doc.** The idle aura column of [pet-aura-and-trail-direction.md](pet-aura-and-trail-direction.md) is superseded for these 65 pets. That file was not edited.
