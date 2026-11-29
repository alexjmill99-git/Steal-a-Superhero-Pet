# Enemy buildouts on Roblox avatar rigs

**Wardrobe review, 2026-11-27:** several catalog items chosen for these looks render differently from their names. Read the [mob wardrobe review](15-mob-wardrobe-review.md) before changing an outfit.

For implementation from a blank template through the first four-region Play test and the full ten-guardian World 1 roster, start with the [agent handoff](09-enemy-implementation-handoff.md). Keep the [per-actor nameplate measurements](10-enemy-ui-measurements.md) beside these wardrobe views.

**Build the enemies as dressed Roblox characters.** The owner confirms that the reference uses standard Roblox rigs for ordinary mobs and bosses. In the Ruins, three names sit over the same smiling block head, square arms and green legs. In the Forest, one hair piece and one jacket identify a whole approaching pocket. The first boss still looks like a member of its field family when it stands over the player. That is the level of construction to aim for. [Field mob frames](../../evidence/enemy-mobs-launch.jpg) · [Guardian frames](../../evidence/enemy-guardians-launch.jpg)

**Production proposal.** Start with one stock **R6 block rig** for the six mob looks and four guardians in the opening art pass. The silhouette and rigid limb swings suit the footage. The source game's R6/R15 setting is unverified. The names and outfits below belong to our game. Heights are existing A1 art targets in studs, measured from the soles to the highest fixed piece of the dressed character. Use the five-stud avatar beside the rig to judge the result.

## Dress one template

1. Insert a block rig with Studio’s Rig Generator. Retain the `Humanoid`, `HumanoidRootPart`, torso, head, two arms, two legs and their standard joints. Use the same idle, run, hit reaction and grounded K.O. poses across a field family. An individual attack starts from a different shoulder or torso pose. [Roblox Rig Generator](https://create.roblox.com/docs/studio/rig-builder)
2. Start with the face, body colors and one original classic shirt/pants set. Paint the lapels, belt, cuffs, boot edges and crest onto the appropriate panels. Check the side of each sleeve and the back of each leg during a stride. Give solid geometry to the pieces that change the outline, such as a hood, shoulder guard or held tool. Fasten each rigid piece to the limb, head or torso that carries it so it follows the stock animation. [Character appearance](https://create.roblox.com/docs/characters/appearance) · [Classic clothing templates](https://create.roblox.com/docs/avatar/classic-clothing)
3. Clone the dressed template into its pockets. Repeat the uniform across levels so a player can recognize the next group across the field. Use the overhead level and HP bar for progression. In the Yard, where three move types mix, vary the torso color, one piece of equipment and the ready stance. Each variant should read when the nameplate is hidden.
4. Make a guardian from the same template. Scale the whole model uniformly first, then fit its headwear and signature equipment. Check the soles, shoulder swing and tool grip again at court size. Keep a label attachment above the highest fixed piece, a hand/tool attachment for the cast and a ground origin projected from the root between the feet. The red highlight, exclamation, freeze coating and floor warnings are temporary combat states.

## Field mobs for the opening four regions

The left column describes the recorded outfit. The right columns specify the proposed wardrobe and how a player should recognize the mob in motion. Pocket counts and attack shapes follow the [field encounter table](../02-world-combat-and-content.md). The individual Yard attacks are authored choices.

| Reference outfit | Our mob and scale | How to dress and pose the rig |
| --- | --- | --- |
| **Puncher Noob** · A 02:29.5. Bare yellow head and arms, simple smile, light torso, green legs. Two Punchers are visible at different depths. | **Pusher** · Yard, 4.8–5.2 | Give all three workers the same uncovered face, navy work trousers and boots. Give Pusher a cream work shirt with a square chest patch and two short, square brass-edged cuff pads. Hold one fist ahead of the other. The lead cuff comes straight toward the player on the jab. |
| **Slugger Noob** · A 02:31. The plain light shirt meets both shoulders flush. Both empty arms swing freely as it runs. | **Sweeper** · Yard, 4.8–5.2 | Sea-green shirt, curved chest patch and a short crescent bracket along the outside of one forearm. Leave the hand and the gap to the hip visible. Carry that arm low and across the body before the close sweep. The arc reads side-on while the square-cuffed Pusher reads head-on. |
| **Brawler Noob** · Fresh 01:13.4. A pink torso picks this one out beside a pale-shirted neighbor with the same head and legs. | **Charger** · Yard, 4.8–5.2 | Ochre work shirt, triangular chest patch and one forward-pointing ceramic shoulder guard. Keep the opposite shoulder bare of armor. Tip the torso forward and present the guarded shoulder down the lane so the silhouette gives away the charge during the wind-up. |
| **Bacon Hair** · A 05:23–05:25. The group repeats swept brown hair, a pale blue open jacket, white center shirt and dark trousers. | **Relay Scout** · Grove, 5.0–5.4 | Use one close-fitting hood, a damp teal jacket with a pale center placket and low brass clasp, and dark work trousers. Fit two short aerial rods behind one shoulder and a wrapped wooden signal tool in the hand. Let the hood and pale shirt opening identify the group head-on. From behind, the rods clear the hood. A hood-edge or pack-trim swap is enough variation between pockets. |
| **Desert Raider** · A 09:14.5. A low cap shades an exposed face. Pale patterned sleeves and legs surround darker straps across the chest. | **Dune Salvager** · Basin, 5.1–5.6 | Dress the block body in sand canvas with a dark diagonal load strap, one ochre shoulder flap and weathered boot cuffs. Use a low sun cap, a small flat shield close to one forearm and a short spade in the opposite hand. Turn the shield edge-on and lower the spade before the lane sweep. Keep the dark strap visible against sand at field distance. |
| **Frost Ninja** · A 11:17.4–11:18. A pale face and dark head ornaments sit above black clothing with a strong cyan diagonal and small cyan marks. The uncoated runner is readable beside a frozen target. | **Rime Acolyte** · Array, 5.4–5.9 | Use a navy wrap, raised cyan collar, pale face and dark boot soles. Paint one broad diagonal cord across the torso. Fit a short angled survey blade to the lead arm and a pale edge to its cuff. Turn that shoulder forward before the lunge. Through ice, the dark torso and the gap between the legs should still show which way the caster faces. |

![Six timestamped field mob outfits from the reference recordings](../../evidence/enemy-mobs-launch.jpg)

## Guardians on the same body

The dimensions give dressed height × shoulder width in studs. Keep the feet, head and two swinging arms easy to find from the court entrance. Use the larger costume pieces to show where the next attack starts. [Guardian attacks](../02-world-combat-and-content.md)

| Reference at court distance | Our guardian | Costume and attack pose |
| --- | --- | --- |
| **Noob King** · A 02:39.5–02:41.6. Same yellow head and arms and green legs as the field family. A blue torso, crown and crossed hilts above the shoulders give the larger figure its rank. | **Yard Custodian** · 8.5 × 4.8 | Keep the workers’ exposed face and trousers. Add a cream ceramic work vest over navy, a gauge offset on the helmet brim and two broad forearm plates. Hang both arms low at idle, lead the lane with one plate and lift both arms for the disc. The gauge sits clear of the face. |
| **Outlaw** · A 05:40–05:41. Broad black hat, dark face covering, red plaid shirt, belt and blue jeans. The hat and belt divide the large body into readable sections. | **Relay Marshal** · 9.3 × 5.3 | Dress the Scout body in a long split teal signal coat. Fit a lantern over the chest and two offset semaphore paddles above the shoulders. Turn the lantern toward the lane, tip the shutter for the flash and spread both paddles for the disc. Hinge the shutter on the lantern accessory. |
| **Sand Sultan** · A 09:38. Dark head covering, patterned torso, gold-banded forearms and dark legs stand out against the pale court. | **Sunwell Regent** · 10 × 5.8 | Dark uniform, gold-edged canvas mantle and split solar-dial crown fastened to the head. The two-ended survey staff is the widest moving feature. Aim it down the lane, plant its butt for the disc and tip it three times for the eruption. Leave daylight between crown, staff and head in the side view. |
| **Dominus Frigidus** · A 11:33.7. Cyan hood around a dark face, white robe with bold black marks and a dark diagonal sash. The dark face and diagonal remain visible on snow. | **Rime Astronomer** · 11 × 6 | Give the rig an indigo torso and legs, a pale lens hood and two open instrument rings mounted around the torso. Keep dark space inside the hood and between the arms and coat. Turn the rings edge-on for the lane, open the lens for the pulse and level the rings for the disc. Check all three poses through the ice effect. |

![Four timestamped guardian outfits from recording A](../../evidence/enemy-guardians-launch.jpg)

## Later World 1 reference

Fresh reaches three further fields. These pairs establish how the reference carries the same avatar construction into later outfits. They are the next three entries after the four-region review milestone in the ten-guardian production roster. [Later field and court frames](../../evidence/enemy-looks-later-world-one.jpg) · [Later-zone build instructions](09-enemy-implementation-handoff.md#6-extend-the-commissioning-pass-through-the-tenth-guardian)

| Field | Ordinary mob | Guardian |
| --- | --- | --- |
| The Volcano | **Magma Imp**, Fresh 19:06. A small smiling head with dark horn-like side pieces sits over bright red, ember-patterned arms, shirt and legs. The repeated suit does most of the work in a group. | **Dominus Infernus**, Fresh 20:41.5. Red patterned limbs repeat the field palette. A much larger dark shape trails behind the shoulders and changes the side profile. |
| Toxic Wasteland | **Toxic Scavenger**, Fresh 35:23.5. Yellow protective suits repeat across the group. Dark face openings, chest panels and bands across the limbs break up the yellow. | **Dominus Vespertilio**, Fresh 26:56. A dark hood, broad square shoulders and patterned charcoal clothing stand out in front of the green-lit gate. |
| Thunder Peaks | **Valkyrie**, Fresh 38:46.5. The nearest mob has a blue headpiece, pale face, dark clothing and bright trim at the cuffs and neckline. Fire and alert icons obscure some neighbors. | **Dominus Aureus**, Fresh 38:29.8. A gold headpiece and pale wing-shaped side ornaments widen the head silhouette above a dark, gold-trimmed outfit. |

The Worlds index names Formidulosus, Astra and Empyreus. Their in-court appearance and the mobs in their fields remain **Open**. The [outstanding capture](../../parity/open-questions.md#enemy-outfits-beyond-thunder-peaks) describes the views needed.

## Integration and visual review

The existing world preview places a Blender figure at each named spawn. The Yard encounter currently selects the first descendant `MeshPart`, uses its bounds and orientation to create `EnemyQueryHull`, and applies visibility and hit highlighting to that mesh. For the rig conversion, keep the spawn names, pocket membership and encounter IDs. Use the rig root for facing, an explicit body-sized query hull for hits, the head attachment for the single encounter nameplate, and the whole dressed model for show/hide and hit feedback. Use the encounter’s existing HP and K.O./respawn flow. A hidden guardian must take its hat, face and held tool with it. [World preview figures](../../../tools/world_figures.py) · [Yard encounter registration](../../../src/server/managers/YardEncounters.luau)

| Studio Play view to pair | What the reviewer should be able to see |
| --- | --- |
| **Mixed approach** · Fresh 01:13.4 and A 05:23–05:25 | Stand at player height and draw a full pocket. With labels hidden, identify all three Yard workers by cuff, crescent and shoulder. Restore labels and check that the face, feet and neighboring target remain visible as the group closes. At 25 and 60 studs, repeat the family recognition check against its own field. |
| **Color and pose under effects** · A 09:14.5 and 11:17.4–11:18 | See one uncoated mob beside a flashed or frozen neighbor. Check the cap and strap against sand, the collar and soles against snow. In a side-on wind-up, identify the casting arm, facing and nearest warning edge before damage lands. |
| **Guardian size, attack and clear** · A 02:41.6, 05:41, 09:38 and 11:33.7 | Put the avatar beside the guardian at the same depth for a scale view. Then pair the recorded approach, wind-up and impact with our court at matching zoom, pitch and occupancy. On K.O., check the whole costume leaves with the body, the reward is visible and the respawn restores the dressed rig. [A1 review shots](02-model-work-orders.md#a1-reference-shots-and-acceptance) |

**Review status — Open.** The sheets show the reference. Acceptance requires paired native Play views of the dressed rigs in the existing project place and the owner’s review.
