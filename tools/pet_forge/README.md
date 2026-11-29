# Pet forge tools

Tools for the [Tripo pet pipeline](../../reference-analysis/build/production/tripo-pet-pipeline.md). Agents start from the [pet-forge skill](../../.agents/skills/pet-forge/SKILL.md). Working files live outside the repository in `D:/Roblox/SuperheroPets/pet-forge/<ID>/`.

The production method uses a continuous skin and regional UV textures. The table below records tools used in earlier trials. The silhouette and sheet checks remain useful. Geometry adjustment, piece splitting and the tiled material belong to the legacy workflow. Follow the current runbook for new builds.

## Historical tool reference

`$B` is the Blender 5.2 executable, by default `%LOCALAPPDATA%/Programs/Blender Foundation/Blender 5.2/blender.exe`.

| Step | Tool | Run | Writes |
| --- | --- | --- | --- |
| 1 | `check_views.py` | `uv run --script tools/pet_forge/check_views.py <ID>/kit/attempts/<n>` | View masks and checker numbers in the attempt's manifest (GPT's kit step) |
| 3 | `silhouette_qa.py` | `"$B" -b --python-exit-code 2 -P tools/pet_forge/silhouette_qa.py -- <glb> <views dir> <ID>/qa` | Clay renders, overlays, `silhouette-qa.json`. Requires four nonempty orthographic masks, IoU ≥0.85 and relative aspect error ≤5% at the calibration settings. |
| 4, 6 | `forge_mesh.py` | `"$B" -b -P tools/pet_forge/forge_mesh.py -- tools/pet_forge/species/<ID>.json <ID>/forge [key=value]` | `forge.glb`, `forge.json`, five renders |
| 4 | `sheet.py` | `uv run --with pillow python tools/pet_forge/sheet.py out.png in1.png in2.png ...` | One side-by-side review image |
| 6 | `inspect_tripo.py` | `"$B" -b -P tools/pet_forge/inspect_tripo.py -- <tripo glb> <out dir>` | `inspect.json` (parts, bones, positions as fractions) and `parts-front.png`, `parts-back.png` |
| 6 | `label_parts.py` | `uv run --with pillow python tools/pet_forge/label_parts.py <out dir>` | `parts-front-labelled.png`, `parts-back-labelled.png` with part numbers and Tripo bone names |
| 6 | `bone_preview.py` | `"$B" -b -P tools/pet_forge/bone_preview.py -- <ID>/forge/forge.glb <ID>/forge/bones-front.png` | Front render with one colour per bone |
| 5, 6 | `upload_forge.js` | `node tools/pet_forge/upload_forge.js <ID> <ID>/forge/forge.glb` | Prints the model asset id; receipts in `species/<ID>-receipts.json` |
| 5 | `stage_review.luau` | Fill `CONFIG`, run with `execute_luau` in a private copy, Edit mode | The pet under `workspace.ForgeReview` with panel-specific relief and the physical expression, for the still |
| 6 | `bind_rig.luau` | Fill `CONFIG`, run with `execute_luau` in a private copy, Edit mode | The rig's `BlockArt` replaced and bones moved to the forged joints |
| once | `make_stud_maps.py`, `upload_stud_maps.js` | `uv run --with numpy --with pillow python tools/pet_forge/make_stud_maps.py` then `node tools/pet_forge/upload_stud_maps.js` | The shared stud maps and `stud-map-receipts.json`. Only when the stud look changes. |
| old | `rig_to_luau.py` | | Emits a Luau apply script for hand-built block rigs. Not used by this pipeline. |

## Species file

`species/<ID>.json`. [S02.json](species/S02.json) is the worked example, driven by Tripo's parts and joints. [S02-boxrules.json](species/S02-boxrules.json) is the same pet with hand-written boxes.

| Field | Meaning |
| --- | --- |
| `glb`, `views` | Tripo mesh and the kit views folder |
| `front_axis` | Which Blender axis the Tripo mesh faces. `+X` so far. |
| `symmetric` | Mirrors colours across the pet and keeps the simplify step symmetric |
| `fit_axis`, `fit_studs` | Defining dimension (`x` side to side, `y` height, `z` length) and its size in studs |
| `facet_tris`, `planar_deg` | Triangle budget after simplifying, and the angle under which neighbours merge |
| `palette_k` or `palette` | Number of colours to find in the views, or named hex colours |
| `view_priority` | Views used for colour. Leave out a view that failed silhouette QA. |
| `face_mode` | Use `physical` for a new kit. Turns off the legacy decal seat and muzzle painting. Small islands are retained by default. Use `faceAssetId = 0` and omit `paintedPiece` on the staged and bound model. |
| `face` (legacy) | `y`, `width`, `height` as fractions of the model's height and width |
| `parts_glb`, `part_bones` | Tripo's segmented model, and each `tripo_part_N` number mapped to one of our bones. Unlisted parts go to `Body`. |
| `rig_glb`, `joints` | Tripo's rigged model, and each of our bones mapped to the Tripo bone at its pivot. A bone with a joint but no part is cut from its parent at that joint. |
| `bone_rules` | No-credit fallback when there is no `parts_glb`: `{ "bone", "box": [x0, x1, y0, y1, z0, z1] }` in fractions of the bounds. `x` below 0.5 is the pet's own left. First match wins, the rest is `Body`. |
| `parents` | Each bone's parent bone. Needed for joint overlap. |
| `joint_overlap` | Studs of each child kept on its parent across the cut. 0.35 for Echowing. |
| `hard_edges` | Flat-shade every facet in Roblox. No visible difference under the stud material. |

## Conventions

- Design space: studs, `x` lateral, `y` up, `-z` forward, lowest point at `y = 0`.
- `forge.glb` is exported at 0.28 m per stud. Scale by `1 / 0.28` in Studio. The Luau scripts do this.
- Piece names are `<Bone>__<paletteKey>`. The Luau scripts read both parts.
- The stud material is a `MaterialVariant` named `PetStud` on `Plastic`, `StudsPerTile` 0.5. Asset ids are in `stud-map-receipts.json` and at the top of both Luau scripts.
