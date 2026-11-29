# W1 · Walk the world

Open the [Phase 1 Studio place](../../../build/World-01-Expedition.rbxlx) and press **Play**. This review covers the map, from the plaza and training fixtures to the four encounter fields, courts and final overlook. Start at the first trainer with the normal player camera. Compare the space it occupies on screen, the next visible destination and the distance between decisions. [Visual review](../../evidence/w1-blender-review.html) · [Original camera measurements](../../evidence/world-camera-rulers.jpg)

## Five stops for the review

| Stop | Walk and look |
| --- | --- |
| **1. Your base and its neighbor** · Z 89, 145 or 201 | Start 14 studs in front of your assigned gate. Press **E** beside the lift to preview the next price and added plates. Choose a disc on the small ground tray. Check the color along the plot border and rail caps. Walk across the open tan floor and check the paw-marked assignment pedestal beside the rear lodge, then look back to the opposite plot and the field opening. |
| **2. Market and Yard entrance** · Z 234–260 | Walk outbound under the floating shop names. Trails stands on the left. On the right, Auras has a cyan-and-white awning and Potions has a violet-and-white awning with a large flask above it. Step onto the bright ring at each open counter. Continue through the square studded gateway to the Yard. |
| **3. Yard court and two exits** · Z 470–578 | Pass three encounter pockets into the smaller court. Approach the guardian and use **View cleared court**. From the coffer, find the small blue home beacon and the onward gate in one turn. **View guardian** restores the first pose. Try **Return to plaza** to verify arrival at your own base, then take the onward route on the next visit. |
| **4. Grove and Basin** · Z 578–1605 | Follow the stream through the Grove’s grouped canopies and enter the sand through its gate. In the Basin, find the west oasis and the solar instrument. Step into a side pocket, turn back toward the court, and look for snow between the uprights before crossing. |
| **5. Array and overlook** · Z 1605–2261 | Enter between the contrasting shelter roofs, cross the flush blue ice and follow the mast to the last court. Walk through the arch to the enclosed deck. Face back toward the Array before returning to its beacon. The fourth clear leads to Volcano in the original. The deck marks this map’s current boundary. |

The trainer, stalls, field groups and guardian poses establish position and scale. The two court controls and the return trip support this walkthrough. Training grants, purchasing, combat, drops, carrying, banking and the player HUD have separate gameplay and interface reviews. [Court preview controller](../../../world/CourtPreview.client.luau) · [Build phases](README.md)

## Dimensions in the saved place

Positive Z points away from home. Dimensions are width × length in Roblox studs. Guardian and coffer share a floor mark at X 0. The return beacon stands at X −11 at the same depth.

| Space | Field width × length and Z bounds | Court width × length and Z bounds | Guardian / coffer Z |
| --- | --- | --- | ---: |
| Headquarters | 225 × 195 · 65–260 | Three plot pairs at Z 89, 145 and 201 | — |
| Calibration Yard | 184 × 210 · 260–470 | 120 × 108 · 470–578 | 529.40 |
| Relay Grove | 214 × 286 · 578–864 | 136 × 125 · 864–989 | 932.75 |
| Sunwell Basin | 224 × 408 · 989–1397 | 144 × 208 · 1397–1605 | 1511.40 |
| Rime Array | 236 × 416 · 1605–2021 | 156 × 216 · 2021–2237 | 2139.80 |
| Rime overlook | 48 × 24 · 2237–2261 | Open connection to the Array and three outer rails | — |

Each plot extends **66 studs deep and 45 along the street**, with a single 12-stud gate. The gate mouths sit at X ±39 and their arrival marks at X ±25. The opposing deadlift platforms leave 55.4 studs between their leading edges. Trails stands at (X +37, Z 243), Auras at (−38, 245) and Potions at (−68, 238). Their open fronts face the centerline at Z 234. The hub gateway has a 38-stud collision opening. Field-to-court jambs leave 22 studs and each onward gate leaves 28.8. The plaza’s inner cliffs range from 44 to 66 studs high, with planted earth shoulders and a rear range of 72–90. The owner chose the smaller plaza and plot footprints. Absolute widths in the source game remain open. [Hub](../../../tools/world_hub.py) · [Fields](../../../tools/world_fields.py) · [Courts](../../../tools/world_courts.py)

## How the route was checked

In Fresh at 34:00–34:01, the player buys Toxic Trail and the displayed speed reaches 80. The desert begins around 34:33.5–34:34, its court around 34:38.5–34:39, and ice around 34:41–34:41.5. The ice court begins around 34:46–34:46.5 and ends around 34:48.5–34:49. The player turns and attacks. Half-second bracketing yields about **4.5–5.5 seconds per field and 2–3 seconds per court** in these late regions. [Fresh recording](../../../GameReferenceFresh.mp4) · [Threshold observations](../../17c-fresh-late.md)

| Route | Trial speed | Field, three-run median | Court, three-run median |
| --- | ---: | ---: | ---: |
| Calibration Yard | 30 studs/s | 7.00 s | 3.60 s |
| Relay Grove | 30 studs/s | 9.53 s | 4.17 s |
| Sunwell Basin | 80 studs/s | 5.12 s | 2.60 s |
| Rime Array | 80 studs/s | 5.20 s | 2.70 s |

The 27 November 2026 Studio walkthrough timed three passages across each threshold, beginning the Yard at Z 260. The complete route measured 47.38 seconds including the home approach and terminal. The avatar stayed grounded in all 8,531 sampled movement frames, with minimum health of 100. Both late fields and both late courts fall within the source ranges above. The Yard and Grove speed is an authored comparison pending a controlled speed-30 recording from the original.

## W1 route and camera checks

A denotes the [original superhero session](../../../BaseGameReference.mp4), Fresh the [longer superhero session](../../../GameReferenceFresh.mp4), and Pet the [companion-game session](../../../PetReference.mp4). Match player height and framing before comparing scenery. The tolerances below are proposed review criteria. [Annotated frames and crops](../../evidence/world-camera-rulers.jpg)

| Recreate this view | What the recording shows | Check in this place |
| --- | --- | --- |
| Trainer to aisle · A 00:35 | The nearby price board, plot and neighbor share the frame. Across the lawn the bright opening is about one fifth of the frame width from the left in this angled view. | At the first west trainer, face the pen, then turn toward the Z 260 opening from the same spot. Check the gate mouth and forward destination from the operating position. |
| First court approach · A 02:36, 02:38 and 02:40 | The guardian stands on a pale pad below the taller exit. Columns enter both sides of the frame as the player approaches. Both edges of the red warning strip remain visible on the paving. | Walk X 0 from the final Yard pocket through Z 470. Use the guardian pose at Z 529.4. Compare the framed subject, court edges and visible portion of the exit. |
| Cleared court · A 02:43.5, 02:48.8, 06:00 and 10:16 | After the pickup the nearby return and far arch are visible together. At 06:00 the return is on screen-left and the arch frames sand. At 10:16 the sand court frames snow. | Toggle the court. From about 12 studs behind the coffer, compare the near beacon against the open route through the arch. Walk both branches. Use the next biome’s surface and silhouette as the landmark. [Reward sequence](../../evidence/06-chest-and-exits.jpg) |
| Two late regions · Fresh 34:33.5–34:49 | The player crosses sand and snow with an upgraded trail. Each field and court has a visible boundary and a different pace. | Record three runs with a consistent starting side and speed. Compare each late field and court median with the ranges above. |

## W2 hub surfaces and placement

A 00:35, 03:42 and 07:12 show a bright lawn, a dark training mat and strong trim around the plot. Pet 01:06 and 01:15 show a pale pen floor and a trainer immediately outside. Here the deadlift platform is 9.7 × 6 studs with a 0.253-stud walking surface. The 7.00 × 3.10-stud tray outside the gate holds three rows of five swatches. Each choice colors six pieces around the tan floor and timber enclosure. The open interior accommodates free placement when residents are introduced. A Studio playtest verified clicking, owner-only changes and respawn at the assigned base. [Superhero plots](../../evidence/08-holders.jpg) · [Companion pen and trainer](../../evidence/pet-follow-fight-and-pen.jpg) · [Base ownership and color](../../../src/server/managers/BaseColorManager.luau)

Fresh 01:01 and 03:17–03:21 show a freestanding upgrade board beside the mat. The 6.10-stud-wide face on our stand shows the current and next level, cash quote and Robux quote. In Studio, preview the first two upgrades and reset with a third press. At A 07:08 the bulk-placement pedestal sits against the rear landmark. Our paw-marked pedestal stands in front of the lodge and shows the empty-pen response. These walkthrough states are local to the plot owner. Cash spending, paid upgrades and assignment with owned pets belong to gameplay. [Spawn comparison](../../evidence/spawn-plot-fixtures.jpg)

At A 04:02, 04:06 and 04:20, Trails stands apart and Auras and Potions sit side by side on the right of the outbound route. A rankings board rises behind Auras. Repeat the approach in Studio from X 0, Z 195–205. Check the striped roofs, open dark counters, pale tread bases, floor rings and colored titles. The cyan counter should sit immediately left of the violet flask in this view. [Shop reference and positioning](02-model-work-orders.md)

**Offer displays.** A 00:06–00:12 and B 00:16–00:32 show floor-standing pack displays on the hub lawn. A 07:38–07:43 shows a towering limited card beside the Trails stall. Every display uses one stepped pedestal: an indigo studded base on a yellow plinth lip, a violet riser with a yellow cap at the back, and a dark front wedge. The wedge carries a thick green capsule reading **Buy! (R$) price**, with a round **?** for odds on the pack displays only. On a pack display a tall foil wrapper (6.4 × 9.4 studs between crimped silver seals) stands upright on the riser inside a sunburst in the set's colour. Above it floats an arc of overlapping sample cards: the centre card is 7.4 × 9.25 studs and wider than the pack, as at A 00:06; the side cards are 74 % and 58 % of that, lower, leaned outward and turned in. The set name follows as "… Pack" in the pixel font, topping out near 25 studs. The featured stand leans a 9.6 × 12 card back 18° on a yellow rail inside an orange sunburst. Above it, "left / total LEFT" sits small over a large **LIMITED!**. `Hub/SpawnOffers` places the four limited sets on the lawn either side of the centre aisle. Each faces spawn, turned 25° toward the aisle, leaving the aisle about 21 studs wide. Bell Tower Court (R$149) is at (−18.5, 117), Three Tempests (R$299) at (+18.5, 117), Polar Soundings (R$129) at (−18.5, 173) and Sunfoil Guild (R$79) at (+18.5, 173). The Vortexlynx stand (R$999) is at (+82, 236), beyond the Pen income board and facing down the aisle. The client draws the wrapper and cards with the shared pack and card renderers. One **View offer** prompt per pedestal opens the Shop with `ShopFocus` set to that offer. The displays never open a payment prompt. Shop listings, odds Details, purchases and the shared 1,499-copy allotment are commerce work. Until the server publishes `FeaturedCopiesLeft`, the headline shows the edition size. Open items: the reference's rotating display face (B 00:16 → 00:31.8), whether the fan's outer cards lean outward or inward (the perspective at A 00:06 is ambiguous), and the cyan structure at the far right of A 00:08. None of these is reproduced. [Builder](../../../tools/world_offers.py) · [Display art and prompt](../../../src/client/controllers/SpawnOfferController.luau)

## W3 field materials and court composition

| Recorded view | Landmark, surface and camera checks |
| --- | --- |
| **Yard** · A 02:16.5 and 02:40 | Bright ground ends at gray buttresses and a pale court. Broken pillars and narrow caps mark its edge. At 1100 × 462, the avatar at 02:40 measures about 60 pixels tall. Just left of the feet, near x 385–442 and y 267–293, diagonal surface marks repeat at 11–13 pixels. Match the avatar height and measure at least four intervals. The proposed pitch is 0.15–0.25 projected avatar heights. Check a moving pan for shimmer. |
| **Grove** · A 05:18 and 06:00 | Canopy bands frame a clearing, with trunks and shadows visible below. A thin stream crosses behind the first encounter and sand appears through the final arch. From our first pocket, look through the trees toward the brook near local Z 75 and the next landmark. Check that trunks leave distinct clearings and side pockets retain a view of the route. |
| **Basin** · A 09:12 and 10:16–10:20 | Broad tan steps rise behind the fine ground texture. The oasis and palms sit to the right of the far gate in the reference entry shot. A tent and pillar stand off the path. Our west oasis is near (−57, 0, 1052). Frame it with the forward destination, then look from one camp toward the court and through the arch into snow. |
| **Array** · A 10:23 and 11:28–11:34 | The entry group sits between dark-blue and red shelters around 30% and 74% of the picture width. White cap layers and conifers break the skyline. Follow the flush crossing near local Z 104. Compare snow, translucent ice, shelter roofs and the darker fighting surface during the same pan. Reserve a 10 × 44 warning strip and a 16-stud-radius disc for the later combat readability test. |

At A 02:39.8 the warning strip spans about three avatar shoulder widths at the player’s feet. At 02:48.8 the forward aperture, avatar and return center around **40%, 50% and 74%** of the picture width. The portal base and player’s feet are at about **68% and 75%** of picture height, measured from the top. Match facing and avatar height first. Compare each horizontal center within four percentage points as a proposed tolerance. Check that trees remain visible through the arch and that the beacon’s base reads against the paving. [Frame rulers](../../evidence/world-camera-rulers.jpg) · [Four source biomes](../../evidence/12-biomes.jpg) · [Live combat comparison](07-gameplay-review.md#g3-expedition-depth-loss-and-co-op)

## W4 dressed world acceptance

- **Repeatable comparisons.** Record the region entrance looking forward, first pocket, guardian from the court threshold, and cleared court looking at its two exits. Save the Studio camera transform, FOV, viewport, avatar height, graphics level and occupancy. Identify each region with its title hidden and record any prop that conceals a subject.
- **Light and texture in motion.** The map uses soft afternoon light at 13:40 with a pale daylight cubemap, exposure −0.07, bloom intensity 0.12 and color-correction saturation −0.03. Compare grass, gray masonry, sand and snow in sun and shadow. Pan laterally and run toward the far aperture on low and high graphics. Check modular joints for shimmer, and verify the warning boundary once live effects exist. [Lighting configuration](../../../default.project.json)
- **Movement and device checks.** Walk each gate edge and return approach, step sideways into each field pocket, and cross the stream and ice without jumping. Repeat on a named phone with the gameplay HUD when available. The comparison target for later dressing is a median change within 0.20 seconds at the same speed, with the late regions also inside the footage brackets.

**Source measurements still open.** To calibrate absolute dimensions, record the original Trails panel at speed 30 with no boost, hold zoom fixed, run straight from the hub opening to each court threshold and onward gate, then traverse the entrance and widest point side to side. Show speed again at the end. For mobile, record landscape with the graphics setting visible, then frame the trainer, first-court return and snow warning with the HUD on. The desktop footage establishes relative scale and visible surfaces. Source UV scale, camera FOV and lighting settings remain open.

## What approval releases

The owner’s review settles the map scale, its sightlines and the four-region route. Record a requested change against a named stop and direction of travel. The phase plan retains the separate hub, environment, game-system and screen reviews. The connected Studio copy received the map through the full Rojo project. The canonical place can also be rebuilt locally from its world and daylight models. [Phase plan](README.md) · [Build instructions](../../../README.md#build-and-run-the-place) · [Authored world](../../../world/WorldReview.rbxmx)
