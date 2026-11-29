"""Inspect a Tripo segmented or rigged GLB: list parts and bones, render parts in distinct colours.

blender -b -P tools/pet_forge/inspect_tripo.py -- <glb> <out_dir>

Writes parts-front.png, parts-back.png (one colour per mesh object, bones drawn as dots when the
file has an armature) and inspect.json with each part's triangle count, closedness and bounds as
fractions of the whole model (x across, y up, z front to back in Blender's import frame), plus
every bone's head position as the same fractions.
"""
import sys, json, colorsys
from pathlib import Path
import bpy, bmesh, numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, out = argv[0], Path(argv[1]); out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
scene = bpy.context.scene
meshes = [o for o in scene.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
for o in [o for o in scene.objects if o.type == "MESH" and o.name.startswith("Icosphere")]:
    bpy.data.objects.remove(o)   # Tripo rig files carry a helper sphere
arms = [o for o in scene.objects if o.type == "ARMATURE"]
allv = np.array([list(o.matrix_world @ v.co) for o in meshes for v in o.data.vertices])
lo, hi = allv.min(0), allv.max(0)
frac = lambda p: [round(float((p[i] - lo[i]) / (hi[i] - lo[i])), 3) for i in range(3)]
report = {"glb": glb, "bbox": [lo.round(4).tolist(), hi.round(4).tolist()], "parts": [], "bones": []}
for i, o in enumerate(sorted(meshes, key=lambda o: o.name)):
    v = np.array([list(o.matrix_world @ x.co) for x in o.data.vertices])
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    open_edges = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    tris = sum(len(f.verts) - 2 for f in bm.faces); bm.free()
    report["parts"].append({"name": o.name, "tris": tris, "open_edges": open_edges,
                            "min": frac(v.min(0)), "max": frac(v.max(0)), "centre": frac((v.min(0) + v.max(0)) / 2),
                            "vertex_groups": len(o.vertex_groups)})
    o.color = (*colorsys.hsv_to_rgb((i * 0.618) % 1, 0.75, 0.9), 1)
for a in arms:
    for b in a.data.bones:
        head = a.matrix_world @ b.head_local
        report["bones"].append({"name": b.name, "parent": b.parent.name if b.parent else None, "head": frac(head)})
        bpy.ops.mesh.primitive_uv_sphere_add(radius=float((hi - lo).max()) * 0.012, location=head)
        s = bpy.context.active_object; s.color = (1, 1, 1, 1); s.show_in_front = True
(out / "inspect.json").write_text(json.dumps(report, indent=1))
print("PARTS", len(report["parts"]), "BONES", len(report["bones"]))
for p in report["parts"]:
    print(" ", p["name"], p["tris"], "open", p["open_edges"], p["min"], p["max"])
for b in report["bones"]:
    print("  bone", b["name"], "<-", b["parent"], b["head"])
scene.render.engine = "BLENDER_WORKBENCH"; scene.display.shading.color_type = "OBJECT"; scene.display.shading.light = "STUDIO"
scene.display.shading.show_xray = bool(arms); scene.display.shading.xray_alpha = 0.55
scene.render.resolution_x = 1000; scene.render.resolution_y = 700; scene.render.film_transparent = True
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); scene.collection.objects.link(cam); scene.camera = cam
cam.data.type = "ORTHO"; c = (lo + hi) / 2; span = float((hi - lo).max()) * 1.1; cam.data.ortho_scale = span
for name, d in (("front", (1, 0, 0)), ("back", (-1, 0, 0))):
    d = Vector(d).normalized(); cam.location = Vector(c.tolist()) + d * span * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(out / f"parts-{name}.png"); bpy.ops.render.render(write_still=True)

# Label each part with its index on the front and back renders (needs Pillow: optional).
try:
    from PIL import Image, ImageDraw
    W, H = scene.render.resolution_x, scene.render.resolution_y
    ppu = W / span
    for name, sign in (("front", 1), ("back", -1)):
        im = Image.open(out / f"parts-{name}.png").convert("RGBA"); dr = ImageDraw.Draw(im)
        for p in report["parts"]:
            cy = lo[1] + p["centre"][1] * (hi[1] - lo[1]); cz = lo[2] + p["centre"][2] * (hi[2] - lo[2])
            x = W / 2 + sign * (cy - c[1]) * ppu; y = H / 2 - (cz - c[2]) * ppu
            label = p["name"].replace("tripo_part_", "")
            dr.rectangle([x - 11, y - 8, x + 11, y + 8], fill=(255, 255, 255, 230)); dr.text((x - 8, y - 6), label, fill=(0, 0, 0, 255))
        im.save(out / f"parts-{name}.png")
except ImportError:
    print("Pillow not available in Blender's Python: renders are unlabelled; match parts by inspect.json centres")
