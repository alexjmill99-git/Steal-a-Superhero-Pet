# Tripo-to-game pet pipeline

Prismhorn kit 7 is the mandatory production method for new and rebuilt pets. The owner adopted it on 28 November 2026 after reviewing the textured follower in native Studio Play. Both project pet-forge skills enter here.

## 1. Build the reference kit

Use the illustrated species card for identity, expression, color boundaries and signature features. Choose two owner-supplied or approved gameplay views of a comparable physical toy creature for construction, overlap, scale cues and clearances. Start the image generation from these three images alone. Use the species brief to specify counts, attachment points, what projects in profile, what stays open and how the body bears weight. Adapt these details for creatures that swim, fly or lack a conventional face. [Turnaround work order](pet-turnaround-generation-prompt.md) · [PetReference3 study](../../parity/pet-reference-3.md)

Produce one wide four-cell sheet, ideally 4096 × 1024. Order the cells front, creature's left profile facing right, back, creature's right profile facing left. Use orthographic cameras, one neutral pose, identical scale and baseline, even light, white background and generous clearance. Model thickness, facial projection and overlapping edges into the shapes. Keep the volume sheet free of studs, strands, outlines, shadows, scenery, glow and labels. Inspect markings from both sides. Save the raw sheet, the four crops and their identities in the kit manifest.

Show the sheet. If a correction regresses the design, restore the exact earlier sheet the owner selected. Crop all four Tripo inputs from that revision. Preserve alternatives separately from the production selection.

## 2. Generate and correct shape in Tripo

Generate through the **Tripo Studio MCP**. The owner switched to it on 28 November 2026 to cut agent tokens: the Chrome runs that day spent most of their tokens on screenshots. The MCP uses the same credit pool and charges the web price.

1. For each view, call `tripo_create_image_upload_grant` with the file's exact byte size, then send the HTTP PUT with `curl` using the returned headers. Never log the grant.
2. Call `tripo_multiview_to_model` with:
   - `family: smart_mesh`, `model_version: Nexus-v2.0-20260801` (web "P2.0"), `quad: true`, `face_limit: 5000`, `texture: false`
   - `front`/`back` from the same-named files, and `left`/`right` from the table below
   - a stable `idempotency_key` such as `S01-kit7-1128-mesh-2`
3. Poll `tripo_get_model_task` until it succeeds. Download `model_url` from `tripo_get_model_asset` to `D:/Roblox/SuperheroPets/pet-forge/<ID>/tripo/`.
4. Run `"$LOCALAPPDATA/Programs/Blender Foundation/Blender 5.2/blender" -b --python-exit-code 2 -P tools/pet_forge/silhouette_qa.py -- <glb> <kit views dir> <out dir>`. Blender isn't on PATH. It writes `clay-<view>.png`, the IoU overlays and `silhouette-qa.json`.
5. Read the JSON first. Look at one clay contact image only when every view is near the gate.

Free trial attempts and free retries do not apply through the MCP: a retry there is a paid new job. For a local defect worth a free **Edit Mesh → Retry Selection**, open that model in Tripo Studio in Google Chrome. Do only that step there and re-read the balance after each retry. On the first MCP run, confirm that the MCP-generated model appears in the web workspace. Earlier web generations did not appear in MCP listings.

**Tripo's profile slots are the reverse of the kit file names.** Tripo's **Left** slot takes the view whose muzzle points to the viewer's **left**. That is the kit's `right.png`. Its **Right** slot takes the muzzle-right view, the kit's `left.png`. The web slot icons show this: the Left figure faces left and the Right figure faces right. Feeding `left.png` to Left makes Tripo build a second face at the back end. That happened to the Prismhorn kit-6 trial, Echowing attempt 5, and the 28 November Springback and Echowing kit runs, at 100 credits each.

| Tripo slot | Kit file | Muzzle points |
| --- | --- | --- |
| Front | `front.png` | toward the viewer |
| Left | `right.png` | left |
| Back | `back.png` | away from the viewer |
| Right | `left.png` | right |

Before every paid generation, record the slot-to-file mapping, each image's muzzle direction and the file hashes in the species ledger. In the web workspace, also enlarge each side slot's icon next to its thumbnail. After generation, a back-view IoU below 0.85 or any face at the rump rejects the candidate before owner review. A request or prompt that maps `left.png` to Left uses the kit naming. Apply this table anyway and tell the owner about the difference.

Start with Smart Topology P2, Quad, one candidate and approximately 5,000 requested quads, then record the actual export counts. Export the FBX with `tripo_export_model` (`format: fbx`) and read it back with `tripo_get_model_export`. Ask for kit approval and the species budget in one message, using the known 100-credit P2 Quad price. Record the project/task ID, candidate, settings, quote, budget already spent and actual charge. Paid mesh and texture stages each need coverage within the owner's approved species budget.

Review the sculpt in clay against all four views. Check the silhouette overlays, profile depth, openings, joint clearance, contact points and face. Use the existing silhouette checker to report IoU and aspect error. The calibration targets are 0.85 IoU and at most 5% aspect error per view. Keep the measurements with any explicit owner acceptance of a deviation.

Give adjustment information to Tripo. For a localized P2 defect, in Chrome, use **Edit Mesh → Retry Selection**, inspect the boundary and both sides from several angles and keep the better candidate, including the original when appropriate. Exhaust useful free retries before spending on another generation. Return a whole-body proportion problem to the kit and prompt. Once selected, freeze the surface. Local sculpting, remeshing, simplification, palette reconstruction, block reconstruction and cutting moving regions out of that mesh change the reviewed asset and fall outside this workflow.

## 3. Generate the texture and apply the stud finish

Have Tripo generate the base texture on the selected mesh. Preserve the raw export and its UV layout. Compare the raw colors to the card on the actual model in neutral light. Note misplaced markings or lighting baked into the colors. For Prismhorn, the selected pass used 2K with lighting removed.

Use the generated base color as the source for the final maps. Mask shallow rounded-square studs onto the designated broad body regions, controlling spacing in physical units so seams and differently sized UV islands keep a consistent repeat. Carry the finish through base color, tangent-space normal and roughness. Keep specified eyes, markings, trim, horns or joints smooth. Preserve geometry and UV coordinates. Keep raw and finished files separately.

Render the finished model from front quarter, profile and rear quarter. Show the owner what changed after Tripo and disclose remaining differences. Obtain shape and finish approval before preparing the game rig. A finish concept shows intent. The approval still comes from the exported mesh with its actual material applied. In an [autonomous batch](pet-batch-pipeline.md#autonomous-mode), the automated gates stand in for this approval and the owner reviews the same renders after integration.

## 4. Rig the accepted surface

Bind an armature to the complete mesh. Match the body plan's joint names, hierarchy and rest pivots to the runtime pose controller. Normalize skin weights, blend across moving joint boundaries and keep rigid landmarks attached to the correct anatomy. Place cast sockets on the bone that physically leads each release. Review the widest stride, fold or extension for stretching, detached details and face clipping.

Compare the local vertex positions, face indices and UVs to the frozen source before and after binding. Measure the maximum evaluated rest-pose error. Separate importer vertex splits at UV or normal seams from changes to the surface. Keep the packed scene, rigged export, hashes, dimensions, floor pivot, facing and socket rest frames together. Inspect the imported result because importers may omit an unweighted socket. Recreate its reviewed parent and rest frame before checking animation.

### Author the species animation

Rigging a pet always includes its animation. Configure it in the same pass as the skin and never ship a new rig on poses written for an earlier one. Owner rule, 28 November 2026.

**Where it lives**
- Kit-7 rigs are animated by `src/shared/Pets/Kit7Poses.luau`.
- `PetController` routes a follower there when its template carries a `PoseSet` StringValue of `Kit7`. Older block-art rigs keep their existing poses.
- Add each species as a function beside Springback and Echowing.

**What to author**
- Idle: breath, attention and secondary motion.
- The travel gait, flight or swim, with its rate driven by measured speed.
- Turns in both directions, driven by the measured yaw rate. The head leads, the body leans or banks, and the trailing parts swing out.
- The Recovery role.
- One distinct physical performance for every cast slot, built from the species' anatomy and the move's design in the ability overhaul.
- A clear wind-up, a release on the server's release time, the move's beats and a readable recovery.

**How it behaves**
- Angles are in the follower's pivot frame.
- Every bone eases through a damped spring, so tails, ears and wingtips lag and overshoot.
- Before Play, pose the skinned mesh at the controller's extremes and measure edge stretch. The S01 and S02 checks used `pose_review.py` in `D:/Roblox/SuperheroPets/pet-forge/rig-k7-1128/`.

## 5. Verify and record in private Play

Open a disposable project snapshot with AgentBridge. Use the equipped follower through the game's normal pet controller, at its intended avatar scale. Check the actual material in Play. Compare the fleece or plates, smooth trim and markings to the approved still. If the client requires smaller maps, derive every map from the approved finish, record the size and carry that version into the production asset. Local Studio content paths are suitable only for an isolated review.

Use a camera that keeps the full creature visible. Record the species animation through idle, travel, both turns and recovery. Trigger every available autonomous cast against a real game target and check wind-up, posed socket, release, contact and recovery against the server cast events. Check the existing pen, follower and portrait presentation at game distance. New moves also follow the species animation and Niagara requirements. [Pet ability workflow](../../../.agents/skills/pet-ability-build/SKILL.md)

Use Studio's direct Play, Luau, capture and recording tools. Save the MP4 outside the checkout, decode it and inspect frames at fast turns and cast extremes. Show the owner the recording and identify any limits of the review. Wait for acceptance of that version before changing the main place. In an [autonomous batch](pet-batch-pipeline.md#autonomous-mode), a pet that passes every automated gate is integrated first, with a recorded rollback, and the owner reviews the recording afterwards.

## 6. Promote exactly what passed

Upload the approved rig and the exact reviewed color, normal and roughness maps as persistent restricted assets for the game's creator. Save receipts and IDs. Check mesh dimensions, topology, rig joints, cast socket, texture orientation and effect attachment points after the upload. Keep the reviewed pose controller and cast timing. Replace the species' mapped rig so a fresh project build reproduces the cloud version.

Test the hosted assets on an equipped follower privately. Submit a scoped AgentBridge plan against the current main-place baseline, verify rest pose and socket motion there and save with the integration note. Record the place version, release the turn and close the private duplicate without saving. A Team Create save and a public experience publication have distinct receipts.

## Prismhorn worked example

The restored kit used the Prismhorn card and two Mesa Ram gameplay frames. The owner kept the original sheet after a pupil edit regressed it. The accepted untouched P2 source had 5,532 vertices. Its four silhouette IoUs were 0.966, 0.800, 0.957 and 0.805. The owner accepted the two profile differences. The mesh cost 100 credits and the texture cost 10. These charges describe this run.

The stud maps preserve Tripo's grape fleece, cream markings, gold horns and ice-blue facets, including small cream patches on the inner legs. The rigged source retained its position, face and UV fingerprint and reproduced the rest pose within 0.00000006 model units. The Play mesh has 11,036 triangles at 9.075 studs tall. Its 1024-pixel material and existing species poses were reviewed on the equipped follower. The recorded autonomous casts were Prism Ram, Split Barrier, Facet Hinge, Bevel Lock and Vault of Facets. [Species manifest](../../../tools/pet_forge/species/S03.json)

The rig, review scripts and MP4 are under `D:/Roblox/SuperheroPets/pet-forge/S03/tripo/reference-only-kit-7/private-play/`. The raw Tripo export and full-resolution finished maps sit beside that folder. Earlier split-piece and local-adjustment experiments are historical and superseded for new builds.

## Earlier trials

| Species | Kit | Tripo | QA (F / L / B / R) | Result |
| --- | --- | --- | --- | --- |
| S01 Springback | Detailed sculpt views | P2, `face_limit` 20,000, 100 credits | 0.82 / 0.82 / 0.39 / 0.83 | Rejected. Voxel brickify, shingle plates and a decimated mesh all failed. Kit must be redrawn. |
| S03 Prismhorn | Detailed sculpt views | P2, limit unset, 100 credits | 0.96 / 0.72 / 0.95 / 0.72 | Interrupted before adjust. Kit must be redrawn. |
| S02 Echowing | Simple cartoon views, attempt 5 | P2, `face_limit` 5,000, 100 credits, 5,760 triangles | 0.94 / 0.60 / 0.95 / 0.59 (side views are a kit fault) | Steps 4 to 7 done in a private copy, twice: with box rules (asset 132335777432430) and with Tripo's segment and rig (about 60 more credits; 30 pieces on 8 bones, 1,849 triangles; asset 128149904682492). Both animate in Play with the wings attached. The Tripo-parts version looks distorted in Play and is not approved; the box-rules version is the one the owner accepted. Waiting at gates B and C. |
| S01 Springback | Simplified kit 7 | Textured P1, web quad retopology | 0.926 / 0.919 / 0.926 / 0.917 | 7.14 studs long. Owner accepted the painted muzzle. Nine art groups bound. Private Play verified the equipped gait, turn and all five autonomous cast slots. The segmented tail shows its joins at full extension. Movement review awaits owner approval. |
| S03 Prismhorn | Simplified kit 6 | Textured HD, local quad conversion | 0.928 / 0.852 / 0.926 / 0.853 | 9.07 studs tall. Web P2 trial rejected on profiles. Six art groups bound. Private Play verified the equipped gait, turn and all five autonomous cast slots. Leg seams remain visible at the longest steps. Movement review awaits owner approval. |

The 28 November movement clips, native model files and their filled binding scripts are in `D:/Roblox/SuperheroPets/pet-forge/review/rig-play/`. Both rigs were exported before the private test closed. Neither required a new Tripo task.
