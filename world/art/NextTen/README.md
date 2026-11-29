# S04–S13 pet models

[NextTenPets.rbxm](NextTenPets.rbxm) contains the ten editable neutral-pose models. The project place stages them under `Workspace.Pet Lineup S04-S13` beside a 5.51-stud R15 avatar. The front and three-quarter views show the scale and silhouette depth before the naming pass. [Front view](../../../reference-analysis/evidence/next-ten-pet-lineup.jpg) · [Three-quarter view](../../../reference-analysis/evidence/next-ten-pet-lineup-angle.jpg)

PetReference2 at 01:28–01:32 shows stepped rectangular forms, fine raised studs and faces built from several values. At 01:34–01:40 the rear view relies on a few large shapes and colors. At 02:26–02:28 the head and short, offset limbs remain readable from a field camera. These ten models apply those construction cues to original species. The hare gets its height from its ears. The gecko stays low and spans nearly twice the avatar’s height from snout to tail. The shell, fins, crests and joint groups turn with the anatomy that carries them. [Art reference](../../../reference-analysis/build/production/03-pet-models-rigs-and-animation.md#read-the-pet-on-the-players-camera)

| Model | Visible width × height × length in studs | Identifying feature |
| --- | --- | --- |
| S04 Zipjack | 3.57 × 6.52 × 4.73 | Swept ears, broad haunches and mint heel guards |
| S05 Mistcloak | 3.83 × 5.65 × 6.71 | Forked white blaze and two tall jade-tipped tail lobes |
| S06 Fennecho | 4.97 × 6.33 × 6.04 | Copper ear forks with an open tuning gap |
| S07 Switchstep | 6.52 × 2.60 × 10.12 | Splayed teal pads and a stepped zigzag tail |
| S08 Rivetclaw | 5.43 × 3.31 × 6.45 | Wide riveted shoulders, ivory face stripe and plated forepaws |
| S09 Frostveil | 3.53 × 6.13 × 8.91 | Frost-rimmed ears and a long stepped brush |
| S10 Voltquill | 4.56 × 5.84 × 6.06 | Broad, staggered rows of metal-tipped quills |
| S11 Fogglass | 5.75 × 4.01 × 5.77 | Horizontal pupils, lens cheeks and folded hind legs |
| S12 Tideshell | 6.62 × 3.75 × 8.16 | Layered scutes, brass front lip and a deep keel |
| S13 Haildrum | 3.95 × 7.33 × 5.12 | Coral crest, flat chisel beak and braced toes |

Each model has named rigid joint groups, `CastOrigin`, `PortraitAim`, `GroundFX` and `Label`. Local −Z is forward. The [face drawings](faces) and [restricted Roblox image receipts](faces/receipts.json) preserve ten distinct sets of eyes, pupils, brows, and species markings. Studio Play loaded all ten assigned decals. The placards kept their physical dimensions and scaled down with the stage before disappearing at the 105-stud cutoff.

The [ability direction](../../../reference-analysis/build/pet-atlas/next-ten-ability-direction.md) records the source cast comparisons and the five moves planned for each species. Animation clips, collection portraits matched to the new decals, live pet registration, and the Niagara and combat passes remain open.

The native models come from the [builder](../../../tools/next_pet_lineup.luau), [S04–S08 source](../../../tools/next_pet_model_data_a.luau) and [S09–S13 source](../../../tools/next_pet_model_data_b.luau). The [Studio staging script](../../../tools/stage_next_pet_lineup.luau) takes the resulting model folder and poses the review lineup.
