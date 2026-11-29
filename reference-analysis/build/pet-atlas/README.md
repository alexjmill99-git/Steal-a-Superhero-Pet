# Companion art and ability atlas

[Open the illustrated atlas](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/index.html>)

The 77 designs fill 33 ordinary World 1 slots and 44 Exclusive slots. The `collection` field in designs.json selects an existing foil-art palette. Use the balance catalog for each pet’s printed rarity and acquisition routes. [World 1 balance](../world-one-pet-drops.md) Search the illustrated atlas by name, ID, power, move or inspiration. Each entry pairs the transparent game-style portrait with the credited animal photograph used before generation.

## Display names

Use one short name per species across the starter picker, collection, rewards and nameplates. A name can combine a power with an animal trait, as in Echowing and Voltquill, or capture a signature movement, as in Springback and Zipjack. The animal references remain in each design sheet. Scorbunny and Jolthog are examples of the compact naming pattern. [Pokémon](https://swordshield.pokemon.com/en-gb/pokemon-galar-region/scorbunny/) · [Palworld](https://www.youtube.com/watch?v=mOh0rCOyaY0)

The 21 recast names of 28 November follow the same pattern: Shellsling throws its shell, Macewing swings a mace and Melonmind thinks with its melon. Saved player data is keyed by species ID, so a rename changes only the label.

## Foil pet cards

Each of the 77 foil fronts pairs its original pet portrait with illustrated scenery chosen for its habitat or power. The etched lines, diagonal reflections and stamped accents sit over the printed image. The shared pack back has an embossed paw-and-lightning shield. Inventory cards hold still and the pack reveal sweeps a reflection over the card during dealing and turning. Names, levels, copy counts and rarity stay as live UI.

- The standard Pokémon back uses one central emblem to make face-down cards immediately recognizable. *Prismatic Evolutions* adds etched symbols to its parallel-card backgrounds. The Superhero Pets back takes the shared-emblem approach with the paw shield. [Pokémon rulebook](https://assets.pokemon.com/assets/cms/pdf/tcg/rulebooks/Arceus_Rulebook.pdf) · [Prismatic Evolutions](https://press.pokemon.com/en/MEDIA-ALERT-Pokemon-Trading-Card-Game-Scarlet-VioletPrismatic-Evolutio)
- *Magic: The Gathering* uses a ripple treatment that catches the light across the card. The pet card uses engraved bands around the silhouette and a brief color shift on the turn. [Modern Horizons 3](https://magic.wizards.com/en/news/feature/collecting-modern-horizons-3)
- *Disney Lorcana: Fabled* uses patterned foil and separately stamped details. The pet card uses small foil corner marks and a separate stamp on the back. [Fabled](https://www.disneylorcana.com/en-US/product/fabled)

The [bake script](../../../tools/bake_pet_holo.py) combines the portrait originals and the four-by-three scenery sheet into 768 × 1024 fronts, a taller 2:3 pack back and seven 1024 × 1024 Roblox texture pages. The binder uses the full portrait and the pack reveal uses a centered 2:3 crop. ImageGen created the scenery sheet from a brief for twelve empty adventure-comic backgrounds with open space for the pets. [Scenery master](<D:/Roblox/SuperheroPets/holo-cards/CardScenery.png>) · [Full roster proof](<D:/Roblox/SuperheroPets/holo-cards/Roster.jpg>)

The signature ability sits in its own transparent layer above the foil art and below the card labels. The three playable starters use the Niagara sheets for Unstrung, Echo Fan and Vault of Facets. The other 74 cards use two power stages from the existing [ability illustrations](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/index.html>) plus a Niagara accent during inspection and pack flips. Level controls opacity and burst strength. Level 5 also selects the larger illustrated stage on these 74 cards. The [layer packer](../../../tools/bake_pet_card_abilities.py) uses the same portrait framing as the fronts.

Cards recast on 28 November need new signature-ability art. The old sheets show the elemental powers, so [draw_recast_card_abilities.py](../../../tools/draw_recast_card_abilities.py) draws each recast power in the same house look, two stages per sheet, and the layer packer reads those sheets through `--effects` in place of the old illustrations. Shellsling (thrown shield), Macewing (mace) and Melonmind (psi rings) have it. The other 24 recast cards still show their old elemental layer until a recipe is drawn: S06, S17, S24, S27, S34, S35, S39, S40, S41, S44, S46, S49, S50, S51, S53, S58, L02, L05, L08, L09, L10, L13, L18 and F01. Their evolution-art lines below describe the intended art. The layer is placed from each portrait's atlas attachment point, so a wide composition shrinks to a sliver on a left-facing card. Keep recast sheets compact.

## Art direction

### Creature variety and visible power

Design the companion around what it **does**. A tiny hearth spirit might stand on one ember and tilt its ceramic shell to let light through. A siege hydra might brace a single heavy chest while three necks sweep different arcs. A living astrolabe might hold tilted rings steady around a motionless core, then align every opening in one deliberate turn. These are examples for future concepts. The species, pack art and combat kit of an existing ID remain the starting point for its model.

When composing a pack or zone, place its concepts side by side. Vary how they stand, move and look back at the player. A rooted guardian that travels by pulling its roots forward belongs beside a fast swimmer or a floating relic as readily as a quadruped does. Use mythical creatures throughout progression. A young myth can make an appealing first discovery and an animal can make a formidable late reward.

| Point in progression | What players should see at follower distance | Example design choice |
| --- | --- | --- |
| Early discovery | A clear silhouette and one ability the player can anticipate from a pose. | The hearth spirit leans its whole shell forward to aim its ember. |
| Middle packs | A structure an earlier creature lacks changes how this one moves or controls space. | A basilisk plants its forefeet while its long armored coil rises independently behind its head. |
| Late discovery | The creature commands attention through weight, reach, coordination or precision, even at rest. | The hydra's necks keep independent watch. A compact astrolabe can suggest comparable power by holding several moving rings in exact alignment. |

Use the reference pen at 2:04–2:14 to see how a long swimmer, a broad-faced ape and a multi-headed creature remain distinct in a crowd. Use our pack order to judge progression. Line up the proposed creature, an earlier unlock and its nearest lookalike beside the same avatar. Hide names, rarity treatments and particles. At follower distance, point to the body feature and the movement that make the later discovery feel more powerful. If the difference disappears, revise the silhouette or pose before commissioning a kit. [PetReference3 study](../../parity/pet-reference-3.md)

Keep the complete animal legible at 48 px. Identify each pair of limbs from its attachment to its tip in the photo, then stagger the near and far sides for the portrait. A bird’s wings are its forelimbs. A mantis’s grasping blades are its first leg pair. A seal has two hind flippers with a small tail between them. The house portraits use a dark contour, broad cel shadows, clear eyes and transparency. Keep editor labels and watermarks off the art. The stage directions preserve those proportions from the small on-body preparation at levels 1–2 through the readable cast at levels 3–4 and full signature at level 5. [Transparent house style](<D:/Roblox/SuperheroPets/hud-art/Pet-Evolution>) · [Standard fabrication](../phases/04-pet-fabrication-standard.md) · [Limited and featured fabrication](../phases/05-pet-fabrication-limited.md)

Echowing uses the owner-selected Night Signal model with a navy mask, gold wing edges, teal membranes and a chest waveform. The waveform reflects this bat’s acoustic power. Keep its wings moving during pen idle, follow and casting. The reference cameras show the pets behind the player at 00:06.25, beside the guardian at 00:15.50 and inside the pen at 01:15. Native model, animation, VFX and camera comparisons remain open for the wider roster. [Night Signal model](../../../world/art/Echowing/NightSignal.glb) · [Reference views](../../evidence/pet-follow-fight-and-pen.jpg) · [Echowing cast comparison](../../evidence/echowing-live-e-detail.jpg)

### Size by species

**Owner decision, 29 November 2026.** A pet's size follows the creature it is built from. Large animals are large pets. A whale, shark, walrus, elephant or dragon stands several times bigger than the player. It should not shrink to the player's scale. It also should not be built at real-life size: aim for roughly a third to a half of the real animal at the game's human scale, where the 5.5-stud avatar is about 1.7 m, so 1 stud is about 0.31 m. Give each large species its own size rather than one shared box, so a pen or a team of big creatures shows a range of sizes.

| Creature class | Longest axis beside the 5.5-stud avatar | Example |
| --- | --- | --- |
| Small animals and spirits | about 0.6–1.5 × the avatar's height | a hare, an owl, a salamander |
| Medium animals | about 1–2 × | a fox, a deer, a big cat |
| Large animals | about 2–3 × | a walrus, a rhino, a bear |
| Giants | about 3–5 × | a whale, a shark, a manta |

The bands are starting points; set each species' exact size from its own animal and role, and record it in designs.json `size` with a `sizeNote`. **Measured example:** S27 Deepcall, a humpback whale, is fitted to 20 studs long (11.2 × 14.4 × 20 with the fluke raised), about 40% of a real humpback at this scale.

When a pet is resized, scale everything that depends on it together:
- the converted rig: settings `game.fit_studs` and `rig.studs_per_unit`, then rerun convert_rig.py
- its sockets
- its Atlas recipe row in AtlasBodyRecipes.luau (width, height, length). This row drives the nameplate height, the shadow, the body radius (follow spacing) and the server cast origin.
- motion position values in studs (breath, heave, hover, recovery drop, cast body offsets)
- the stud bake, since studs keep one physical size

Larger animals also move with slower strokes so their mass reads. Check the result beside the avatar in Play, in the pen and on the collection portrait.

A giant must also stay out of the player's way:
- **Follow:** it swims or walks alongside the player rather than trailing between the camera and the avatar.
- **Pen and recovery bed:** it keeps its whole footprint inside the pen fence.

S27's private test measured these (CompanionMotion side offset and PetController pen clamp, both pending merge):
- the camera-to-head line was never blocked in 10 samples
- 0.00 studs of overhang while roaming the pen
- 1.5 studs inside the fence on the recovery bed

## Combat design

Each species owns five original moves. The power can be an original idea. When a reference helps, draw on heroes, villains or any other source of superhuman abilities. Use a body mark only when it conveys that animal’s individual power. Keep packaging crests and editor labels off portraits. Every damaging input covers a large area. Resolve every eligible enemy inside the visible area on each authored hit or tick, including basics and paired, solo and evolved casts. The aim target supplies a center or direction. Footprints are proposed first-pass dimensions for Studio. Visual damage and low-quality effects must cover the same space. Test the center, multiple edges, a clustered group, an outside enemy and an occluded enemy.

Every manual cast originates from the avatar. Equipped pets cast on their own clocks from their posed emission sockets, using M1 when they have no special ready. A strike can fill a fan, cut through a wide lane, roll a broad patch along a path or open a field around a landing point. Read the action and footprint together. R unlocks at pet level 3 and Q at level 5. The fifth-slot behavior in the original footage remains open. The five moves below each describe this game’s design. [Combat specification](../02-world-combat-and-content.md#4-player-and-primary-pet-combat) · [Unlock evidence](../../15-duplicate-placement-and-evolution.md) · [Machine-readable designs](designs.json)

**Recast species, 28 November.** Twenty-seven species carry a new comic-book power, hook and five move names from the [pet ability overhaul](../production/pet-ability-overhaul.md#power-classes), and 21 of them carry a new name. Species IDs and move ids never change. designs.json gives each recast move its permanent `id`, and `formerName` keeps the earlier species name. The damage areas in these tables are still the live footprints until each species' overhaul kit ships, and until then a renamed move plays its earlier effect. The roster files hold each kit's archetypes, footprint tokens, tempo and hook.

The S04–S13 production notes trace ability variety to timestamped reference shots and describe each pet's source, motion, 3D effect body and Niagara layers. The roster verification records the approved bakes and checks for all other kits. [Ability direction for S04–S13](next-ten-ability-direction.md) · [Roster verification](roster-ability-acceptance.md)

## Roster

| Ordinary rarity or Exclusive source | Pet sheets |
| --- | --- |
| Common | [S01 Springback](#s01) · [S02 Echowing](#s02) · [S03 Prismhorn](#s03) · [S04 Zipjack](#s04) |
| Uncommon | [S05 Mistcloak](#s05) · [S06 Fennecho](#s06) · [S07 Switchstep](#s07) · [S08 Rivetclaw](#s08) |
| Rare | [S09 Frostveil](#s09) · [S10 Voltquill](#s10) · [S11 Fogglass](#s11) · [S12 Shellsling](#s12) |
| Epic | [S13 Haildrum](#s13) · [S14 Skyrush](#s14) · [S15 Coilcrest](#s15) · [S16 Verdigris](#s16) |
| Legendary | [S17 Breakwater](#s17) · [S18 Glassbolt](#s18) · [S19 Snowlens](#s19) · [S20 Rainlope](#s20) |
| Mythic | [S21 Cragfist](#s21) · [S22 Clocktide](#s22) · [S23 Cloudseed](#s23) |
| God | [S47 Sunorbit](#s47) · [S25 Stormnet](#s25) · [S32 Faultline](#s32) |
| Secret | [S27 Deepcall](#s27) · [S28 Inkwake](#s28) · [S29 Whiteout](#s29) |
| Cosmic | [S41 Moonphase](#s41) · [S48 Cometrail](#s48) |
| Ancient | [S37 Atlasback](#s37) · [S58 Dronecrown](#s58) |
| Three Tempests · Exclusive | [L01 Stormray](#l01) · [L02 Rapierfin](#l02) · [L03 Stillwind](#l03) |
| Bell Tower Court · Exclusive | [L04 Ashbell](#l04) · [L05 Duskfang](#l05) · [L06 Belltusk](#l06) · [L07 Reapjack](#l07) · [L08 Dawnpyre](#l08) |
| Polar Soundings · Exclusive | [L09 Bigtop](#l09) · [L10 Steelcoat](#l10) · [L11 Icewire](#l11) · [L12 Melonmind](#l12) · [L13 Silverglass](#l13) |
| Sunfoil Guild · Exclusive | [L14 Foilroll](#l14) · [L15 Sunstreak](#l15) · [L16 Foilwing](#l16) · [L17 Sunbastion](#l17) · [L18 Goldchirr](#l18) |
| Weatherfront · Exclusive | [S26 Zephyroo](#s26) · [S36 Sirocco](#s36) · [S30 Macewing](#s30) · [S31 Blueflash](#s31) · [S54 Typhoon](#s54) |
| Tideglass · Exclusive | [S24 Starglide](#s24) · [S35 Luckdial](#s35) · [S46 Mendgill](#s46) · [S53 Clearbell](#s53) · [S49 Wrathjaw](#s49) |
| Canopy Signal · Exclusive | [S39 Jadestance](#s39) · [S40 Shifttail](#s40) · [S34 Bowhorn](#s34) · [S38 Chimecrest](#s38) · [S50 Sevenbell](#s50) |
| Night Sky · Exclusive | [S42 Meridart](#s42) · [S45 Starlace](#s45) · [S43 Eclipsa](#s43) · [S44 Zenith](#s44) · [S56 Longnight](#s56) |
| Crown Vault · Exclusive | [S33 Cairnshell](#s33) · [S52 Orbithorn](#s52) · [S55 Lodestar](#s55) · [S57 Sunwheel](#s57) · [S51 Crownfang](#s51) |
| Featured · Exclusive | [F01 Razorlynx](#f01) |

<a id="s01"></a>

### S01 · Springback

**Stored recoil.** Gambit is the power reference. Kinetic energy can be stored in an object and released later. The pangolin winds its overlapping tail scales like a spring. Players can see how much recoil is stored before the forepaws release it. [Character source](https://www.marvel.com/characters/gambit)

**Model.** 2.4 × 2.6 × 3.8 studs, width × height × length. Low almond torso, wedge snout, overlapping plate skirt in three broad rows. A single open coil fills the rear third. Satin copper back scales over dark umber gaps. Matte cream belly and broad forepads. Thin warm line along the outer coil. Separate tail base, arc and tip bones. Tip releases after the coil swings clear of the flank. From behind, see daylight through the coil; in the portrait see both eyes and the tail rim.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Restore both hind legs below the plating. the tail is a separate appendage. Short-tailed Pangolin (*Manis pentadactyla*), (c) Skink Chen, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/86534237) · [More views](https://www.inaturalist.org/taxa/43366) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S01.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Spring jab | 150° fan · 20-stud radius | Overlapping tail scales snap into a broad forehand. A bright bevel travels across the armored fan. |
| E | Lv 1 | Pressure wave | Lane · 24 × 52 studs | A plated roller crosses the lane once. Its hot edges turn under load and shed swept-back pressure wakes. |
| F | Lv 1 | Ratchet return | Lane · 18 × 44 studs | A slack tether flies out harmlessly. Its hook opens into a toothed crossbar that damages on the return. |
| R | Lv 3 | Double wind | Two 14-stud discs · centers 9 studs left/right | Two forepad impacts land on opposite sides, 0.42 seconds apart. Each lifts armor around its own strike. |
| Q | Lv 5 | Unstrung | Three advancing discs · radii 13 / 17 / 23 studs | Three armored eruptions breach the ground 6, 20 and 37 studs downfield at release, +0.48 and +0.83 seconds. |

**Evolution art.** At levels 3–4, a single amber compression lip releases from the forepad. At level 5, three copper pressure waves uncoil in sequence, each farther from the striking pad.

<a id="s02"></a>

### S02 · Echowing

**Directional acoustic pressure.** Black Canary is the power reference. A voice can deliver a concussive sonic attack. The bat trades a human voice for two independently cupped ears. Rotating the ears steers the acoustic front while the wings keep it airborne. [Character source](https://www.dc.com/characters/black-canary)

**Model.** 2.2 × 2.5 × 1.8 studs, width × height × length. Pear-shaped body, two 0.8-high cupped ears and three scallops per wing. Full span 4.2. Night Signal has a navy faceted mask, gold wing edges, teal membranes and an approved chest waveform. Keep the bat airborne throughout idle, travel and casting. Aim the shared origin between the ear cups. Ear swivel and wing fold use separate joints. In the discovery pose, preserve the V between ear tips as the near wing opens.

**Anatomy.** Two membranous wings are the forelimbs. visible shoulder, elbow, wrist/wing thumb, long finger rays. Exactly TWO short hind legs and hooked feet below the rump. Show both wing tips, both feet and an unbroken membrane. Hover in flight. Brown Long-eared Bat (*Plecotus auritus*), (c) Martin Grimm, some rights reserved (CC BY-NC), uploaded by Martin Grimm. [Selected photograph](https://www.inaturalist.org/photos/4050832) · [More views](https://www.inaturalist.org/taxa/40416) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S02.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Echo sweep | 120° fan · 18-stud radius | The active wrist or ear edge draws a hooked pressure crescent across the full fan. |
| E | Lv 1 | Resonant burst | Disc · 15-stud radius | Crossed charge loops compress a note. The launched core opens three banked crests around its landing point. |
| F | Lv 1 | Needle note | Lane · 16 × 32 studs | A thin aiming filament leads a much wider sonic sheet through the entire lane. |
| R | Lv 3 | Echo fan | Forward semicircle · 18-stud radius | Two high arcs cross above one damaging forward semicircle. |
| Q | Lv 5 | Overdrive chorus | Disc · 19-stud radius | Three airborne voices converge on one aimed point and release one broad open-rim burst. |

**Evolution art.** At levels 3–4, one cyan pressure crescent clears the open ear cup. At level 5, three banked aqua sound fronts open into a chorus with a dark gap between each crest.

<a id="s03"></a>

### S03 · Prismhorn

**Split-prism hard light.** John Stewart is the power reference. A Green Lantern ring gives designed structures physical form. Light enters the split horns and exits as flat, load-bearing panes. Rotating the head changes how the panes overlap. [Character source](https://www.dc.com/characters/john-stewart)

**Model.** 2.5 × 3.2 × 3.1 studs, width × height × length. Box shoulder mass, wedge muzzle, two split horn prisms. Front feet stand 15% wider than rear. Indigo wool and mask, cream brow and muzzle, opaque brass horn roots with pale glass faces and solid outer edges. Attach the projection origin between the forward horn forks. Neck pitch lowers both forks together. Leave a visible gap beside each tip in the 48 px three-quarter portrait.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Bighorn Sheep (*Ovis canadensis*), (c) Marshal Hedin, some rights reserved (CC BY-NC-SA), uploaded by Marshal Hedin. [Selected photograph](https://www.inaturalist.org/photos/5005575) · [More views](https://www.inaturalist.org/taxa/42391) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S03.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Prism ram | 120° fan · 18-stud radius | Both horn forks project a faceted wedge that sweeps outward as the ram takes one step. |
| E | Lv 1 | Split barrier | Disc · 17-stud radius | A planted pane divides at the horns and its two leaves press across the whole field. |
| F | Lv 1 | Facet hinge | Lane · 16 × 32 studs | A long translucent panel pivots from horizontal to vertical, sweeping the lane as it rises. |
| R | Lv 3 | Bevel lock | Disc · 16-stud radius | Four pane edges tilt inward and press through the marked floor together. |
| Q | Lv 5 | Vault of facets | Disc · 21-stud radius | A low prism vault assembles around the area, then flattens into one bright damaging plane. |

**Evolution art.** At levels 3–4, a triangular light pane slides forward from the split horn. At level 5, staggered prism planes open at different angles and refract a stripe across the gaps.

<a id="s04"></a>

### S04 · Zipjack

**Momentum banking.** The Flash is the power reference. Super-speed changes the relationship between movement, momentum and time. A hare can plant its heels and change direction in one bound. Its power banks the lost momentum and releases it around the next turn. [Character source](https://www.dc.com/characters/the-flash)

**Model.** 1.8 × 3.0 × 2.8 studs, width × height × length. Tapered chest, large paired haunches, swept paddle ears. Rear foot length equals half the torso length; offset ear tips vertically by 0.35. Sand-colored fur with dark distal ears, slate heel guards and pale mint piping behind the hocks. Fore-and-aft hip and hock controls. Put origin behind the outer edge of the striking heel. At full kick the heel clears its tucked forepaws and the taller ear remains in frame.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Black-tailed Jackrabbit (*Lepus californicus*), (c) Susan E Adams, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/15013277) · [More views](https://www.inaturalist.org/taxa/43130) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S04.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Wind kick | 120° fan · 18-stud radius | The outside heel banks speed through a sweeping kick, drawing a mint wake across the fan. |
| E | Lv 1 | Slipstream dash | Lane · 18 × 36 studs | The hare races the full lane. Its trailing air catches up from the start and hits the lane a second beat later. |
| F | Lv 1 | Turnstile | Disc · 14-stud radius | A planted heel becomes a pivot. A complete circle of disturbed air sweeps outward. |
| R | Lv 3 | Overtake | Lane · 20 × 40 studs | Two opposite wakes race in from either end and damage their whole swept paths. |
| Q | Lv 5 | Last lap | Disc · 20-stud radius | A sprint around the boundary banks momentum until a single release crosses the interior. |

**Evolution art.** At levels 3–4, one tight heel wake holds its curve after the foot lifts. At level 5, a banked double slipstream peels apart at the turn and rejoins behind the heel.

<a id="s05"></a>

### S05 · Mistcloak

**Controllable vapor density.** Poison Ivy is the power reference. Plant chemistry and plant control provide the starting point. The skunk’s raised tail meters a fictional vapor. Changing its density lets a puff stay low, roll forward or hang as a curtain. [Character source](https://www.dc.com/characters/poison-ivy)

**Model.** 2.1 × 2.8 × 3.3 studs, width × height × length. Low barrel belly, tapered head and a two-lobed fan tail. Fan rises one head-height above the back. Charcoal fur, forked bone-white stripe and a muted jade tip on each tail lobe. Keep muzzle matte. Three tail controls lift, curl and sweep the fan toward the outside shoulder. Origin sits between the lobes. In profile the release stays above and beside the head.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Striped Skunk (*Mephitis mephitis*), (c) Joe Miller, some rights reserved (CC BY-NC), uploaded by Joe Miller. [Selected photograph](https://www.inaturalist.org/photos/233452676) · [More views](https://www.inaturalist.org/taxa/41880) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S05.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Mist dart | Disc · 13-stud radius | A pin of jade vapor expands into a low scalloped gas bloom at its endpoint. |
| E | Lv 1 | Vapor cloak | Lane · 18 × 36 studs | The two tail fans peel a dense moving blanket over the lane. Its leading folds pulse across everyone they reach. |
| F | Lv 1 | Condensation trap | Disc · 15-stud radius | The mist settles, beads up and drops as one dense area shower after a short delay. |
| R | Lv 3 | Tailwind inversion | 120° fan · 20-stud radius | The two tail lobes turn against each other and pull the vapor back across its original fan. |
| Q | Lv 5 | Closed weather | Disc · 21-stud radius | A dome of vapor encloses the field, then condenses from top to floor in three broad pulses. |

**Evolution art.** At levels 3–4, a dense jade puff rolls off the raised tail tip. At level 5, three hollow vapor rolls grade from dense near the tail to translucent at the outer lip.

<a id="s06"></a>

### S06 · Fennecho

**Radar sense and acrobatics.** Recast on 28 November; the earlier atlas power was *Phase cancellation*. **Hook: radar sense.** Its ears ping the field every few seconds. Pinged enemies show a glowing weak point, and hits on a weak point always crit. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 2.4 × 3.1 × 2.9 studs, width × height × length. Narrow triangular muzzle, oval torso, paired kite-shaped ears as wide together as the chest. Cut a deep U into each ear's rigid outer brace. Warm fawn coat, cocoa paws, copper ear braces surrounding soft blue-gray interiors. Aim from between the ear braces using left/right tuning-tip attachments. At peak vibration both U-shaped gaps remain visible from the front.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Fennec Fox (*Vulpes zerda*), (c) pfaucher, some rights reserved (CC BY-NC), uploaded by pfaucher. [Selected photograph](https://www.inaturalist.org/photos/38258258) · [More views](https://www.inaturalist.org/taxa/42058) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S06.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ear flick | 120° fan · 18-stud radius | A four-hit acrobatic string: flip kick, spinning heel, a thrown baton that ricochets back, a handspring finisher. Each hit lands on a radar ring 10 tall that shows the target's outline in green. |
| E | Lv 1 | Blind fury | Disc · 16-stud radius | It closes its eyes. A radar pulse 28 tall sweeps the disc and every enemy lights up as a green wireframe. It strikes all of them in one blur, a strike line joining each to the next. |
| F | Lv 1 | Ricochet baton | Disc · 14-stud radius | A baton bounces from enemy to enemy off invisible angles, each bounce a ring burst 12 tall, and returns to the paw. |
| R | Lv 3 | Sound map | Lane · 18 × 36 studs | One sharp bark. The fan turns to a dark radar screen, and weak points pin onto every enemy in it. Marks. |
| Q | Lv 5 | World on fire | Disc · 20-stud radius | The world goes black. Only radar remains: the field redrawn as glowing green-amber outlines, rings sweeping out from the fox 45 tall. Every enemy's weak point burns bright. The fox crosses the field in one unbroken acrobatic run, a dozen strikes, each a white flash on the black. Sight returns and every strike lands at once. |

**Evolution art.** At levels 3–4, a single green radar ring leaves the ears and paints one glowing weak point. At level 5, three radar sweeps spread from the ears and a green strike line joins every lit weak point.

<a id="s07"></a>

### S07 · Switchstep

**Paired spatial transfers.** Nightcrawler is the power reference. Teleportation gives a movement distinct departure and arrival points. A gecko can stick to distant surfaces with the same four toe pads. The pads are paired entrances and exits for short spatial transfers. [Character source](https://cdn.marvel.com/u/prod/marvel/i/pdf/MMRPG_XMen97_20240517.pdf)

**Model.** 2.0 × 1.8 × 3.5 studs, width × height × length. Flattened head, splayed hands with three broad visible pad groups, zigzag tail making up 40% of length. Olive matte skin, saffron tail chevrons, teal rubbery pads with a chalk-white outside edge. IK-ready forefeet and segmented tail. Put origin just past the leading palm's center pad. Raise the palm toward camera and see the pads separately at icon size.

**Anatomy.** Four legs. Low, splayed shoulder and hip pairs, separated left and right, all four feet visible, continuous tail. Keep toe groups connected to their own hands. Tokay Gecko (*Gekko gecko*), (c) Bernard DUPONT, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/356069249) · [More views](https://www.inaturalist.org/taxa/34615) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S07.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Pad sweep | 120° fan · 18-stud radius | The lifted palm prints a fan of short-lived spatial folds that shut outward in sequence. |
| E | Lv 1 | Switchback spool | Lane · 18 × 36 studs | Two offset lanes are stitched into one broad zigzag route. the gecko blinks between ends as the seams close. |
| F | Lv 1 | Swap print | Disc · 14-stud radius | Two pad-shaped rifts exchange positions inside the marked disc and the entire disc ripples. |
| R | Lv 3 | Upside step | Disc · 16-stud radius | A ceiling-side fold briefly appears over the field, then transfers a broad impact to the ground. |
| Q | Lv 5 | Four-corner transit | Disc · 21-stud radius | Four splayed pad anchors outline a transit field. A single closing seam traverses all four corners. |

**Evolution art.** At levels 3–4, a mint spatial slit opens beneath the lifted palm. At level 5, a second slit receives a spray of displaced air from the first. Both seams stay open around a dark center.

<a id="s08"></a>

### S08 · Rivetclaw

**Impact absorption in riveted armor.** Bishop is the power reference. Incoming energy can be absorbed, stored and redirected. The badger catches impacts in riveted forearm armor. Its planted stance lets the player read the moment the metal gives that energy back. [Character source](https://www.marvel.com/characters/bishop-lucas-bishop)

**Model.** 2.5 × 2.2 × 3.3 studs, width × height × length. Front-heavy wedge, two broad shoulder shells, short head between them. Each armored forepaw is 1.4× a hind paw's width. Graphite fur with ivory face stripes, worn pewter shoulders and restrained brass rivets. Wrist bones drive the paired forepaw plates. Project from the leading plate. In a crouched bracing pose the muzzle extends past both shoulders.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. European Badger (*Meles meles*), (c) caroline legg, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/187833913) · [More views](https://www.inaturalist.org/taxa/855297) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S08.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Rivet jab | 120° fan · 18-stud radius | The foreplate dents, then springs flat and throws stored force across its face. |
| E | Lv 1 | Pile-driver wave | Lane · 18 × 36 studs | Rows of brass rivets depress in sequence and drive a segmented slab through the lane. |
| F | Lv 1 | Catch and set | Disc · 14-stud radius | The plates clamp inward, then a stored impact opens under every enemy in the marked disc. |
| R | Lv 3 | Reverse peen | Lane · 16 × 32 studs | A visibly dented strip reforms from its far end and pushes a reverse wave back toward the paw. |
| Q | Lv 5 | Pressure vessel | Disc · 21-stud radius | Both shoulders unload their stored force in concentric expanding steel-colored fronts. |

**Evolution art.** At levels 3–4, one rivet on the leading foreplate releases a compact amber pressure lip. At level 5, three overlapping hammered fronts ripple away from the loaded wrist, flattening as they travel.

<a id="s09"></a>

### S09 · Frostveil

**Heat extraction.** Killer Frost is the power reference. Drawing heat out of the surroundings feeds the character's cold powers. Pull warm color toward the fox’s paws as frost spreads away. That exchange makes heat extraction visible even before the ground changes. [Character source](https://www.dc.com/characters/killer-frost)

**Model.** 2.1 × 2.9 × 3.7 studs, width × height × length. Wedge head, long lower legs, broad tapered brush filling the rear 40%. Raised ears and low tail create opposing triangles. Blue-gray fur, ivory throat, frosted ends on ears and brush. Keep a dark line across the upper muzzle. Upper jaw drives a forward breath socket. Animate the tail away from the muzzle on the wind-up. In a three-quarter portrait the tail tip has sky behind it.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Arctic Fox (*Vulpes lagopus*), (c) Emma, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/388749029) · [More views](https://www.inaturalist.org/taxa/233598) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S09.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Frost fang | Disc · 13-stud radius | A cold breath seed drains heat from a whole landing patch. Frost reaches its rim before the white plume fades. |
| E | Lv 1 | Glacier veil | Disc · 16-stud radius | A curtain of cold descends through an aimed patch and repeatedly frosts eligible enemies inside. |
| F | Lv 1 | Cold sink | Lane · 18 × 36 studs | A strip goes pale as heat streams back toward the muzzle. Each crossed hull takes the lane hit. |
| R | Lv 3 | White breath | 120° fan · 20-stud radius | The fox exhales one broad fan, then the visible ice lace fractures across the same footprint. |
| Q | Lv 5 | Heat eclipse | Disc · 21-stud radius | A dark thermal center pulls color from the field before a tall crown of ice collapses outward. |

**Evolution art.** At levels 3–4, heat shimmer draws inward toward one forepaw as a pale frost edge grows. At level 5, a low cobalt wedge drinks in three amber heat wisps and leaves a fan of white frost.

<a id="s10"></a>

### S10 · Voltquill

**Electromagnetic quill induction.** Magneto is the power reference. Magnetic fields can move and arrange metal from a distance. Each quill behaves as a separate magnetic conductor. The direction the quills lean tells the player where the next sheet of filings will run. [Character source](https://cdn.marvel.com/u/prod/marvel/i/pdf/MMRPG_MarvelRivals_20241220.pdf)

**Model.** 2.8 × 2.6 × 3.0 studs, width × height × length. Compact egg torso, tiny paws and three staggered rows of broad quill blades. Two longest outer quills overhang the shoulders by 0.3. Espresso body, slate quills with yellow metal tips. Separate the tip from the back with one pale band. Bone the fan in left, center and right groups. Arc between the outside tips. Check the two outer endpoints remain distinct during the recoil from a rear view.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. North American Porcupine (*Erethizon dorsatum*), (c) Silas Wareham, some rights reserved (CC BY-NC), uploaded by Silas Wareham. [Selected photograph](https://www.inaturalist.org/photos/688667600) · [More views](https://www.inaturalist.org/taxa/44026) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S10.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Static quill | Disc · 13-stud radius | Outer quills charge a local field. A bright discharge crosses the entire struck patch. |
| E | Lv 1 | Arc volley | Lane · 18 × 36 studs | A staggered row of quill conductors fills the lane with parallel current sheets. |
| F | Lv 1 | Induction bed | Disc · 15-stud radius | Alternating outer quills reverse the field and lift bright iron filings through the occupied disc. |
| R | Lv 3 | Opposed poles | Lane · 20 × 40 studs | Two banks of quills spark from opposite sides of the lane, closing the space between them. |
| Q | Lv 5 | Faraday fan | Disc · 21-stud radius | The fan raises a ribbed cage around the area. Current washes across its interior in two pulses. |

**Evolution art.** At levels 3–4, a blue induction filament bridges two adjacent quill tips. At level 5, a curved sheet of filings aligns across three quills, with an arc visible between the rows.

<a id="s11"></a>

### S11 · Fogglass

**Optical fog lenses.** Mysterio is the power reference. Stage illusion changes what an observer thinks is physically present. The frog inflates its cheek sacs into optical lenses. A doubled horizon or an enemy silhouette slipping out of register makes the illusion readable. [Character source](https://www.marvel.com/comics/issue/79484/AMAZING_MARY_JANE_1)

**Model.** 2.4 × 1.9 × 2.3 studs, width × height × length. Low broad head, compressed thighs and two cheek spheres, each 0.42 diameter at rest. Cheek radius grows by a third on the cast pose. Soft gray-green skin, amber irises and smoky pale-green cheek membranes supported by an opaque rim. Throat and separate cheek controls. Socket on the forward cheek between rim and lip. Inflate the cheeks and verify both eyes and toe pads stay clear.

**Anatomy.** Tailless adult, two slender forearms and two strong folded hind legs. Show both knees, both long rear feet and two smaller front hands. stagger the far side. Gray Treefrog (*Dryophytes versicolor*), (c) Todd Pierson, some rights reserved (CC BY-NC-SA). [Selected photograph](https://www.inaturalist.org/photos/40622) · [More views](https://www.inaturalist.org/taxa/1668923) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S11.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Cheek pop | Disc · 13-stud radius | An inflated cheek releases a hollow lens. It magnifies the ground patch, then shatters across it. |
| E | Lv 1 | Fogbank roll | Lane · 18 × 36 studs | Cloud lenses overlap down the lane, briefly producing duplicate silhouettes before each lens pops. |
| F | Lv 1 | False shore | 120° fan · 18-stud radius | The frog projects a false horizon over the fan and peels the optical layer toward the viewer. |
| R | Lv 3 | Double exposure | Disc · 16-stud radius | Two images of the target area slide apart and snap back into register for a field hit. |
| Q | Lv 5 | Hall of dew | Disc · 20-stud radius | Six lens walls rotate around the disc. Their combined image collapses through everyone inside. |

**Evolution art.** At levels 3–4, one smoky convex lens lifts off the cheek and bends a reflected line. At level 5, three translucent dew lenses slide out of register, splitting a single highlight into false images.

<a id="s12"></a>

### S12 · Shellsling

**Thrown shield.** Recast on 28 November (was Tideshell); the earlier atlas power was *Hydraulic displacement*. **Hook: the shield.** Its shell is a thrown shield that always comes back. Each ricochet before it returns adds damage to the catch. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 2.6 × 2.0 × 3.0 studs, width × height × length. Low domed shell, a central boat-shaped keel, tapered head. Make front shell edge about 0.35 thick, visibly deeper than the skirt around the legs. Muted blue-green scutes, navy keel, brass binding on the front lip and pale throat. Shell stays rigid above independent neck and leg joints. Emitter at the center of the front rim. Bracing lowers the hull while the feet remain visible beneath it.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Use short turtle limbs, webbed feet, rigid carapace, neck and short tail. Diamondback Terrapin (*Malaclemys terrapin*), (c) Janet Wright, some rights reserved (CC BY-NC), uploaded by Janet Wright. [Selected photograph](https://www.inaturalist.org/photos/47064077) · [More views](https://www.inaturalist.org/taxa/39836) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S12.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Shell bash | 120° fan · 18-stud radius | Three shield blows: a backhand, a rim strike, an overhead slam that rings like a gong and throws a shock disc 10 tall. |
| E | Lv 1 | Ricochet throw | Disc · 17-stud radius | The shell flies as a spinning disc with a light trail, banks off five points down the lane, each bank a ring burst 20 tall, and curves home. |
| F | Lv 1 | Shell slide | Lane · 16 × 32 studs | It drops onto its shell and rides it down the lane like a sled, sparks pouring off the rim. Push. |
| R | Lv 3 | Hold the line | Lane · 20 × 40 studs | It plants the shell edge-down. A hemisphere of force 24 tall blooms from it. Guard. The dome bursts outward. |
| Q | Lv 5 | Shell game | Disc · 21-stud radius | It throws the shell straight up. It splits into seven. They come down ricocheting off each other and off the field's edge in a storm of spinning discs 40 studs high, light trails weaving a cage. They merge back into one shell 30 across that falls flat on the centre. Stun. |

**Evolution art.** At levels 3–4, the shell leaves the back as one spinning amber disc with a short star-white trail. At level 5, the thrown shell banks off two points, each bank a white ring burst, and curves home on a gold light trail.

<a id="s13"></a>

### S13 · Haildrum

**Percussive vibration through solids.** Quake is the power reference. Directed seismic vibration travels through physical material. A woodpecker already tests a solid surface with its beak. Here the strike sends a readable vibration through the material under an entire group. [Character source](https://www.marvel.com/watch/digital-series/marvel-101/agent-daisy-johnson-marvel-101)

**Model.** 1.8 × 3.0 × 2.3 studs, width × height × length. Upright tapering torso, diagonal wedge crest and straight chisel beak about 45% of head length. Two large toe groups grip at rest. Dark blue feather mantle, cream cheek, frost-blue beak ridges and one muted coral crest face. Hinge head at neck base and place origin at beak tip. At the bottom of the peck, tip passes the chest and feet; keep the raised diagonal crest in the portrait.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Pileated Woodpecker (*Dryocopus pileatus*), (c) Joshlaymon, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/168915535) · [More views](https://www.inaturalist.org/taxa/17855) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S13.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Chisel tap | 120° fan · 18-stud radius | A peck sends ripples along the ground grain in a wide fan. |
| E | Lv 1 | Hollow roll | Lane · 18 × 36 studs | Three pecks drive separate traveling ridges through one length of ground, fastest ridge last. |
| F | Lv 1 | Sounding bore | Disc · 14-stud radius | The beak sounds a buried cavity. Its traced rim collapses inward after the return echo. |
| R | Lv 3 | Heartwood beat | Disc · 16-stud radius | Two perpendicular sets of grain lines lift and fall beneath the whole disc. |
| Q | Lv 5 | Fault drum | Lane · 22 × 44 studs | Closely spaced pecks release a rolling corrugation that sweeps the entire broad corridor. |

**Evolution art.** At levels 3–4, two fine woodgrain ripples vibrate at the beak tip. At level 5, an off-center fan of woodgrain fronts splits along a vibrating seam.

<a id="s14"></a>

### S14 · Skyrush

**Elastic airfoils.** Plastic Man is the power reference. A body can stretch, flatten and reshape itself while staying connected. The long ferret tail stretches into an elastic airfoil. Bending it stores tension and releasing it changes the shape of the moving air. [Character source](https://www.dc.com/characters/plastic-man)

**Model.** 1.7 × 1.8 × 3.7 studs, width × height × length. Elongated capsule torso, small rounded ears and a blade-like upright tail vane taking the final quarter of body length. Silver-fawn coat with a dark face mask and graduated turquoise along the vane edge. Two flexible spine sections and three tail bones. Put origin at tail-fin tip. On the snap, arc beside the avatar-side shoulder and check the fin never cuts through the ears.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. European Polecat (*Mustela putorius*), (c) Cloudtail the Snow Leopard, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/189056705) · [More views](https://www.inaturalist.org/taxa/41812) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S14.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Vane cut | 120° fan · 18-stud radius | The blade tail stretches beyond its normal reach, bends into a bow, then sweeps the fan on recoil. |
| E | Lv 1 | Silver slipstream | Lane · 18 × 36 studs | A stretched ribbon of air bows down the lane and snaps back through it. |
| F | Lv 1 | Sling loop | Disc · 14-stud radius | The vane lassos the perimeter in air, then releases the tension through the enclosed disc. |
| R | Lv 3 | Elastic turn | 120° fan · 20-stud radius | The ferret arches its spine and whips a long airfoil through two adjacent sectors. |
| Q | Lv 5 | Snap sail | Lane · 22 × 44 studs | An inflated sail of air stalls over the lane, then turns edge-on and sweeps its entire width. |

**Evolution art.** At levels 3–4, the tail vane stretches a fine airfoil and then lets its far edge curl. At level 5, two counterwound elastic airfoils roll apart while their tips stay visibly connected.

<a id="s15"></a>

### S15 · Coilcrest

**Converts crest vibration into light.** Dazzler is the power reference. Sound energy can be converted into visible light. A vibrating bead inside the crest converts a mechanical note to light. The opening crest controls the width of the projected color. [Character source](https://www.marvel.com/characters/dazzler-alison-blaire)

**Model.** 1.9 × 3.3 × 2.4 studs, width × height × length. Pear chest, hooked bill and a looping crest around a central bead. Crest occupies top third of height. Chalk-cream feathers, black bill, brushed copper crest with a lemon bead suspended inside. Servo-like crest bones unwind separately from head turn. Release at the coil tip. With wings folded the central bead and coil gap remain readable at 48 px.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Sulphur-crested Cockatoo (*Cacatua galerita*), (c) Austen Armstrong, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/508608907) · [More views](https://www.inaturalist.org/taxa/116834) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S15.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Crest spark | 120° fan · 18-stud radius | A crest click becomes a broad wedge of lemon light projected from the bead. |
| E | Lv 1 | Coil discharge | Lane · 18 × 36 studs | Successive crest turns convert a rising note into moving bands of light across the lane. |
| F | Lv 1 | Pitch prism | Disc · 14-stud radius | A rising trill splits into colored planes that fill a disc one pitch at a time. |
| R | Lv 3 | Daybreak chord | 120° fan · 20-stud radius | Three crest notes merge into one broad fan of white light with separated color edges. |
| Q | Lv 5 | Aftertone | Disc · 21-stud radius | The bead falls silent as stored light blooms across the field in three delayed exposures. |

**Evolution art.** At levels 3–4, the vibrating crest releases a small ribbon of warm light. At level 5, a crest-shaped sheet of light unrolls in separate gold and red bands.

<a id="s16"></a>

### S16 · Verdigris

**Accelerated patination.** Metamorpho is the power reference. The body can take on different material forms. The newt changes the surface state of droplets from fresh copper to verdigris. The advancing color boundary shows exactly where the transformation has reached. [Character source](https://www.dc.com/characters/metamorpho)

**Model.** 2.0 × 1.9 × 3.6 studs, width × height × length. Tapering lizard body, low dorsal sail and two fore-neck gill fans, each about half the head width. Patinated teal skin, dark dorsal ridge and brushed copper gill fins against cream throat skin. Separate jaw and gill fan joints. Left/right vent attachments feed a centered release ahead of the neck. Turn 30° and flex so the near fan still clears the forelimb.

**Anatomy.** Four legs. Low, splayed shoulder and hip pairs, separated left and right, all four feet visible, continuous tail. Keep toe groups connected to their own hands. Triturus cristatus (*Triturus cristatus*), (c) Frederic Griesbaum, some rights reserved (CC BY-NC), uploaded by Frederic Griesbaum. [Selected photograph](https://www.inaturalist.org/photos/604580707) · [More views](https://www.inaturalist.org/taxa/1629145) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S16.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Gill spit | Disc · 13-stud radius | A bead from the forward vent spreads an oxidized skin across its landing patch. |
| E | Lv 1 | Patina tide | Lane · 18 × 36 studs | The gills exhale a copper-green sheet. Its changing surface travels through the entire lane. |
| F | Lv 1 | Verdant film | Disc · 14-stud radius | A thin deposited film cracks visibly from the edges inward and pulses under every occupant. |
| R | Lv 3 | Tarnish reversal | 120° fan · 20-stud radius | The near gill strips patina back across a fan, exposing a bright moving metal face. |
| Q | Lv 5 | Copper winter | Disc · 21-stud radius | Successive copper, teal and chalk surfaces form across one large patch and slough away. |

**Evolution art.** At levels 3–4, one copper droplet blooms green from the edge inward. At level 5, three wet scallops change from fresh copper to chalky verdigris along the moving edge.

<a id="s17"></a>

### S17 · Breakwater

**Force fields.** Recast on 28 November; the earlier atlas power was *Breakwater pressure barriers*. **Hook: force fields.** It shapes invisible force that shows as rippling glass. Fields it leaves standing block enemy shots for the team. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 3](../production/pet-ability-overhaul/roster-3-energy-and-blasts.md)

**Model.** 2.9 × 2.8 × 3.4 studs, width × height × length. Broad seal-like shoulders, short rear flippers, paired tusks with a clear 0.55 gap at their narrowest. A blunt brow frames the tusks. Cool umber hide, pale whisker pads, porcelain tusks with sea-green protective bands at the roots. Neck and jaw articulate independently. Center the shield origin in front of both tusks. When leaning forward verify both tips clear the floor.

**Anatomy.** Two foreflippers at the chest, two paired hind flippers at the rear, small tail between hind flippers. Show both foreflippers and both rear flippers on a staggered three-quarter silhouette. Walrus (*Odobenus rosmarus*), (c) Charles Young, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/65857) · [More views](https://www.inaturalist.org/taxa/41766) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S17.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tusk brace | 120° fan · 18-stud radius | Three shoves. Each throws a flat pane of force 12 tall that slides forward and shatters. The third stays as a barrier. |
| E | Lv 1 | Bubble burst | Disc · 17-stud radius | A force bubble forms small at the caster's chest and expands to 28 tall, pushing everything out with it. Push. It pops with a ring. |
| F | Lv 1 | Battering pane | Lane · 18 × 36 studs | A slab of force 20 wide hangs over the lane and hammers down three times, far, middle, near. |
| R | Lv 3 | Containment | Disc · 16-stud radius | A sphere of force closes around the pack and lifts it 10 studs. Stun. The sphere squeezes and drops them. |
| Q | Lv 5 | Pressure dome | 120° fan · 24-stud radius | A dome of force 50 tall closes over the field, visible only as light bending on its surface. Inside it a second, smaller dome grows from the centre. Everything between the two is pressed against the outer wall, flattened like a pressed flower, floor bricks peeling up. The inner dome touches the outer and both shatter into falling panes. |

**Evolution art.** At levels 3–4, a small pane of rippling sea-glass force stands in front of the tusks. At level 5, a force bubble swells from the chest into a sea-glass dome crossed by ivory ripple lines.

<a id="s18"></a>

### S18 · Glassbolt

**Refractive cutting planes.** John Stewart is the power reference. A Green Lantern ring gives designed structures physical form. The mantis’s translucent foreblades act like two movable prisms. Crossing or uncrossing them redirects the two cutting planes. [Character source](https://www.dc.com/characters/john-stewart)

**Model.** 2.2 × 3.2 × 2.8 studs, width × height × length. Triangular head, narrow thorax and two folded angular forearms with long clear blades. Each forearm extends to about head height at rest. Jade chitin, deep green flex joints, pale glass blade faces inside opaque amber rims. Separate shoulder, elbow and scythe-tip bones per arm. Origin at leading inner wrist. In the silhouette pose keep head visible in the opening between the forearms.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. The raptorial forearms ARE the first pair of legs. Add only four slender walking legs. total six. European Mantis (*Mantis religiosa*), (c) Ryszard, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/180063407) · [More views](https://www.inaturalist.org/taxa/53905) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S18.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Sickle snap | 120° fan · 18-stud radius | Clear forearm blades cross and project a sheet of amber-edged shear through a fan. |
| E | Lv 1 | Glass circuit | Lane · 18 × 36 studs | Light reflects internally between the blades, drawing a broad zigzag cutting plane down the lane. |
| F | Lv 1 | Critical angle | Disc · 14-stud radius | The mantis changes one wrist angle. A floating sheet turns and sweeps the entire disc. |
| R | Lv 3 | Double bevel | 120° fan · 20-stud radius | Two broad refracted planes cross in sequence and leave a clean gap above the floor. |
| Q | Lv 5 | Total reflection | Lane · 22 × 44 studs | Multiple internal reflections build one wide sheet between the scythes, then the sheet travels intact. |

**Evolution art.** At levels 3–4, the scythe face throws a small amber plane beyond the blade. At level 5, paired cutting planes refract through each other and leave a broad, angular glass wake.

<a id="s19"></a>

### S19 · Snowlens

**Optical concentration of cold.** Captain Cold is the power reference. A device can project cold and freeze material into obstacles. The owl’s eye rims are a focusing device. Frost first appears at the optical waist, then expands into the area beyond. [Character source](https://www.dc.com/characters/captain-cold)

**Model.** 2.2 × 2.7 × 1.9 studs, width × height × length. Round head above a compact tapered body, two raised lens discs filling two-thirds of head width. Break the brow at the bridge. Snow-colored feathers, charcoal stone lens rings and cold-blue irises. Dark tips outline the folded wings. One head yaw control and paired eye attachments. Shared origin just forward of disc centers. At 48 px each lens needs its own ring and pupil.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Boreal Owl (*Aegolius funereus*), (c) Геннадий, some rights reserved (CC BY-NC), uploaded by Геннадий. [Selected photograph](https://www.inaturalist.org/photos/43710040) · [More views](https://www.inaturalist.org/taxa/20359) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S19.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Lens shard | Disc · 13-stud radius | The owl focuses cold into a landing disc. Its soft edge sharpens until the whole area flashes. |
| E | Lv 1 | Snow focus | Disc · 16-stud radius | Two lens images align over the chosen point and a circular bank of frost comes into focus. |
| F | Lv 1 | Defocus | 120° fan · 18-stud radius | The eye lenses widen and turn a thin focal point into a broad frost fan. |
| R | Lv 3 | Parallax frost | Lane · 18 × 36 studs | The two eyes cast offset frost strips that slide together across a full lane. |
| Q | Lv 5 | Diopter field | Disc · 21-stud radius | Three concentric focal planes descend at different speeds and freeze through the field in sequence. |

**Evolution art.** At levels 3–4, a short blue focus cone condenses frost at its waist. At level 5, two lenses pinch a single broad sheet of cold into a fan of ice crystals.

<a id="s20"></a>

### S20 · Rainlope

**Localized monsoon control.** Storm is the power reference. Weather control brings wind, moisture and atmospheric charge into play. The gazelle tilts its swept horns to gather or part a local rain front. Slanted drops make its change of direction visible. [Character source](https://www.marvel.com/characters/storm)

**Model.** 1.9 × 3.5 × 3.3 studs, width × height × length. Lean barrel on narrow ankles, paired swept horns and one scarf-shaped mane. Horns reach about one third of the pose height. Tawny hide, black ankle bands, dark blue mane with a pale rain stripe and satin gray horn ridges. Separate horn pair on neck, flexible mane bones. Socket follows the forward horn arc on a dip. In a running profile the mane flows above the legs and below the horn tips.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Thomson's Gazelle (*Eudorcas thomsonii*), (c) Bob, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/70540735) · [More views](https://www.inaturalist.org/taxa/74321) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S20.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Rain stride | 120° fan · 18-stud radius | A dipped horn combs falling rain into a wide running fan. |
| E | Lv 1 | Monsoon spindle | Lane · 18 × 36 studs | The gazelle bends a curtain of rain around its horns and rolls that curtain along its path. |
| F | Lv 1 | Cloudburst step | Disc · 15-stud radius | A hoof plant lifts a patch of vapor. It falls back as one dense circular shower. |
| R | Lv 3 | Crossing squalls | Disc · 17-stud radius | Two slanting rain fronts traverse the same large patch from different bearings. |
| Q | Lv 5 | Season break | 120° fan · 24-stud radius | A moving monsoon wall passes through the broad fan, pauses as fine drizzle, then sweeps back. |

**Evolution art.** At levels 3–4, a strand of rain bends around the forward horn. At level 5, two ribbons of monsoon cloud converge into a slanting curtain of rain.

<a id="s21"></a>

### S21 · Cragfist

**Rock stress storage.** Quake is the power reference. Directed seismic vibration travels through physical material. A wombat’s broad digging forelimbs become stores of rock stress. Opening the knuckles lets the ground shear a moment after contact. [Character source](https://www.marvel.com/watch/digital-series/marvel-101/agent-daisy-johnson-marvel-101)

**Model.** 2.7 × 2.1 × 3.1 studs, width × height × length. Stocky low barrel, small round ears, square wrist mantles. Each forearm is twice the thickness of its rear ankle. Ochre fur, dark basalt knuckles with pale stone fracture marks and cream nose bridge. Rig the stone shells rigid to wrists. Set the socket ahead of the leading knuckle. Side view of the jab must show claw, muzzle and trailing wrist on separate contours.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Bare-nosed Wombat (*Vombatus ursinus*), (c) Dean Hester, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/586427647) · [More views](https://www.inaturalist.org/taxa/43009) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S21.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Basalt jab | 120° fan · 18-stud radius | Knuckle cracks brighten and unload stored strain as a low fan. |
| E | Lv 1 | Crag press | Lane · 18 × 36 studs | A basalt layer slides under the lane and heaves upward in sections. |
| F | Lv 1 | Load point | Disc · 14-stud radius | The paws load opposite sides of a slab until the whole marked disc buckles. |
| R | Lv 3 | Shear bed | Lane · 20 × 40 studs | Two strata slide sideways past each other across the lane. |
| Q | Lv 5 | Mountain release | Disc · 21-stud radius | Three buried stress rings lift as terraces, then fall flat through the field. |

**Evolution art.** At levels 3–4, one pale stress crack opens beyond the leading knuckles. At level 5, two slate slabs tilt apart under stored pressure, spilling a wedge of ochre chips.

<a id="s22"></a>

### S22 · Clocktide

**Local time offsets.** The Flash is the power reference. Super-speed changes the relationship between movement, momentum and time. The cricket’s wingbeats get briefly ahead of or behind local time. A second motion trace shows which strike is waiting to catch up. [Character source](https://www.dc.com/characters/the-flash)

**Model.** 2.0 × 2.5 × 3.0 studs, width × height × length. Oval thorax, two large dial-shaped thighs, a pair of overlapping ridge-backed wing covers. Rear legs project 0.45 above the back. Green-black chitin, bronze thigh dials and blue enamel ridges on the wing covers. Rig rear hocks and split the covers at the thorax. Origin sits at the meeting of the raised stridulating ridges. Show the contact in profile while keeping a dial exposed.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. One pair of massive jumping hind legs flanks two smaller pairs. two antennae. European Field Cricket (*Gryllus campestris*), (c) Ryszard, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/157317382) · [More views](https://www.inaturalist.org/taxa/71248) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S22.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ridge scrape | 120° fan · 18-stud radius | The cricket plays a scrape twice, with the second wave arriving before the first fades. |
| E | Lv 1 | Clockwork peal | Disc · 16-stud radius | The thigh dials hold three vibration fronts at the rim and let them traverse the field in quick succession. |
| F | Lv 1 | Skipped beat | Lane · 16 × 32 studs | One section of time vanishes and a broad ripple jumps to the far end, then sweeps back. |
| R | Lv 3 | Borrowed second | Disc · 15-stud radius | A hovering dial hand sweeps the disc slowly, then the same field repeats at twice the speed. |
| Q | Lv 5 | Midnight backlog | Disc · 21-stud radius | Stored beats hang motionless around the perimeter until the wing files release the whole sequence. |

**Evolution art.** At levels 3–4, a tiny offset afterimage lags behind the vibrating wing case. At level 5, three staggered wingbeat traces slip out of time and rejoin at one bright seam.

<a id="s23"></a>

### S23 · Cloudseed

**Instant seed-cloud growth.** Swamp Thing is the power reference. Plants can extend and move under a single will. The salamander carries seed pods on its back. Moisture from the skin starts a rapidly growing cloud of seeds and shoots. [Character source](https://www.dc.com/characters/swamp-thing)

**Model.** 2.2 × 1.9 × 3.5 studs, width × height × length. Smooth tapering body, broad tail and three rounded seed-gill lobes on each side. Big lobe diameter roughly 0.4. Cream underside, slate-lavender back, soft white gill pods with yellow-green pores. Three-bone tail, gill bases on the neck. Socket at front pod's outer pore. Open the pods in sequence and keep a strip of neck visible between pod and foreleg.

**Anatomy.** Four legs. Low, splayed shoulder and hip pairs, separated left and right, all four feet visible, continuous tail. Keep toe groups connected to their own hands. Spotted Salamander (*Ambystoma maculatum*), (c) Robert Dobbs, some rights reserved (CC BY-NC), uploaded by Robert Dobbs. [Selected photograph](https://www.inaturalist.org/photos/86183826) · [More views](https://www.inaturalist.org/taxa/26790) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S23.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Pod bead | Disc · 13-stud radius | A gill pod deposits seed mist that erupts into a broad cushion of shoots. |
| E | Lv 1 | Cloudseed bank | Lane · 18 × 36 studs | A cloud rolls ahead while soft roots lift the lane behind its advancing edge. |
| F | Lv 1 | Floating nursery | Disc · 15-stud radius | Three suspended pods seed a shared patch. A single canopy rises across it. |
| R | Lv 3 | Germination front | 120° fan · 20-stud radius | The neck fans open in sequence and drive a widening bloom through the fan. |
| Q | Lv 5 | Season in a breath | Disc · 21-stud radius | A full canopy sprouts, flowers and sheds a heavy seed shower across the same disc. |

**Evolution art.** At levels 3–4, a yellow-green seed escapes the first white pod. At level 5, three lavender seed puffs open and send connected green shoots along a broad edge.

<a id="s24"></a>

### S24 · Starglide

**Cosmic surfer.** Recast on 28 November (was Floeglide); the earlier atlas power was *Creates and tips suspended ice shelves*. **Hook: the board.** It rides a floe-shaped board of cosmic silver. It never touches the ground, and speed built up on the board adds to its next blast. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 3](../production/pet-ability-overhaul/roster-3-energy-and-blasts.md)

**Model.** 2.0 × 2.6 × 2.1 studs, width × height × length. Barrel belly, triangular deep bill and two stepped wing shelves. Bill depth is about half the head height, full wingspan 3.6. Black wing backs, chalk belly, orange-and-teal bill and a solid navy rim below ice-blue shelves. Wing elbow and shelf tip joints. Origin rides the leading wing edge. During the low glide the bill clears the wing shelf and the tucked feet stay inside the silhouette.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Atlantic Puffin (*Fratercula arctica*), (c) Paul Pratt, some rights reserved (CC BY-NC), uploaded by Paul Pratt. [Selected photograph](https://www.inaturalist.org/photos/90318491) · [More views](https://www.inaturalist.org/taxa/4504) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S24.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Board cut | 120° fan · 18-stud radius | Three carving passes. The board's edge draws a silver arc 10 tall on each. The finisher is a kick-flip that sends the board spinning out and back. |
| E | Lv 1 | Star surf | Lane · 18 × 36 studs | It climbs a wave of starlight 25 studs up and rides it down the lane. The wave is 22 tall with a galaxy turning inside it. Launch. |
| F | Lv 1 | Board toss | Disc · 14-stud radius | It leaps off. The board flies the lane alone as a silver blade and returns under its feet. |
| R | Lv 3 | Cosmic blast | 120° fan · 20-stud radius | Both wings forward. A wide cone of silver-violet energy 18 tall with star specks streaming through it. |
| Q | Lv 5 | Herald's run | Disc · 21-stud radius | The sky opens to deep space. The puffin drops in from orbit on its board, a silver streak with a trail across the stars. It carves a figure eight through the field at blinding speed, the trail hanging behind it as a ribbon 30 tall. It stops dead at the centre, raises a wing, and the whole ribbon detonates in sequence. |

**Evolution art.** At levels 3–4, a silver floe board slides under the feet with a short violet star trail. At level 5, the board rides a curling wave of starlight with a galaxy turning inside it.

<a id="s25"></a>

### S25 · Stormnet

**Conducting web tension.** Spider-Man is the power reference. Webbing can be laid between surfaces and pulled under tension. An eight-legged spider can maintain several anchors at once. Pulling one line sends stress through the whole web and across everyone standing in it. [Character source](https://www.marvel.com/characters/spider-man-peter-parker)

**Model.** 3.2 × 2.1 × 2.8 studs, width × height × length. Separate head-thorax and raised domed abdomen, eight splayed legs and a net-shaped rear crest. Abdomen occupies roughly half the body length. Blue-black chitin, slate leg joints; three connected brass threads pick out the dorsal net. Four paired leg chains. Put the front emission guide between the forelegs and flex the rear net at release. Front pose keeps the guide visible and all eight legs off the muzzle line.

**Anatomy.** Eight walking legs in four pairs attached to the cephalothorax, 4 individually traceable feet each side, all 8 terminal points separate. two short pedipalps near mouth, smaller than any leg. Compact abdomen behind. A high oblique top view can separate all eight legs. preserve an appealing face. Yellow Garden Spider (*Argiope aurantia*), (c) Patrick Coin, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/102387595) · [More views](https://www.inaturalist.org/taxa/67707) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S25.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Thread zap | 120° fan · 18-stud radius | Tension travels along a cast web fan, pulsing every cell it crosses. |
| E | Lv 1 | Storm lattice | Disc · 17-stud radius | The spider anchors a conductive web around the field and plucks it from the forelegs. The whole net pulses. |
| F | Lv 1 | Trip mesh | Lane · 18 × 36 studs | A drawn web strip springs upright like a broad curtain across the lane. |
| R | Lv 3 | Slack line | Disc · 16-stud radius | The net falls slack, then all radial threads pull taut through the occupied field. |
| Q | Lv 5 | Canopy snare | Disc · 21-stud radius | A high web canopy lowers onto the footprint, then releases stored tension in widening rings. |

**Evolution art.** At levels 3–4, a taut diagonal thread bends adjacent web strands under load. At level 5, an asymmetrical web pulls tight from three anchor points and sends a luminous tension wave down its strands.

<a id="s26"></a>

### S26 · Zephyroo

**Redirects momentum in midair.** The Flash is the power reference. Super-speed changes the relationship between movement, momentum and time. The jerboa changes momentum between takeoff and landing. A bend in the visible wake tells the player which way the stored jump will turn. [Character source](https://www.dc.com/characters/the-flash)

**Model.** 1.7 × 3.1 × 3.0 studs, width × height × length. Upright seed-shaped body, long folded hind feet and balancing tassel tail. Hind feet are 1.8× the head length. Pale cinnamon fur, ivory chest, dark tail tuft and sea-green streaks along heel plates. Separate pelvis and long hocks, tail counterweights the jump. Emitter at forward-launched heel. In the suspended pose, both feet and the tuft silhouette separately.

**Anatomy.** Two small forepaws and two elongated hind legs with long hind feet. One balancing tufted tail, eyes and nose high. Show both tiny forelimbs separately and both folded hind hocks. Lesser Egyptian Jerboa (*Jaculus jaculus*), (c) animalita, some rights reserved (CC BY-NC), uploaded by animalita. [Selected photograph](https://www.inaturalist.org/photos/10364628) · [More views](https://www.inaturalist.org/taxa/43906) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S26.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tassel kick | 120° fan · 18-stud radius | The jerboa changes direction at the top of its jump and throws momentum across the fan. |
| E | Lv 1 | Zephyr vault | Lane · 18 × 36 studs | Two leaps leave vaulted air fronts that spring down along the same broad corridor. |
| F | Lv 1 | Dead stop | Disc · 14-stud radius | The body halts in midair and sheds its remaining speed into a circular ground burst. |
| R | Lv 3 | Heel transfer | 120° fan · 20-stud radius | The two hind feet exchange momentum and send offset fronts across the fan. |
| Q | Lv 5 | Zero-gravity hop | Disc · 21-stud radius | Three suspended landings cross the field, then a final downward pulse fills the entire disc. |

**Evolution art.** At levels 3–4, a mint wake bends sharply at the heel as momentum turns. At level 5, two crossing jump wakes meet at a sharp midair change of direction.

<a id="s27"></a>

### S27 · Deepcall

**Sea-beast summoner.** Recast on 28 November (was Hollowbell); the earlier atlas power was *Acoustic depth sounding*. **Hook: king of the deep.** It calls sea creatures out of the floor as if it were ocean. Each call stays for a second hit when it dives back. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 11.2 × 14.4 × 20 studs, width × height × length: a huge whale, about twice the avatar's height and 3.6 times its height in length ([size by species](#size-by-species)). Bulb forehead, tapering barrel and flared bell-shaped tail, with a tail notch one third of fluke width. Indigo hide, cream underjaw and warm metallic lip around the tail's flare. A narrow pale circle surrounds the blowhole. Float on a shallow water ribbon; flex two tail segments. Blowhole socket tilts forward with the head's nod. The pulse must clear the forehead and show the fluke notch in three-quarter view.

**Anatomy.** Two pectoral flippers total. A single horizontal tail fluke with two lobes, a central notch and a narrow tailstock. No hind legs, fish tail, or extra flippers. Humpback body with long pectoral flippers, small dorsal hump. Humpback Whale (*Megaptera novaeangliae*), (c) Wayne and Pam Osborn, some rights reserved (CC BY-NC), uploaded by Wayne and Pam Osborn. [Selected photograph](https://www.inaturalist.org/photos/255461843) · [More views](https://www.inaturalist.org/taxa/41566) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S27.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tide call | 120° fan · 18-stud radius | Three calls. A spectral swordfish spears through, a giant crab claw snaps shut 12 tall, then a tail fluke slaps down for the finisher. |
| E | Lv 1 | Shark run | Disc · 16-stud radius | Six spectral sharks 14 long breach along the lane in a line, jaws open, each one arcing 20 studs out of the floor and back in. |
| F | Lv 1 | Whirlpool | Lane · 18 × 36 studs | The floor turns to dark water and spins. Pull and Slow. |
| R | Lv 3 | Sea wall | Disc · 17-stud radius | A ring of giant kelp and coral 26 tall bursts up at radius 14 to 24 around the caster and sways. Guard inside. |
| Q | Lv 5 | Release the deep | Disc · 21-stud radius | The field becomes open sea under a dimmed sky. A shadow passes beneath, bigger than the field. Eight tentacles 50 tall rise around the rim. The kraken's head breaks the surface at the centre, 30 across, and the tentacles slam inward. A whale breaches over all of it and lands on the kraken. Two hits. 5 s. |

**Evolution art.** At levels 3–4, one spectral shark fin cuts up out of the floor beside the whale. At level 5, a row of spectral sharks breaches in deep blue arcs under a gold trident glint.

<a id="s28"></a>

### S28 · Inkwake

**Manipulates ink shadows.** Cloak is the power reference. Darkforce gives a shadow substance, depth and a spatial boundary. The octopus feeds a living shadow through its siphon. Opening the eight arms determines whether it spreads flat or hangs as an ink curtain. [Character source](https://www.marvel.com/articles/comics/darkforce-dimension-energy-users-explained)

**Model.** 3.0 × 2.7 × 3.2 studs, width × height × length. Hood-shaped mantle above eight curling arms. Keep four pairs visually grouped with the two front tips sweeping 0.4 past the head. Dark plum upper mantle, sea-green arm interiors and pale suckers widening near animal midline. Eight short flexible chains and a separately aimable siphon under the forward eye line. Fold arms aside at release so the siphon is visible from front and above.

**Anatomy.** Exactly eight muscular arms in four pairs radiate from one central crown beneath the mantle. each has one traceable attachment and one separately spaced tip, no cutoffs or branching. Use a slightly elevated fan arrangement and do not overlap the arm tips. Common Octopus (*Octopus vulgaris*), (c) Susanne Spindler, some rights reserved (CC BY-NC-ND), uploaded by Susanne Spindler. [Selected photograph](https://www.inaturalist.org/photos/166419253) · [More views](https://www.inaturalist.org/taxa/49315) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S28.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Siphon drop | Disc · 13-stud radius | One ink bead opens into a broad patch of thick shadow at contact. |
| E | Lv 1 | Brine curtain | Lane · 18 × 36 studs | The siphon unfolds a moving shadow curtain with gaps between its folds. Each fold sweeps the lane. |
| F | Lv 1 | Undertint | Disc · 15-stud radius | The octopus draws eight dark arms of ink inward from the field edge, compressing the whole patch. |
| R | Lv 3 | Negative tide | 120° fan · 20-stud radius | The siphon reverses flow and pulls a veil of darkness back through the fan. |
| Q | Lv 5 | Midnight mantle | Disc · 21-stud radius | A mantle-shaped shadow canopy descends and presses through every occupied part of the disc. |

**Evolution art.** At levels 3–4, a dense ink droplet lengthens as its shadow spreads. At level 5, a broad ink curtain hangs in three translucent folds with a dark moving lower edge.

<a id="s29"></a>

### S29 · Whiteout

**Snow afterimages.** Multiple Man is the power reference. Copies of a single body can act at different positions. The lynx sheds copies made of snow at earlier footfalls. Their delayed movements turn a single pounce into staggered attacks over open ground. [Character source](https://www.marvel.com/characters/multiple-man)

**Model.** 2.1 × 2.9 × 3.3 studs, width × height × length. Compact long-legged cat, wide cheek ruff and two dark ear tufts. Each tuft projects 0.45 above its ear. Frost-gray coat, bright off-white ruff, dark navy tufts and pale-blue wristguard. Forelimb sweep drives a claw-line emitter. In a turning lunge, keep the short tail and both tall tufts visible from behind; portrait near paw stays below eyes.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Canada Lynx (*Lynx canadensis*), (c) Albert, some rights reserved (CC BY-NC), uploaded by Albert. [Selected photograph](https://www.inaturalist.org/photos/22782432) · [More views](https://www.inaturalist.org/taxa/41974) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S29.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Rime rake | 120° fan · 18-stud radius | Two brief snow doubles flank the lynx and rake a single wide fan together. |
| E | Lv 1 | Whiteout rake | Disc · 16-stud radius | Four displaced silhouettes race across a white field and their rakes comb the entire patch. |
| F | Lv 1 | False spoor | Lane · 18 × 36 studs | Prints laid by the doubles flare from back to front through the lane. |
| R | Lv 3 | Twin blind | 120° fan · 20-stud radius | Two snow copies spring from opposite fan edges and sweep toward the middle. |
| Q | Lv 5 | Vanishing pride | Disc · 21-stud radius | A ring of snow doubles converges, dissolving into one broad whiteout at center. |

**Evolution art.** At levels 3–4, one pale snow duplicate lags a fraction behind the striking paw. At level 5, three overlapping snow afterimages break apart into powder at different moments.

<a id="s30"></a>

### S30 · Macewing

**Winged warrior with a mace.** Recast on 28 November (was Downburst); the earlier atlas power was *Vertical air pressure control*. **Hook: winged warrior.** It fights with a gold mace it carries in its talons. Hits from above crit, so every move ends higher than it started. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.8 × 2.6 × 2.5 studs, width × height × length. Muscular wedge chest, short hooked bill, broad wedge tail. Extended wingspan 4.1, deep shoulder-to-elbow segment. Slate shoulder feathers, ivory throat and dark wing fingers tipped ochre. Paired emission points along wing elbows converge under chest on double downstroke. Stage wings at different heights in the icon so the hooked bill remains outlined.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Peregrine Falcon (*Falco peregrinus*), (c) Shirley Zundell, some rights reserved (CC BY), uploaded by Shirley Zundell. [Selected photograph](https://www.inaturalist.org/photos/17316283) · [More views](https://www.inaturalist.org/taxa/4647) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S30.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Mace swing | 120° fan · 18-stud radius | Three heavy swings, left, right, overhead. Each trails a gold arc 12 tall and lands with a dented shock plate. |
| E | Lv 1 | Stoop | Disc · 17-stud radius | It climbs out of view and comes down the lane wings folded, mace forward, a sonic cone trailing. A trench of flattened floor follows it. |
| F | Lv 1 | Mace throw | Lane · 18 × 36 studs | The mace flies end over end down the lane and back to the talons, each turn a gold ring. |
| R | Lv 3 | Wing buffet | Disc · 16-stud radius | Wings snap open to 24 across. A wall of wind and feathers throws the fan back. Push. |
| Q | Lv 5 | Hammer of the sky | Disc · 21-stud radius | It flies straight up through the clouds, which part in a ring. The mace grows as it falls back: 10 long, 20, 40, glowing gold-white, a meteor trail behind it. The falcon rides it down. Impact crater radius 30, a ring of gold shock 25 tall rolling to the edge, feathers falling for seconds after. |

**Evolution art.** At levels 3–4, the gold mace swings from the talons with one bright arc. At level 5, the mace comes down through nested gold crescents onto a dented shock plate, feathers trailing.

<a id="s31"></a>

### S31 · Blueflash

**Delayed flashes of stored light.** Jubilee is the power reference. Explosive light can be placed and discharged in bursts. The firefly places flashes that mature on different beats. Its lantern dims after each placement so a waiting flash looks different from a spent one. [Character source](https://cdn.marvel.com/u/prod/marvel/i/pdf/MMRPG_XMen97_20240520.pdf)

**Model.** 1.8 × 2.0 × 3.0 studs, width × height × length. Dark domed wing covers, small bead head, pear-shaped rear lantern filling the last third. Add two short forward antennae. Ink-blue carapace, pale-blue frosted lantern with a solid navy hinge ring and fine cream antenna tips. Split elytra and pivot abdomen aside. Emitter at the rear lens aims past the flank. In a forward cast the turned lantern has line of sight and the wings leave the head readable.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. Common Eastern Firefly (*Photinus pyralis*), (c) Katja Schulz, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/4202184) · [More views](https://www.inaturalist.org/taxa/129350) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S31.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Lantern snap | Disc · 13-stud radius | A single floating spark blooms into a large flash centered at its release point. |
| E | Lv 1 | Beacon rail | Lane · 18 × 36 studs | The lantern leaves a row of suspended lights. They flare in sequence from rear to front across a broad strip. |
| F | Lv 1 | Blackout blink | Disc · 14-stud radius | The lantern cuts out. A single afterimage swells across the patch one beat later. |
| R | Lv 3 | Double exposure flash | 120° fan · 20-stud radius | Two staggered flash fans reveal successive silhouettes of the same moving area. |
| Q | Lv 5 | Night display | Disc · 21-stud radius | Clusters of small light seeds burst at different heights over one shared large field. |

**Evolution art.** At levels 3–4, blue light swells beneath the lantern rim and hangs briefly in the air. At level 5, a chain of separate pale-blue flashes blooms outward at different delays, leaving the lantern readable.

<a id="s32"></a>

### S32 · Faultline

**Redirects buried fault lines.** Quake is the power reference. Directed seismic vibration travels through physical material. The mole’s shovel paws choose the direction of a buried fault. The floor slips along that line before the fracture surfaces elsewhere. [Character source](https://www.marvel.com/watch/digital-series/marvel-101/agent-daisy-johnson-marvel-101)

**Model.** 2.5 × 1.9 × 3.0 studs, width × height × length. Rounded mole body and two broad shovel forearms, one split ridge over the back. Palms each about 0.75 wide. Cocoa fur, dusty slate wrist paddles, amber fault seam and muted rose nose. Palms fan on wrist joints, socket at center of striking palm. At impact show the flat palm face and nose above it, with ground clearance behind the elbow.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. European Mole (*Talpa europaea*), (c) Bogdan V. Kryzhatyuk, some rights reserved (CC BY-NC-SA), uploaded by Bogdan V. Kryzhatyuk. [Selected photograph](https://www.inaturalist.org/photos/79276172) · [More views](https://www.inaturalist.org/taxa/46970) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S32.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Shovel slap | 120° fan · 18-stud radius | A spread palm shoves an underground fracture through the whole fan. |
| E | Lv 1 | Fault shove | Lane · 18 × 36 studs | A fault travels downrange and raises both sides of the lane as it passes. |
| F | Lv 1 | Blind tunnel | Disc · 14-stud radius | A burrowing pressure trace travels unseen to the marked field and breaks the surface together. |
| R | Lv 3 | Offset fault | Lane · 20 × 40 studs | Two banks of ground slide in opposite directions, exposing a broad moving amber seam. |
| Q | Lv 5 | Epicenter | Disc · 21-stud radius | The mole strikes with both palms and a buried rupture returns as three widening surface waves. |

**Evolution art.** At levels 3–4, an amber fault lights along the edge of the shovel paw. At level 5, twin slate lips slip past one another along a branching subterranean seam.

<a id="s33"></a>

### S33 · Cairnshell

**Telekinetic balancing of stone.** Jean Grey is the power reference. Telekinesis supports and moves material without physical contact. Stone tiers float off the tortoise shell under telekinetic restraint. A tilted upper tier calls for a counterweight on the opposite side. [Character source](https://www.marvel.com/characters/phoenix-jean-grey)

**Model.** 2.8 × 2.6 × 3.3 studs, width × height × length. Broad tortoise shell supporting three offset flattened scutes like a cairn. Lowest scute spans 70% of back width; feet stand at four corners. Dusty olive skin, layered gray-blue stone plates with dark gaps and one ivory edge per tier. Shell and stack move as one rigid mass above the leg rig. Project from brass lip above the front shell rim. In a bow the beak and emitter remain below the first stair edge.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Use elephantine tortoise legs, neck, short tail and high shell. Galápagos Giant Tortoise (*Chelonoidis niger*), (c) Juan Arias Bermeo, some rights reserved (CC BY-NC), uploaded by Juan Arias Bermeo. [Selected photograph](https://www.inaturalist.org/photos/108080459) · [More views](https://www.inaturalist.org/taxa/539452) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S33.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Scute drive | 120° fan · 18-stud radius | The lowest cairn stone hovers forward and presses an invisible broad plane into the fan. |
| E | Lv 1 | Cairn circle | Disc · 17-stud radius | Three levitating scutes orbit a marked field, then settle to drive pressure through its interior. |
| F | Lv 1 | Counterweight | Lane · 18 × 36 studs | Lifting the rear stone forces a matched broad stone plane down the lane. |
| R | Lv 3 | Stack collapse | Disc · 16-stud radius | The three stones fall in order through the same large area and return to the shell. |
| Q | Lv 5 | Unbalanced orbit | Disc · 21-stud radius | The cairn tilts, releasing three eccentric stone orbits that each cross the whole field. |

**Evolution art.** At levels 3–4, a pale stone edge rises and hovers clear of the shell. At level 5, three stone terraces float at opposing angles, balanced around a central pocket of air.

<a id="s34"></a>

### S34 · Bowhorn

**Trick archer.** Recast on 28 November (was Beacorn); the earlier atlas power was *Controls electromagnetic beacons*. **Hook: trick arrows.** Its long horns are a bow's limbs with a string of light between them. Each move fires a different trick arrow, and no two in a row are the same. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.9 × 3.5 × 3.1 studs, width × height × length. Slim tapered chest, long forelegs and two straight banded horns spaced 0.65 apart at the tips. Ears splay to either side. Chestnut back, black lower legs, polished brass horn bands separated by dark horn. Pale turquoise caps carry the brightest value. Head swivel aims the two terminal sockets either side of an axial origin. On recoil the tips remain apart on screen, and sideways ears remain outside the horn pair.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Gemsbok (*Oryx gazella*), (c) dushenkov, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/150081877) · [More views](https://www.inaturalist.org/taxa/42308) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S34.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Quick draw | 120° fan · 18-stud radius | Four shots in a second, each a light arrow with a 12-stud trail. The fourth splits into five in flight. |
| E | Lv 1 | Explosive tip | Lane · 18 × 36 studs | One arrow lobbed high with a blinking red point. It lands and a fireball 28 tall goes up. Launch. |
| F | Lv 1 | Net arrow | Disc · 14-stud radius | The arrow bursts into a net of light that drops over the pack and pins it. Stun. |
| R | Lv 3 | Boxing glove | Disc · 17-stud radius | An arrow with a red glove 8 across on its tip punches the whole lane. Push to the end. |
| Q | Lv 5 | Arrow storm | Disc · 21-stud radius | It rears and fires one arrow into the sky. It bursts at the top into a signal flare. A thousand arrows answer it, falling in a slanted sheet across the whole field for 2 s, each sticking and glowing. The last arrow is 40 long. It hits the centre and every arrow on the field detonates. |

**Evolution art.** At levels 3–4, a string of light draws taut between the horn tips with a red-tipped arrow nocked. At level 5, three trick arrows leave the horn bow at once: a blinking red tip, a net head and a boxing glove.

<a id="s35"></a>

### S35 · Luckdial

**Luck and probability.** Recast on 28 November (was Snowdial); the earlier atlas power was *Indexes and releases stored cold*. **Hook: luck.** A roulette dial spins between its horns on every cast. The number it lands on scales the move from 0.6× to 2×, and a triple seven fires the move twice. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 2.3 × 3.4 × 3.2 studs, width × height × length. Stocky shoulder barrel, short neck and two recurved horns nearly 1.0 across their arc. Three raised rings per horn project above the ear. Charcoal fur and pale beard, blue-gray horn ridges; satin silver inset on the near horn hub. Origin at the cold dial in the horn hub. Turn the head to throw a side-on pulse. At three-quarter view see the aperture inside the curve and a clear gap to the cheek.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Alpine Ibex (*Capra ibex*), (c) Paul Morris, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/169926747) · [More views](https://www.inaturalist.org/taxa/42357) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S35.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Chip flick | 120° fan · 18-stud radius | Three flicks of the horns throw casino chips 3 across that burst in coin sparks 10 tall. The finisher is a pair of dice that tumble and explode. |
| E | Lv 1 | Loaded dice | Disc · 16-stud radius | Two dice 14 across fall from the sky and bounce twice. The total shown is the number of blasts that follow. |
| F | Lv 1 | Wild card | Lane · 18 × 36 studs | A fan of seven playing cards 12 tall flies the lane edge-on. One of them is always the ace and hits triple. |
| R | Lv 3 | Jinx | Disc · 17-stud radius | A black cat's-paw sigil lands on the disc. Marked enemies' next attack misses and hits their neighbours. |
| Q | Lv 5 | Jackpot | Disc · 21-stud radius | A slot machine 50 tall, all brass and lights, slams down behind the caster. The reels spin for 1.2 s and stop one by one with a bell each. Whatever lines up pours out of it across the field: a flood of gold coins, a rain of anvils, or three giant sevens that fall like pillars. Every outcome covers the whole field. Three matching reels add a second pull. |

**Evolution art.** At levels 3–4, a small roulette dial spins between the horns, its brass pointer ticking. At level 5, the dial lands on triple seven and two red dice tumble out of a burst of brass chips.

<a id="s36"></a>

### S36 · Sirocco

**Controls granular flow.** Sandman is the power reference. A body made of sand can separate, flow and reassemble into a new shape. The roadrunner’s strides lift sand, steer its flow and pack it into a moving dune. Loose grains show the change from carrying to releasing. [Character source](https://www.marvel.com/characters/sandman-william-baker/in-comics)

**Model.** 1.7 × 2.8 × 3.6 studs, width × height × length. Sloped dash-shaped body, swept crown feathers and long fan tail. Tail accounts for about 40% of length, feet have long distinct toes. Warm sand feathers, deep umber fan tips and a cyan stripe along outside shin. Keep bright heel spur small. Running hips and independent toe roll; kick from outside heel socket. A passing foot can cross under the body without striking the low tail fan in the run cycle.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Greater Roadrunner (*Geococcyx californianus*), (c) MarvalPhotography19, some rights reserved (CC BY), uploaded by MarvalPhotography19. [Selected photograph](https://www.inaturalist.org/photos/243403713) · [More views](https://www.inaturalist.org/taxa/1986) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S36.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Spur kick | 120° fan · 18-stud radius | A heel spur shears a fan of loose sand into a low sheet. |
| E | Lv 1 | Sirocco wheel | Lane · 18 × 36 studs | A rotating sand wheel travels down the lane, shedding broad ridges at ground level. |
| F | Lv 1 | Granular sink | Disc · 14-stud radius | Sand loosens across a marked patch and packs hard again under every occupant. |
| R | Lv 3 | Dune exchange | Lane · 20 × 40 studs | Two low dunes trade places and sweep the entire corridor in opposite directions. |
| Q | Lv 5 | Hourglass run | Disc · 21-stud radius | The bird drains a shallow sand basin and refills it through an overhead curtain. |

**Evolution art.** At levels 3–4, a curved spray of sand leaves the rear heel. At level 5, a sunlit dune rolls forward and breaks into two long trails of individual grains.

<a id="s37"></a>

### S37 · Atlasback

**Deployable load-bearing armor.** Blue Beetle is the power reference. An adaptive scarab suit deploys physical armor and tools. The beetle’s shell and spade horn form a deployable load-bearing structure. Each brace takes weight before the next one opens. [Character source](https://www.dc.com/characters/blue-beetle)

**Model.** 2.6 × 2.2 × 3.1 studs, width × height × length. Domed back with two wing cases, six outward feet, broad spade horn protruding 0.6 ahead of brow. Keep the underside of the horn visibly concave. Patinated bronze cases with a matte ink relief pattern, darker belly and burnished spade lip. Split elytra at middle seam, bind spade to head. Socket lies along its leading tip. In frontal charge the nose tips forward without burying the spade in the floor.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. One central spade horn attached to the head. Two hard wing covers meet along one seam. Giant Hercules Beetles (*Dynastes hercules*), (c) TOUROULT Julien, some rights reserved (CC BY), uploaded by TOUROULT Julien. [Selected photograph](https://www.inaturalist.org/photos/18333696) · [More views](https://www.inaturalist.org/taxa/1502695) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S37.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Spade nudge | 120° fan · 18-stud radius | The head horn pries up linked bronze panels across a wide fan. |
| E | Lv 1 | Atlas heave | Lane · 18 × 36 studs | The wing cases split to deploy a broad lifting surface that rolls the length of the corridor. |
| F | Lv 1 | False floor | Disc · 14-stud radius | A concealed plate spreads beneath the field and tilts upward in one motion. |
| R | Lv 3 | Cantilever | 120° fan · 20-stud radius | Three linked armor sections unfold from the horn into a sweeping lever. |
| Q | Lv 5 | Shoulder the sky | Disc · 21-stud radius | Six supports brace around the field before a single roof plate descends across it. |

**Evolution art.** At levels 3–4, a bronze load-bearing lip extends past the horn. At level 5, a sequence of interlocking bronze shell segments unfolds into a heavy cantilever.

<a id="s38"></a>

### S38 · Chimecrest

**Transforms pendant tones into visible strokes.** Dazzler is the power reference. Sound energy can be converted into visible light. Each throat pendant sounds a different tone. The crane writes that tone through the air as a visible stroke whose width follows the note. [Character source](https://www.marvel.com/characters/dazzler-alison-blaire)

**Model.** 1.8 × 3.5 × 2.7 studs, width × height × length. Upright long-legged body and S-neck with three pendant throat plates. Beak projects about 0.6 beyond face. Pearl feathers, rust-orange crown, weathered brass pendants over a charcoal throat patch. Three neck controls and separate throat-plate swing. Center the source at the front pendant. Open the beak above it; check the nearest pendant clears the chest during a dip.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Red-crowned Crane (*Grus japonensis*), (c) Christoph Moning, some rights reserved (CC BY), uploaded by Christoph Moning. [Selected photograph](https://www.inaturalist.org/photos/102480851) · [More views](https://www.inaturalist.org/taxa/39) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S38.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Pendant tap | 120° fan · 18-stud radius | One throat plate swings and its note paints a wide pearl arc. |
| E | Lv 1 | Three-chime peal | Disc · 16-stud radius | Three swinging pendants paint distinct arcs at different heights before they sweep the same ground patch. |
| F | Lv 1 | Silent brush | Lane · 18 × 36 studs | The crane traces a translucent stroke with its neck and makes it flash across the lane on the next note. |
| R | Lv 3 | Bell crossing | 120° fan · 20-stud radius | Two different pitches paint transverse sheets that cross the fan one after another. |
| Q | Lv 5 | Calligraphy of sound | Disc · 21-stud radius | The neck draws a continuous luminous stroke around the field. The final pendant makes the whole surface ring. |

**Evolution art.** At levels 3–4, one throat pendant sends a fine brass stroke of light forward. At level 5, three stroke widths overlap as the pendant tones become a broad fan of calligraphic light.

<a id="s39"></a>

### S39 · Jadestance

**Chi martial artist.** Recast on 28 November (was Reedveil); the earlier atlas power was *Living reed filters*. **Hook: stances.** It holds a martial stance between moves. Each second held builds chi, shown as a rising jade aura, and full chi doubles the next strike's reach. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.8 × 3.4 × 2.9 studs, width × height × length. Slim body, long beak, hunched neck and three reed-shaped plumes shielding each shoulder sac. The folded neck forms a distinct S silhouette. Gray-green outer feathers, cream underneck, olive shoulder sac with a wet dark edge and a warm horn-color beak. Swell the sac, extend neck and emit from beak. At full extension the beak points past the near folded wing and the shoulder reeds stay within the portrait crop.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Grey Heron (*Ardea cinerea*), (c) Victor, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/105024965) · [More views](https://www.inaturalist.org/taxa/4954) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S39.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Heron form | Disc · 13-stud radius | A four-strike form: beak jab, wing chop, sweeping leg, rising knee. Each strike throws a jade after-image of the limb 10 tall. |
| E | Lv 1 | Thousand beaks | Lane · 18 × 36 studs | Its neck blurs. A hundred jade beak strikes fill the lane in a second as a wall of after-images 22 tall. |
| F | Lv 1 | One-inch wing | Disc · 14-stud radius | It rests a wingtip on the air and holds for half a second. A point-blank shock sphere 16 tall. Push, far. |
| R | Lv 3 | Crane's balance | 120° fan · 20-stud radius | It rises on one leg and turns once with both wings out. A ring of chi 44 across sweeps at head height. |
| Q | Lv 5 | Jade dragon | Disc · 21-stud radius | It sinks into a deep stance and its aura climbs to 40 tall. The aura takes the shape of a dragon coiled around it, scales and whiskers drawn in jade light. It punches. The dragon uncoils down the lane, 100 long, roaring, jaws open, and bites down at the far end. |

**Evolution art.** At levels 3–4, a thin jade chi aura rises off the held stance. At level 5, a wall of jade beak after-images fans forward from the neck between ink-grey brush strokes.

<a id="s40"></a>

### S40 · Shifttail

**Beast forms.** Recast on 28 November (was Vanetail); the earlier atlas power was *Steers wakes by yawing its tail vane*. **Hook: beast forms.** It shifts into a different animal for every move, each one green-tinted and keeping its own tail. Using four different forms in a row unlocks a fifth strike. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 1.8 × 1.9 × 3.5 studs, width × height × length. Low tapered torso, round ears and a broad thin blade on the tail end. Make the vane roughly twice as deep as the tail shaft. Cinnamon coat, charcoal feet and dark-teal vane with one pale leading stripe. Two spine controls and three tail controls. Cast from the vane's swept tip. Turn across the rear of the body and verify the vane is outside the spine silhouette when it fires.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Indian Grey Mongoose (*Urva edwardsii*), no rights reserved, uploaded by Subash Jeyan. [Selected photograph](https://www.inaturalist.org/photos/31256883) · [More views](https://www.inaturalist.org/taxa/925977) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S40.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Quick change | 120° fan · 18-stud radius | Four hits, four forms: a cat's swipe, a ram's butt, a kangaroo's kick, a crocodile's tail whip 14 long. |
| E | Lv 1 | Rhino rush | Lane · 18 × 36 studs | It becomes a rhino 16 tall mid-stride and ploughs the lane, turning back into a mongoose at the far end. Push. |
| F | Lv 1 | Hawk form | Disc · 14-stud radius | It becomes a hawk, climbs and strafes with talons out. |
| R | Lv 3 | Gorilla slam | 120° fan · 20-stud radius | It becomes a gorilla 18 tall and brings both fists down. Launch. |
| Q | Lv 5 | Apex form | Lane · 22 × 44 studs | It shifts faster and faster: wolf, bear, elephant, each bigger. It settles on a tyrannosaur 50 tall. It roars, and the roar is a shock ring. It stomps across the field twice, each footfall a crater, and sweeps its tail through a full circle. It shrinks back to a mongoose sitting in the last footprint. |

**Evolution art.** At levels 3–4, a green-tinted rhino horn silhouette forms over the snout. At level 5, rhino, hawk and gorilla silhouettes flash in sequence along one green slash, each keeping the mongoose tail.

<a id="s41"></a>

### S41 · Moonphase

**Intangibility.** Recast on 28 November (was Moontide); the earlier atlas power was *Shapes water with lunar tides*. **Hook: intangible.** It can turn to mist-silver and pass through anything. Passing through an enemy chills it. Slow. Turning solid inside its space is a heavy hit. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 3.5 × 1.5 × 3.6 studs, width × height × length. Low diamond body, broad crescent fin edges, twin nose lobes. Lobe gap 0.45, tapered tail starts behind the wide center. Midnight-blue upper skin, pearl underside and silver edges on nose fins, pale-teal water ribbon below. Root floats 0.75 off ground. Both fins flex in two segments. Socket centered in front of nose-lobe gap. Bank without dipping solid fin tips through the ground.

**Anatomy.** Two broad pectoral fins fused into a disc, paired small pelvic fins near the tail base, one long whip tail. Show the unbroken left and right disc edges, both eyes, and complete tail. No legs. Manta has two rolled cephalic lobes at the mouth. Oceanic Manta Ray (*Mobula birostris*), (c) Programa Marino del Golfo de California, some rights reserved (CC BY-NC), uploaded by Programa Marino del Golfo de California. [Selected photograph](https://www.inaturalist.org/photos/33852153) · [More views](https://www.inaturalist.org/taxa/623966) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S41.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ghost glide | 120° fan · 18-stud radius | Three slow glides straight through the pack. A silver after-image marks each path and solidifies into a blade 12 tall. |
| E | Lv 1 | Solid again | Disc · 17-stud radius | It sinks through the floor. Five ghost mantas rise through the enemies from below and turn solid at once. Launch. |
| F | Lv 1 | Phase wall | Lane · 18 × 36 studs | A sheet of silver mist 20 tall slides down the lane. Everything it touches flickers transparent, then snaps back with a jolt. Stun. |
| R | Lv 3 | Reach through | Disc · 16-stud radius | A giant ghostly wingtip reaches up through the floor, closes on the pack and drags it under to the waist. Pull. |
| Q | Lv 5 | The other side | Disc · 21-stud radius | A full moon rises and the whole field fades to silver glass: floor, walls and enemies all see-through, outlines only. The manta swims through them freely, a pale shape passing through bodies, and each one it crosses turns a little more solid white. It surfaces through the moon's reflection. The world snaps back to solid and everything it touched shatters outward. |

**Evolution art.** At levels 3–4, the near wing turns to mist-silver and a pale ghost edge trails it. At level 5, five ghost mantas rise through a moonlit disc and snap solid on the same frame.

<a id="s42"></a>

### S42 · Meridart

**Folds distance along a flight path.** Nightcrawler is the power reference. Teleportation gives a movement distinct departure and arrival points. The swallow folds space between two points on its flight path. A missing segment of its gold trail shows where the bird skipped the distance. [Character source](https://cdn.marvel.com/u/prod/marvel/i/pdf/MMRPG_XMen97_20240517.pdf)

**Model.** 1.6 × 2.2 × 2.9 studs, width × height × length. Slender barrel, long pointed wings and deeply cut V tail. Fork extends about one-third of resting length; full span 3.9. Cobalt upper feather, cream belly and a narrow brass-colored stripe splitting down the back into the fork tips. Hinge outer tail feathers independently, emit from the outside tip in a turning pass. At rear 48 px view, both stripes diverge and the background separates the two streamers.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Barn Swallow (*Hirundo rustica*), (c) Ad Konings, some rights reserved (CC BY-NC), uploaded by Ad Konings. [Selected photograph](https://www.inaturalist.org/photos/122469139) · [More views](https://www.inaturalist.org/taxa/11901) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S42.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Fork sweep | 120° fan · 18-stud radius | The tail streamers draw two routes that briefly touch. Air jumps the gap as a wide fan. |
| E | Lv 1 | Meridian gyre | Lane · 18 × 36 studs | The bird folds its outbound and return routes together, sweeping the whole lane on each passage. |
| F | Lv 1 | Short latitude | Disc · 14-stud radius | The two tail tips mark distant points in one disc and fold the ground image between them. |
| R | Lv 3 | Cross meridian | Lane · 20 × 40 studs | Two flight paths intersect and transfer a full-width wake from one to the other. |
| Q | Lv 5 | Pole shift | Disc · 21-stud radius | Four displaced flight paths rotate around the field, then close the distance across its entire interior. |

**Evolution art.** At levels 3–4, a narrow opening appears just past the outside tail streamer. At level 5, two distant openings share one interrupted gold flight trail, with a clear gap between.

<a id="s43"></a>

### S43 · Eclipsa

**Eclipse and shadow boundaries.** Cloak is the power reference. Darkforce gives a shadow substance, depth and a spatial boundary. The ocelot moves the boundary between light and shadow. A passing eclipse changes which edge of the field is bright enough to read. [Character source](https://www.marvel.com/articles/comics/darkforce-dimension-energy-users-explained)

**Model.** 2.0 × 2.7 × 3.4 studs, width × height × length. Bounding cat body, small high ears and a thick counterweight tail. Reserve one whole shoulder panel for the eclipse ring marking. Blue-black coat, muted copper rings on the hindquarters, gunmetal near shoulder with a thin icy crescent. Leave eye line warm cream. Leading wrist carries the shot. Roll that shoulder toward the viewer at wind-up, then rake forward. In portrait both crescent and raised paw are visible with an unobscured muzzle.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Ocelot (*Leopardus pardalis*), (c) kviall, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/608548210) · [More views](https://www.inaturalist.org/taxa/41997) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S43.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Eclipse claw | 120° fan · 18-stud radius | The wrist pulls a crescent of shadow across the broad fan. |
| E | Lv 1 | Crescent fall | Disc · 16-stud radius | The shoulder marking occludes an imagined light over the field. A moving penumbra sweeps the floor twice. |
| F | Lv 1 | Umbra edge | Lane · 18 × 36 studs | A long hard shadow cuts across the lane, followed by its softer trailing edge. |
| R | Lv 3 | Ring contact | Disc · 17-stud radius | Two discs of shadow overlap, then diverge to sweep the full marked patch. |
| Q | Lv 5 | Totality | Disc · 21-stud radius | The eclipse closes over the entire field. A bright return stroke traces outward as the light reappears. |

**Evolution art.** At levels 3–4, a thin crescent of exposed light forms beside the paw. At level 5, a dark eclipse sweeps through overlapping light slivers and reverses their bright edges.

<a id="s44"></a>

### S44 · Zenith

**The paragon: flight, strength, heat vision, freeze breath.** Recast on 28 November; the earlier atlas power was *Throws calls along a water surface*. **Hook: the paragon.** It has the classic set: flight, strength, heat vision and freezing breath. Each power used charges the others, shown as a chest emblem filling. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 2.0 × 2.6 × 3.0 studs, width × height × length. Low oval floating body, straight upright neck and narrow pointed bill. Three throat rings span half the visible neck height. Navy lacquer-like back feathers, ivory ring banding over charcoal throat, cold gray bill. Float above a compact ribbon with folded feet. Neck extends and beak releases sound forward. At mouth-open pose the lower beak clears all three throat rings.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Common Loon (*Gavia immer*), (c) Matt Felperin, some rights reserved (CC BY), uploaded by Matt Felperin. [Selected photograph](https://www.inaturalist.org/photos/401884218) · [More views](https://www.inaturalist.org/taxa/4626) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S44.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | One-two | 120° fan · 18-stud radius | Three flying punches. Each lands with a comic-book impact star 10 tall. The finisher is an uppercut that carries it 15 studs up. |
| E | Lv 1 | Heat vision | Disc · 16-stud radius | Twin red beams from its eyes sweep the lane from near to far. The floor behind them glows, then erupts in a line 20 tall. |
| F | Lv 1 | Freeze breath | Lane · 18 × 36 studs | A cone of white breath 18 tall. Enemies frost over. Freeze. |
| R | Lv 3 | Lift and throw | 120° fan · 20-stud radius | It rips a chunk of floor 20 across out of the ground, flies up with it and throws it down. |
| Q | Lv 5 | From orbit | Disc · 21-stud radius | It shoots straight up and is gone. The camera follows the sky. A point of light appears, red-hot, re-entry flames around it. It comes down fist first at meteor speed. The impact frame is white. Crater radius 32, a shock ring 30 tall, and the loon standing in the middle with its cape of water still settling. |

**Evolution art.** At levels 3–4, twin red heat-vision beams leave the eyes for a short sweep. At level 5, red heat beams, a blue freeze breath and a gold chest emblem fire together in one paragon pose.

<a id="s45"></a>

### S45 · Starlace

**Stores current in a dorsal relay.** Black Lightning is the power reference. Electrical charge and electromagnetic fields can be controlled deliberately. Five dorsal nodes pass current forward along the eel. Their sequential glow shows the difference between a charging relay and the released field. [Character source](https://www.dc.com/characters/black-lightning)

**Model.** 1.7 × 1.8 × 4.4 studs, width × height × length. Slender S-curve, broad head and tapered ribbon tail. Five raised nodes run along the dorsal line at alternating heights. Deep violet skin with muted silver speckles. Make node bases dark and crowns pale yellow. Keep the jaw edge matte. Independently bend head, four spine segments and tail. A jaw-tip emitter aims from a stable head as the nodes light in order. In portrait the first node stays behind the face.

**Anatomy.** Single long continuously tapering eel body, no walking legs. Small paired pectoral fins immediately behind the head, continuous dorsal and anal fin joining the tail, no pelvic fins. European Eel (*Anguilla anguilla*), (c) Mattia, some rights reserved (CC BY-NC), uploaded by Mattia. [Selected photograph](https://www.inaturalist.org/photos/21512695) · [More views](https://www.inaturalist.org/taxa/94105) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S45.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Node zap | Lane · 16 × 32 studs | Five real dorsal nodes charge in order and a moving current sheet leaves the jaw. |
| E | Lv 1 | Starlace relay | Disc · 16-stud radius | Nodes seed junctions around the field. A conducting mesh lights between them and energizes its whole interior. |
| F | Lv 1 | Open circuit | 120° fan · 18-stud radius | The eel disconnects its middle node and the released load spreads in a broad fan. |
| R | Lv 3 | Reverse polarity | Lane · 20 × 40 studs | A pulse travels tail to jaw then reverses across the occupied lane. |
| Q | Lv 5 | Constellation circuit | Disc · 21-stud radius | Five junctions describe a shifting network. Each reconnection discharges through the full field. |

**Evolution art.** At levels 3–4, a short contact glow skips between the first dorsal nodes. At level 5, a traveling relay of silver filaments lights each node in turn and releases a broad fan.

<a id="s46"></a>

### S46 · Mendgill

**Regeneration and adaptation.** Recast on 28 November (was Prismotl); the earlier atlas power was *Absorbs and re-emits colored radiance*. **Hook: regrowth.** It heals itself and nearby pets a little with every move. Anything it loses grows back bigger, so its limbs get larger as the fight goes on. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 2.4 × 1.8 × 3.4 studs, width × height × length. Wide smiling head, soft belly and a thick paddle tail. Each side has three gill branches, with the middle branch longest at 0.75. Matte pale apricot skin, dark eyes, cyan-to-rose gill fronds with opaque petal-like masses. Keep neck separate from six controllable gill branches. Shared outward release sits between front gills above the snout. Splay branches and preserve a small gap at each fork.

**Anatomy.** Four legs. Low, splayed shoulder and hip pairs, separated left and right, all four feet visible, continuous tail. Keep toe groups connected to their own hands. Axolotl (*Ambystoma mexicanum*), (c) Seánín Óg, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/87949947) · [More views](https://www.inaturalist.org/taxa/26777) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S46.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tail lash | Disc · 13-stud radius | Three tail whips. The tail detaches on the third, flies as a spinning pink blade 12 long, and a new one grows in before it lands. |
| E | Lv 1 | Overgrowth | Lane · 18 × 36 studs | Its gills branch and keep branching into a coral tree 28 tall that spears up through the disc and crumbles to petals. Heals the team inside. |
| F | Lv 1 | Shed skin | 120° fan · 18-stud radius | It sheds a full copy of itself that runs the lane and bursts in a healing pink cloud 14 tall. |
| R | Lv 3 | Adapt | Disc · 16-stud radius | A ripple of colour runs over its skin and out as a ring. It takes on a hard green shell for 3 s. Guard. |
| Q | Lv 5 | Hydra | Disc · 21-stud radius | It rears and a second head grows beside the first. Then four, then eight, each on a neck 40 long, pink and frilled, rising like a fan over the field. The heads strike down one after another across the whole area. Each one that hits splits into two. Sixteen strike together. They wither to petals that heal the team as they fall. |

**Evolution art.** At levels 3–4, one pink gill branch grows longer around a green regrowth bud. At level 5, the gills branch into a pink coral tree that spears upward and sheds healing petals.

<a id="s47"></a>

### S47 · Sunorbit

**Stores orbital kinetic energy in its mane.** Gambit is the power reference. Kinetic energy can be stored in an object and released later. The bison stores motion in the rotation of its mane. Stopping the head allows the orbital fronts to keep moving across the field. [Character source](https://www.marvel.com/characters/gambit)

**Model.** 2.8 × 3.2 × 3.5 studs, width × height × length. High domed shoulder hump, low head, short sweeping blunt horns. Layer the mane into three concentric plate-like tufts around the brow. Russet fur, espresso hindquarters, satin copper horns and a narrow gold rim across the near mane arc. Chest drives the hump; neck lowers the brow origin between horns. In front three-quarter charge the brow projects beyond the mane while both horn tips clear the floor.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. American Bison (*Bos bison*), (c) Enrique Perez Carrillo, some rights reserved (CC BY-NC), uploaded by Enrique Perez Carrillo. [Selected photograph](https://www.inaturalist.org/photos/23978310) · [More views](https://www.inaturalist.org/taxa/208700) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S47.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Brow jab | 120° fan · 18-stud radius | The copper mane arcs rotate inward and the brow releases a heavy pressure fan. |
| E | Lv 1 | Perihelion surge | Lane · 18 × 36 studs | The outer mane completes one orbit and sends its stored speed down a wide corridor. |
| F | Lv 1 | Aphelion brake | Disc · 14-stud radius | A wide slow orbit collapses at the hooves, driving a low pulse through the disc. |
| R | Lv 3 | Slingshot brow | 120° fan · 20-stud radius | The bison swings its head past the shoulder hump and throws the stored orbit forward. |
| Q | Lv 5 | Three-body pass | Disc · 21-stud radius | Three differently sized orbital fronts sweep the arena patch, crossing only after each has reached the rim. |

**Evolution art.** At levels 3–4, a copper orbit slides forward from the mane. At level 5, two kinetic rims shear past the brow and uncouple into widening arcs.

<a id="s48"></a>

### S48 · Cometrail

**Condenses a comet tail into ice.** Captain Cold is the power reference. A device can project cold and freeze material into obstacles. The stoat lays a cometlike trail of condensed ice behind a quick movement. Its thin tail defines the start of a much broader freezing front. [Character source](https://www.dc.com/characters/captain-cold)

**Model.** 1.6 × 1.9 × 3.6 studs, width × height × length. Narrow low body, tapered muzzle and long pale brush narrowing to a point. Brush length roughly equals the ribcage length. Dark charcoal back, cream throat, frosted silver tail tip and a cold-blue brace on the forward paw. Three spine/tail controls maintain the taper. Release from the lead paw as the tail fans laterally. Keep the bright tail out of the paw's sightline in the strike frame.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Eurasian Stoat (*Mustela erminea*), (c) E. A., some rights reserved (CC BY), uploaded by E. A.. [Selected photograph](https://www.inaturalist.org/photos/114544303) · [More views](https://www.inaturalist.org/taxa/41808) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S48.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Comet paw | 120° fan · 18-stud radius | A swipe turns the tail's vapor trail into a wide fan of fine ice. |
| E | Lv 1 | Comet shower | Disc · 16-stud radius | Three heavy condensation trails fall over the field, each breaking into a broad frost patch. |
| F | Lv 1 | Long tail | Lane · 18 × 36 studs | The stoat races ahead, leaving vapor that freezes progressively down the whole lane. |
| R | Lv 3 | Perigee skip | 120° fan · 20-stud radius | A low tail sweep skips a sheet of ice twice across the fan. |
| Q | Lv 5 | Falling trail | Disc · 21-stud radius | A ring of vapor hangs overhead, then freezes into a descending curtain across the full field. |

**Evolution art.** At levels 3–4, a tapered strand of ice condenses beside the forepaw. At level 5, three silver comet trails thicken from mist into solid blades with separate frost wakes.

<a id="s49"></a>

### S49 · Wrathjaw

**Rage that grows the body.** Recast on 28 November (was Highwater); the earlier atlas power was *Regulates water level with jaw pressure*. **Hook: rage.** A rage meter fills as it takes and deals damage. It grows with the meter, from its normal size up to twice as large, and its moves grow with it. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 2.9 × 2.5 × 3.4 studs, width × height × length. Wide barrel, heavy rectangular lower jaw and a shield-shaped raised back. Jaw depth about 40% of head height. Ears perch above the brow. Muted slate-violet hide with a dark blue back shield, cream inner mouth and polished pale edges along the lip. Mandible hinge and separate nostril flare. Center the shield origin just outside the open mouth plane. In frontal wind-up both eyes remain above the open jaw.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Common Hippopotamus (*Hippopotamus amphibius*), (c) David Renoult, some rights reserved (CC BY-NC), uploaded by David Renoult. [Selected photograph](https://www.inaturalist.org/photos/10173120) · [More views](https://www.inaturalist.org/taxa/42149) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S49.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Smash | 120° fan · 18-stud radius | Three double-fisted ground smashes. Each cracks the floor in a star 20 across and throws bricks 12 high. |
| E | Lv 1 | Thunderclap | Disc · 17-stud radius | It claps its front feet together. A visible shock front 28 tall, a curved wall of compressed air, rolls out across a wide fan. Push. |
| F | Lv 1 | Leap | Lane · 18 × 36 studs | It jumps 40 studs, far too high for its size, and lands. Crater radius 22. Launch. |
| R | Lv 3 | Hurl | Disc · 16-stud radius | It tears a slab of floor 18 across out of the ground and throws it in a high arc. |
| Q | Lv 5 | Strongest there is | Lane · 22 × 44 studs | It roars and swells to 30 tall, purple veins of light across its hide, the floor sinking under its weight. It raises both forefeet as high as they go and the sky above darkens to red. It brings them down. The whole field jumps: every brick lifts 10 studs and falls, in a wave from the centre to the rim. A second smash follows, then a third, each bigger. |

**Evolution art.** At levels 3–4, a purple rage vein lights across the jaw with a small red shock ring. At level 5, a curved red shock front rolls out from the clapped forefeet under purple rage veins.

<a id="s50"></a>

### S50 · Sevenbell

**Thunder weapon.** Recast on 28 November; the earlier atlas power was *Seven tuned resonators*. **Hook: the worthy weapon.** A bell-headed bronze hammer answers its call from the sky. Wherever the hammer lies, lightning strikes it every few seconds. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 3](../production/pet-ability-overhaul/roster-3-energy-and-blasts.md)

**Model.** 2.6 × 3.5 × 3.3 studs, width × height × length. Deep chest on long legs and two sweeping asymmetrical antlers. Model seven bell-shaped solid tips total, four on one antler and three on the other. Deep cedar coat, cream throat, dark satin antlers and subdued bronze tips. Keep the two innermost bells bright. One rigid antler group on the neck plus tip controls for a small ringing swing. Cast from inner crown. Turn three-quarter and count all seven terminal bells in the hero view.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Wapiti (*Cervus canadensis*), (c) Floyd E. Hayes, some rights reserved (CC BY-NC), uploaded by Floyd E. Hayes. [Selected photograph](https://www.inaturalist.org/photos/394812167) · [More views](https://www.inaturalist.org/taxa/204114) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S50.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Hammer swing | 120° fan · 18-stud radius | Three swings of a hammer held in its antlers. Each rings like a bell and throws a blue arc 12 tall with lightning crawling on it. |
| E | Lv 1 | Hammer throw | Disc · 17-stud radius | The hammer flies the lane spinning, lightning trailing in a helix 20 across, and tears back to the antlers. |
| F | Lv 1 | Call it down | Lane · 18 × 36 studs | It lifts the hammer. One bolt 40 tall comes straight down through it into the floor. Stun. |
| R | Lv 3 | Thunder ring | 120° fan · 20-stud radius | It strikes the floor. A ring of seven bolts walks outward in an expanding circle. |
| Q | Lv 5 | God of thunder | Disc · 21-stud radius | Thunderheads pile up from every horizon until the sky is black. The elk rises off the ground, antlers crackling, eyes white. It spins the hammer until it is a disc of light. Seven bolts, each 15 across, strike the field in a ring, one per toll of a great bell. The hammer comes down in the middle with the eighth, and the cloud tears open in a circle above it. |

**Evolution art.** At levels 3–4, a bronze bell-headed hammer spins at the antlers with one blue spark. At level 5, the hammer flies on a blue lightning helix and a bolt from the sky strikes its head.

<a id="s51"></a>

### S51 · Crownfang

**Hypnosis and mind control.** Recast on 28 November; the earlier atlas power was *Builds a field between paired fang electrodes*. **Hook: hypnosis.** Enemies that look at its hood are charmed, shown by spiral eyes. Charmed enemies attack each other, and breaking the charm with a hit deals double. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 2.4 × 3.2 × 3.3 studs, width × height × length. Raised head on a shallow coil, flared crown-shaped hood, two forward fangs. Hood spans 1.8 and retains a visible notch at the top center. Jade belly plates, nearly black back and hood interior, copper edge scales and tiny pale-yellow electrodes on fangs. Weighted coil spline and rigid skull, with hood spread controls. Emit between fang tips. In a forward lunge the lower jaw and the front coil keep daylight between them.

**Anatomy.** A continuous legless body from raised head through hood to tail tip. The hood is expanded neck skin, with a clear central notch. No legs, arms, wings or separate tail appendage. Indian Cobra (*Naja naja*), (c) shajanshaki, some rights reserved (CC BY-NC), uploaded by shajanshaki. [Selected photograph](https://www.inaturalist.org/photos/553532776) · [More views](https://www.inaturalist.org/taxa/53492) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S51.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Swaying strike | 120° fan · 18-stud radius | Three slow sways and a strike. Violet spiral rings 12 tall drift off the hood and burst on contact. |
| E | Lv 1 | Look into my eyes | Lane · 18 × 36 studs | The hood flares. Twin cones of spiral light sweep a wide fan. Every enemy touched turns and attacks its neighbour for 3 s. |
| F | Lv 1 | Sleep | Disc · 14-stud radius | A soft violet pulse. Everything in the disc nods off, shown by drifting Z shapes. Stun, long. Any hit wakes them. |
| R | Lv 3 | Puppet strings | 120° fan · 20-stud radius | Threads of light drop onto the pack and march it into a tight knot. Pull. |
| Q | Lv 5 | All hail the king | Disc · 21-stud radius | A spectral hood 55 tall opens behind it and its eye-spots become two turning spirals that fill the sky. The world tints violet. Every enemy on the field stops, turns to face the cobra and bows. It rises over them. On its hiss they all turn on each other at once, a whole field of mobs trading blows. It snaps the charm and the backlash hits every one of them. |

**Evolution art.** At levels 3–4, a single violet spiral opens in the flared hood. At level 5, twin cones of gold and violet spiral light sweep out from the hood.

<a id="s52"></a>

### S52 · Orbithorn

**Steers orbital planes with a tusk instrument.** Doctor Fate is the power reference. Sorcery makes an external force respond to a deliberate gesture. The narwhal turns the rings around its tusk as a magical instrument. Their crossing planes predict which way the orbital sweep will tilt. [Character source](https://www.dc.com/characters/doctor-fate)

**Model.** 2.0 × 2.1 × 4.3 studs, width × height × length. Rounded forehead, tapered flukes and a long straight tusk. Two narrow orbital bands encircle the middle third of the tusk at different pitches. Blue-gray hide, pearl tusk and burnished brass rings with cool blue inserts. Dark muzzle gives the tusk a clear root. Float with body pitch independent of tail. Tusk-tip socket, separate pivots for rings. At full ring rotation nothing crosses the eyes or extends beyond the emitter.

**Anatomy.** Two pectoral flippers total. A single horizontal tail fluke with two lobes, a central notch and a narrow tailstock. No hind legs, fish tail, or extra flippers. One spiral tusk extending forward and a low dorsal ridge. Narwhal (*Monodon monoceros*), (c) 
пресс-служба ПАО "Газпром нефть", some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/66927345) · [More views](https://www.inaturalist.org/taxa/41459) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S52.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tusk shard | 120° fan · 18-stud radius | The two physical bands aim an orbit of bright fragments through a broad fan. |
| E | Lv 1 | Armillary winter | Disc · 17-stud radius | Crossed orbital planes carry frost around the aimed patch, then tip through its interior. |
| F | Lv 1 | Inclination | Lane · 18 × 36 studs | A moving orbit turns edge-on and sweeps a wide corridor along its tilted axis. |
| R | Lv 3 | Precession | Disc · 17-stud radius | A frost ring changes its axis between sweeps, covering the marked disc from two orientations. |
| Q | Lv 5 | Grand conjunction | Disc · 21-stud radius | Both bands momentarily align with three projected orbits and pull all three through the field. |

**Evolution art.** At levels 3–4, one blue orbital plane tilts about the tusk axis. At level 5, crossed rings rotate on different planes and sweep a fan of starlike dust outward.

<a id="s53"></a>

### S53 · Clearbell

**Invisibility.** Recast on 28 November (was Glassrain); the earlier atlas power was *Changes droplets between fluid and glass*. **Hook: invisible.** It fades from view between moves, shown to its owner as a faint outline. Attacks made from invisibility are ambushes that crit. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 2.6 × 2.8 × 2.6 studs, width × height × length. Faceted bell with a firm lower rim and four grouped tapering tendon bundles. Bell consumes the upper 55% of height. Milky blue dome backed by an opaque inner cap, pale violet core and navy outlines down the tendons. Float 0.6 above the ground root. Flex the bell via two radial controls and trail tendons. Release origin below the underbell, aiming through the front gap; tips remain clear of floor.

**Anatomy.** Moon-jelly reference. Single dome with central oral arms and many short marginal tentacles. design four clearly separated primary oral-arm bundles below the bell and show the short finer fringe along its continuous rim. No eyes, feet or vertebrate limbs. Common Moon Jelly (*Aurelia aurita*), (c) Bianca Bahlert, some rights reserved (CC BY-NC), uploaded by Bianca Bahlert. [Selected photograph](https://www.inaturalist.org/photos/492583365) · [More views](https://www.inaturalist.org/taxa/48328) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S53.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Unseen sting | Disc · 13-stud radius | Four stings from nowhere. Only the tentacle tips flash into view, 10 long, each from a different side. |
| E | Lv 1 | Now you see me | Lane · 18 × 36 studs | Six shimmering outlines appear around the pack. All six sting inward. Five fade. It was the sixth. |
| F | Lv 1 | Vanish | Disc · 14-stud radius | It pops like a bubble in a ring of glitter 14 tall and reappears 20 studs away. Stun on the pop. |
| R | Lv 3 | Invisible wall | 120° fan · 20-stud radius | Something unseen crosses the lane. Only the dust it pushes and the enemies it hits show its shape, 18 tall. |
| Q | Lv 5 | Nothing there | Disc · 21-stud radius | It fades and so does everything it touches: a ripple of invisibility spreads over the whole field until the enemies stand on nothing, in nothing. Stings land from every direction, a hundred violet flashes in 2 s with no source. The field snaps back into view. The jelly is hanging 40 studs up, 30 across, tentacles trailing to the floor, and it drops. |

**Evolution art.** At levels 3–4, the bell fades to a faint violet outline with a shimmer at the rim. At level 5, six shimmering glass outlines ring the jelly and five fade as the real one stings.

<a id="s54"></a>

### S54 · Typhoon

**Harvests lift from different wind layers.** Storm is the power reference. Weather control brings wind, moisture and atmospheric charge into play. The albatross draws lift from air moving at different heights. Opposed ribbons show the shear between the two layers. [Character source](https://www.marvel.com/characters/storm)

**Model.** 2.0 × 2.4 × 2.9 studs, width × height × length. Broad chest, hooked bill and long narrow wings, extended span 4.5. Fan two curled primaries at the end of each wing. Parchment feather body with deep storm-blue wings, dull brass bill and pale gray edges on the hooked primary tips. Two main wing joints plus outer primary control. Swing the outer wing source into the flight line on a bank. Keep the far hooked tip visible behind the head in portrait.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Wandering albatross species complex (*Diomedea exulans*), (c) Tony Palliser, some rights reserved (CC BY-NC), uploaded by Tony Palliser. [Selected photograph](https://www.inaturalist.org/photos/279903914) · [More views](https://www.inaturalist.org/taxa/1528569) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S54.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Primary sweep | 120° fan · 18-stud radius | Curled outer primaries skim a broad layer of air into an ascending fan. |
| E | Lv 1 | Typhoon turn | Lane · 18 × 36 studs | The albatross banks through two wind layers and sheds a rolling wall along the lane. |
| F | Lv 1 | Wind shear | Disc · 14-stud radius | Opposing sheets at two heights slide across the whole field. |
| R | Lv 3 | Dynamic soar | 120° fan · 20-stud radius | The bird trades height for speed and drags a full fan of wind up on the climb. |
| Q | Lv 5 | Eye crossing | Disc · 21-stud radius | The still eye travels over the field between two distinct sweeping eyewalls. |

**Evolution art.** At levels 3–4, one wind ribbon peels off a curled outer primary. At level 5, wind ribbons at different heights spiral around a hollow core and shear apart.

<a id="s55"></a>

### S55 · Lodestar

**Anchors and releases heavy magnetic masses.** Magneto is the power reference. Magnetic fields can move and arrange metal from a distance. The gorilla uses its knuckles as magnetic anchors for two heavy masses. Suspending, releasing or redirecting them produces different attack timings. [Character source](https://cdn.marvel.com/u/prod/marvel/i/pdf/MMRPG_MarvelRivals_20241220.pdf)

**Model.** 2.9 × 3.2 × 3.1 studs, width × height × length. Short hindquarters, broad inverted-triangle shoulders and knuckle-walking forearms. Forearm depth is about 1.5× upper arm depth. Leave a clear chest panel. Iron-gray coat, charcoal hands and a solid inset bronze five-point chest star. Keep the facial plane lighter than the surrounding fur. Separate shoulder, elbow and wrist. Emit from the braced fist's knuckle plane. In profile keep rear knuckles planted until the striking arm clears the chest star.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Gorilla has two arms, two legs, no tail, and weight-bearing knuckles on forelimbs. Western Gorilla (*Gorilla gorilla*), (c) Thomas Fuhrmann, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/86526064) · [More views](https://www.inaturalist.org/taxa/43580) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S55.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Lodestar jab | 120° fan · 18-stud radius | A planted knuckle pins iron dust as the other fist pushes its broad face forward. |
| E | Lv 1 | Anchor press | Lane · 18 × 36 studs | Two magnetic anchors squeeze a suspended metal plane down the lane. |
| F | Lv 1 | Iron fall | Disc · 14-stud radius | The gorilla lets go of a levitated mass and a broad circle of iron grains drops together. |
| R | Lv 3 | Pole swap | Lane · 20 × 40 studs | The fists exchange polarity and a wide metallic field reverses along the corridor. |
| Q | Lv 5 | Load bearing | Disc · 21-stud radius | Both knuckles hold a heavy lattice overhead before its whole area drops and rebounds. |

**Evolution art.** At levels 3–4, a bronze field pulls small iron fragments toward the knuckles. At level 5, two heavy masses hang apart for a beat before accelerating together through an iron-filing field.

<a id="s56"></a>

### S56 · Longnight

**Projects a living shadow mantle.** Raven is the power reference. The soul-self can take a visible form outside the body. The leopard can cast its own shadow away from its feet. Moonlit edges show when the mantle is extending, turning or folding back. [Character source](https://www.dc.com/characters/raven)

**Model.** 2.1 × 2.8 × 3.6 studs, width × height × length. Long low cat torso, a mantle of shoulder fur tapering toward the tail, and wide climbing paws. Mantle extends down the first third of the ribs. Charcoal plum coat with silver rosettes, blue-black shoulder mantle and pale faceted tips on the foreclaws. Rig mantle tufts to the shoulder and attach cast origin to foreclaws. In a swipe, the pale near paw clears the mantle and both green-gray eyes stay visible.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Leopard (*Panthera pardus*), (c) Raja bandi, some rights reserved (CC BY), uploaded by Raja bandi. [Selected photograph](https://www.inaturalist.org/photos/90399697) · [More views](https://www.inaturalist.org/taxa/41963) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S56.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Frost claw | 120° fan · 18-stud radius | The dark mantle follows a claw sweep a beat late, carrying a colder shadow across the fan. |
| E | Lv 1 | Longnight fall | Disc · 16-stud radius | The mantle expands into an overhead shadow, then falls across the entire patch in successive folds. |
| F | Lv 1 | Stolen outline | Lane · 18 × 36 studs | A flattened silhouette slips out of the mantle and stretches to fill the corridor. |
| R | Lv 3 | Night double | 120° fan · 20-stud radius | The shadow leaves the shoulder and rakes the same wide fan from the opposite side. |
| Q | Lv 5 | Long eclipse | Disc · 21-stud radius | The mantle wraps over the field, pauses with its edge visible, and draws back through every occupant. |

**Evolution art.** At levels 3–4, a silver-edged shadow stretches ahead of the foreclaws. At level 5, a living mantle unfolds in three dark layers, each edged by narrow moonlight.

<a id="s57"></a>

### S57 · Sunwheel

**Turns footfall vibration into daylight.** Dazzler is the power reference. Sound energy can be converted into visible light. Each cheetah footfall rings a shoulder resonator and converts the vibration into daylight. The distance between light fronts records its stride. [Character source](https://www.marvel.com/characters/dazzler-alison-blaire)

**Model.** 1.9 × 3.0 × 3.7 studs, width × height × length. Slim deep chest, long straight legs and broad shoulder discs. Three concentric sun marks sit on the outside of the near shoulder girdle. Matte warm gold coat with small brown spots, umber shoulder disc and three ceramic cream rings. Dark marks run from eyes to muzzle. Independent foreleg lift gives the disc a clean downward rotation. Emit from the lifted forepaw on impact. Freeze at full stride and confirm leg separation and all three rings on the near side.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Cheetah (*Acinonyx jubatus*), (c) Irene Domhoff, some rights reserved (CC BY-NC), uploaded by Irene Domhoff. [Selected photograph](https://www.inaturalist.org/photos/57582224) · [More views](https://www.inaturalist.org/taxa/41955) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S57.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Sunstep | 120° fan · 18-stud radius | A forepaw strike lights its shoulder disc and paints a warm pressure fan across the ground. |
| E | Lv 1 | Sunwheel peal | Disc · 16-stud radius | The three physical shoulder rings convert a running rhythm into three visible broad pulses. |
| F | Lv 1 | Stride exposure | Lane · 18 × 36 studs | Successive footprints expose bands of daylight across the length of a wide lane. |
| R | Lv 3 | Golden cadence | 120° fan · 20-stud radius | The cheetah changes stride and the spacing between three illuminated fronts changes with it. |
| Q | Lv 5 | Noon sprint | Disc · 21-stud radius | A full circuit charges the shoulder disc until the stored cadence becomes a broad radiant field. |

**Evolution art.** At levels 3–4, an ivory light ripple follows the landing forepaw. At level 5, three warm daylight fronts spread from successive footfalls and overlap at the outer rim.

<a id="s58"></a>

### S58 · Dronecrown

**Jet wing-suit and drones.** Recast on 28 November (was Galecrown); the earlier atlas power was *Splits and steers crosswinds*. **Hook: wing-suit and drones.** It wears a jet harness with a flock of six small drones. Drones stay on targets it hits and add a shot to every later move. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 1.8 × 2.7 × 2.8 studs, width × height × length. Forked tail, swept crown, angular wings. Three main crown feathers extend 0.45 above the back of the head; full span 4.2. Teal-gray back, amber inner flight feathers, navy crown roots with ivory tips and a dark bill. Rig individual crown groups, wing elbows and tail fork. Emit along the leading edge on the plunging wing sweep. In diving portrait the two tail lobes clear the feather crown.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Red Kite (*Milvus milvus*), (c) Noel Reynolds, some rights reserved (CC BY). [Selected photograph](https://www.inaturalist.org/photos/27653798) · [More views](https://www.inaturalist.org/taxa/5267) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/S58.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Wing blades | 120° fan · 18-stud radius | Three banking passes. Steel wing edges cut arcs 12 tall. The drones peel off and peck with small lasers. |
| E | Lv 1 | Missile run | Lane · 18 × 36 studs | Shoulder pods open. Twenty micro-missiles corkscrew down the lane on smoke trails and land in a rolling line of blasts 22 tall. |
| F | Lv 1 | Afterburner | Disc · 14-stud radius | The jets flare blue. It crosses the lane in a blink with a burn trail on the floor. |
| R | Lv 3 | Drone net | 120° fan · 20-stud radius | The six drones take position around the disc and link with laser lines into a hexagon. It contracts. Stun. |
| Q | Lv 5 | Air superiority | Disc · 21-stud radius | A hundred drones rise behind it in formation and the sky fills with their running lights. It leads three strafing runs across the field from three directions, each a carpet of laser fire and missile bursts. On the fourth it flies through the middle at ground level and every drone dives in after it. |

**Evolution art.** At levels 3–4, one small steel drone lifts off the shoulder on a jet-blue thruster. At level 5, shoulder pods open and corkscrewing micro-missiles fan out on smoke trails beside six drones.

<a id="l01"></a>

### L01 · Stormray

**Stores static in a banked wing wake.** Storm is the power reference. Weather control brings wind, moisture and atmospheric charge into play. Banking the ray charges the water and air along its wing edges. The three gold dorsal spines show the order in which the wake discharges. [Character source](https://www.marvel.com/characters/storm)

**Model.** 3.8 × 1.25 × 4.1 studs, width × height × length. Block a shallow diamond from two triangular wings, a raised central saddle and a tapering tail occupying the rear 40% of length. Fit three short gilt spines down the midnight-teal back. Use a pearl underside and broad matte wing roots so the metal spine catches the eye.  Rig wings at the root and outer third, plus a two-joint tail. Put CastOrigin on the foremost dorsal spine tip. Bank 25° toward the portrait camera and let the far wing crest above the back. All three spines should separate in the rear follow view.

**Anatomy.** Two broad pectoral fins fused into a disc, paired small pelvic fins near the tail base, one long whip tail. Show the unbroken left and right disc edges, both eyes, and complete tail. No legs. Spotted Eagle Ray (*Aetobatus narinari*), (c) michel candel, some rights reserved (CC BY-NC-SA). [Selected photograph](https://www.inaturalist.org/photos/195315918) · [More views](https://www.inaturalist.org/taxa/49297) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L01.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Spine zap | 120° fan · 18-stud radius | The three gold spines lift in sequence and shed a broad fan of charged wake behind the bank. |
| E | Lv 1 | Gilded tempest | Lane · 18 × 36 studs | Opposite wing edges lay down two charged wakes. A gold crosscurrent sweeps the entire corridor between them. |
| F | Lv 1 | Bank reversal | Disc · 14-stud radius | The ray rolls over its own wake, releasing a broad upward discharge from the water surface. |
| R | Lv 3 | Spine relay | 120° fan · 20-stud radius | Charge moves through the three physical ridges, steering three successive full-width sweeps. |
| Q | Lv 5 | Storm inversion | Disc · 21-stud radius | The ray dives beneath a suspended charge sheet and rolls it inside out across the whole field. |

**Evolution art.** At levels 3–4, a short gold filament passes along the lead dorsal spine into its wake. At level 5, a broad charged sheet rolls inside out past the wing edge, gold along its lip and teal in its wake.

<a id="l02"></a>

### L02 · Rapierfin

**Master duelist.** Recast on 28 November (was Squallfin); the earlier atlas power was *Raises wind-driven sheets of water with its sail*. **Hook: the duelist.** Its bill is a rapier. It fights in flawless form: every third hit is a riposte that cannot miss, and a perfect string ends in a flourish. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.35 × 2.55 × 4.45 studs, width × height × length. Start with a spindle tapering into a forked tail. A narrow bill adds 0.8 stud at the nose. Raise a triangular 1.2-stud indigo sail, with pale-blue fin rays swept backward across it. Keep the flanks satin silver and the bill tip dark.  Hinge the sail at its base and bend the tail in two stages. Put CastOrigin just beyond the bill on the head. Stage a shallow bank on release. In a three-quarter portrait leave a visible wedge of background between the top sail and far tail fork.

**Anatomy.** Long bill, two pectoral fins, narrow pelvic fins, one raised dorsal sail and a vertical forked caudal fin. Show both front fin roots, whole fork and clear space between sail and tail. Sailfish (*Istiophorus platypterus*), (c) Robin Hughes, some rights reserved (CC BY-NC-SA). [Selected photograph](https://www.inaturalist.org/photos/152543) · [More views](https://www.inaturalist.org/taxa/119719) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L02.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | En garde | 120° fan · 18-stud radius | Lunge, parry, cut, flourish. Each stroke leaves a hair-thin silver line 24 long that hangs and then slices. |
| E | Lv 1 | Flèche | Lane · 18 × 36 studs | One running lunge down the lane. It is a silver streak. A row of piercing rings hangs along its path and bursts. |
| F | Lv 1 | Riposte | Disc · 14-stud radius | It steps aside from nothing, appears behind the pack and delivers one cut. |
| R | Lv 3 | Signature | 120° fan · 20-stud radius | Three strokes carve its initial into the air 20 tall. The letter flies forward and brands every enemy. Marks. |
| Q | Lv 5 | A thousand cuts | Lane · 22 × 44 studs | It salutes. The sky darkens to storm blue. It vanishes into a flurry: five passes criss-cross the lane, then ten, then too many to count, the lane filling with a lattice of silver lines 35 tall. It reappears at the start, back turned, and slowly sheathes its bill. On the click every line cuts at once. 5.5 s in three phases. |

**Evolution art.** At levels 3–4, a silver glint runs down the rapier bill and leaves one piercing ring. At level 5, a silver lunge streak leaves a row of piercing rings that burst in sequence.

<a id="l03"></a>

### L03 · Stillwind

**Stills air by draining its heat.** Killer Frost is the power reference. Drawing heat out of the surroundings feeds the character's cold powers. The harrier takes heat out of moving air until it stills. A feather-edged pocket of quiet makes the effect visible around the wing. [Character source](https://www.dc.com/characters/killer-frost)

**Model.** 1.95 × 2.5 × 2.9; open span 4.4 studs, width × height × length. Build a pinched waist, hooked wedge beak, narrow legs and three lifted collar feathers forming a ruff behind the head. Sweep long graphite wing tips beyond an ivory tail. Three pale blue bands cross the outer flight feathers.  Rig the wrists to sweep independently of the shoulders. Put CastOrigin on the near outer wing feather and turn the wrist forward to send its frozen wake. Perch with both feet planted. At 48 px the pale collar should stand above the folded dark wing.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Northern Harrier (*Circus hudsonius*), (c) Jonathan Eisen, some rights reserved (CC BY), uploaded by Jonathan Eisen. [Selected photograph](https://www.inaturalist.org/photos/134615032) · [More views](https://www.inaturalist.org/taxa/558446) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L03.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Stillfeather | 120° fan · 18-stud radius | The outer primaries draw heat from moving air and sweep a wide frozen wake. |
| E | Lv 1 | Quiet squall | Disc · 16-stud radius | A pocket of air stops moving over the disc, then its rime falls across the full patch. |
| F | Lv 1 | Thermal theft | Lane · 18 × 36 studs | The harrier draws a broad rising thermal out of the corridor and leaves a descending frost sheet. |
| R | Lv 3 | Hover hush | Disc · 17-stud radius | A stationary hover chills the field in successive outward passes. |
| Q | Lv 5 | Dead calm | Disc · 21-stud radius | The bird removes lift from a bank of cold air and drops it in one continuous curtain across the area. |

**Evolution art.** At levels 3–4, heat shimmer pulls inward along the outer wrist feather. At level 5, a still pocket of cold air expands between three feather-shaped edges of rime.

<a id="l04"></a>

### L04 · Ashbell

**Turns ash into buoyant foam.** Metamorpho is the power reference. The body can take on different material forms. The toad converts suspended ash into buoyant foam inside its cheek sacs. Each release visibly changes material as it moves. [Character source](https://www.dc.com/characters/metamorpho)

**Model.** 2.65 × 1.8 × 2.7 studs, width × height × length. Flatten a broad pear-shaped torso onto low splayed feet. Two bell-shaped cheek pouches extend 0.4 stud on either side of the jaw. Use charcoal skin, muted moss on the folded hind legs, and a copper lip on each matte ash pouch.  Bind each pouch to a scale control. Put CastOrigin at the forward rim of the near pouch for the mist release. Inflate both in the pen preview. The lips should clear the front toes in a low crouch and leave the two eyes visible in profile.

**Anatomy.** Tailless adult, two slender forearms and two strong folded hind legs. Show both knees, both long rear feet and two smaller front hands. stagger the far side. American Toad (*Anaxyrus americanus*), (c) Alex Shure, some rights reserved (CC BY-NC), uploaded by Alex Shure. [Selected photograph](https://www.inaturalist.org/photos/130773208) · [More views](https://www.inaturalist.org/taxa/64968) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L04.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ash pouch | Disc · 13-stud radius | A cheekful of ash foams outward into a broad landing patch. |
| E | Lv 1 | Bellows bank | Lane · 18 × 36 studs | Copper-rimmed pouches pump a low bank of expanding ash foam along the lane. |
| F | Lv 1 | Cinder raft | Disc · 14-stud radius | A floating crust forms over the field then breaks under a second breath. |
| R | Lv 3 | Ash lift | 120° fan · 20-stud radius | The cheeks alternate pressure and lift fan-wide sheets of ash from the floor. |
| Q | Lv 5 | Caldera foam | Disc · 21-stud radius | A bubbling ash bed rises across the marked disc and collapses in broad overlapping blisters. |

**Evolution art.** At levels 3–4, a copper-rimmed ash bubble whitens at its upper edge. At level 5, a broad ribbon changes from dark ash to buoyant pale foam and breaks into hollow bubbles.

<a id="l05"></a>

### L05 · Duskfang

**Vampiric drain.** Recast on 28 November (was Duskbell); the earlier atlas power was *Projects low-frequency brass resonance*. **Hook: drain.** Its hits pull orange life motes back to it. Motes heal it and its owner, and overfill becomes a shield. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 2.1 × 2.45 × 1.9; open span 4.35 studs, width × height × length. Use a russet fox-shaped muzzle, small pointed ears and broad aubergine wings that fold alongside the flanks. A copper throat bell 0.65 stud wide sits below the chin. Its dark clapper sits inside the lower rim and separates it from the chest fur.  Rig shoulders, elbows and wrists so both wings cup the throat on anticipation. Set CastOrigin on the forward rim of the throat fitting. Keep a continuous wingbeat during pen idle and test the portrait with one open quarter wing. The throat bell remains visible in both.

**Anatomy.** Two membranous wings are the forelimbs. visible shoulder, elbow, wrist/wing thumb, long finger rays. Exactly TWO short hind legs and hooked feet below the rump. Show both wing tips, both feet and an unbroken membrane. Hover in flight. Grey-headed Flying-fox (*Pteropus poliocephalus*), (c) Paul G. Schrijvershof, some rights reserved (CC BY-NC-ND), uploaded by Paul G. Schrijvershof. [Selected photograph](https://www.inaturalist.org/photos/187227977) · [More views](https://www.inaturalist.org/taxa/40905) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L05.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Night bite | 120° fan · 18-stud radius | Three swooping bites. Each leaves a purple wing arc 10 tall and draws a stream of motes back. |
| E | Lv 1 | Colony | Disc · 16-stud radius | It bursts into a hundred small bats that pour down the lane as a dark cloud 22 tall and re-form at the far end. |
| F | Lv 1 | Mist form | Lane · 18 × 36 studs | It turns to purple mist, flows through the pack and re-forms behind it with a wing slash. |
| R | Lv 3 | Thrall gaze | 120° fan · 20-stud radius | Its eyes glow orange. A cone of dusk light. Enemies freeze where they stand. Stun. |
| Q | Lv 5 | Night feast | Disc · 21-stud radius | Dusk falls and a huge orange moon rises behind it. It spreads its wings to 40 across, casting a shadow over the whole field. Streams of orange motes lift from every enemy in the shadow and spiral into it like a whirlpool in the air. It glows brighter. It folds its wings, and the stolen light bursts back out as a ring. |

**Evolution art.** At levels 3–4, three blood-orange life motes drift back toward the fangs. At level 5, a dusk-purple cloud of small bats pours forward and sends orange life motes home.

<a id="l06"></a>

### L06 · Belltusk

**Stores collision energy in a brass shoulder plate.** Bishop is the power reference. Incoming energy can be absorbed, stored and redirected. The boar catches collision energy in its shoulder plate. The tusks point the returning impulse, and the brass visibly buckles before the field releases. [Character source](https://www.marvel.com/characters/bishop-lucas-bishop)

**Model.** 2.3 × 2.35 × 3.45 studs, width × height × length. Build the forward barrel chest higher than the rump. Use a wedge snout and paired ivory tusks curving out and up. Place a brushed brass saddle over the shoulder ridge, with a raised impact face and dark seams above the umber coat.  Drive tusks from the jaw and saddle from the chest. Put CastOrigin between the tusk tips on the jaw. Lower the shoulders 0.3 stud for the impact pose. Maintain daylight between both tusks and the ground and between the saddle and ears.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Wild Boar (*Sus scrofa*), (c) budak, some rights reserved (CC BY-NC), uploaded by budak. [Selected photograph](https://www.inaturalist.org/photos/30500419) · [More views](https://www.inaturalist.org/taxa/42134) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L06.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Tusk knock | 120° fan · 18-stud radius | A shoulder dip loads the saddle and the paired tusks direct its released pressure through a fan. |
| E | Lv 1 | Gilt ram | Lane · 18 × 36 studs | The boar drives a buckling brass-colored impulse down the lane with its full shoulder mass. |
| F | Lv 1 | Shoulder check | Disc · 14-stud radius | The plate takes a false impact, then rebounds into a circular shock field. |
| R | Lv 3 | Load transfer | 120° fan · 20-stud radius | The boar rolls weight from the outer tusk to the inner one and sweeps the stored impulse across the fan. |
| Q | Lv 5 | Last buttress | Lane · 22 × 44 studs | The shoulder holds a wide pressure front still, then lets it run the entire lane in one release. |

**Evolution art.** At levels 3–4, the shoulder plate flexes and sends an amber glint along the tusks. At level 5, a held shoulder impact releases two broad buckling brass pressure fronts ahead of the snout.

<a id="l07"></a>

### L07 · Reapjack

**Accelerates the growth and bending of grain.** Swamp Thing is the power reference. Plants can extend and move under a single will. A landing heel starts a wave of fast-growing grain. Its bent stalks store tension until the hare lets the harvest spring back. [Character source](https://www.dc.com/characters/swamp-thing)

**Model.** 1.65 × 3.15 × 2.45 studs, width × height × length. Set a compact chest ahead of two tall oval haunches. Fold the hind feet lengthwise. Add asymmetric upright ears with wheat-shaped ochre fringes. Use warm gray fur, cream inner ears and dark heel pads.  Rig ears and hocks separately. Parent CastOrigin to the striking hind heel. In the kick pose sweep the heel outside the torso before rotating it toward the target. Test the rest portrait with one ear tilted so the wheat fringe reads at icon size.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Brown Hare (*Lepus europaeus*), (c) Paul Cools, some rights reserved (CC BY-NC), uploaded by Paul Cools. [Selected photograph](https://www.inaturalist.org/photos/1843520) · [More views](https://www.inaturalist.org/taxa/43128) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L07.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Harvest kick | 120° fan · 18-stud radius | A hind kick raises ripe stalks in a fan. The swept seed heads strike the whole marked area. |
| E | Lv 1 | Threshing turn | Lane · 18 × 36 studs | The hare runs beside a row of stalks and bends it into a rolling wave across the corridor. |
| F | Lv 1 | Lodged crop | Disc · 14-stud radius | A ring of wheat lies flat, then springs upright throughout the marked patch. |
| R | Lv 3 | Second harvest | 120° fan · 20-stud radius | Seed from the first sweep germinates into a second broad fan on the return kick. |
| Q | Lv 5 | Golden field | Disc · 21-stud radius | Stalks grow in concentric swaths and bow toward the center before shedding their seed together. |

**Evolution art.** At levels 3–4, one ochre awn sprouts from the heel’s landing point. At level 5, two bands of living grain grow, bend and spring back in the direction of the kick.

<a id="l08"></a>

### L08 · Dawnpyre

**Phoenix fire and rebirth.** Recast on 28 November (was Dawnchime); the earlier atlas power was *Stores dawn light in its comb*. **Hook: rebirth.** When it falls it burns to ash and rises once per fight at full health with a blast. Its flames grow hotter each time it is hurt. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 3](../production/pet-ability-overhaul/roster-3-energy-and-blasts.md)

**Model.** 1.8 × 3.15 × 2.9 studs, width × height × length. Shape the chest as an upright drop and run two long sickle feathers from the rump. Break the gold comb into three rounded sun-catching lobes above an oxblood head. Use deep blue tail feathers and pale copper throat wattles.  Rig neck, comb root and two tail springs. Set CastOrigin on the front comb segment. Lean the breast forward and pitch the head up to throw an arc. In side view leave a gap between the highest comb segment and the lifted tail.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Red Junglefowl (*Gallus gallus*), (c) Julien Renoult, some rights reserved (CC BY), uploaded by Julien Renoult. [Selected photograph](https://www.inaturalist.org/photos/3784873) · [More views](https://www.inaturalist.org/taxa/882) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L08.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ember spurs | 120° fan · 18-stud radius | Three kicks. Each spur draws a feather-shaped flame 12 tall. |
| E | Lv 1 | Firebird dive | Disc · 16-stud radius | It rises wreathed in flame, wings of fire 30 across spread behind it, and dives the lane as a burning bird. Burn along the lane. |
| F | Lv 1 | Ash step | Lane · 18 × 36 studs | It collapses to a pile of ash and bursts out of another pile 20 studs on. |
| R | Lv 3 | Wing of flame | 120° fan · 20-stud radius | One sweep of a fire wing 30 long. |
| Q | Lv 5 | Rise | Disc · 21-stud radius | It burns away to nothing. A single ember hangs in the air while the world dims. The ember cracks like an egg. A firebird 60 across from wingtip to wingtip unfolds from it, tail feathers trailing to the floor, and screams. It beats its wings once and a wall of flame crosses the field. It folds inward and the rooster drops out of it, renewed, with the team healed. |

**Evolution art.** At levels 3–4, a small flame crest flares from the comb. At level 5, phoenix wings of fire spread wide behind the bird as it dives in a burning arc.

<a id="l09"></a>

### L09 · Bigtop

**Gag props.** Recast on 28 November (was Floecrest); the earlier atlas power was *Floats and rolls buoyant slabs*. **Hook: gags.** Every move pulls a different oversized prop from nowhere. Enemies hit by three different props are dazed, with stars circling their heads. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 1.95 × 1.85 × 3.35 studs, width × height × length. Model a tapered graphite-blue body, two wide foreflippers and two webbed hind flippers framing a small tail. Set a flat glacier-blue ridge back from the brow. Use a broad cream chest and keep the muzzle blunt.  Rig chest lift and flipper tips. Put CastOrigin at the front of the chest. Rear back to project the shield and raise the chin clear of it. In pen rest the flippers touch the floor and the forehead ridge stays visible above the nose.

**Anatomy.** Two foreflippers at the chest, two paired hind flippers at the rear, small tail between hind flippers. Show both foreflippers and both rear flippers on a staggered three-quarter silhouette. Harbor Seal (*Phoca vitulina*), (c) ucumari photography, some rights reserved (CC BY-NC-ND). [Selected photograph](https://www.inaturalist.org/photos/190781270) · [More views](https://www.inaturalist.org/taxa/41708) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L09.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Slapstick | 120° fan · 18-stud radius | A giant flipper slap, a custard pie that splats 10 wide, a bicycle horn honk that is a ring wave, then a ball bounced off its nose into the pack. |
| E | Lv 1 | Big top mallet | Disc · 17-stud radius | A red and yellow mallet 26 tall appears in its flippers and comes down. Enemies pop out flat. Stun. |
| F | Lv 1 | Cannon shot | Lane · 18 × 36 studs | It climbs into a circus cannon and fires itself down the lane in a puff of confetti. |
| R | Lv 3 | Jack-in-the-box | Disc · 16-stud radius | A wrapped box lands in the pack. A boxing glove on a spring 20 tall bursts out. Launch. |
| Q | Lv 5 | Greatest show | Disc · 21-stud radius | A striped big top 55 tall drops over the field and spotlights swing. Drum roll. Props rain down for 2.5 s: anvils, bowling balls, pies, a piano. The seal rides a unicycle along a high wire across the top, juggling bombs, and drops them one by one. The last thing to fall is a giant weight marked with its own face. |

**Evolution art.** At levels 3–4, a red and yellow slapstick prop pops out of nowhere with a white star. At level 5, a giant red and yellow mallet comes down in a burst of confetti and circling stars.

<a id="l10"></a>

### L10 · Steelcoat

**Living steel skin.** Recast on 28 November (was Sleetcoat); the earlier atlas power was *Sheds overlapping sleet armor*. **Hook: living steel.** It turns its whole body to steel on command. In steel form it cannot be moved and its hits ring, and its changes back and forth are part of every move. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.75 × 2.45 × 2.4 studs, width × height × length. A thick upright haunch supports a short neck and rounded ears. Layer three diagonal dark slate fur plates over the back, separated by narrow blue-gray seams. An ivory muzzle and a cyan tick on one forepaw identify the face and emitter.  Rig elbow and wrist on the casting forepaw. Set CastOrigin on its front pad. Raise it above shoulder height with the palm forward. A rear three-quarter portrait must show both the raised pad beyond the face and the slatted coat.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Alpine Marmot (*Marmota marmota*), (c) Boris Mittermeier, some rights reserved (CC BY-NC), uploaded by Boris Mittermeier. [Selected photograph](https://www.inaturalist.org/photos/281597745) · [More views](https://www.inaturalist.org/taxa/46082) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L10.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Steel paws | 120° fan · 18-stud radius | Three punches. Its forelegs flash to chrome on each and the hit throws a ringing metal shock 10 tall. |
| E | Lv 1 | Cannonball | Disc · 16-stud radius | It curls, turns to solid steel in the air 30 studs up and drops. Crater radius 22. |
| F | Lv 1 | Fastball | Lane · 18 × 36 studs | A giant spectral hand picks it up and throws it down the lane as a steel ball. Push. |
| R | Lv 3 | Unmovable | 120° fan · 20-stud radius | It plants and goes full steel. Anything attacking it bounces off. Guard. A shock ring 16 tall on the change. |
| Q | Lv 5 | Juggernaut of steel | Disc · 21-stud radius | Steel plates grow out of its fur and keep growing. It becomes a chrome marmot 40 tall, the field reflected in its hide. It stands, whistles a note that is a shock ring, and slams both paws down three times, left, right, both. It curls into a ball 35 across and rolls a full circle around the field before shrinking back. |

**Evolution art.** At levels 3–4, a polished steel sheen ripples across the back. At level 5, the marmot curls into a steel cannonball and drops with a ringing pink-edged crater flash.

<a id="l11"></a>

### L11 · Icewire

**Receives and redirects radio interference.** Cyborg is the power reference. Integrated electronics let a living body interface with machine systems. The puffbird’s open crown loops act as a receiver and retransmitter. Clean signals overlap into static where the fields interfere. [Character source](https://www.dc.com/characters/cyborg)

**Model.** 1.65 × 2.15 × 1.85; open span 3.15 studs, width × height × length. Start with a deep round body, short bill and stubby tail. Above the crown form two open wire loops, each at least 0.42 stud across internally, with small exposed tips. Give the bird a dark navy cap, warm white breast and pewter loops tipped cyan.  Attach loops to the skull and place CastOrigin midway between their free tips. Dip the head and then lift on release. Render the closed-wing portrait with its crown off the dark cap edge. Both loops need a visible hole at 48 px.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. White-necked Puffbird (*Notharchus hyperrhynchus*), (c) Paul Donahue, some rights reserved (CC BY-NC), uploaded by Paul Donahue. [Selected photograph](https://www.inaturalist.org/photos/60395189) · [More views](https://www.inaturalist.org/taxa/73106) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L11.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Loop zap | 120° fan · 18-stud radius | Twin antenna loops pick up noise, then project it as a wide comb-shaped front. |
| E | Lv 1 | Icewire rail | Lane · 18 × 36 studs | One loop transmits and the other receives. The interference curtain travels down a broad lane. |
| F | Lv 1 | Open channel | Disc · 14-stud radius | A resonant dead zone forms over the field and collapses on the receiver's retune. |
| R | Lv 3 | Frequency hop | 120° fan · 20-stud radius | The bird hops three carrier frequencies, each producing a broad sweep at a different height. |
| Q | Lv 5 | Wideband | Disc · 21-stud radius | Both loops sweep the full spectrum and move an interference maximum through the entire disc. |

**Evolution art.** At levels 3–4, a narrow interference band passes between the two open crown loops. At level 5, two radio wave trains beat against each other and form a wide traveling band of static.

<a id="l12"></a>

### L12 · Melonmind

**Mega-mind psionics.** Recast on 28 November (was Berguga); the earlier atlas power was *Focuses underwater sound through a faceted melon*. **Hook: mega-mind.** Its domed head glows as it thinks. It reads the next enemy attack and the team takes less damage from anything it predicted. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 1.7 × 1.85 × 4.4 studs, width × height × length. Keep the long white body full at the neck and narrow before the horizontal flukes. Form the bulbous melon forehead from five large opaque blue-white facets above a rounded beak. A dark single depth line down the center breaks the face into two readable planes.  Rig a two-joint tail and a head pitch bone. Set CastOrigin at the forward face of the melon. Tilt to send a ring over the low beak. In the pen hover place the belly 0.6 stud up and dip the tail through its full cycle with both flukes clear of the floor.

**Anatomy.** Two pectoral flippers total. A single horizontal tail fluke with two lobes, a central notch and a narrow tailstock. No hind legs, fish tail, or extra flippers. Belugas have no tall dorsal fin. round melon and low dorsal ridge. Beluga (*Delphinapterus leucas*), (c) Frédéric LEVIEZ, some rights reserved (CC BY-NC), uploaded by Frédéric LEVIEZ. [Selected photograph](https://www.inaturalist.org/photos/212179651) · [More views](https://www.inaturalist.org/taxa/41461) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L12.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Psi bolt | 120° fan · 18-stud radius | Three bolts of cyan thought fired from its forehead, each a rippling ring-dart that bursts 10 tall. |
| E | Lv 1 | Brain blast | Disc · 16-stud radius | Its head swells with light. A beam of concentric psi rings 22 wide fires the lane. Enemies stagger with spirals over their heads. Stun. |
| F | Lv 1 | Mind over matter | Lane · 18 × 36 studs | It lifts every loose brick nearby with a thought and drops them on the disc. |
| R | Lv 3 | Psychic scream | 120° fan · 20-stud radius | A silent ring of warped air. Colours invert inside it for an instant. |
| Q | Lv 5 | Big idea | Disc · 21-stud radius | Its head glows until it lights the field. A thought bubble 40 across forms overhead, and inside it a drawing takes shape: the thing it has imagined. The bubble pops and the idea is real, a brick-built object 50 tall, different in each fight (a rocket, a giant hammer, a whale). It falls on the field. |

**Evolution art.** At levels 3–4, one cyan psi ring-dart leaves the glowing domed head. At level 5, a beam of concentric pink and cyan psi rings fires from the swollen head, a spiral turning above it.

<a id="l13"></a>

### L13 · Silverglass

**Mirror magic.** Recast on 28 November (was Winterglass); the earlier atlas power was *Builds rotating winterglass shutters*. **Hook: mirrors.** It hangs floating mirrors around the field for 8 s. It can step out of any mirror, and its attacks leave through every mirror at once. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 2](../production/pet-ability-overhaul/roster-2-mind-magic-and-reality.md)

**Model.** 2.15 × 2.65 × 2.15; open span 4.4 studs, width × height × length. Use a broad circular facial disc with no ear tufts. Stagger three crystal mantle plates across each shoulder over a solid indigo underwing. Place pale ice on the outer plates and a navy ring around each gold eye.  Give each shoulder one mantle hinge and turn the head independently. Put CastOrigin at the near eye ring, facing forward along the gaze. Fold the mantle for a seated pose. The dark underwing must keep all three plate tips readable with glass effects disabled.

**Anatomy.** One pair of feathered wings attached to shoulders and one pair of legs with feet attached to hips. Show both wingtips and both feet. even folded wings have distinct edges. Tail feathers stem from rump. Snowy Owl (*Bubo scandiacus*), (c) Jacob Truetken, some rights reserved (CC BY-NC), uploaded by Jacob Truetken. [Selected photograph](https://www.inaturalist.org/photos/597055401) · [More views](https://www.inaturalist.org/taxa/144594) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L13.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Reflected strike | 120° fan · 18-stud radius | Three talon rakes. Its reflection in the nearest mirror makes the same strike from the mirror's side. |
| E | Lv 1 | Hall of mirrors | Disc · 16-stud radius | Six mirrors 16 tall ring the disc. One beam from its eyes enters the first and bounces between all six, drawing a star. |
| F | Lv 1 | Through the glass | Lane · 18 × 36 studs | It steps into one mirror and bursts out of another in a spray of shards. |
| R | Lv 3 | Trapped | 120° fan · 20-stud radius | A mirror falls flat over the pack. They are seen inside it, pounding on the glass. Stun. It shatters. |
| Q | Lv 5 | Shattered world | Disc · 21-stud radius | A crack runs across the screen. The whole view breaks into a dozen mirror shards that drift apart, each showing the field from a different angle, an owl in every one. All the owls strike in their own shard at the same moment. The shards slam back together and the damage from every reflection lands at once. |

**Evolution art.** At levels 3–4, a single floating mirror catches a cold blue glint. At level 5, a beam from the eyes bounces between hanging mirrors and draws a silver star.

<a id="l14"></a>

### L14 · Foilroll

**Folds flexible armor into moving surfaces.** Plastic Man is the power reference. A body can stretch, flatten and reshape itself while staying connected. The armadillo unrolls its plates into continuous flexible foil. The moving fold shows how a compact shell can reach across a whole lane. [Character source](https://www.dc.com/characters/plastic-man)

**Model.** 1.95 × 1.8 × 3.3 studs, width × height × length. Place a low domed shell over four dark legs. Separate the shoulder plate, three overlapping middle bands and tapered rump plate. Fan a half-sun of shallow grooves over the brass shoulder, above the pointed cream muzzle.  Segment the long tail and bind shell bands to successive spine controls. Set CastOrigin on the leading shoulder plate. Coil into a three-quarter roll. The bands should overlap through the tuck and leave the forward edge of the emission plate exposed.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Southern Long-nosed Armadillo (*Dasypus novemcinctus*), (c) javierluque89, some rights reserved (CC BY-NC). [Selected photograph](https://www.inaturalist.org/photos/528221418) · [More views](https://www.inaturalist.org/taxa/47075) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L14.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Foil bump | 120° fan · 18-stud radius | A shoulder panel unfolds like stiff foil and presses a broad crease through the fan. |
| E | Lv 1 | Sunfold press | Lane · 18 × 36 studs | The three middle shell bands unroll in a row and project a broad folded plane downrange. |
| F | Lv 1 | Reverse crease | Disc · 14-stud radius | An embossed field flexes up, reverses the fold, and flattens under its occupants. |
| R | Lv 3 | Concertina | Lane · 20 × 40 studs | Three linked folds compress and expand along a wide corridor. |
| Q | Lv 5 | Uncreased sun | Disc · 21-stud radius | A fully folded disc opens from the middle, sending each fold outward before the whole field lies flat. |

**Evolution art.** At levels 3–4, one bright folded corner lifts from a shoulder plate. At level 5, two connected sunfoil panels unfold from the armor like a single flexible sheet.

<a id="l15"></a>

### L15 · Sunstreak

**Runs along temporary ribbons of light.** The Flash is the power reference. Super-speed changes the relationship between movement, momentum and time. The caracal leaves temporary strips of solid light beneath its feet. The route it has already run becomes the surface for the next sweep. [Character source](https://www.dc.com/characters/the-flash)

**Model.** 1.55 × 2.85 × 3.2 studs, width × height × length. Give this lean cat a narrow torso, long legs, rear-pointing ear tassels and a long tapering tail. Use russet fur, near-black tassels and close-fitting gold lower-leg wraps. Put one fan of sun notches on the outside front wrap.  Rig each tassel from the ear tip. Place CastOrigin on the back edge of the front ankle wrap, which acts as the stylized front heel. Extend the foreleg before aiming the release. A rear view must separate the long tail from both dark ear tips.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Caracal (*Caracal caracal*), (c) mikeloomis, some rights reserved (CC BY-NC), uploaded by mikeloomis. [Selected photograph](https://www.inaturalist.org/photos/29894444) · [More views](https://www.inaturalist.org/taxa/42042) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L15.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Ankle cut | 120° fan · 18-stud radius | The front wrap lays a broad light ribbon and the paw sweeps it across the fan. |
| E | Lv 1 | Tassel gale | Lane · 18 × 36 studs | The caracal runs over its own ribbon. Each contact sends a wide ripple down the suspended track. |
| F | Lv 1 | Air tread | Disc · 14-stud radius | The animal plants one paw above the ground and transfers the landing across a circular light surface. |
| R | Lv 3 | Ribbon switch | Lane · 20 × 40 studs | Two luminous tracks cross and a running pulse transfers between their full-width lanes. |
| Q | Lv 5 | Sun circuit | Disc · 21-stud radius | A looped light track surrounds the patch, then unwinds inward across its entire area. |

**Evolution art.** At levels 3–4, a slim gold ribbon stays suspended where the ankle passed. At level 5, three luminous running surfaces twist through one another beyond the leading foot.

<a id="l16"></a>

### L16 · Foilwing

**Converts wingbeat interference into light.** Dazzler is the power reference. Sound energy can be converted into visible light. The dragonfly overlaps the wakes from two wing pairs. Where the wingbeats interfere, stored vibration emerges as a sheet of iridescent light. [Character source](https://www.marvel.com/characters/dazzler-alison-blaire)

**Model.** 3.9 × 1.05 × 3.55; open span 4.5 studs, width × height × length. Build a dark teal thorax, paired large eyes and a long gold-segmented abdomen. Four wings attach in two pairs, the hind pair slightly lower and broader. Retain a fine opaque brass leading edge and three radial ribs per wing around translucent panels.  Give all four roots independent hinges. Put CastOrigin between the forward wing joints. In the hovering release, spread the forewings 20° ahead of the hind pair. In the 48 px top three-quarter view all four outer tips must remain distinct.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. Show both pairs of narrow branching wings (four total) in different planes. Six short legs cluster under the thorax. Common Green Darner (*Anax junius*), (c) Kevin, some rights reserved (CC BY-NC), uploaded by Kevin. [Selected photograph](https://www.inaturalist.org/photos/374837307) · [More views](https://www.inaturalist.org/taxa/67731) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L16.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Wing spark | 120° fan · 18-stud radius | Four wings beat out of phase and the lit veins project a broad moiré fan. |
| E | Lv 1 | Four-wing relay | Lane · 18 × 36 studs | Forewing and hindwing pairs overlap, sending a moving light lattice through a wide lane. |
| F | Lv 1 | Hover fringe | Disc · 14-stud radius | A sustained hover draws a circular interference fringe that sweeps inward. |
| R | Lv 3 | Beat offset | 120° fan · 20-stud radius | The forewing pair changes phase halfway through a sweep, reversing the bright stripes across the fan. |
| Q | Lv 5 | Sunfoil exposure | Disc · 21-stud radius | Four independent wing rhythms synchronize for one field-wide flash and separate into traveling fringes. |

**Evolution art.** At levels 3–4, a reflected line takes color where two wing wakes cross. At level 5, interfering gold and green bands spread from the wing veins into an iridescent sheet.

<a id="l17"></a>

### L17 · Sunbastion

**Builds hinged siege barriers.** John Stewart is the power reference. A Green Lantern ring gives designed structures physical form. The rhinoceros uses its horn as the hinge point for broad projected barriers. The brass collar visibly braces before a surface swings outward. [Character source](https://www.dc.com/characters/john-stewart)

**Model.** 2.15 × 2.3 × 3.65 studs, width × height × length. Set a broad front shoulder on thick short legs. Surround the neck with three overlapping brass collar plates. Build a low ivory horn that scoops upward from the slate muzzle; the collar fan and scoop should read as two separate contours.  Keep the collar on the chest and horn on the skull. Put CastOrigin at the horn base angled through the scoop. Dip and brace as the shield opens. Check that the horn and forward collar plate clear each other through the lowest head pose.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. White Rhinoceros (*Ceratotherium simum*), (c) janaohrner, some rights reserved (CC BY-NC), uploaded by janaohrner. [Selected photograph](https://www.inaturalist.org/photos/57287523) · [More views](https://www.inaturalist.org/taxa/43348) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L17.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Horn brace | 120° fan · 18-stud radius | The horn scoops a broad hinged barrier upright and tips it through the fan. |
| E | Lv 1 | Sunfoil bulwark | Disc · 17-stud radius | Three collar plates open linked shield panels around a disc. The panels swing across the interior. |
| F | Lv 1 | Rampart roll | Lane · 18 × 36 studs | A broad barrier tips into the next one down the lane like a row of gates. |
| R | Lv 3 | Gate swing | 120° fan · 20-stud radius | Two heavy panels pivot from the horn in opposite directions across the same fan. |
| Q | Lv 5 | Citadel fold | Disc · 21-stud radius | A complete enclosure of hinged panels folds flat toward the center in a single ordered sweep. |

**Evolution art.** At levels 3–4, a curved brass projection opens at the base of the horn. At level 5, two hinged barriers open in opposite directions and brace each other past the horn.

<a id="l18"></a>

### L18 · Goldchirr

**Golden touch.** Recast on 28 November; the earlier atlas power was *Turns tymbal vibration into solid structures*. **Hook: golden touch.** What it hits turns to gold for a moment. Gilded enemies are Stunned, and breaking a gold statue drops bonus coins. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 4](../production/pet-ability-overhaul/roster-4-creatures-craft-and-elements.md)

**Model.** 1.8 × 1.45 × 2.55; open span 3.8 studs, width × height × length. Use a broad head with side-set dark eyes above a short tapered abdomen. Two roof-like folded forewings form the back ridge. Each wing has a radial fan of copper veins over smoked amber membrane; tuck the small hind wings underneath.  Hinge the forewings along the roof ridge and expose two ribbed sound plates beneath their roots. Put CastOrigin midway between the plates, facing the head. Raise one wing in the discovery pose so the portrait shows both the roof profile and near sound plate.

**Anatomy.** Three pairs of jointed legs (six legs) originate on the thorax. Separate all six tips from antennae and wing edges, and visibly connect each of the three left and three right legs to its root. Show two forewings, two shorter hindwings, two antennae. Swamp Cicada (*Neotibicen tibicen*), (c) Dan Century, some rights reserved (CC BY-SA). [Selected photograph](https://www.inaturalist.org/photos/248452) · [More views](https://www.inaturalist.org/taxa/469282) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/L18.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Gilding buzz | 120° fan · 18-stud radius | Four wing buzzes. Each sends a shimmer 10 tall that leaves the floor and anything on it plated gold for a second. |
| E | Lv 1 | Gold rush | Disc · 16-stud radius | A vein of gold races down the lane and erupts into nuggets and ingots 22 tall. |
| F | Lv 1 | Coin toss | Lane · 18 × 36 studs | A fan of spinning gold coins 4 across, thirty of them, each ringing as it hits. |
| R | Lv 3 | Statue garden | 120° fan · 20-stud radius | A gold ripple spreads from it. Every enemy in the disc becomes a gold statue. Stun. |
| Q | Lv 5 | Treasury | Disc · 21-stud radius | The floor of the whole field turns to a single sheet of gold and the sky goes amber. A vault door 40 across opens in the air above. A column of coins, crowns and gold bars pours through it onto the field for 2 s and piles into a mountain 35 tall with the enemies under it. The mountain bursts into a shower of coins. |

**Evolution art.** At levels 3–4, a gold sheen spreads from the touching foreleg. At level 5, a vein of gold races forward and erupts in nuggets and ingots.

<a id="f01"></a>

### F01 · Razorlynx

**Feral claws and fast healing.** Recast on 28 November (was Vortexlynx); the earlier atlas power was *Counter-rotates air at its two wrists*. **Hook: berserker.** It heals fast and fights faster the more it is hurt. Below half health its claws glow and every string gains extra slashes. [Power classes](../production/pet-ability-overhaul.md#power-classes) · [Kit: Roster 1](../production/pet-ability-overhaul/roster-1-might-and-motion.md)

**Model.** 1.95 × 2.85 × 2.85 studs, width × height × length. A compact shoulder-heavy cat has a 0.45-stud bobtail, cheek ruffs, dark ear tufts and oversized forepaws. Use cool gray fur, a parchment muzzle and charcoal toes. Fit two open sea-green wind ribbons around the front wrists with pale ice on the trailing tips. Keep the spiral open over the dark claws.  Parent each coil to its corresponding wrist, with a separate unwind control. Place CastOrigin on the front coil of the striking paw. In the attack pose extend that paw while the opposite wrist stays readable. In the rear view both tufts and the bobtail must separate from the two coils; in the icon, leave the striking claws visible.

**Anatomy.** Four limbs total, one foreleg from each shoulder and one hind leg from each hip. Put all four paws/feet in separate quadrants of the pose with staggered distal tips. visibly connect each limb to the body. Eurasian Lynx (*Lynx lynx*), (c) Christoph Moning, some rights reserved (CC BY), uploaded by Christoph Moning. [Selected photograph](https://www.inaturalist.org/photos/186702089) · [More views](https://www.inaturalist.org/taxa/41979) · [Open the portrait](<D:/Roblox/SuperheroPets/Pet-Design-Atlas/portraits/F01.png>)

| Input | Unlock | Move | Damage area | Motion and effect |
| --- | --- | --- | --- | --- |
| M1 | Lv 1 | Claw flurry | 120° fan · 18-stud radius | Five slashes in a second from both paws. Each leaves three parallel silver cuts 12 tall. The last is an X. |
| E | Lv 1 | Feral pounce | Lane · 18 × 36 studs | It springs 25 studs and comes down claws first. A star of twelve claw trenches radiates from the landing. |
| F | Lv 1 | Lunge | Disc · 15-stud radius | A straight blur down the lane with both claws out, cutting two parallel lines the whole way. |
| R | Lv 3 | Whirling claws | 120° fan · 20-stud radius | It spins on the spot, claws out. A red-silver buzz saw 32 across. |
| Q | Lv 5 | Berserker barrage | Disc · 21-stud radius | Its eyes go red and it howls. The screen edges tint crimson. It vanishes into the pack and the field fills with claw marks: slashes appear everywhere at once, dozens a second, crossing and recrossing, each one a silver line with a red edge. It lands in the centre on all fours, breathing hard. Every mark opens. |

**Evolution art.** At levels 3–4, three silver claw slashes cross with a crimson edge. At level 5, a star of crimson-edged claw trenches radiates from the pounce, the claws glowing.
