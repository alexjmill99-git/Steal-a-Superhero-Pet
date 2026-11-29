"""Build the shared VFX mesh kit in headless Blender.

  "$B" -b --python-exit-code 2 -P tools/vfx_mesh_kit/build_kit.py -- [--sheet DIR] [--no-export] [Name ...]

Rebuild only the names you changed: the FBX bytes carry a timestamp, so every exported file
counts as new to upload_kit.js. --no-export renders sheets and refreshes kit-build.json only.

For every shape in shapes.ORDER (or the names given) this
- orients the shape, measures it and bakes an inverted-hull outline copy,
- exports world/art/VfxMeshKit/meshes/<Name>.fbx holding two objects, <Name> and
  <Name>Outline, at EXPORT studs for the largest dimension (1 Blender unit = 1 stud),
- writes world/art/VfxMeshKit/kit-build.json with normalised sizes, pivots, anchors,
  outline offsets and triangle counts (inputs to make_manifest.py),
- with --sheet, renders two greyscale contact sheets (clay, and clay with the outline
  shells under back-face culling) into DIR.

Roblox space is X right, Y up, -Z forward. Blender gets (-X, Z, Y): the FBX Y-up export and
Roblox import turn Blender +Y into Roblox +Z here (verified on FeatherBlade and CrescentThin
by comparing the imported outline offset), so Roblox reads the authored coordinates unchanged.
"""
import bpy
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import shapes as S  # noqa: E402

ROOT = HERE.parents[1]
OUT = ROOT / 'world' / 'art' / 'VfxMeshKit'
EXPORT = 8.0      # studs spanned by the largest dimension in the uploaded mesh

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
sheet_dir = None
no_export = '--no-export' in argv
if no_export:
    argv.remove('--no-export')
if '--sheet' in argv:
    k = argv.index('--sheet')
    sheet_dir = Path(argv[k + 1])
    del argv[k:k + 2]
names = argv or list(S.ORDER)


def bbox(points):
    lo = [min(p[k] for p in points) for k in range(3)]
    hi = [max(p[k] for p in points) for k in range(3)]
    return lo, hi


def face_normal(m, f):
    n = (0.0, 0.0, 0.0)
    p0 = m.v[f[0]]
    for q in range(1, len(f) - 1):
        n = S.add(n, S.cross(S.sub(m.v[f[q]], p0), S.sub(m.v[f[q + 1]], p0)))
    return n  # length = 2 * area


def outline_hull(m, t):
    """Inverted hull: push every vertex out along its area-weighted normal by t
    (corrected toward even thickness at creases), then reverse the winding."""
    acc = [(0.0, 0.0, 0.0)] * len(m.v)
    adj = [[] for _ in m.v]
    for f in m.f:
        n = face_normal(m, f)
        nu = S.norm(n)
        for k in f:
            acc[k] = S.add(acc[k], n)
            adj[k].append(nu)
    h = S.Mesh()
    for i, p in enumerate(m.v):
        n = S.norm(acc[i])
        lo = min((S.dot(n, fn) for fn in adj[i]), default=1.0)
        s = 1.0 / max(lo, 0.5)
        h.vert(S.add(p, S.mul(n, t * s)))
    for f, uv in zip(m.f, m.uv):
        h.f.append(tuple(reversed(f)))
        h.uv.append(list(reversed(uv)))
        h.flat.append(False)
    return h


def to_blender(name, m, scale, origin, flat_all):
    verts = [(-(x - origin[0]) * scale, (z - origin[2]) * scale, (y - origin[1]) * scale) for x, y, z in m.v]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], [list(f) for f in m.f])
    uv = me.uv_layers.new(name='UVMap')
    for poly, fuv, fl in zip(me.polygons, m.uv, m.flat):
        for li, (u, v) in zip(poly.loop_indices, fuv):
            uv.data[li].uv = (u, v)
        poly.use_smooth = not (fl or flat_all)
    me.update()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def rel(p, centre, md):
    return [round((p[k] - centre[k]) / md, 5) for k in range(3)]


def build_all():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    (OUT / 'meshes').mkdir(parents=True, exist_ok=True)
    record_file = OUT / 'kit-build.json'
    records = json.loads(record_file.read_text()) if record_file.exists() else {}
    built = {}
    for name in names:
        m, info = S.build(name)
        S.orient(m)
        lo, hi = bbox(m.v)
        size = [hi[k] - lo[k] for k in range(3)]
        md = max(size)
        centre = [(lo[k] + hi[k]) / 2 for k in range(3)]
        hull = outline_hull(m, info['outline'] * md)
        hlo, hhi = bbox(hull.v)
        hsize = [hhi[k] - hlo[k] for k in range(3)]
        hcentre = [(hlo[k] + hhi[k]) / 2 for k in range(3)]
        pivot = info['pivot'] if info['pivot'] is not None else tuple(centre)
        scale = EXPORT / md
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        # Place both meshes relative to the energy mesh's bounding-box centre.
        a = to_blender(name, m, scale, centre, info['flat'])
        b = to_blender(name + 'Outline', hull, scale, centre, True)
        bpy.ops.object.select_all(action='DESELECT')
        a.select_set(True)
        b.select_set(True)
        bpy.context.view_layer.objects.active = a
        if not no_export:
            bpy.ops.export_scene.fbx(filepath=str(OUT / 'meshes' / (name + '.fbx')), use_selection=True,
                                     object_types={'MESH'}, axis_forward='-Z', axis_up='Y', global_scale=1,
                                     apply_unit_scale=True, apply_scale_options='FBX_SCALE_UNITS', bake_anim=False,
                                     mesh_smooth_type='FACE', path_mode='STRIP', embed_textures=False,
                                     use_custom_props=False)
        rec = {
            'kind': info['kind'], 'family': info['family'], 'archetypes': info['archetypes'],
            'notes': info['notes'], 'scale': info['scale'],
            'symmetric': info['symmetric'], 'uv': info['uv'], 'flat': info['flat'],
            'triangles': m.triangles(), 'outlineTriangles': hull.triangles(),
            'components': len(S.components(m)),
            'nativeSize': [round(s / md, 5) for s in size],
            'exportSize': [round(s * scale, 4) for s in size],
            'pivot': rel(pivot, centre, md),
            'anchors': {k: rel(v, centre, md) for k, v in info['anchors'].items()},
            'outlineFraction': info['outline'],
            'outlineNativeSize': [round(s / md, 5) for s in hsize],
            'outlineOffset': rel(hcentre, centre, md),
        }
        records[name] = rec
        built[name] = (m, hull, centre, md)
        print(f"{name}: {rec['triangles']} + {rec['outlineTriangles']} outline tris, native {rec['nativeSize']}", flush=True)
    ordered = {k: records[k] for k in S.ORDER if k in records}
    record_file.write_text(json.dumps(ordered, indent=1) + '\n')
    return built


def contact_sheets(built, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'MATERIAL'
    sh.show_backface_culling = True
    sh.show_cavity = True
    sh.cavity_type = 'WORLD'
    scene.render.film_transparent = False
    scene.world = scene.world or bpy.data.worlds.new('World')
    clay = bpy.data.materials.new('clay')
    clay.diffuse_color = (0.78, 0.78, 0.78, 1)
    ink = bpy.data.materials.new('ink')
    ink.diffuse_color = (0.02, 0.02, 0.025, 1)
    label_mat = bpy.data.materials.new('label')
    label_mat.diffuse_color = (0.1, 0.1, 0.1, 1)
    cols = 9
    gap = 1.75
    hulls = []
    view = (0.38, -1.0, 0.36)  # Blender-space direction from target to camera (Roblox front -Z is Blender -Y)
    labels = []
    for i, name in enumerate(built):
        m, hull, centre, md = built[name]
        col, row = i % cols, i // cols
        off = (col * gap, 0.0, -row * gap)
        for mesh, mat, suffix in ((m, clay, ''), (hull, ink, 'Outline')):
            obj = to_blender('sheet_' + name + suffix, mesh, 1.0 / md, centre, True)
            obj.location = off
            obj.data.materials.append(mat)
            if suffix:
                hulls.append(obj)
        bpy.ops.object.text_add(location=(off[0], off[1] - 0.2, off[2] - 0.72))
        txt = bpy.context.active_object
        txt.data.body = name
        txt.data.size = 0.15
        txt.data.align_x = 'CENTER'
        txt.data.materials.append(label_mat)
        labels.append(txt)
    rows = (len(built) + cols - 1) // cols
    cx, cz = (cols - 1) * gap / 2, -(rows - 1) * gap / 2
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = cols * gap + 0.6
    d = S.norm(view)
    dist = 40.0
    cam.location = (cx + d[0] * dist, d[1] * dist, cz + d[2] * dist)
    from mathutils import Vector
    direction = Vector((cx, 0.0, cz)) - cam.location
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    for txt in labels:
        txt.rotation_euler = cam.rotation_euler
    scene.render.resolution_x = 2700
    scene.render.resolution_y = int(2700 * (rows * gap + 0.8) / (cols * gap + 0.6))
    for hidden, fname in ((True, 'contact-clay.png'), (False, 'contact-outlined.png')):
        for h in hulls:
            h.hide_render = hidden
        scene.render.filepath = str(out_dir / fname)
        bpy.ops.render.render(write_still=True)
        print('wrote', scene.render.filepath, flush=True)


built = build_all()
if sheet_dir:
    contact_sheets(built, sheet_dir)
