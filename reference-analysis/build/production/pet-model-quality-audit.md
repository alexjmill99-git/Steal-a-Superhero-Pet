# Pet model quality audit

**28 November 2026 · World One and shop roster**

**52 of the 77 modeled pets need a body rebuild.** Eighteen have a recognizable foundation but need a major anatomical change. Seven can retain their silhouette and receive a smaller detail pass. A further eight shop identities have artwork and no body in the current follower pipeline. These are art-review judgments. Owner acceptance remains open.

[Open the illustrated audit of all 85 pets](../../evidence/pet-model-audit.html). Each modeled pet has a front three-quarter view, a rear three-quarter view, its current collection artwork, an avatar-scale lineup, the visible failure and a proposed correction. Search by name, ID or animal, or filter by verdict.

[Native hub and model comparison captures](../../evidence/pet-model-audit/README.md)

## How smaller pieces improve the rebuild

**Use more, smaller bricks to sculpt the animal at its existing oversized scale.** Start with its weight-bearing masses. On a cat, the shoulder and thigh need width, the waist pulls inward and the hock steps back before the paw comes forward. Build each transition from short plates of different widths, depths and offsets. If a large rectangular core still protrudes through the waist, narrow it there so the smaller pieces actually determine the outline.

Keep the LEGO look through flat brick faces, stepped edges, overlapping plates and exposed studs at a consistent scale. Place studs on surfaces wide enough to carry them, such as a wing root, shoulder cap or upper scute. Use thinner tiles and wedges at a wing edge, eyelid or claw tip. Keep clear space inside a coil, between legs or around a hooked beak. Those openings help a player read the animal when individual studs become too small to see.

| Example | How to spend the extra pieces | What should improve in Play |
| --- | --- | --- |
| Inkwake’s mantle and arms | Stack offset courses that widen through the mantle and narrow toward the crown. Start each arm several plates wide, overlap progressively smaller pieces around bends and roll selected tips to expose pale sucker pieces. Leave purple studs across the mantle and broad arm backs. | Beside the avatar, the dome should rise over the eyes. Looking down, players should be able to follow eight arms to separate tips. The pale underside should reveal the direction of each curl. |
| Stormnet’s abdomen and legs | Build a raised abdomen with shorter plates above and below its widest course. Widen the upper legs with layered armor, place several small facets around each knee and taper the shins into pointed feet. Keep studs on the broad chitin plates. | From the side, separate knee heights should break the skyline. From above, four pairs should fan out from the smaller front body, leaving the raised abdomen visible behind them. |
| Whiteout’s ribs and hips | Step cheek wedges outward, overlap short studded shoulder plates, inset the flanks at the waist, then widen the hind thighs above angled hocks. Make each snow paw from several offset toes. | In rear three-quarter view the viewer should see a narrow waist between substantial shoulders and hips, with broad paws beneath them. The ruffs and bobtail should distinguish the lynx beside a leopard. |

The illustrated audit gives each modeled species its own smaller-piece construction and expected improvement. The eight shop-only pets have a first-build check. The two diagrams are proposed construction details. The Studio screenshots show the audited models. [Construction diagrams and species entries](../../evidence/pet-model-audit.html#construction)

For the before-and-after review, frame the original and rebuilt pet at the same avatar scale. At follower distance, look for the change in outline, stance and gaps from the front, side and rear. Up close, check the plate overlaps, visible studs and clearance through one moving joint. A successful rebuild should show its anatomical improvement in both views.

## Where the construction breaks down

The same builder supplies **64 bodies**, across S14–S58, L01–L18 and F01. Its starting shape is a rectangular torso, a shorter shoulder block and a dorsal cap. Its head starts as another cuboid with a flat face carrier. On many animals the shoulder or cap sits inside the outline of the core. A stud or colored trim tile then changes the surface while the side still reads as a single uninterrupted wall. The three starters and ten supplied models use different assets and have individual findings in the audit. [Rig builder](../../../src/shared/Pets/AtlasPetRig.luau) · [Body recipes](../../../src/shared/Pets/AtlasBodyRecipes.luau) · [Follower model selection](../../../src/client/controllers/PetController.luau)

| Pet | What the player sees | First geometry change |
| --- | --- | --- |
| [Inkwake](../../evidence/pet-model-audit.html#S28) | A wide purple box, a pale shelf across the face and eight short, nearly straight spokes. In the card, the mantle rises above the eyes and the arms curl far enough to expose their undersides. | Build an oval mantle above a central arm crown. Use broad overlapping roots, narrower midsections and curled tips. Put pale sucker plates on the insides of the bends. Replace the shelf with a small off-center siphon. |
| [Stormnet](../../evidence/pet-model-audit.html#S25) | Four near-side legs align along a flat wall. Each consists of two rectangular bars held at a fixed bend. Three brass fins sit where the card shows a net wrapping a raised abdomen. | Split the front body from a domed abdomen. Fan four pairs out from the front body, stagger their knee heights and build plated knees between wider upper segments and fine pointed feet. |
| [Glassrain](../../evidence/pet-model-audit.html#S53) | The moon jelly has a flat roof, square face and four appendages that read as supporting legs. | Step rings outward to the bell rim, scallop its lower edge and hang four unequal folded bundles from underneath. |
| [Starlace](../../evidence/pet-model-audit.html#S45) and [Crownfang](../../evidence/pet-model-audit.html#S51) | The eel is straight across most of its length. The cobra rises at a right angle from a rectangular base. | Establish the eel’s continuous S-curve and the cobra’s planted coil as separate body plans. Use overlapping sections so both curves survive a turn. |
| [Blueflash](../../evidence/pet-model-audit.html#S31) and [Foilwing](../../evidence/pet-model-audit.html#L16) | The firefly lacks the spread wings and rear lantern in its print. The dragonfly’s near and far wing panels merge over a short body. | Give the firefly domed wing cases over a pear-shaped lantern. Give the dragonfly four separate wing roots, large lateral eyes and a long segmented abdomen. |
| [Eclipsa](../../evidence/pet-model-audit.html#S43), [Longnight](../../evidence/pet-model-audit.html#S56) and [Vortexlynx](../../evidence/pet-model-audit.html#F01) | The ocelot, leopard and lynx share upright ear spikes, a straight flank and a short tail. Their prints promise different animals. | Give the ocelot a balancing tail and rounded ears, the leopard a long low spine and heavy climbing paws, and the lynx a short bobtail, broad cheek ruffs and oversized forepaws. |

In the live follower models, **119 of Inkwake’s 158 visible parts and 74 of Stormnet’s 101 are pieces named as studs**. Each octopus arm has one joint for its whole two-segment shape. Each spider leg likewise has a single pivot for both bars. Adding another row of studs would leave the same profile. Smaller bricks earn their place when they turn the mantle, bridge a joint, taper a shin, open a wing gap or show which side of a limb faces the camera.

## Online 3D model references

| Model studied | Construction worth adapting |
| --- | --- |
| [LEGO Creator Sunken Treasure Mission, 31130](https://www.lego.com/en-us/product/sunken-treasure-mission-31130) | The red octopus carries an egg-shaped mantle above a low crown. Short hinged runs change direction and expose contrasting undersides. This supplies a brick-built example for Inkwake’s card. |
| [Mylenium’s original octopus build](https://myleniumsbrickcorner.wordpress.com/2019/05/23/krakken-alert-an-octopus-moc/) | The builder describes fitting slopes on the sides, front and top to give the mantle volume, then spacing eight ball joints at the arm roots. These are two concrete modeling problems to solve separately on Inkwake. |
| [LEGO Creator Surprising Spider, 31159](https://www.lego.com/en-us/product/wild-animals-surprising-spider-31159) | The rear mass rises behind the face. Changes in direction, joint hardware and differently angled feet separate adjacent legs. Stormnet can borrow that structure while retaining its lean garden-spider proportions. |
| [LEGO Ideas The Insect Collection, 21342](https://www.lego.com/en-us/product/the-insect-collection-21342) | The mantis emphasizes its folded forearms and narrow thorax. The Hercules beetle emphasizes domed cases and a projecting horn. Fine support legs work when those larger landmarks are present. |
| [LEGO Creator Majestic Tiger, 31129](https://www.lego.com/en-us/product/majestic-tiger-31129) | The shoulder, belly, hind thigh and paw have different cross-sections. The running line from hip to hock gives the leg bend and load. Apply that ordering to the cats and build each tail to its species. |
| [LEGO Icons Kingfisher Bird, 10331](https://www.lego.com/en-us/product/kingfisher-bird-10331) and [Creator Fantasy Forest Creatures, 31125](https://www.lego.com/en-us/product/fantasy-forest-creatures-31125) | The kingfisher’s broad inner wing breaks into pointed overlapping feathers. The small owl spends its largest round shapes on the facial discs and uses just a few pieces for each foot. Both preserve the animal at different detail budgets. |

The project’s visual reference at **PetReference2 01:28** makes the same point at Roblox distance. The dark companion’s ear, muzzle and tail project beyond the torso. The round green companion narrows toward its feet in successive offset layers. At **01:36**, the body outlines, tail and sprout still separate the two in shadow. Our oversized proportions are an owner decision. [Reference comparison and native lineups](../../evidence/pet-model-audit.html#reference) · [Species anatomy and model briefs](../pet-atlas/designs.json)

## Order of work

1. **Rebuild Inkwake and Stormnet first.** Use their current prints, retain their palettes and establish the two different limb constructions. From a high oblique view, trace eight separate roots to eight tips on each animal. At follower distance the first read should be a mantle with curling arms for Inkwake and a raised abdomen on angled legs for Stormnet. Check the siphon and front guide against their existing cast sockets.
2. **Prove the body plan on Glassrain, Starlace, Crownfang, Glassbolt, Hollowbell and Vortexlynx.** This covers bell, eel, coiled snake, mantis, whale and cat. Prioritize a curved side wall, changing cross-section and a readable load-bearing or flexing joint. Keep studs on exposed plates where they convey the size of the pieces.
3. **Recheck the rest in their own families.** Use the species rows to distinguish haunch from hock, wrist from inner wing, shell from belly and fin root from tail stock. Preserve the workable starting points, particularly Springback’s open coil, Switchstep’s pads, Rivetclaw’s front armor and Tideshell’s layered skirt. Reconcile Prismhorn’s current purple model and print with the owner’s blue direction.

For review, put the rebuilt animal beside a human-scale avatar and its nearest lookalike. Compare front three-quarter, side and rear views in neutral and moving poses at the same camera distance. At collection size, cover the name and check the face plus the defining anatomical feature. In Play, examine one turn and one cast for gaps between smaller bricks, displaced sockets, or silhouettes lost behind effects. These are proposed acceptance checks for a future rebuild.

**Evidence scope.** The review used a private Studio Play snapshot of the mapped project. All 77 physical IDs resolved and appeared in the production follower renderer, staged in groups of up to four with the same 5.46-stud avatar. The gallery also uses individually framed rest models and collection-front images resolved by the game. P01–P02 and E01–E06 resolved to artwork only. The report judges visible body construction. Full locomotion cycles, evolution variants, ability choreography and device performance remain ungraded. No game assets were edited in this review.
