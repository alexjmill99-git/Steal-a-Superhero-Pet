# PetReference3 · Pet body and surface study

The owner selected this walk-through as the visual target for new and rebuilt pet bodies, including **physical faces**. Use our species, pack colors, expression and relative size. Match how the reference constructs volume, separates colors and places surface detail. Earlier Studio captures are comparison models. [Reference board](../evidence/pet-reference3-style.jpg) · [Starter comparisons](../evidence/pet-reference3-starter-comparison.jpg)

## What changes as the camera moves

The recording runs 2:15.87 at 3436 × 1366, 30 fps. The opening pen orbit shows small companions from opposing angles. The crowded pen, canyon encounters and second pen give progressively more complex examples. The travel and menu transition around 1:30–1:40 provides little model evidence. Seek the original with `refshot.py frame pet3 mm:ss`.

| Time | Observed in the recording | Carry into the build |
| --- | --- | --- |
| 0:02–0:12 | The green sprout reads as a near-round mass from behind. Narrowing green courses, a split pair of leaves and pink bud finish its top. The dark quadruped beside it has an elongated back, short pale paws, tall ears and an upturned tipped tail. | Draw a different rear silhouette, stance and distribution of mass for each species. A standard torso with swapped ears would lose the distinction. |
| 0:20–0:32 | A flier has a long segmented neck, parted beak and arched wing with a dark perimeter. On a long dark-blue swimmer a single yellow zigzag remains visible across several body sections. A large white animal stands out through clusters of gold on a predominantly pale body. | Spend contour detail on the appendage that identifies the animal. Give secondary color a continuous route the eye can follow. Preserve clean stretches between accents. |
| 0:48–0:54 | On the green companion, the cheek tabs and eye surrounds project from a pale front plane. A bright highlight sits within the dark-framed colored eye. The narrow green crown edges look smooth beside the square repeat on broad panels. A cactus uses a related face scale with different arms, outline and colors. | Give the eye surround, inset pupil, brow and projecting muzzle distinct depths and colors. Compare them as the head turns. Use the pack expression to choose how wide, narrow or side-set the eyes are. |
| 0:56–1:03 | The sunfrill spreads into a broad radial fan seen head-on and narrows sharply from the side. Turquoise inserts repeat around its warm rim and echo its eye color. | Specify fan diameter **and thickness**, rib roots and outer tips on the same kit. Describe where the rim color turns onto the back. |
| 1:08–1:14, 1:24 | The Mesa Ram has a projecting white snout, nostrils, squared eye frames and an open, angular curl. Cream, orange and rust flank courses end at different heights and cast small shadows. The narrow shins have square bumps and terminate in dark hooves. | Model coat lips, horn opening, muzzle projection and leg joints. Compare an orbit in clay before checking color. Painting those bands onto an egg would give the right colors and the wrong side view. |
| Around 1:21 | The scorpion carries a low, wide body between flat pincers and an upright segmented hook. Red joints separate the pale tail sections. | Reserve triangles for the pincer opening, elbow turns and tail arc. Check daylight between appendages in oblique views. |
| 1:44–1:53 | The purple orb surrounds two bright eyes with a raised ring of plaques. The sail-backed reptile has long separated jaws, a narrow red mouth interior, small teeth and a slit eye. On the red wing, square repeats occupy wide membrane panels between raised dark edging and narrow gold ribs. | Preserve different ways to make a face. A slit eye can be a recessed opening under a ledge. Match material coverage panel by panel, including membranes where the reference shows relief. Exclude aura and cast light from base color. |
| 2:04–2:14 | A broad-faced ape, blue swimmer and purple multi-headed creature share the pen. The swimmer has long smooth-looking panels with cyan accents. On the hydra, square repeats occupy broad purple leg faces and pale chest bars. Dark caps and orange outlines frame them. The necks and open jaws separate at pen distance. | Let repeated relief appear on selected large planes and disappear into the body color with distance. Build contour breaks, jaw gaps and chest shelves large enough to survive that transition. |

## Surface calibration

At 2:08 the closest purple lower leg shows about three to four repeats across a forward panel and roughly five rows vertically. At 0:48 a narrow trim edge can show no repeat while an adjoining pale side piece carries one prominent square. These counts describe particular **visible panels** at those angles. Use an analogous panel and match its displayed width first. Count across the central, least foreshortened row. Check the shape of one square, spacing, direction of the rows, edge clearance and whether the repeat obscures the panel border.

For our first finish comparison, keep identical geometry, camera, neutral light and palette. Capture the current shared tile as a control. Select one broad studded region, one smooth rim and one physical eye or mouth detail. On the second finish, correct coverage first, then adjust spacing until the row count at matched panel width agrees with the crop. Finish with a turn in side light and a follower-distance still. If the eye or the seam disappears, address its depth or value contrast before increasing stud strength. Record the chosen settings and the two counts. A measured match in one panel still needs a second panel and a second angle.

The current shared tile contains four rounded-square repeats per edge. At 0.5 Roblox studs per tile its nominal repeat pitch is 0.125 Roblox studs. This describes our material. The footage provides no reliable physical pitch, texture resolution, shader values, UV layout, mesh/normal-map split or triangle count. It does show where the repeat stops and which edges occlude other forms. [Shared tile generator](../../tools/pet_forge/make_stud_maps.py)

## Polycount for the next test

Start one P2 Quad candidate at **5,000 requested quads** as an editable source. A pure 5,000-quad mesh triangulates to 10,000 triangles. An export can contain mixed topology. Record actual quads, triangles, n-gons and triangulated total on the FBX. Keep an untouched copy. Our archived delivery files give concrete starting budgets for simplifying the new result.

| Starter | Earlier input GLB triangles | Blender simplification target | Earlier delivered GLB triangles / meshes | Protect during simplification |
| --- | ---: | ---: | ---: | --- |
| Echowing | 5,760 | 1,500 | 1,869 / 30 | Head silhouette, raised cream lenses, muzzle and fang gap, ear rims, spars and three scallops per wing |
| Springback | 8,823 | 3,200 | 3,622 / 29 | Staggered scute lips over a continuous back, low cream underside, amber eyes and open coil |
| Prismhorn | 9,710 | 4,200 | 4,479 / 25 | Two horn openings, gold rims and ice facets, fleece tiers, horizontal pupils and dark hoof separation |

The delivery counts come from the indexed triangles in the earlier S02 forge, S01 kit 7 face-fix and S03 kit 6 forge GLBs. Joint overlap and caps add triangles after simplification. Start at the species' previous target and compare against the same full-detail source under the same camera. If simplification closes a horn, flattens an eye or erases a visible lip, raise the local budget and compare again. A denser source is justified only if the approved kit clearly shows a feature and that feature is already missing on the raw source. For the eventual Play review, record delivered triangles, mesh count, and median/p95 frame time with the same ten residents, camera and hardware. Scene performance and the reference assets' counts remain open.

## First calibration

Use Prismhorn as the proposed first test. The Mesa Ram offers flank, front and horn comparisons of the same body plan in one recording. Preserve Prismhorn’s grape fleece, cream face, horizontal pupils, gold forked horns with ice-blue facets, and 9.07-stud height. Capture the unedited first output even if it fails. Record kit revision, settings, source counts, first failed landmark, free regional repairs, paid generations, elapsed work and final result. Count a first-pass success only when the original candidate passes the four view checks, physical face, silhouette landmarks and material-layout review before retries or manual reconstruction. Report successful first outputs divided by all tested kits, and report repaired successes separately. One ram can settle an art decision. Repeat on Springback and Echowing to test how well the process transfers.


### Checks exercised before a new generation

The archived Springback geometry passed all four silhouette checks. Its lowest IoU was 0.917 and its largest width-to-height error was 1.89%. Stretching the front view yielded IoU 0.925 after mask fitting, yet its aspect error was 25.87%. The checker rejected it and also reported an empty back and missing right mask in that run. This is why the trial requires both measurements.

Four local Blender passes exercised the new physical-face setting on archived geometry. With Springback's old options still present, physical mode skipped muzzle painting and face-seat flattening. The legacy configuration still produced its painted head. On Echowing, 62 vertices across two small disconnected details survived simplification and export, with 1,496 adjusted triangles against a 1,500 target. These tests verify tool behavior. The first newly modeled physical face and the PetReference3 material match still need visual review.
