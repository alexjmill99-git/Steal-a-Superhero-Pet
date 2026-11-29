# Roster ability verification

The primary pet supplies the avatar's five moves. Each equipped pet uses the same kit independently from its own posed socket. The server commits each hit and timed beat. The client follows the hand or socket during anticipation, carries the released 3D front along the approved path and places contacts at server positions.

## S04–S13

Studio Play exercised every move through the production cast request and renderer, from both the avatar and the autonomous primary at full and reduced effects. The check covered 200 combinations of move, actor, and effects setting. It checked loaded Niagara imagery during source, release, travel, contact and decay, as well as visible temporary geometry. Zipjack's Slipstream Dash applied two separate beats across the three eligible Yard targets. Mistcloak and Frostveil passed their full-effects retakes after the first run interrupted casts or missed a sampled release frame. [Play check](../../../tools/niagara/check_roster_pet_play.luau)

| Comparison | Studio observation |
| --- | --- |
| Slugger R, C 02:36.0–02:37.4 | Switchstep secures four anchors and closes one moving seam through the planted field. Raised rifts and ground-level closure read separately while the avatar moves. [Reference](../../evidence/slugger-r-phases.jpg) · [Switchstep in Studio](../../evidence/pet-casts-switchstep-transit.jpg) |
| Slugger E, C 02:31.5–02:32.5 | Haildrum's travelling ground ridges separate along the same progression from a heavy front to a thinner wake. Reduced Effects kept the raised cross-section and first wake in the moving cast. [Reference](../../evidence/slugger-e-phases.jpg) · [Haildrum in Studio](../../evidence/pet-casts-haildrum-fault.jpg) |

All 50 slot IDs match the registered move, shoulder and rig pose, 3D recipe, Unreal Niagara capture and approved Roblox image. [Ability designs](next-ten-ability-direction.md) · [Bake manifest](../../../world/art/PetVFX/roster-bake-manifest.json) · [Image receipts](../../../world/art/PetVFX/roster-sheets-receipts.json)

## S14–S58, L01–L18 and F01

The remaining 64 species have 320 original moves, 320 cast scores, and 64 oversized studded rigs with individual faces. Each move has a pose sequence for both actors, temporary 3D geometry and its own 16-frame Niagara capture. The core four casts share a texture page per species. Each Q has a separate higher-resolution page. Roblox approved all 128 pages and all 64 face decals. The three starter kits bring the full roster to 77 species and 385 moves. [Cast scores](../../../src/shared/Pets/RosterCastProfiles.luau) · [Bake manifest](../../../world/art/PetVFX/roster-bake-manifest.json) · [Face receipts](../../../world/art/PetVFX/roster-face-receipts.json)

| Move | Release and footprint |
| --- | --- |
| Skyrush E, Silver Slipstream | Sends a harmless seed ahead and returns along the same lane. The reverse front reaches a farther target before a nearer one. A wall truncates the front to the reachable side. |
| Downburst F, Ceiling Drop | Raises a canopy above the lane and drops its full length together. The regular F key hit three Yard targets on one beat while the avatar moved. Reduced Effects retain planted impact stations. [Full-effects contact](../../evidence/pet-casts-ceiling-drop.jpg) |
| Sevenbell E, Sevenbell Toll | Sounds seven separate field beats. Each pulse applies its own eligible-target pass and keeps its own impact window under Reduced Effects. From the same Yard camera, its rings leave the target positions and intervening floor visible. [Reduced-effects contact](../../evidence/pet-casts-sevenbell-toll.jpg) |

Studio Play checked 1,280 combinations of move, actor and effects setting in this batch. All 320 moves hit from both actors at both settings. The checks observed native geometry and loaded Niagara imagery at source, release, travel, contact and decay. The initial full-effects runs missed 41 short avatar basic-attack release flashes. The renderer now carries the loaded source image through the release handoff. All 41 focused retests and the complete Reduced Effects sweep passed. Downburst's five live hotbar icons loaded their individual atlas cells. [Play check](../../../tools/niagara/check_roster_pet_play.luau)

The Yard camera compares Ceiling Drop's suspended lane and planted stations with Sevenbell Toll's separate rings and exposed floor. The pair extends the comparison with Slugger's charged travelling edge at C 02:31.5–02:32.5 and its elevated effects over ground marks at C 02:36.0–02:37.4. [Travelling strike reference](../../evidence/slugger-e-phases.jpg) · [Planted field reference](../../evidence/slugger-r-phases.jpg)

The offline combat audit drove the real pen, support, and primary role endpoints, then checked 640 avatar and autonomous casts across regular and delayed updates. It recorded 3,760 target hits and checked edge and outside targets, reverse and lateral walls, locked slots and replayed input. The client geometry audit drew 19,200 samples at full and reduced detail using the server's actual release packets. It checked visible wind-ups and cast bodies, valid transforms, disabled collision and part cleanup. The rig audit assembled all 64 models, checked their cast sockets and articulation, and verified that each had its own face ID.
