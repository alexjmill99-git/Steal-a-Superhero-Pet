"""Blender side of stage.py. One subcommand per job; each prints one `RESULT {json}` line and writes
its full report to disk. Workers call stage.py, which fills these arguments from the settings file.

blender -b --python-exit-code 2 -P blender_ops.py -- <op> <args...>

  glb      <in.fbx> <out.glb>                                   FBX to GLB (mesh counts)
  surface  <mesh> <native.npz> <bake.npz> <front>               per-triangle xyz + uv, and the copy rotated so
                                                                the front sits at low Y (bake_studs.py frame)
  clay     <mesh.glb> <out_dir> <front>                         clay limb renders (6 views) + foot slices
  stray    <src> <dst> <report.json> <max_verts> <expect>       delete detached parts of <= max_verts welded
                                                                vertices; re-import and check every kept face
  fix      <op> <src> <out.glb> <report.json> <params.json>     free rig weight/pivot fixes (mirror_limb,
                                                                smooth, move_pivot, shells_to_bone)
  explain  <rig.glb> <poses.json> <front> <spu> <out.json>      bone pairs behind edges stretched past +-50%
  views    <mesh> <out_prefix> <front> <color> [normal] [rough] six textured EEVEE renders
  weights  <rigged> <out_prefix> <front> <groups.json|->       dominant-bone colour renders
  gaps     <glb> <out_dir> <res>                                see-through (back-face-first) rays + open loops
  rigdump  <game-rig.glb> <out.npz> <front> <spu>               game-frame LBS arrays for gait.py

Every fix asserts the surface fingerprint (positions, faces, UVs) is unchanged; none moves a vertex.
"""
import bpy, bmesh, sys, json, math, hashlib, struct
from pathlib import Path
from collections import Counter, defaultdict
import numpy as np
from mathutils import Matrix, Vector, kdtree
from mathutils.bvhtree import BVHTree

A = sys.argv[sys.argv.index("--") + 1:]
OP = A.pop(0)
AX = {"-Y": [[-1, 0, 0], [0, 0, 1], [0, 1, 0]], "+Y": [[1, 0, 0], [0, 0, 1], [0, -1, 0]],
      "+X": [[0, -1, 0], [0, 0, 1], [-1, 0, 0]], "-X": [[0, 1, 0], [0, 0, 1], [1, 0, 0]]}  # Blender -> game
FRONT = {"-Y": Vector((0, -1, 0)), "+Y": Vector((0, 1, 0)), "+X": Vector((1, 0, 0)), "-X": Vector((-1, 0, 0))}


def result(d):
    print("RESULT " + json.dumps(d, ensure_ascii=False))


def load(path, factory=True):
    if factory:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    p = str(path)
    if p.lower().endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=p)  # the importer convert_rig.py uses, so vertex order matches
    else:
        bpy.ops.import_scene.gltf(filepath=p)


def meshes(min_verts=0):
    return [o for o in bpy.context.scene.objects if o.type == "MESH" and len(o.data.vertices) > min_verts]


def skinned():
    arm = next((o for o in bpy.context.scene.objects if o.type == "ARMATURE"), None)
    mesh = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.vertex_groups)
    return arm, mesh


def fingerprint(o, weights=False):
    h = hashlib.sha256()
    for v in o.data.vertices: h.update(struct.pack("3f", *v.co))
    for f in o.data.polygons: h.update(struct.pack("I" * len(f.vertices), *f.vertices))
    for uv in o.data.uv_layers.active.data: h.update(struct.pack("2f", *uv.uv))
    if weights:
        for v in o.data.vertices:
            for g in sorted(v.groups, key=lambda g: g.group): h.update(struct.pack("If", g.group, g.weight))
    return h.hexdigest()


def export_rig(out, all_influences=True):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", export_animations=False, export_morph=False,
                              export_skins=True, export_yup=True, export_all_influences=all_influences)


def bounds(objs):
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def ortho_camera(sc, scale):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = scale
    return cam


def aim(cam, ctr, d, up, dist):
    d = Vector(d).normalized(); x = Vector(up).cross(d).normalized(); y = d.cross(x)
    cam.location = ctr + d * dist
    cam.rotation_euler = Matrix((x, y, d)).transposed().to_euler()


def six_dirs(front):
    F = FRONT[front]; Z = Vector((0, 0, 1)); L = Z.cross(F)  # creature's left
    return [("front", F, Z), ("left", L, Z), ("back", -F, Z), ("right", -L, Z), ("top", Z, F), ("underside", -Z, F)]


def weight_matrix(mesh):
    names = [g.name for g in mesh.vertex_groups]
    W = np.zeros((len(mesh.data.vertices), len(names)))
    for v in mesh.data.vertices:
        for g in v.groups: W[v.index, g.group] = g.weight
    return names, W / np.maximum(W.sum(1, keepdims=True), 1e-9)


def write_weights(mesh, names, new, old):
    vg = mesh.vertex_groups
    new[new < 2e-3] = 0
    new /= np.maximum(new.sum(1, keepdims=True), 1e-12)
    for i in range(len(new)):
        for j in range(len(names)):
            if new[i, j] > 0: vg[j].add([i], float(new[i, j]), "REPLACE")
            elif old[i, j] > 0: vg[j].remove([i])
    return new


def welded(mesh, world=False):
    me = mesh.data
    V = np.array([(mesh.matrix_world @ v.co) if world else v.co for v in me.vertices])
    _, wid = np.unique(np.round(V, 5), axis=0, return_inverse=True)
    wid = wid.ravel()
    E = np.unique(np.sort(wid[np.array([e.vertices[:] for e in me.edges])], axis=1), axis=0)
    return V, wid, E[E[:, 0] != E[:, 1]]


# ---------------------------------------------------------------- conversions and QA renders
def op_glb(src, out):
    load(src)
    ms = [{"name": o.name, "verts": len(o.data.vertices), "faces": len(o.data.polygons),
           "dims": [round(v, 3) for v in o.dimensions]} for o in meshes()]
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
    result({"out": out, "meshes": ms})


def op_surface(src, native, bake, front):
    load(src)
    xyz, uvs = [], []
    for o in meshes(100):
        me = o.data; me.calc_loop_triangles(); uv = me.uv_layers.active.data
        for t in me.loop_triangles:
            xyz.append([list(o.matrix_world @ me.vertices[i].co) for i in t.vertices])
            uvs.append([list(uv[j].uv) for j in t.loops])
    p, uv = np.array(xyz), np.array(uvs)
    np.savez_compressed(native, xyz=p, uv=uv)
    # bake_studs.py wants the front at low Y: rotate about Z so FRONT[front] -> -Y (UVs unchanged)
    rot = {"-Y": lambda q: q, "+X": lambda q: np.stack([q[..., 1], -q[..., 0], q[..., 2]], -1),
           "+Y": lambda q: np.stack([-q[..., 0], -q[..., 1], q[..., 2]], -1),
           "-X": lambda q: np.stack([-q[..., 1], q[..., 0], q[..., 2]], -1)}[front]
    q = rot(p)
    np.savez_compressed(bake, xyz=q, uv=uv)
    a = q.reshape(-1, 3)
    result({"triangles": int(len(p)), "bake_min": a.min(0).round(3).tolist(), "bake_max": a.max(0).round(3).tolist(),
            "native": native, "bake": bake})


def op_clay(glb, out, front):
    load(glb)
    ms = meshes()
    Path(out).mkdir(parents=True, exist_ok=True)
    lo, hi = bounds(ms); H = hi.z - lo.z
    F = FRONT[front]; L = Vector((0, 0, 1)).cross(F)
    res = {"bbox": [list(lo), list(hi)], "front": front}
    for frac in (0.03, 0.06, 0.10):
        comps = []
        for o in ms:
            bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bm.verts.ensure_lookup_table(); bm.verts.index_update()
            sel = {v.index for v in bm.verts if (o.matrix_world @ v.co).z < lo.z + frac * H}
            seen = set()
            for s in sel:
                if s in seen: continue
                stack, comp = [s], []
                while stack:
                    i = stack.pop()
                    if i in seen: continue
                    seen.add(i); comp.append(i)
                    for e in bm.verts[i].link_edges:
                        j = e.other_vert(bm.verts[i]).index
                        if j in sel and j not in seen: stack.append(j)
                c = sum((o.matrix_world @ bm.verts[i].co for i in comp), Vector()) / len(comp)
                comps.append({"n": len(comp), "forward": round(c.dot(F), 3), "left": round(c.dot(L), 3)})
            bm.free()
        res[f"slice_{frac}"] = {"components": len(comps), "centres": sorted(comps, key=lambda c: -c["n"])}
    sc = bpy.context.scene; sc.render.engine = "BLENDER_WORKBENCH"; sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "SINGLE"; sc.display.shading.show_cavity = True
    sc.render.resolution_x = sc.render.resolution_y = 600
    ctr = (lo + hi) / 2; R = max(hi - lo)
    cam = ortho_camera(sc, R * 1.12)
    for name, d, up in six_dirs(front):
        aim(cam, ctr, d, up, R * 3)
        sc.render.filepath = f"{out}/clay-limb-{name}.png"; bpy.ops.render.render(write_still=True)
    Path(out, "limb-slice.json").write_text(json.dumps(res, indent=1))
    result({k: {"components": v["components"], "largest": [c["n"] for c in v["centres"][:6]]}
            for k, v in res.items() if k.startswith("slice")})


def parts(ob):
    me = ob.data
    key = [tuple(round(c, 5) for c in (ob.matrix_world @ v.co)) for v in me.vertices]
    par = {k: k for k in key}

    def find(k):
        while par[k] != k:
            par[k] = par[par[k]]; k = par[k]
        return k
    for e in me.edges:
        x, y = find(key[e.vertices[0]]), find(key[e.vertices[1]])
        if x != y: par[x] = y
    out = {}
    for i, k in enumerate(key): out.setdefault(find(k), []).append(i)
    return key, sorted(out.values(), key=lambda p: -len({key[i] for i in p}))


def face_corners(ob, skip):
    me = ob.data; uv = me.uv_layers.active.data if me.uv_layers.active else None; out = []
    for f in me.polygons:
        if set(f.vertices) & skip: continue
        out.append(tuple((tuple(round(c, 4) for c in (ob.matrix_world @ me.vertices[me.loops[l].vertex_index].co)),
                          tuple(round(c, 4) for c in uv[l].uv) if uv else ()) for l in f.loop_indices))
    return sorted(out)


def op_stray(src, dst, rep, max_verts, expect):
    max_verts, expect = int(max_verts), int(expect)
    load(src)
    ms = meshes(); assert len(ms) == 1, [o.name for o in ms]
    ob = ms[0]
    key, ps = parts(ob)
    sizes = [len({key[i] for i in p}) for p in ps]
    small = [n for n in sizes if n <= max_verts]
    assert small and (expect <= 0 or len(small) == expect), (f"expected {expect} detached part(s) of <= {max_verts} vertices", sizes[:12])
    stray = {i for p, n in zip(ps, sizes) if n <= max_verts for i in p}
    pts = sorted({key[i] for i in stray})
    nf = sum(1 for f in ob.data.polygons if set(f.vertices) & stray)
    before = (len(ob.data.vertices), len(ob.data.polygons))
    keep = face_corners(ob, stray)
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in sorted(stray)], context="VERTS"); bm.to_mesh(ob.data); bm.free()
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    if dst.lower().endswith(".glb"):
        bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=True)
    else:
        bpy.ops.export_scene.fbx(filepath=dst, use_selection=True, object_types={"MESH"}, mesh_smooth_type="FACE", path_mode="AUTO")
    load(dst)
    ob2 = meshes()[0]
    k2, p2 = parts(ob2)
    after = face_corners(ob2, set())
    assert len(after) == len(keep), (len(after), len(keep))
    drift = 0.0
    for fa, fb in zip(keep, after):
        assert len(fa) == len(fb)
        for (pa, ua), (pb, ub) in zip(fa, fb):
            drift = max(drift, max(abs(x - y) for x, y in zip(pa, pb)), max([abs(x - y) for x, y in zip(ua, ub)] or [0]))
    assert drift <= 2e-4, drift
    r = {"source": src, "out": dst, "stray_points": pts, "stray_vertices": len(stray), "stray_faces": nf, "parts_before": sizes,
         "parts_after": [len({k2[i] for i in p}) for p in p2], "verts_faces_before": before,
         "verts_faces_after": (len(ob2.data.vertices), len(ob2.data.polygons)), "kept_faces_max_position_uv_drift": drift,
         "source_sha256": hashlib.sha256(open(src, "rb").read()).hexdigest(),
         "out_sha256": hashlib.sha256(open(dst, "rb").read()).hexdigest()}
    Path(rep).write_text(json.dumps(r, indent=1))
    result({"stray_vertices": len(stray), "stray_faces": nf, "parts_before": sizes[:6], "parts_after": r["parts_after"][:6],
            "drift": drift})


# ---------------------------------------------------------------- free rig fixes
def fix_mirror_limb(arm, mesh, P):
    """Mirror a complete Tripo limb chain across the centre plane onto the side whose chain is a stub
    (S04/S08/S14/S20 precedent). params: root, good [chain], stub [bones], twin {bone: twin}, lateral (1 = Blender Y
    for front +X, 0 for front +-Y), prefix."""
    ROOT, GOOD, STUB = P["root"], P["good"], P["stub"]
    NEW = [f"{P.get('prefix', 'fix::Mirror_Limb_')}{k + 1}" for k in range(len(GOOD))]
    TWIN = dict(P.get("twin", {})); TWIN.update({v: k for k, v in list(TWIN.items())})
    LAT = int(P.get("lateral", 1))
    W = np.array([mesh.matrix_world @ v.co for v in mesh.data.vertices])
    lo, hi = W.min(0), W.max(0); centre = (lo[LAT] + hi[LAT]) / 2

    def mirror(p):
        q = Vector(p); q[LAT] = 2 * centre - q[LAT]; return q
    for s in STUB:
        assert not arm.data.bones[s].children and arm.data.bones[s].parent.name == ROOT, ("stub layout changed", s)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones; M, Mi = arm.matrix_world, arm.matrix_world.inverted()
    for k, (g, n) in enumerate(zip(GOOD, NEW)):
        b = eb[g]; nb = eb.new(n)
        nb.head = Mi @ mirror(M @ b.head); nb.tail = Mi @ mirror(M @ b.tail); nb.roll = -b.roll
        nb.parent = eb[NEW[k - 1]] if k else eb[ROOT]; nb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    vg = mesh.vertex_groups
    for n in NEW: vg.new(name=n)
    names = {g.index: g.name for g in vg}
    weights = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-5} for v in mesh.data.vertices]
    kd = kdtree.KDTree(len(W))
    for i, p in enumerate(W): kd.insert(Vector(p), i)
    kd.balance()
    good_w = np.array([sum(w.get(s, 0) for s in GOOD) for w in weights])
    stub_side = -np.sign(((W[:, LAT] - centre) * good_w).sum())
    stub_w = np.array([sum(w.get(s, 0) for s in STUB) for w in weights])
    assert np.sign(((W[:, LAT] - centre) * stub_w).sum()) == stub_side, "stub is not on the other side of the twin"
    eps = 0.01 * (hi - lo)[LAT]
    remap = {**dict(zip(GOOD, NEW)), **TWIN}
    moved, cross, dists = 0, 0, []
    for i, w in enumerate(weights):
        side = (W[i, LAT] - centre) * stub_side
        held = any(w.get(t, 0) > 0 for t in STUB + GOOD)
        if side <= eps:
            x = sum(w.get(t, 0) for t in STUB)
            if x > 0:
                for t in STUB:
                    if w.get(t, 0) > 0: vg[t].remove([i])
                vg[ROOT].add([i], x, "ADD"); cross += 1
            continue
        if not held and good_w[kd.find(mirror(W[i]))[1]] <= 0.02: continue
        co, j, d = kd.find(mirror(W[i])); dists.append(d)
        new = {}
        for g, x in weights[j].items():
            if g in STUB: g = ROOT
            g2 = remap.get(g, g); new[g2] = new.get(g2, 0) + x
        s = sum(new.values())
        for g in list(w): vg[g].remove([i])
        for g, x in new.items():
            if g not in vg: vg.new(name=g)
            vg[g].add([i], x / s, "REPLACE")
        moved += 1
    for t in STUB: vg.remove(vg[t])
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for t in reversed(STUB): arm.data.edit_bones.remove(arm.data.edit_bones[t])
    bpy.ops.object.mode_set(mode="OBJECT")
    d = np.array(dists) if dists else np.zeros(1)
    return {"stub_removed": STUB, "new_chain": NEW, "mirrored_from": GOOD, "vertices_reweighted": moved,
            "stub_weight_to_hip_root": cross, "lateral_centre": float(centre),
            "mirror_match_dist_units": {"median": float(np.median(d)), "p95": float(np.percentile(d, 95)), "max": float(d.max())}}


def fix_smooth(arm, mesh, P):
    """Laplacian weight smoothing over the welded mesh of every vertex whose dominant GAME bone is in `bones`
    (S08/S10/S19/S20 precedent). params: bones, iterations, lambda (0.5), mapping {tripo: game},
    split {a: "Head", b: "NeckMid", y0, y1 (game studs, 0 = keep the current share), sharpen, spu} (optional)."""
    MAPPING, LAM, ITER = P["mapping"], float(P.get("lambda", 0.5)), int(P["iterations"])
    FREE = {b.replace("{S}", s) for b in P["bones"] for s in "LR"}
    me = mesh.data
    V, wid, E = welded(mesh); M = wid.max() + 1
    names, W = weight_matrix(mesh)
    Ww = np.zeros((M, len(names))); cnt = np.zeros(M); np.add.at(Ww, wid, W); np.add.at(cnt, wid, 1); Ww /= cnt[:, None]
    deg = np.zeros(M); np.add.at(deg, E[:, 0], 1); np.add.at(deg, E[:, 1], 1)
    game = sorted(set(MAPPING.values()))
    G = np.zeros((len(V), len(game)))
    for j, n in enumerate(names):
        if n in MAPPING: G[:, game.index(MAPPING[n])] += W[:, j]
    rep = {}
    if P.get("split"):
        sp = P["split"]; spu = float(sp.get("spu", 1)); Y0, Y1, K = float(sp.get("y0", 0)), float(sp.get("y1", 0)), float(sp.get("sharpen", 1))
        wz = np.array([(mesh.matrix_world @ v.co).z for v in me.vertices]); wz = (wz - wz.min()) * spu
        yv = np.zeros(M); np.add.at(yv, wid, wz); yv /= cnt
        hj = [j for j, n in enumerate(names) if MAPPING.get(n) == sp["a"]]; nj = [j for j, n in enumerate(names) if MAPPING.get(n) == sp["b"]]
        both = Ww[:, hj].sum(1) + Ww[:, nj].sum(1)
        share = Ww[:, hj].sum(1) / np.maximum(both, 1e-9)
        if Y0 > 0:
            q = np.clip((yv - Y0) / (Y1 - Y0), 0, 1); share = q * q * (3 - 2 * q)
        share = np.clip((share - 0.5) * K + 0.5, 0, 1)
        rep["split_weight_moved"] = round(float(np.abs(both * share - Ww[:, hj].sum(1)).sum()), 1)
        Ww[:, hj] = 0; Ww[:, nj] = 0; Ww[:, hj[0]] = both * share; Ww[:, nj[0]] = both * (1 - share)
    free = np.zeros(M, bool)
    free[wid[np.array([game[i] in FREE for i in G.argmax(1)])]] = True
    for _ in range(ITER):
        acc = np.zeros_like(Ww); np.add.at(acc, E[:, 0], Ww[E[:, 1]]); np.add.at(acc, E[:, 1], Ww[E[:, 0]])
        Ww = np.where((free & (deg > 0))[:, None], (1 - LAM) * Ww + LAM * acc / np.maximum(deg, 1)[:, None], Ww)
    new = write_weights(mesh, names, Ww[wid], W)
    return {**rep, "iterations": ITER, "lambda": LAM, "free_dominant_bones": sorted(FREE & set(game)),
            "free_welded_vertices": int(free.sum()), "mean_weight_change": round(float(np.abs(new - W).sum(1).mean() / 2), 4)}


def fix_move_pivot(arm, mesh, P):
    """Slide joint heads a fraction t toward another bone's head (S08/S20 shoulder precedent). Bones only.
    params: pairs [[bone, toward_bone], ...], t."""
    t = float(P["t"]); fw = fingerprint(mesh, weights=True); moved = {}
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for upper, lower in P["pairs"]:
        b, c = arm.data.edit_bones[upper], arm.data.edit_bones[lower]
        old = b.head.copy(); new = old.lerp(c.head, t)
        b.use_connect = False; b.head = new
        moved[upper] = {"from": [round(x, 4) for x in arm.matrix_world @ old], "to": [round(x, 4) for x in arm.matrix_world @ new]}
    bpy.ops.object.mode_set(mode="OBJECT")
    assert fingerprint(mesh, weights=True) == fw, "surface or weights changed"
    return {"t": t, "moved": moved}


def fix_shells_to_bone(arm, mesh, P):
    """Separate welded shells (wings, shelves) whose centroid lies beyond min_x studs from the centre line get
    their other-bone weight moved onto the same side's target bones (S24 wing_shells precedent).
    params: mapping, spu, front, targets ["Wing{S}", "Wrist{S}"] (first = default, later ones win where their
    own share is larger), left_x_sign (game x sign of L; avian -1, quadruped +1), min_x (1.7), keep (0)."""
    MAPPING, spu, MIN_X, KEEP = P["mapping"], float(P["spu"]), float(P.get("min_x", 1.7)), float(P.get("keep", 0))
    G = Matrix(AX[P.get("front", "+X")]); lsign = P.get("left_x_sign", -1)
    me = mesh.data
    V = np.array([mesh.matrix_world @ v.co for v in me.vertices])
    gx_all = np.array([(G @ Vector(p)).x for p in V])
    _, wid = np.unique(np.round(V, 5), axis=0, return_inverse=True); wid = wid.ravel()
    parent = np.arange(wid.max() + 1)

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for e in me.edges:
        p, q = find(wid[e.vertices[0]]), find(wid[e.vertices[1]])
        if p != q: parent[p] = q
    comp = np.array([find(w) for w in wid])
    names, W = weight_matrix(mesh)
    cols = {}
    for j, n in enumerate(names): cols.setdefault(MAPPING.get(n, "?"), []).append(j)
    new = W.copy(); shells = []
    for c in np.unique(comp):
        ids = np.where(comp == c)[0]
        gx = float(gx_all[ids].mean() * spu)
        if abs(gx) < MIN_X: continue
        side = "L" if np.sign(gx) == lsign else "R"
        tg = [t.replace("{S}", side) for t in P["targets"]]
        tcols = [cols.get(t, []) for t in tg]
        if not tcols[0]: continue
        other = [j for j, n in enumerate(names) if MAPPING.get(n) not in tg]
        share = new[np.ix_(ids, other)].sum(1)
        if share.sum() < 1e-6: continue
        for k, i in enumerate(ids):
            mv = share[k] * (1 - KEEP)
            if mv <= 0: continue
            new[i, other] *= KEEP
            own = [W[i, tc].sum() if tc else 0.0 for tc in tcols]
            tgt = tcols[0]
            for tc, s in zip(tcols[1:], own[1:]):
                if tc and s > own[0]: tgt = tc
            j = max(tgt, key=lambda j: W[:, j].sum())
            new[i, j] += mv
        shells.append({"side": side, "vertices": int(len(ids)), "centroid_x_studs": round(gx, 2),
                       "non_target_share_moved": round(float(share.sum() * (1 - KEEP)), 1)})
    write_weights(mesh, names, new, W)
    return {"min_x_studs": MIN_X, "keep": KEEP, "targets": P["targets"], "shells": shells}


FIXES = {"mirror_limb": fix_mirror_limb, "smooth": fix_smooth, "move_pivot": fix_move_pivot, "shells_to_bone": fix_shells_to_bone}


def op_fix(kind, src, out, rep, params):
    P = json.loads(Path(params).read_text(encoding="utf-8"))
    load(src)
    arm, mesh = skinned()
    fp0 = fingerprint(mesh)
    r = FIXES[kind](arm, mesh, P)
    assert fingerprint(mesh) == fp0, "surface changed"
    export_rig(out, P.get("all_influences", True))  # false = glTF's 4 strongest per vertex (S20 mirror precedent)
    full = {"op": kind, "source": src, "out": out, **r, "surface_fingerprint": fp0, "paid": False}
    Path(rep).write_text(json.dumps(full, indent=1))
    result({k: v for k, v in r.items() if k not in ("mirror_match_dist_units",)})


# ---------------------------------------------------------------- posing (deform attribution, as deform_check.py)
def poser(front):
    G = Matrix(AX[front]); Gi = G.inverted()
    arm, mesh = skinned()

    def depth(b):
        d = 0
        while b.parent: b, d = b.parent, d + 1
        return d
    pbs = sorted(arm.pose.bones, key=lambda pb: depth(pb.bone))
    bone_names = {b.name for b in arm.data.bones}

    def game_rot(deg, mirror):
        p, y, r = (math.radians(v) for v in deg)
        if mirror: y, r = -y, -r
        return (Gi @ (Matrix.Rotation(p, 3, "X") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(r, 3, "Z")) @ G).to_4x4()

    def apply(pose):
        for pb in arm.pose.bones: pb.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()
        ex = {}
        for k, v in pose.items():
            if "{S}" in k:
                for s in "LR": ex[k.replace("{S}", s)] = (v, s == "R")
            else:
                ex[k] = (v, k.endswith("R") and k[:-1] + "L" in bone_names)
        for pb in pbs:
            if pb.name not in ex: continue
            deg, mirror = ex[pb.name]
            cur = pb.matrix.copy(); pivot = cur.to_translation()
            pb.matrix = Matrix.Translation(pivot) @ game_rot(deg, mirror) @ Matrix.Translation(-pivot) @ cur
            bpy.context.view_layer.update()

    def evaluated():
        bpy.context.view_layer.update()
        ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
        return np.array([ev.matrix_world @ v.co for v in ev.data.vertices])
    return arm, mesh, G, apply, evaluated


def op_explain(glb, poses, front, spu, out):
    load(glb)
    arm, mesh, G, apply, evaluated = poser(front)
    me = mesh.data
    edges = np.array([e.vertices[:] for e in me.edges])
    rest = evaluated()
    L0 = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
    names = {vg.index: vg.name for vg in mesh.vertex_groups}
    top = [names[max(v.groups, key=lambda x: x.weight).group] if v.groups else "-" for v in me.vertices]
    gv = np.array([list(G @ Vector(p)) for p in rest]); lo, hi = gv.min(0), gv.max(0)
    frac = lambda v: [round(float((gv[v][i] - lo[i]) / (hi[i] - lo[i]) - (0.5 if i != 1 else 0)), 2) for i in range(3)]
    report = {}
    for name, pose in json.loads(Path(poses).read_text(encoding="utf-8")).items():
        apply(pose)
        p = evaluated()
        ratio = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1) / np.maximum(L0, 1e-9)
        bad = np.where((ratio > 1.5) | (ratio < 0.5))[0]
        c, ex = Counter(), {}
        for e in bad:
            v0, v1 = edges[e]; k = "/".join(sorted((top[v0], top[v1])))
            c[k] += 1; ex.setdefault(k, {"at_frac": frac(v0), "ratio": round(float(ratio[e]), 2)})
        report[name] = {"p99": round(float(np.percentile(ratio, 99)), 3), "beyond_50pct": round(float(len(bad) / len(ratio) * 100), 3),
                        "pairs": [{"bones": k, "edges": n, **ex[k]} for k, n in c.most_common(8)]}
    Path(out).write_text(json.dumps(report, indent=1))
    result({n: {"p99": r["p99"], "pct": r["beyond_50pct"], "top": [f"{q['bones']}:{q['edges']}" for q in r["pairs"][:3]]}
            for n, r in report.items()})


# ---------------------------------------------------------------- review renders
def op_views(src, prefix, front, col, nrm=None, rgh=None):
    load(src)
    ms = meshes(100)
    mat = bpy.data.materials.new("m"); mat.use_nodes = True
    nt = mat.node_tree; b = nt.nodes["Principled BSDF"]

    def tex(path, data):
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(path)
        if data: t.image.colorspace_settings.name = "Non-Color"
        return t
    nt.links.new(tex(col, False).outputs["Color"], b.inputs["Base Color"])
    if nrm:
        n = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(tex(nrm, True).outputs["Color"], n.inputs["Color"])
        nt.links.new(n.outputs["Normal"], b.inputs["Normal"])
    if rgh:
        nt.links.new(tex(rgh, True).outputs["Color"], b.inputs["Roughness"])
    else:
        b.inputs["Roughness"].default_value = 0.7
    for o in ms:
        o.data.materials.clear(); o.data.materials.append(mat)
    sc = bpy.context.scene; sc.render.engine = "BLENDER_EEVEE"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    sc.view_settings.view_transform = "Standard"
    for nm, e, rot in (("s", 2.2, (35, 25, 40)), ("s2", 0.9, (150, -20, -30))):
        sun = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN")); sc.collection.objects.link(sun); sun.data.energy = e
        sun.rotation_euler = tuple(math.radians(v) for v in rot)
    lo, hi = bounds(ms); ctr = (lo + hi) / 2; R = max(hi - lo)
    sc.render.resolution_x = sc.render.resolution_y = 700
    cam = ortho_camera(sc, R * 1.15)
    files = []
    for name, d, up in six_dirs(front):
        aim(cam, ctr, d, up, R * 3)
        sc.render.filepath = f"{prefix}-{name}.png"; bpy.ops.render.render(write_still=True); files.append(sc.render.filepath)
    result({"renders": files, "maps": [m for m in (nrm, rgh) if m]})


def op_weights(src, prefix, front, groups):
    load(src)
    ms = meshes()
    cols = [(1, 0, 0), (0, 0.8, 0), (0, 0.3, 1), (1, 0.8, 0), (1, 0, 1), (0, 1, 1), (1, 0.5, 0), (0.6, 0.3, 1),
            (0.5, 0.5, 0.5), (1, 1, 1), (0.3, 0.6, 0.2), (0.8, 0.4, 0.4)]
    if groups != "-":
        gr = json.loads(Path(groups).read_text(encoding="utf-8"))
    else:  # one colour per game bone family (side letter dropped), from the vertex groups present
        gr = defaultdict(list)
        for o in ms:
            for g in o.vertex_groups:
                base = g.name[:-1] if g.name[-1:] in "LR" and len(g.name) > 1 else g.name
                gr[base].append(g.name)
        gr = dict(gr)
    lab = {b: i for i, (l, bs) in enumerate(gr.items()) for b in bs}
    counts = Counter()
    for o in ms:
        me = o.data; names = {g.index: g.name for g in o.vertex_groups}
        ca = me.color_attributes.new("W", "FLOAT_COLOR", "POINT")
        for v in me.vertices:
            best = max(v.groups, key=lambda g: g.weight, default=None)
            i = lab.get(names[best.group], 8) if best else None
            counts[list(gr)[i] if i is not None and i < len(gr) else "unweighted"] += 1
            ca.data[v.index].color = (*((0.1, 0.1, 0.1) if i is None else cols[i % len(cols)]), 1)
        me.color_attributes.active_color = ca
    lo, hi = bounds(ms); c = (lo + hi) / 2; R = (hi - lo).length
    sc = bpy.context.scene; sc.render.engine = "BLENDER_WORKBENCH"; sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "VERTEX"; sc.render.resolution_x = sc.render.resolution_y = 640
    sc.world = bpy.data.worlds.new("w"); sc.world.color = (0.05, 0.05, 0.05)
    for o in bpy.context.scene.objects:
        if o.type == "ARMATURE": o.hide_render = True
    cam = ortho_camera(sc, R * 0.95)
    F = FRONT[front]; S = Vector((0, 0, 1)).cross(F)
    for name, d in {"front": F, "side": S, "back": -F, "q": (F + S).normalized(), "rq": (-F + S * 0.7).normalized(),
                    "under": (F * 0.3 + Vector((0, 0, -1))).normalized()}.items():
        cam.location = c + d * R * 2; cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{prefix}-{name}.png"; bpy.ops.render.render(write_still=True)
    result({"colours": {l: i % len(cols) for l, i in ((l, i) for i, l in enumerate(gr))}, "dominant_vertices": dict(counts)})


def op_gaps(glb, out, res):
    """See-through check (b04 gap_check.py): Roblox culls back faces, so a ray whose first hit is a back face
    shows through the body. 26 directions; open boundary loops welded by position."""
    out = Path(out); res = int(res); out.mkdir(parents=True, exist_ok=True)
    load(glb)
    for a in [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]:
        a.data.pose_position = "REST"
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    has_arm = any(o.type == "ARMATURE" for o in bpy.context.scene.objects)
    verts, tris = [], []
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or (has_arm and not any(m.type == "ARMATURE" for m in obj.modifiers)):
            continue
        ev = obj.evaluated_get(deps); me = ev.to_mesh(); me.calc_loop_triangles()
        base = len(verts); flip = obj.matrix_world.determinant() < 0
        verts += [obj.matrix_world @ v.co for v in me.vertices]
        for t in me.loop_triangles:
            a, b, c = (base + i for i in t.vertices)
            tris.append((a, c, b) if flip else (a, b, c))
        ev.to_mesh_clear()
    assert tris, "no mesh found"
    P = np.array(verts); lo, hi = P.min(0), P.max(0)
    centre = Vector((lo + hi) / 2); radius = float(np.linalg.norm(hi - lo)) / 2; longest = float((hi - lo).max())
    ids, inv, rep = {}, [], []
    for p in P:
        key = tuple(np.round((p - lo) / longest * 100000).astype(int))
        if key not in ids: ids[key] = len(rep); rep.append(p)
        inv.append(ids[key])
    edges = defaultdict(int)
    for a, b, c in tris:
        for u, v in ((a, b), (b, c), (c, a)):
            u, v = inv[u], inv[v]
            if u != v: edges[(min(u, v), max(u, v))] += 1
    adj = defaultdict(set)
    for (u, v), n in edges.items():
        if n == 1: adj[u].add(v); adj[v].add(u)
    seen, loops = set(), []
    for s in list(adj):
        if s in seen: continue
        stack, comp = [s], []; seen.add(s)
        while stack:
            x = stack.pop(); comp.append(x)
            for y in adj[x]:
                if y not in seen: seen.add(y); stack.append(y)
        pts = np.array([rep[x] for x in comp])
        loops.append({"span_of_longest_side": round(float((pts.max(0) - pts.min(0)).max()) / longest, 4), "verts": len(comp),
                      "centre_frac_blender_xyz": [round(float(m), 2) for m in ((pts.max(0) + pts.min(0)) / 2 - lo) / np.maximum(hi - lo, 1e-9)]})
    loops.sort(key=lambda l: -l["span_of_longest_side"])
    bvh = BVHTree.FromPolygons([Vector(v) for v in P], tris, all_triangles=True)

    def clusters(mask):
        todo = set(zip(*np.nonzero(mask))); found = []
        while todo:
            s = todo.pop(); stack, comp = [s], [s]
            while stack:
                i, j = stack.pop()
                for di in (-1, 0, 1):
                    for dj in (-1, 0, 1):
                        n = (i + di, j + dj)
                        if n in todo: todo.remove(n); stack.append(n); comp.append(n)
            found.append(comp)
        return sorted(found, key=len, reverse=True)
    span = radius * 2.05; pix = span / res; report = []
    for key in [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if (x, y, z) != (0, 0, 0)]:
        d = Vector(key).normalized(); ray = -d
        up = Vector((0, 0, 1)) if abs(d.z) < 0.99 else Vector((1, 0, 0))
        right = up.cross(d).normalized(); cup = d.cross(right).normalized()
        shade = np.zeros((res, res, 4), np.float32); bad = np.zeros((res, res), bool); pts = {}
        for i in range(res):
            v = (0.5 - (i + 0.5) / res) * span
            for j in range(res):
                h = ((j + 0.5) / res - 0.5) * span
                loc, normal, _, _ = bvh.ray_cast(centre + d * (radius * 3) + right * h + cup * v, ray)
                if loc is None: continue
                facing = normal.dot(ray)
                if facing > 0.08:
                    bad[i, j] = True; pts[(i, j)] = loc; shade[i, j] = (1.0, 0.0, 1.0, 1.0)
                else:
                    g = 0.25 + 0.6 * min(1.0, abs(facing)); shade[i, j] = (g, g, g, 1.0)
        big = [c for c in clusters(bad) if len(c) >= 6]
        if not big: continue
        entry = {"camera_direction_blender_xyz": list(key), "see_through_px": int(sum(len(c) for c in big)), "clusters": []}
        for c in big[:6]:
            mean = np.mean([np.array(pts[p]) for p in c], axis=0); ys, xs = [p[0] for p in c], [p[1] for p in c]
            entry["clusters"].append({"px": len(c), "extent_of_longest_side": round(max(max(ys) - min(ys) + 1, max(xs) - min(xs) + 1) * pix / longest, 4),
                                      "centre_frac_blender_xyz": [round(float(m), 2) for m in (mean - lo) / np.maximum(hi - lo, 1e-9)]})
        name = "gap_%d_%d_%d.png" % key
        img = bpy.data.images.new(name, res, res, alpha=True); img.pixels = shade[::-1].ravel()
        img.filepath_raw = str(out / name); img.file_format = "PNG"; img.save()
        entry["overlay"] = str(out / name); report.append(entry)
    report.sort(key=lambda e: -e["see_through_px"])
    r = {"glb": str(glb), "triangles": len(tris), "res": res, "open_edges": sum(1 for n in edges.values() if n == 1),
         "open_loops": loops[:12], "directions_with_see_through": len(report), "see_through": report}
    (out / "gap-check.json").write_text(json.dumps(r, indent=1), encoding="utf-8")
    result({"open_edges": r["open_edges"], "loops": len(loops), "directions": len(report),
            "worst_extent": max((c["extent_of_longest_side"] for e in report for c in e["clusters"]), default=0)})


def op_rigdump(glb, out, front, spu):
    """Game-frame (studs, +Y up) rest arrays for gait.py: V verts, W weights per bone, H bone heads, P parents."""
    spu = float(spu); G = np.array(AX[front], float)
    load(glb)
    arm, mesh = skinned()
    def depth(b):
        d = 0
        while b.parent: b, d = b.parent, d + 1
        return d
    bones = sorted(arm.data.bones, key=depth); names = [b.name for b in bones]  # parents before children
    H = np.array([G @ np.array(arm.matrix_world @ b.head_local) for b in bones]) * spu
    P = np.array([names.index(b.parent.name) if b.parent else -1 for b in bones])
    V = np.array([G @ np.array(mesh.matrix_world @ v.co) for v in mesh.data.vertices]) * spu
    gi = {g.index: g.name for g in mesh.vertex_groups}
    W = np.zeros((len(V), len(names)))
    for v in mesh.data.vertices:
        for g in v.groups:
            if gi[g.group] in names: W[v.index, names.index(gi[g.group])] = g.weight
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    np.savez_compressed(out, V=V, W=W, H=H, P=P, names=np.array(names))
    result({"bones": len(names), "verts": len(V), "floor": round(float(V[:, 1].min()), 4), "out": out})


OPS = {"glb": op_glb, "surface": op_surface, "clay": op_clay, "stray": op_stray, "fix": op_fix, "explain": op_explain,
       "views": op_views, "weights": op_weights, "gaps": op_gaps, "rigdump": op_rigdump}
OPS[OP](*A)
