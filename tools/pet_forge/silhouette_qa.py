"""Clay renders and per-view silhouette IoU for a Tripo volume (pipeline step 3).

blender -b --python-exit-code 2 -P tools/pet_forge/silhouette_qa.py -- <glb> <views_dir> <out_dir> [min_iou=0.85] [max_aspect_error=0.05]

All four orthographic masks and renders must be present and nonempty. Each must pass
the project's silhouette IoU gate and the proposed 5% width/height tolerance for the
PetReference3 calibration. The latter is a project test setting. Relative aspect error
is abs(render_aspect / kit_aspect - 1), measured before fitting the masks together.
Failures exit 2. Inspect silhouette-qa.json and the iou-<view>.png overlays (red = kit
only, blue = mesh only). The optional three-quarter view is reported for comparison.

Views follow the kit convention: front (snout toward camera), left.png (snout
points right on the page), back, right.png (snout points left). Each render is
an orthographic silhouette fitted to the view's bounding box, so IoU measures
shape agreement independent of framing.
"""
import sys, json, math
from pathlib import Path
import bpy, numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, views_dir, out_dir = Path(argv[0]), Path(argv[1]), Path(argv[2])
min_iou = float(argv[3]) if len(argv) > 3 else 0.85
max_aspect_error = float(argv[4]) if len(argv) > 4 else 0.05
if not 0 <= min_iou <= 1 or not math.isfinite(max_aspect_error) or max_aspect_error < 0:
    raise ValueError("Expected min_iou in [0, 1] and finite max_aspect_error >= 0")
out_dir.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(glb))
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
pts = np.array([list(o.matrix_world @ v.co) for o in meshes for v in o.data.vertices])
lo, hi = pts.min(0), pts.max(0)
print("tris", sum(len(o.data.polygons) for o in meshes), "bbox", lo.round(3), hi.round(3))

scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "SINGLE"
scene.display.shading.single_color = (0.75, 0.62, 0.5)
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.film_transparent = True
center = (lo + hi) / 2
span = float((hi - lo).max()) * 1.15
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = span

# Tripo Smart Mesh P2 output (checked on S01): Blender +Z up, snout toward +X.
views = {
    "front": Vector((1, 0, 0)),        # camera in front of the snout
    "left": Vector((0, -1, 0)),        # snout points right on the page
    "back": Vector((-1, 0, 0)),
    "right": Vector((0, 1, 0)),        # snout points left
    "three-quarter": Vector((0.7, -0.7, 0.35)).normalized(),
}

def render(name, direction):
    cam.location = Vector(center) + direction * span * 3
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(out_dir / f"clay-{name}.png")
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(scene.render.filepath)
    px = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)[::-1]
    print(name, "rendered px", int((px[..., 3] > 0.5).sum()))
    return px[..., 3] > 0.5

def crop(mask):
    ys, xs = np.nonzero(mask)
    return mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1]

def resize(mask, shape):
    h, w = shape
    yi = (np.arange(h) * mask.shape[0] / h).astype(int)
    xi = (np.arange(w) * mask.shape[1] / w).astype(int)
    return mask[yi][:, xi]

def load_mask(path):
    img = bpy.data.images.load(str(path))
    px = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], img.channels)[::-1]
    mask = px[..., :3].mean(-1) > 0.5
    if img.channels == 4 and px[..., 3].min() < 0.5:
        mask = px[..., 3] > 0.5
    print(path.name, "mask px", int(mask.sum()), img.channels)
    return mask

report = {}
required_views = ("front", "left", "back", "right")
for name, direction in views.items():
    mask = render(name, direction)
    ref_path = views_dir / f"{name}-mask.png"
    if not ref_path.exists():
        if name in required_views:
            report[name] = {"failures": ["missing reference mask"]}
        continue
    ref = load_mask(ref_path)
    if not ref.any() or not mask.any():
        report[name] = {"failures": ["empty reference mask" if not ref.any() else "empty render"]}
        continue
    ref = crop(ref)
    rendered = crop(mask)
    render_aspect = rendered.shape[1] / rendered.shape[0]
    kit_aspect = ref.shape[1] / ref.shape[0]
    aspect_error = abs(render_aspect / kit_aspect - 1)
    got = resize(rendered, ref.shape)
    iou = float((ref & got).sum() / max(1, (ref | got).sum()))
    failures = []
    if iou < min_iou:
        failures.append("IoU below threshold")
    if aspect_error > max_aspect_error:
        failures.append("aspect error above tolerance")
    report[name] = {
        "iou": round(iou, 6), "aspect_render": round(render_aspect, 6),
        "aspect_view": round(kit_aspect, 6), "aspect_error": round(aspect_error, 6),
        "failures": failures,
    }
    diff = np.zeros(ref.shape + (4,)); diff[..., 3] = 1
    diff[ref & got] = (0.8, 0.8, 0.8, 1); diff[ref & ~got] = (1, 0.2, 0.2, 1); diff[~ref & got] = (0.2, 0.4, 1, 1)
    im = bpy.data.images.new(f"diff-{name}", ref.shape[1], ref.shape[0], alpha=True)
    im.pixels = diff[::-1].ravel().tolist()
    im.filepath_raw = str(out_dir / f"iou-{name}.png"); im.file_format = "PNG"; im.save()
report["bbox"] = {"min": lo.round(4).tolist(), "max": hi.round(4).tolist()}
failed = [name for name in required_views if report[name]["failures"]]
report["gate"] = {"threshold": min_iou, "max_aspect_error": max_aspect_error, "failed": failed, "pass": not failed}
(out_dir / "silhouette-qa.json").write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
print("SILHOUETTE", "PASS" if not failed else "FAIL " + ",".join(failed))
if failed:
    sys.exit(2)
