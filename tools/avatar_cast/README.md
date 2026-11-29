# Player avatar cast animations

One universal cast animation per ability key (MB1, E, F, R, Q) for the player's avatar. Every pet
plays the same clip for a key, so the gestures are generic casting motions. They never suggest a
delivery shape, because the same key is a beam on one pet and a ground burst on another (owner
decision, 29 Nov 2026). Keys differ by intensity and rhythm, and every release ends with the right
hand (the avatar's `Hand` effect socket) aimed at the target.

| Key | Clip | Gesture |
| --- | --- | --- |
| MB1 | Quick cast | One-hand palm push. Stroke A pushes from the shoulder, stroke B rises from the hip. Presses inside 0.9 s alternate them. |
| F | Snap point | Arm swings back low, a short step, the arm snaps to a straight point. |
| R | Command | Hand raised overhead, then driven down to point; the off fist at the chest. |
| E | Charged blast | Both hands cup at the right hip, then a two-palm thrust with a step. |
| Q | Power surge | Trembling fists-at-hips power-up, arms flung wide on the toes, then a braced point. |

## Pipeline

The animations are authored in Blender (owner rule). `AvatarCasts.blend` holds an R15 armature
built from the game avatar's joint data (`r15_rig.json`), with box preview meshes, leg IK from
`IK_Foot.*` controllers and one `Cast_<KEY>` Action per key. Edit the Actions in the Dope Sheet or
Graph Editor, then bake, build and upload:

```powershell
$B = "$env:LOCALAPPDATA/Programs/Blender Foundation/Blender 5.2/blender.exe"
& $B -b tools/avatar_cast/AvatarCasts.blend --python tools/avatar_cast/export_casts.py
python tools/avatar_cast/make_rbxm.py
node tools/avatar_cast/upload_casts.js --out src/client/controllers/AvatarCastClips.luau
```

- `build_casts.py` rebuilds the .blend from the seed poses in `cast_clips.py`. It overwrites the
  Actions, so use it only for a fresh start or after changing the seeds.
- `render_casts.py` renders contact sheets and 60 fps MP4 previews for review.
- `export_casts.py` evaluates every frame (IK included) and solves each R15 joint `Transform`.
- `make_rbxm.py` writes two KeyframeSequences per key with Rojo: the full-body clip for standing
  casts and an `_Upper` clip (waist up, pelvis twist folded into the waist) for moving casts.
- `upload_casts.js` uploads changed files as Animation assets to the experience's group (the same
  creator as `tools/lib/roblox_cloud.js`), keeps `receipts.json`, and regenerates
  `AvatarCastClips.luau`. Open Cloud cannot update an Animation, so a changed clip gets a new id.

Markers in each Action (`Release`, `End`, `Stop`, plus `A*`/`B*` for MB1) become named keyframes.
`End` is where the game starts blending back to locomotion.

## Runtime

`src/client/controllers/AvatarCastAnimator.luau` plays the clips. `PetController.Pose` starts a cast
for the local player's prediction and for every `CastAccepted`. The Cast Director calls it for
migrated kits.

- The local avatar plays both variants and cross-fades them by movement, so standing casts are
  full body and moving casts keep the run cycle. Animator playback replicates to other players.
- The wind-up is time-warped so the `Release` frame lands on the move's server release; after
  release the clip runs at normal speed and follows the cast clock, so owner hit-stop holds it.
- Every client adds a small waist and neck yaw toward each caster's target (`AvatarCast.Aim`).
