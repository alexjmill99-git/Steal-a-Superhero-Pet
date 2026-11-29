"""Adjust a Tripo mesh into the game's pet form (pipeline step 4). The Tripo mesh stays the model.

blender -b -P tools/pet_forge/forge_mesh.py -- <species.json> <out_dir> [key=value ...]

Steps, all deterministic and local:
  1. clean      merge doubles, drop small islands, fix normals
  2. normalise  design space in studs: x lateral, y up, z = -forward, lowest point at y = 0
  3. facet      collapse to `facet_tris`, then planar-dissolve at `planar_deg`, flat shading
  4. face seat  flatten the head front under the decal (optional)
  5. colour     palette key per face, sampled from the kit views with an occlusion test,
                then majority-smoothed so colour changes follow facet groups
  6. split      one mesh per (bone, colour); bones come from `bone_rules` (optional)
Writes forge.glb (0.28 m per stud, the project's glTF convention), forge.json and review renders.
key=value pairs override top-level numbers in the species file, for parameter sweeps.

Set "face_mode": "physical" in a species JSON when its expression is modeled in the
source. This disables the decal seat and muzzle paint, including inherited settings.
Small islands are retained and excluded from simplification in this mode. After
inspecting the source, set physical_min_island_fraction to discard tiny fragments.
Legacy species keep their original min_island_fraction, seat and paint behavior.
"""
import sys, json, math
from pathlib import Path
import bpy, bmesh, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
spec = json.loads(Path(argv[0]).read_text())
out = Path(argv[1]); out.mkdir(parents=True, exist_ok=True)
for pair in argv[2:]:
    k, v = pair.split("="); spec[k] = float(v) if "." in v else int(v)
STUD_M = 0.28
face_mode = spec.get("face_mode", "legacy")
if face_mode not in {"legacy", "physical"}:
    raise ValueError("face_mode must be 'legacy' or 'physical'")
physical_face = face_mode == "physical"
face = None if physical_face else spec.get("face")
paint = None if physical_face else spec.get("muzzle_paint")
min_island_fraction = (spec.get("physical_min_island_fraction", 0.0) if physical_face
                       else spec.get("min_island_fraction", 0.01))

# --- 1. load and clean ----------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=spec["glb"])
src = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bm = bmesh.new()
for o in src:
    tmp = bmesh.new(); tmp.from_mesh(o.data); tmp.transform(o.matrix_world)
    me_tmp = bpy.data.meshes.new("t"); tmp.to_mesh(me_tmp); bm.from_mesh(me_tmp); tmp.free()
# Tripo P2 output in Blender: +Z up, front toward +X. `front_axis` records any exception.
fa = spec.get("front_axis", "+X")
for v in bm.verts:
    x, y, z = v.co
    if fa == "+X":   v.co = Vector((-y, z, -x))
    elif fa == "-X": v.co = Vector((y, z, x))
    elif fa == "+Y": v.co = Vector((x, z, -y))
    else:            v.co = Vector((-x, z, y))
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
bm.faces.ensure_lookup_table()
seen, islands = set(), []
for f in bm.faces:
    if f.index in seen:
        continue
    stack, group = [f], []; seen.add(f.index)
    while stack:
        a = stack.pop(); group.append(a)
        for e in a.edges:
            for b in e.link_faces:
                if b.index not in seen:
                    seen.add(b.index); stack.append(b)
    islands.append(group)
islands.sort(key=len, reverse=True)
total = sum(len(g) for g in islands)
discarded = [g for g in islands if len(g) < min_island_fraction * total]
small = [f for g in discarded for f in g]
if len(small) == total:
    raise ValueError("Island cleanup would leave an empty mesh")
# Protect small detached anatomy, such as a pupil or tooth, through mesh reduction.
details = [g for g in islands[1:] if physical_face and min_island_fraction * total <= len(g) < 0.01 * total]
bmesh.ops.delete(bm, geom=small, context="FACES")
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
report = {"species": spec["id"], "face_mode": face_mode, "source_tris": total, "islands": len(islands),
          "min_island_fraction": min_island_fraction, "islands_dropped": len(discarded),
          "islands_protected_from_simplification": len(details)}

# --- 2. normalise ---------------------------------------------------------------
pts = np.array([list(v.co) for v in bm.verts]); lo, hi = pts.min(0), pts.max(0)
axis = {"x": 0, "y": 1, "z": 2}[spec["fit_axis"]]
scale = spec["fit_studs"] / (hi[axis] - lo[axis])
offset = np.array([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
for v in bm.verts:
    v.co = Vector(((np.array(v.co) + offset) * scale).tolist())
pts = np.array([list(v.co) for v in bm.verts]); lo, hi = pts.min(0), pts.max(0)
report["size_studs"] = (hi - lo).round(3).tolist()

# --- 3. facet -------------------------------------------------------------------
detail_mesh = None
detail_tris = 0
if details:
    detail_faces = [f for group in details for f in group]
    detail_tris = sum(len(f.verts) - 2 for f in detail_faces)
    detail_vertices = list(dict.fromkeys(v for f in detail_faces for v in f.verts))
    indices = {v: i for i, v in enumerate(detail_vertices)}
    detail_mesh = bpy.data.meshes.new("physical_face_details")
    detail_mesh.from_pydata([v.co.copy() for v in detail_vertices], [],
                            [tuple(indices[v] for v in f.verts) for f in detail_faces])
    bmesh.ops.delete(bm, geom=detail_faces, context="FACES")
report["protected_detail_tris"] = detail_tris
me = bpy.data.meshes.new("forge"); bm.to_mesh(me); bm.free()
work = bpy.data.objects.new("forge", me); bpy.context.scene.collection.objects.link(work)
bpy.context.view_layer.objects.active = work
tris = sum(len(p.vertices) - 2 for p in me.polygons)
body_target = max(4, spec["facet_tris"] - detail_tris) if details else spec["facet_tris"]
if body_target < tris:
    m = work.modifiers.new("collapse", "DECIMATE"); m.ratio = body_target / tris
    m.use_symmetry = bool(spec.get("symmetric", False)); m.symmetry_axis = "X"
    bpy.ops.object.modifier_apply(modifier=m.name)
if spec.get("planar_deg", 0) > 0:
    m = work.modifiers.new("planar", "DECIMATE"); m.decimate_type = "DISSOLVE"
    m.angle_limit = math.radians(spec["planar_deg"])
    bpy.ops.object.modifier_apply(modifier=m.name)
bm = bmesh.new(); bm.from_mesh(work.data)
if detail_mesh is not None:
    bm.from_mesh(detail_mesh)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table(); bm.normal_update()
report["facet_tris"] = len(bm.faces)

# --- 4. face seat ---------------------------------------------------------------
if face:
    cy = lo[1] + face["y"] * (hi[1] - lo[1]); w = face["width"] * (hi[0] - lo[0]); h = face["height"] * (hi[1] - lo[1])
    foot = [v for v in bm.verts if abs(v.co.x) < w / 2 and abs(v.co.y - cy) < h / 2 and v.normal.z < -0.2]
    seat_z = float(np.percentile([v.co.z for v in foot], face.get("seat_percentile", 35))) if foot else float(lo[2])
    for v in foot:
        if v.co.z < seat_z:
            v.co.z = seat_z
    bm.normal_update()
    report["face"] = {"centre": [0.0, round(cy, 3), round(seat_z - 0.02, 3)], "size": [round(w, 3), round(h, 3)]}

# --- 5. colour ------------------------------------------------------------------
views_dir = Path(spec["views"])
tree = BVHTree.FromBMesh(bm)
views = {}
for name in ("front", "left", "back", "right"):
    img = bpy.data.images.load(str(views_dir / f"{name}.png"))
    rgb = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], img.channels)[::-1, :, :3]
    ys_, xs_ = np.nonzero(rgb.min(-1) < 0.94)
    views[name] = (rgb, xs_.min(), xs_.max(), ys_.min(), ys_.max())
# Camera direction (from the surface toward the camera) and page mapping per view, in design space.
CAM = {"front": Vector((0, 0, -1)), "back": Vector((0, 0, 1)), "left": Vector((1, 0, 0)), "right": Vector((-1, 0, 0))}
def page(name, c):
    xu = (c[0] - lo[0]) / (hi[0] - lo[0]); zu = (c[2] - lo[2]) / (hi[2] - lo[2]); yv = 1 - (c[1] - lo[1]) / (hi[1] - lo[1])
    return {"front": (1 - xu, yv), "back": (xu, yv), "left": (1 - zu, yv), "right": (zu, yv)}[name]
def sample(name, c):
    rgb, x0, x1, y0, y1 = views[name]
    u, v = page(name, c)
    x = int(round(x0 + u * (x1 - x0))); y = int(round(y0 + v * (y1 - y0)))
    patch = rgb[max(y - 2, 0):y + 3, max(x - 2, 0):x + 3].reshape(-1, 3)
    patch = patch[patch.min(-1) < 0.94]
    return np.median(patch, 0) if len(patch) >= 6 else None
# Palette: named colours from the species file, or k-means over the kit views.
if "palette" in spec:
    names = list(spec["palette"]); pal = np.array([[int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)] for c in spec["palette"].values()])
else:
    px = np.concatenate([v[0][v[3]:v[4], v[1]:v[2]].reshape(-1, 3)[::7] for v in views.values()])
    px = px[px.min(-1) < 0.94]
    rng = np.random.default_rng(0); pal = px[rng.choice(len(px), spec.get("palette_k", 7), replace=False)]
    for _ in range(25):
        lab = ((px[:, None] - pal[None]) ** 2).sum(-1).argmin(1)
        pal = np.array([px[lab == i].mean(0) if (lab == i).any() else pal[i] for i in range(len(pal))])
    names = [f"c{i}" for i in range(len(pal))]
def quant(rgb):
    return int((((pal - rgb) ** 2) * (0.3, 0.59, 0.11)).sum(-1).argmin())

# Sample the original triangles so simplification cannot interpolate across UV islands.
# Quantize the base colour so each Roblox piece can still use the shared stud material.
atlas = None
if spec.get("color_source") == "tripo_base_color":
    images = set()
    for obj in src:
        for material in obj.data.materials:
            shader = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            link = shader.inputs["Base Color"].links
            if not link or link[0].from_node.type != "TEX_IMAGE":
                raise ValueError("Expected an image connected to the Tripo base colour")
            images.add(link[0].from_node.image)
    if len(images) != 1 or "palette" not in spec:
        raise ValueError("Tripo base colour requires one atlas, UVs and a named sRGB palette")
    image = images.pop()
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    atlas = pixels.reshape(height, width, 4)
    from mathutils.geometry import barycentric_transform
    vertices, triangles, uv_triangles = [], [], []
    for obj in src:
        mesh = obj.data
        mesh.calc_loop_triangles()
        uv_data = mesh.uv_layers.active.data
        start = len(vertices)
        for vertex in mesh.vertices:
            x, y, z = obj.matrix_world @ vertex.co
            design = {"+X": (-y, z, -x), "-X": (y, z, x), "+Y": (x, z, -y)}.get(fa, (-x, z, y))
            vertices.append(Vector((np.array(design) + offset) * scale))
        for tri in mesh.loop_triangles:
            triangles.append(tuple(start + v for v in tri.vertices))
            uv_triangles.append(tuple(uv_data[j].uv.to_3d() for j in tri.loops))
    source_tree = BVHTree.FromPolygons(vertices, triangles, all_triangles=True)

order = spec.get("view_priority", ["front", "back", "left", "right"])
color = {}
for f in bm.faces:
    if atlas is not None:
        point, _, index, _ = source_tree.find_nearest(f.calc_center_median())
        corners = [vertices[j] for j in triangles[index]]
        uv = barycentric_transform(point, *corners, *uv_triangles[index])
        srgb = atlas[int((uv.y % 1) * height), int((uv.x % 1) * width), :3]
        if image.is_float:
            srgb = np.where(srgb <= 0.0031308, 12.92 * srgb, 1.055 * srgb ** (1/2.4) - 0.055)
        color[f.index] = quant(srgb)
        continue
    c = f.calc_center_median(); best = None
    for name in sorted(order, key=lambda n: -f.normal.dot(CAM[n])):
        if f.normal.dot(CAM[name]) < 0.15:
            break
        hit = tree.ray_cast(c + CAM[name] * 1e-3, CAM[name])
        if hit[0] is not None:
            continue                      # hidden from this camera
        s = sample(name, c)
        if s is not None:
            best = quant(s); break
    color[f.index] = best
for _ in range(spec.get("smooth_passes", 4) + 6):   # fill unknowns first, then smooth
    new = {}
    for f in bm.faces:
        votes = {}
        if color[f.index] is not None:
            votes[color[f.index]] = 1.5
        for e in f.edges:
            for g in e.link_faces:
                if g is not f and color[g.index] is not None:
                    votes[color[g.index]] = votes.get(color[g.index], 0) + 1
        new[f.index] = max(votes, key=votes.get) if votes else None
    color = new
fallback = max(set(color.values()) - {None}, key=list(color.values()).count)
color = {k: (fallback if v is None else v) for k, v in color.items()}
if spec.get("symmetric"):   # mirror colour across x so both sides agree
    centres = {f.index: f.calc_center_median() for f in bm.faces}
    for f in bm.faces:
        c = centres[f.index]
        if c.x < -1e-3:
            hit = tree.find_nearest(Vector((-c.x, c.y, c.z)))
            if hit[2] is not None:
                color[f.index] = color[hit[2]]

# --- 6. split by (bone, colour) and export --------------------------------------
def axes(co):
    """Blender import coordinates -> design axis order (x lateral, y up, z = -forward), unscaled."""
    x, y, z = co
    return np.array({"+X": (-y, z, -x), "-X": (y, z, x), "+Y": (x, z, -y)}.get(fa, (-x, z, y)))

def fitter(mesh_objects):
    """Tripo's part and rig files do not share the source file's scale. Map a point through its own
    file's mesh bounds onto this model's bounds, which holds because all three show the same mesh."""
    pts_f = np.array([axes(o.matrix_world @ v.co) for o in mesh_objects for v in o.data.vertices])
    flo, fhi = pts_f.min(0), pts_f.max(0)
    return lambda co: lo + (axes(co) - flo) / (fhi - flo) * (hi - lo)

def load_tripo(path):
    """Import a Tripo GLB and return (mesh objects, armature objects), dropping helper spheres."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    fresh = [o for o in bpy.context.scene.objects if o not in before]
    return ([o for o in fresh if o.type == "MESH" and not o.name.startswith("Icosphere")],
            [o for o in fresh if o.type == "ARMATURE"])

# Tripo segmentation: every forged face takes the bone of the nearest Tripo part.
part_lookup = None
if spec.get("parts_glb"):
    from mathutils.kdtree import KDTree
    part_meshes, _ = load_tripo(spec["parts_glb"])
    to_design = fitter(part_meshes)
    centres = []
    for o in part_meshes:
        idx = o.name.replace("tripo_part_", "")
        b = spec["part_bones"].get(idx, spec.get("root_bone", "Body"))
        for poly in o.data.polygons:
            centres.append((to_design(o.matrix_world @ poly.center), b))
    kd_parts = KDTree(len(centres))
    for i, (c, _) in enumerate(centres):
        kd_parts.insert(Vector(c.tolist()), i)
    kd_parts.balance()
    part_lookup = lambda c: centres[kd_parts.find(c)[1]][1]
    report["parts"] = {"glb": spec["parts_glb"], "count": len(part_meshes)}

# Tripo rig: joint positions for the bones named in `joints` (our bone -> Tripo bone).
joints = {}
if spec.get("rig_glb"):
    rig_meshes, arms = load_tripo(spec["rig_glb"])
    to_design = fitter(rig_meshes)
    heads = {b.name.replace("tripo::", ""): to_design(a.matrix_world @ b.head_local) for a in arms for b in a.data.bones}
    for ours, theirs in spec.get("joints", {}).items():
        assert theirs in heads, f"rig has no bone {theirs}; see inspect_tripo.py output"
        joints[ours] = heads[theirs]
    report["joints"] = {k: v.round(4).tolist() for k, v in joints.items()}
    report["joints_fraction"] = {k: ((v - lo) / (hi - lo)).round(4).tolist() for k, v in joints.items()}

def bone_of(c):
    if part_lookup:
        # With Tripo parts, `bone_rules` act as overrides: a face inside a rule's box takes that
        # bone, but only if its part belongs to the rule's `from` bone (when `from` is given).
        base = part_lookup(c)
        n = [(c[i] - lo[i]) / (hi[i] - lo[i]) for i in range(3)]
        for rule in spec.get("bone_rules", []):
            b = rule["box"]
            if rule.get("from", base) == base and b[0] <= n[0] <= b[1] and b[2] <= n[1] <= b[3] and b[4] <= n[2] <= b[5]:
                return rule["bone"]
        return base
    for rule in spec.get("bone_rules", []):
        b = rule["box"]   # normalised bbox fractions [x0, x1, y0, y1, z0, z1]
        n = [(c[i] - lo[i]) / (hi[i] - lo[i]) for i in range(3)]
        if b[0] <= n[0] <= b[1] and b[2] <= n[1] <= b[3] and b[4] <= n[2] <= b[5]:
            return rule["bone"]
    return spec.get("root_bone", "Body")
# Each bone's faces become their own closed shell: the cut left by the split is capped, so a
# rotating joint never shows an open edge. Cap faces take the colour of the face they touch.
by_bone, own = {}, {}
for f in bm.faces:
    own[f.index] = bone_of(f.calc_center_median())
    by_bone.setdefault(own[f.index], []).append(f)
# A bone that has a joint but no faces is cut out of its parent at that joint: everything on
# the far side of the joint, along the parent-joint -> this-joint direction, becomes this bone.
for child, parent in spec.get("parents", {}).items():
    if child in joints and parent in joints and not by_bone.get(child):
        axis = joints[child] - joints[parent]
        moved = [f for f in by_bone.get(parent, []) if (np.array(f.calc_center_median()) - joints[child]) @ axis > 0]
        if moved:
            keep = set(moved)
            by_bone[parent] = [f for f in by_bone[parent] if f not in keep]
            by_bone[child] = moved
            for f in moved:
                own[f.index] = child
            report.setdefault("auto_splits", {})[child] = len(moved)

# Joint overlap: a rigid piece that sweeps about its joint opens a gap on the far side of the
# cut. So every child face within `joint_overlap` studs of the cut is ALSO given to the parent
# bone (`parents` in the species file). At rest the two copies coincide. In motion the parent
# keeps that strip as a fixed stub, so there is always material across the joint.
overlap = spec.get("joint_overlap", 0.35)
excluded_children = set(spec.get("joint_overlap_exclude", []))
parents = spec.get("parents", {})
shared = 0
if overlap > 0 and parents:
    cuts = {}                                    # (child, parent) -> cut edge midpoints
    for e in bm.edges:
        if len(e.link_faces) == 2:
            a, b = own[e.link_faces[0].index], own[e.link_faces[1].index]
            for child, parent in ((a, b), (b, a)):
                if child not in excluded_children and child != parent and parents.get(child) == parent:
                    cuts.setdefault((child, parent), []).append((e.verts[0].co + e.verts[1].co) / 2)
    for (child, parent), mids in cuts.items():
        pts_c = np.array([list(m) for m in mids])
        for f in [g for g in by_bone[child] if own[g.index] == child]:
            c = np.array(f.calc_center_median())
            if np.min(((pts_c - c) ** 2).sum(1)) < overlap ** 2:
                by_bone[parent].append(f); shared += 1
report["joint_overlap"] = {"studs": overlap, "shared_faces": shared}
pieces, caps = {}, 0
for bone, faces in by_bone.items():
    sub = bmesh.new(); vmap = {}; layer = sub.faces.layers.int.new("colour")
    for f in faces:
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = sub.verts.new(v.co)
            vs.append(vmap[v.index])
        try:
            nf = sub.faces.new(vs)
        except ValueError:
            continue
        nf[layer] = color[f.index]
    sub.edges.ensure_lookup_table()
    boundary = [e for e in sub.edges if len(e.link_faces) == 1]
    if boundary and len(by_bone) > 1:
        before = set(sub.faces)
        bmesh.ops.holes_fill(sub, edges=boundary, sides=0)
        fresh = [f for f in sub.faces if f not in before]
        for f in fresh:
            near = [g for e in f.edges for g in e.link_faces if g in before]
            f[layer] = near[0][layer] if near else color[faces[0].index]
        bmesh.ops.triangulate(sub, faces=fresh)
        caps += len(fresh)
    # Keep the source winding. Reorienting an open overlap strip can turn
    # its visible side inward, making it disappear in Roblox.
    for f in sub.faces:
        pc = pieces.setdefault((bone, names[f[layer]]), {"v": [], "f": []}); base = len(pc["v"])
        pc["v"].extend(np.array(v.co) for v in f.verts); pc["f"].append(tuple(range(base, base + len(f.verts))))
    sub.free()
report["cap_faces"] = caps
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
hexof = lambda rgb: "".join(f"{int(round(max(0, min(1, x)) * 255)):02x}" for x in rgb)
report["pieces"] = []
for (bone, cname), pc in sorted(pieces.items()):
    v = np.array(pc["v"]); centre = (v.min(0) + v.max(0)) / 2; rel = v - centre
    name = f"{bone}__{cname}"
    mesh = bpy.data.meshes.new(name)
    # design (x, y, z) -> Blender (x, -z, y); the glTF exporter maps Blender Z-up back to Y-up.
    mesh.from_pydata([(p[0] * STUD_M, -p[2] * STUD_M, p[1] * STUD_M) for p in rel], [], pc["f"])
    mesh.validate(); mesh.update()
    # hard_edges keeps one vertex set per triangle so Roblox shades every facet flat.
    # Without it Roblox smooths the welded mesh and the pet reads as a rounded toy.
    if not spec.get("hard_edges", False):
        b2 = bmesh.new(); b2.from_mesh(mesh); bmesh.ops.remove_doubles(b2, verts=b2.verts[:], dist=1e-6); b2.to_mesh(mesh); b2.free()
    for poly in mesh.polygons:
        poly.use_smooth = not spec.get("hard_edges", False)
    o = bpy.data.objects.new(name, mesh); scene.collection.objects.link(o)
    o.location = (centre[0] * STUD_M, -centre[2] * STUD_M, centre[1] * STUD_M)
    if paint and name == paint["piece"]:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        from paint_muzzle import paint_muzzle
        paint_muzzle(o, paint, STUD_M, out)
        name = o.name
    rgb = pal[names.index(cname)]
    o.color = (*[((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in rgb], 1)
    report["pieces"].append({"name": name, "bone": bone, "color": hexof(rgb), "centre": centre.round(4).tolist(),
                             "size": (v.max(0) - v.min(0)).round(4).tolist(), "tris": len(pc["f"])})
report["palette"] = {n: hexof(c) for n, c in zip(names, pal)}
(out / "forge.json").write_text(json.dumps(report, indent=1))
bpy.ops.export_scene.gltf(filepath=str(out / "forge.glb"), export_format="GLB", export_apply=True,
                          export_normals=True, export_materials="EXPORT" if paint else "NONE")
print("FORGE", json.dumps({k: report[k] for k in ("source_tris", "islands_dropped", "facet_tris", "size_studs")}), "pieces", len(report["pieces"]))

# --- review renders -------------------------------------------------------------
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"; scene.display.shading.color_type = "OBJECT"
if paint:
    scene.display.shading.color_type = "TEXTURE"
    for obj in scene.objects:
        if obj.type == "MESH" and not obj.data.materials:
            swatch = bpy.data.materials.new(obj.name)
            swatch.diffuse_color = obj.color
            obj.data.materials.append(swatch)
scene.display.shading.show_cavity = True; scene.display.shading.show_object_outline = False
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x = scene.render.resolution_y = 720
scene.render.film_transparent = True
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scene.collection.objects.link(cam); scene.camera = cam
cam.data.type = "ORTHO"
objs = [o for o in scene.objects if o.type == "MESH"]
allv = np.array([list(o.matrix_world @ v.co) for o in objs for v in o.data.vertices])
c = (allv.min(0) + allv.max(0)) / 2; span = float((allv.max(0) - allv.min(0)).max()) * 1.12
cam.data.ortho_scale = span
# The design front (-z) is Blender +Y here, so the front camera sits at +Y.
for name, d in (("front", (0, 1, 0)), ("left", (1, 0, 0)), ("back", (0, -1, 0)), ("three-quarter", (0.7, 0.7, 0.35)), ("rear-quarter", (-0.6, -0.7, 0.5))):
    d = Vector(d).normalized(); cam.location = Vector(c.tolist()) + d * span * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(out / f"forge-{name}.png"); bpy.ops.render.render(write_still=True)
