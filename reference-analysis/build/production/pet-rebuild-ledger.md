# Pet model rebuild ledger

**Scope change, owner decision, 28 November 2026.** This ledger tracks models, rigs, faces, sockets and locomotion only. Abilities and cast animations are tracked by the [pet ability overhaul](pet-ability-overhaul.md). Cast evidence already recorded in a row describes the old kit.

[Approved benchmark and individual work orders](pet-rebuild-handoff.html) · [Editable manual](pet-rebuild-handoff.md)

## Inkwake pilot

| Species | Starting problem | Physical rebuild | Evidence at player scale | Cloud save | Owner art decision |
| --- | --- | --- | --- | --- | --- |
| S28 · Inkwake | Flat square mantle, broad face shelf and eight short spokes. | Rearward-leaning mantle built from eight bands of pitched plates. Eight independently drawn, tapering arms with three joints each, rolled sea-green undersides and ivory sucker rims. A small cheek siphon carries the casting socket. | The top view separates all eight tips. Matched side and rear views show the swollen mantle narrowing into the arm crown. The original face texture carries the expression, with gold iris pigment overprinted in the same UVs. | Steal a Superhero Pet · 80629123213061 · v185 · AgentBridge #251 | Owner selected v185 as the implementation benchmark |

[Illustrated audit and collection comparison](../../evidence/inkwake-rebuild/index.html) · [Matched views](../../evidence/inkwake-rebuild/matched-views.jpg) · [Animation reel](../../evidence/inkwake-rebuild/motion.mp4)

The private Play check exercised idle, propulsion, left and right turns, recovery and all five S28 attacks. The live cast socket stayed on the moving siphon. The original face decal and gold iris overlay both loaded successfully. The main-place Play check spawned the equipped follower and verified the moving socket. Studio Version History identifies the saved revision as v185.

With ten pen residents and five equipped pets visible, S28 rose from 158 to 442 visible body parts. The population total rose from 1,932 to 2,216. The desktop Studio sample measured median frame intervals of 16.58 ms before and 16.70 ms after across 120 frames per run.

<details>
<summary>84 species with individual designs and open implementation</summary>

The mapped project resolves 77 physical species through three starter templates, ten supplied rigs and 64 atlas recipes. The shop adds eight artwork-only identities. Every existing model is scheduled for a full rebuild, including those with an earlier Refine grade. Each row links to its starting audit and its exact-ID work order. The work order gives the geometry, palette, movement and acceptance tests to implement. Record actual geometry, evidence and the cloud version here when the work passes.

| Species | Current baseline | Rebuild, motion check and cloud save |
| --- | --- | --- |
| [S01 · Springback](../../evidence/pet-model-audit.html#S01) | Existing physical body | [Work order](pet-rebuild-handoff.html#S01) · Rebuild open · Play and cloud evidence pending |
| [S02 · Echowing](../../evidence/pet-model-audit.html#S02) | Existing physical body | [Work order](pet-rebuild-handoff.html#S02) · Rebuild open · Play and cloud evidence pending |
| [S03 · Prismhorn](../../evidence/pet-model-audit.html#S03) | Approved kit 7 continuous Tripo skin | [Rig and review manifest](../../../tools/pet_forge/species/S03.json) · Equipped movement and all five autonomous casts verified · Owner accepted · Main cloud v194, request 332 |
| [S04 · Zipjack](../../evidence/pet-model-audit.html#S04) | Existing physical body | [Work order](pet-rebuild-handoff.html#S04) · Rebuild open · Play and cloud evidence pending |
| [S05 · Mistcloak](../../evidence/pet-model-audit.html#S05) | Existing physical body | [Work order](pet-rebuild-handoff.html#S05) · Rebuild open · Play and cloud evidence pending |
| [S06 · Fennecho](../../evidence/pet-model-audit.html#S06) | Existing physical body | [Work order](pet-rebuild-handoff.html#S06) · Rebuild open · Play and cloud evidence pending |
| [S07 · Switchstep](../../evidence/pet-model-audit.html#S07) | Existing physical body | [Work order](pet-rebuild-handoff.html#S07) · Rebuild open · Play and cloud evidence pending |
| [S08 · Rivetclaw](../../evidence/pet-model-audit.html#S08) | Existing physical body | [Work order](pet-rebuild-handoff.html#S08) · Rebuild open · Play and cloud evidence pending |
| [S09 · Frostveil](../../evidence/pet-model-audit.html#S09) | Existing physical body | [Work order](pet-rebuild-handoff.html#S09) · Rebuild open · Play and cloud evidence pending |
| [S10 · Voltquill](../../evidence/pet-model-audit.html#S10) | Existing physical body | [Work order](pet-rebuild-handoff.html#S10) · Rebuild open · Play and cloud evidence pending |
| [S11 · Fogglass](../../evidence/pet-model-audit.html#S11) | Existing physical body | [Work order](pet-rebuild-handoff.html#S11) · Rebuild open · Play and cloud evidence pending |
| [S12 · Tideshell](../../evidence/pet-model-audit.html#S12) | Existing physical body | [Work order](pet-rebuild-handoff.html#S12) · Rebuild open · Play and cloud evidence pending |
| [S13 · Haildrum](../../evidence/pet-model-audit.html#S13) | Existing physical body | [Work order](pet-rebuild-handoff.html#S13) · Rebuild open · Play and cloud evidence pending |
| [S14 · Skyrush](../../evidence/pet-model-audit.html#S14) | Existing physical body | [Work order](pet-rebuild-handoff.html#S14) · Rebuild open · Play and cloud evidence pending |
| [S15 · Coilcrest](../../evidence/pet-model-audit.html#S15) | Existing physical body | [Work order](pet-rebuild-handoff.html#S15) · Rebuild open · Play and cloud evidence pending |
| [S16 · Verdigris](../../evidence/pet-model-audit.html#S16) | Existing physical body | [Work order](pet-rebuild-handoff.html#S16) · Rebuild open · Play and cloud evidence pending |
| [S17 · Breakwater](../../evidence/pet-model-audit.html#S17) | Existing physical body | [Work order](pet-rebuild-handoff.html#S17) · Rebuild open · Play and cloud evidence pending |
| [S18 · Glassbolt](../../evidence/pet-model-audit.html#S18) | Existing physical body | [Work order](pet-rebuild-handoff.html#S18) · Rebuild open · Play and cloud evidence pending |
| [S19 · Snowlens](../../evidence/pet-model-audit.html#S19) | Existing physical body | [Work order](pet-rebuild-handoff.html#S19) · Rebuild open · Play and cloud evidence pending |
| [S20 · Rainlope](../../evidence/pet-model-audit.html#S20) | Existing physical body | [Work order](pet-rebuild-handoff.html#S20) · Rebuild open · Play and cloud evidence pending |
| [S21 · Cragfist](../../evidence/pet-model-audit.html#S21) | Existing physical body | [Work order](pet-rebuild-handoff.html#S21) · Rebuild open · Play and cloud evidence pending |
| [S22 · Clocktide](../../evidence/pet-model-audit.html#S22) | Existing physical body | [Work order](pet-rebuild-handoff.html#S22) · Rebuild open · Play and cloud evidence pending |
| [S23 · Cloudseed](../../evidence/pet-model-audit.html#S23) | Existing physical body | [Work order](pet-rebuild-handoff.html#S23) · Rebuild open · Play and cloud evidence pending |
| [S24 · Floeglide](../../evidence/pet-model-audit.html#S24) | Existing physical body | [Work order](pet-rebuild-handoff.html#S24) · Rebuild open · Play and cloud evidence pending |
| [S25 · Stormnet](../../evidence/pet-model-audit.html#S25) | Existing physical body | [Work order](pet-rebuild-handoff.html#S25) · Rebuild open · Play and cloud evidence pending |
| [S26 · Zephyroo](../../evidence/pet-model-audit.html#S26) | Existing physical body | [Work order](pet-rebuild-handoff.html#S26) · Rebuild open · Play and cloud evidence pending |
| [S27 · Hollowbell](../../evidence/pet-model-audit.html#S27) | Existing physical body | [Work order](pet-rebuild-handoff.html#S27) · Rebuild open · Play and cloud evidence pending |
| [S29 · Whiteout](../../evidence/pet-model-audit.html#S29) | Existing physical body | [Work order](pet-rebuild-handoff.html#S29) · Rebuild open · Play and cloud evidence pending |
| [S30 · Downburst](../../evidence/pet-model-audit.html#S30) | Existing physical body | [Work order](pet-rebuild-handoff.html#S30) · Rebuild open · Play and cloud evidence pending |
| [S31 · Blueflash](../../evidence/pet-model-audit.html#S31) | Existing physical body | [Work order](pet-rebuild-handoff.html#S31) · Rebuild open · Play and cloud evidence pending |
| [S32 · Faultline](../../evidence/pet-model-audit.html#S32) | Existing physical body | [Work order](pet-rebuild-handoff.html#S32) · Rebuild open · Play and cloud evidence pending |
| [S33 · Cairnshell](../../evidence/pet-model-audit.html#S33) | Existing physical body | [Work order](pet-rebuild-handoff.html#S33) · Rebuild open · Play and cloud evidence pending |
| [S34 · Beacorn](../../evidence/pet-model-audit.html#S34) | Existing physical body | [Work order](pet-rebuild-handoff.html#S34) · Rebuild open · Play and cloud evidence pending |
| [S35 · Snowdial](../../evidence/pet-model-audit.html#S35) | Existing physical body | [Work order](pet-rebuild-handoff.html#S35) · Rebuild open · Play and cloud evidence pending |
| [S36 · Sirocco](../../evidence/pet-model-audit.html#S36) | Existing physical body | [Work order](pet-rebuild-handoff.html#S36) · Rebuild open · Play and cloud evidence pending |
| [S37 · Atlasback](../../evidence/pet-model-audit.html#S37) | Existing physical body | [Work order](pet-rebuild-handoff.html#S37) · Rebuild open · Play and cloud evidence pending |
| [S38 · Chimecrest](../../evidence/pet-model-audit.html#S38) | Existing physical body | [Work order](pet-rebuild-handoff.html#S38) · Rebuild open · Play and cloud evidence pending |
| [S39 · Reedveil](../../evidence/pet-model-audit.html#S39) | Existing physical body | [Work order](pet-rebuild-handoff.html#S39) · Rebuild open · Play and cloud evidence pending |
| [S40 · Vanetail](../../evidence/pet-model-audit.html#S40) | Existing physical body | [Work order](pet-rebuild-handoff.html#S40) · Rebuild open · Play and cloud evidence pending |
| [S41 · Moontide](../../evidence/pet-model-audit.html#S41) | Existing physical body | [Work order](pet-rebuild-handoff.html#S41) · Rebuild open · Play and cloud evidence pending |
| [S42 · Meridart](../../evidence/pet-model-audit.html#S42) | Existing physical body | [Work order](pet-rebuild-handoff.html#S42) · Rebuild open · Play and cloud evidence pending |
| [S43 · Eclipsa](../../evidence/pet-model-audit.html#S43) | Existing physical body | [Work order](pet-rebuild-handoff.html#S43) · Rebuild open · Play and cloud evidence pending |
| [S44 · Zenith](../../evidence/pet-model-audit.html#S44) | Existing physical body | [Work order](pet-rebuild-handoff.html#S44) · Rebuild open · Play and cloud evidence pending |
| [S45 · Starlace](../../evidence/pet-model-audit.html#S45) | Existing physical body | [Work order](pet-rebuild-handoff.html#S45) · Rebuild open · Play and cloud evidence pending |
| [S46 · Prismotl](../../evidence/pet-model-audit.html#S46) | Existing physical body | [Work order](pet-rebuild-handoff.html#S46) · Rebuild open · Play and cloud evidence pending |
| [S47 · Sunorbit](../../evidence/pet-model-audit.html#S47) | Existing physical body | [Work order](pet-rebuild-handoff.html#S47) · Rebuild open · Play and cloud evidence pending |
| [S48 · Cometrail](../../evidence/pet-model-audit.html#S48) | Existing physical body | [Work order](pet-rebuild-handoff.html#S48) · Rebuild open · Play and cloud evidence pending |
| [S49 · Highwater](../../evidence/pet-model-audit.html#S49) | Existing physical body | [Work order](pet-rebuild-handoff.html#S49) · Rebuild open · Play and cloud evidence pending |
| [S50 · Sevenbell](../../evidence/pet-model-audit.html#S50) | Existing physical body | [Work order](pet-rebuild-handoff.html#S50) · Rebuild open · Play and cloud evidence pending |
| [S51 · Crownfang](../../evidence/pet-model-audit.html#S51) | Existing physical body | [Work order](pet-rebuild-handoff.html#S51) · Rebuild open · Play and cloud evidence pending |
| [S52 · Orbithorn](../../evidence/pet-model-audit.html#S52) | Existing physical body | [Work order](pet-rebuild-handoff.html#S52) · Rebuild open · Play and cloud evidence pending |
| [S53 · Glassrain](../../evidence/pet-model-audit.html#S53) | Existing physical body | [Work order](pet-rebuild-handoff.html#S53) · Rebuild open · Play and cloud evidence pending |
| [S54 · Typhoon](../../evidence/pet-model-audit.html#S54) | Existing physical body | [Work order](pet-rebuild-handoff.html#S54) · Rebuild open · Play and cloud evidence pending |
| [S55 · Lodestar](../../evidence/pet-model-audit.html#S55) | Existing physical body | [Work order](pet-rebuild-handoff.html#S55) · Rebuild open · Play and cloud evidence pending |
| [S56 · Longnight](../../evidence/pet-model-audit.html#S56) | Existing physical body | [Work order](pet-rebuild-handoff.html#S56) · Rebuild open · Play and cloud evidence pending |
| [S57 · Sunwheel](../../evidence/pet-model-audit.html#S57) | Existing physical body | [Work order](pet-rebuild-handoff.html#S57) · Rebuild open · Play and cloud evidence pending |
| [S58 · Galecrown](../../evidence/pet-model-audit.html#S58) | Existing physical body | [Work order](pet-rebuild-handoff.html#S58) · Rebuild open · Play and cloud evidence pending |
| [L01 · Stormray](../../evidence/pet-model-audit.html#L01) | Existing physical body | [Work order](pet-rebuild-handoff.html#L01) · Rebuild open · Play and cloud evidence pending |
| [L02 · Squallfin](../../evidence/pet-model-audit.html#L02) | Existing physical body | [Work order](pet-rebuild-handoff.html#L02) · Rebuild open · Play and cloud evidence pending |
| [L03 · Stillwind](../../evidence/pet-model-audit.html#L03) | Existing physical body | [Work order](pet-rebuild-handoff.html#L03) · Rebuild open · Play and cloud evidence pending |
| [L04 · Ashbell](../../evidence/pet-model-audit.html#L04) | Existing physical body | [Work order](pet-rebuild-handoff.html#L04) · Rebuild open · Play and cloud evidence pending |
| [L05 · Duskbell](../../evidence/pet-model-audit.html#L05) (Duskfang in the ability overhaul) | Complete. P2 Quad model from attempt 2 with continuous avian skin, 9.9-stud wingspan, regional studs and a forward hood stud. | Owner approved for production on 29 November 2026. Locomotion and the final material verified in private Studio Play. Main-place integration pending. [Material still](<D:/Roblox/SuperheroPets/pilot-sol-sonnet-L05-1129/forge-review/production-attempt-2/material-panel-review/Duskbell-crown-detail-in-Play.png>) · [Material in Play](<D:/Roblox/SuperheroPets/pilot-sol-sonnet-L05-1129/forge-review/production-attempt-2/material-panel-review/Duskbell-panel-review.mp4>) · [Locomotion review](<D:/Roblox/SuperheroPets/pilot-sol-sonnet-L05-1129/forge-review/production-attempt-2/play-review/Duskbell-private-Play.mp4>) · [Work order](pet-rebuild-handoff.html#L05) |
| [L06 · Belltusk](../../evidence/pet-model-audit.html#L06) | Existing physical body | [Work order](pet-rebuild-handoff.html#L06) · Rebuild open · Play and cloud evidence pending |
| [L07 · Reapjack](../../evidence/pet-model-audit.html#L07) | Existing physical body | [Work order](pet-rebuild-handoff.html#L07) · Rebuild open · Play and cloud evidence pending |
| [L08 · Dawnchime](../../evidence/pet-model-audit.html#L08) | Existing physical body | [Work order](pet-rebuild-handoff.html#L08) · Rebuild open · Play and cloud evidence pending |
| [L09 · Floecrest](../../evidence/pet-model-audit.html#L09) | Existing physical body | [Work order](pet-rebuild-handoff.html#L09) · Rebuild open · Play and cloud evidence pending |
| [L10 · Sleetcoat](../../evidence/pet-model-audit.html#L10) | Existing physical body | [Work order](pet-rebuild-handoff.html#L10) · Rebuild open · Play and cloud evidence pending |
| [L11 · Icewire](../../evidence/pet-model-audit.html#L11) | Existing physical body | [Work order](pet-rebuild-handoff.html#L11) · Rebuild open · Play and cloud evidence pending |
| [L12 · Berguga](../../evidence/pet-model-audit.html#L12) | Existing physical body | [Work order](pet-rebuild-handoff.html#L12) · Rebuild open · Play and cloud evidence pending |
| [L13 · Winterglass](../../evidence/pet-model-audit.html#L13) | Existing physical body | [Work order](pet-rebuild-handoff.html#L13) · Rebuild open · Play and cloud evidence pending |
| [L14 · Foilroll](../../evidence/pet-model-audit.html#L14) | Existing physical body | [Work order](pet-rebuild-handoff.html#L14) · Rebuild open · Play and cloud evidence pending |
| [L15 · Sunstreak](../../evidence/pet-model-audit.html#L15) | Existing physical body | [Work order](pet-rebuild-handoff.html#L15) · Rebuild open · Play and cloud evidence pending |
| [L16 · Foilwing](../../evidence/pet-model-audit.html#L16) | Existing physical body | [Work order](pet-rebuild-handoff.html#L16) · Rebuild open · Play and cloud evidence pending |
| [L17 · Sunbastion](../../evidence/pet-model-audit.html#L17) | Existing physical body | [Work order](pet-rebuild-handoff.html#L17) · Rebuild open · Play and cloud evidence pending |
| [L18 · Goldchirr](../../evidence/pet-model-audit.html#L18) | Existing physical body | [Work order](pet-rebuild-handoff.html#L18) · Rebuild open · Play and cloud evidence pending |
| [F01 · Vortexlynx](../../evidence/pet-model-audit.html#F01) | Existing physical body | [Work order](pet-rebuild-handoff.html#F01) · Rebuild open · Play and cloud evidence pending |
| [P01 · Quasar Red Panda](../../evidence/pet-model-audit.html#P01) | Artwork only | [Work order](pet-rebuild-handoff.html#P01) · First build open · Play and cloud evidence pending |
| [P02 · Spearwing Gyrfalcon](../../evidence/pet-model-audit.html#P02) | Artwork only | [Work order](pet-rebuild-handoff.html#P02) · First build open · Play and cloud evidence pending |
| [E01 · Hollowhoof](../../evidence/pet-model-audit.html#E01) | Artwork only | [Work order](pet-rebuild-handoff.html#E01) · First build open · Play and cloud evidence pending |
| [E02 · Brickwright Beaver](../../evidence/pet-model-audit.html#E02) | Artwork only | [Work order](pet-rebuild-handoff.html#E02) · First build open · Play and cloud evidence pending |
| [E03 · Fission Newt](../../evidence/pet-model-audit.html#E03) | Artwork only | [Work order](pet-rebuild-handoff.html#E03) · First build open · Play and cloud evidence pending |
| [E04 · Fracture Hound](../../evidence/pet-model-audit.html#E04) | Artwork only | [Work order](pet-rebuild-handoff.html#E04) · First build open · Play and cloud evidence pending |
| [E05 · Nullcrow](../../evidence/pet-model-audit.html#E05) | Artwork only | [Work order](pet-rebuild-handoff.html#E05) · First build open · Play and cloud evidence pending |
| [E06 · Cindermimic](../../evidence/pet-model-audit.html#E06) | Artwork only | [Work order](pet-rebuild-handoff.html#E06) · First build open · Play and cloud evidence pending |

</details>
