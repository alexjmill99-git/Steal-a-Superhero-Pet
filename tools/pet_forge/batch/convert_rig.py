"""Tripo rig -> Roblox skinned review rig (batch pipeline F3, stage S4).

blender -b --python-exit-code 2 -P tools/pet_forge/batch/convert_rig.py -- <settings.json> [out_dir]

Reads the species settings file (tools/pet_forge/batch/settings/<ID>.json), its body-plan
template (bodyplans/<topology>.json), the approved source FBX and the Tripo-rigged model.
The output surface is the APPROVED source mesh, unchanged: positions, faces and UVs are
fingerprinted before and after. Tripo contributes only its skeleton and skin weights, which
are transferred by nearest vertex and merged onto the game's bone names by the template's
position rules. Writes to out_dir (default <settings.work>/tripo-rig/):

  <Name>.mesh            Roblox v4 skinned mesh, studs, part frame = game frame (-Z front)
  <Name>Rig.rbxmx        review model: MeshPart (rbxasset:// paths), bones, sockets, anchors
  <Name>-game-rig.glb    source mesh + game-named armature, for deform_check.py
  convert-report.json    mapping, side checks, rest error, Tripo surface drift, joint layout

Exits non-zero (assert) on a side mismatch, a missing required bone or a changed surface.

Region bones (Phase 0, 29 Nov 2026). Tripo has no bones for crests, hoods, gills, mantles
or jaws. A region rule weights the vertices inside a box to a new game bone:

  "regions": [{"bone": "Jaw", "parent": "Head", "box": {"x": [-.1, .1], "y": [.2, .4], "z": [-.5, -.3]},
               "pivot": [0, .38, -.32], "feather": 0.02, "take_from": ["Head"], "mirror": false,
               "reason": "S13 cast: the bill opens on every peck"}]

Box and pivot are game-frame fractions of the mesh bounds (as in tripo_map rules). Inside
the box the bone takes the weight of the `take_from` bones (default: its parent), blended
over `feather` (a fraction of the bounds) at the box faces. The feather fades at EVERY box face, so extend
outer faces past the mesh bounds (e.g. z to -0.6 for a snout region) or the extremity stays on
the old bone (S07). The same bone may appear in several region rules; their moves add in turn (S18). `"bone": "Gill{S}"` with
`"mirror": true` makes an L/R pair, the box and pivot as authored for L. Owner decision
29 Nov: region bones only when the species card, a cast or the expression rule needs the
part to move on its own, so every region needs a non-empty `reason`. Rules may live in the
template ("regions") or in the settings rig block ("rig.regions"); settings is preferred.
A region may also supply an OPTIONAL template bone that no Tripo rule mapped (S11's
forelimbs when Tripo builds none); it asserts if a rule maps it too. `"shells_only": true`
(with `shell_min_inside`, default 0.9) weights only whole connected mesh shells lying inside
the box, e.g. a cheek sac, a thrown shell or a detachable tail tip modelled as its own part.

Weight rules (octopod pilot S25, 29 Nov 2026). Some Tripo skeletons put bone heads and tails
where they do not identify the limb (octopod: legs starting at the body centre, a single-bone
leg whose head coincides with the head bones). tripo_map "weight_rules" match each Tripo bone
by its WEIGHTED CENTROID instead (keys cx, cabsx, cy, cz, and caz = azimuth in degrees about
tripo_map "radial_centre", 0 front, 90 side, 180 back); side comes from the sign of cx. They
override tree rules for the bones they match. Options:
  "segments_geometric": [["Leg1{S}", f], ["Leg1Tip{S}", 1.0]]  splits the merged limb by
      horizontal distance from its root; f is a fraction of reach or "break" (the steepest drop
      of the limb's height profile, e.g. a spider's femur-patella knee). Root pivot = the limb
      vertices at the 10-25th percentile of distance from radial_centre; split pivot = the ring
      of limb vertices at the split.
  "pivot": {"extreme": "-z", "pct": 5} | {"direction": [0,-1,-1], "pct": 4, "centre_x": true}
      | {"nearest": "<bone>", "pct": 4} | {"boundary": "<bone>", "radius_studs": 0.12}
Settings rig "mirror_pivots": true averages each L/R pivot pair across the centre line (symmetric
species whose Tripo weights near the body differ L/R). Region rules may give "boxes" (a union)
instead of "box".

Off-path branches inside a `segments` chain inherit the segment of their parent joint, or
with `"branch_inherit": "sibling"` the segment of the on-path sibling (e.g. a second toe
cluster at a hock follows the paw, as on S01's Tripo hind leg).
"""
import bpy, bmesh, sys, json, hashlib, struct, re, uuid
from pathlib import Path
import numpy as np
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
args = sys.argv[sys.argv.index("--") + 1:]
S = json.loads(Path(args[0]).read_text())
# The template is the settings "bodyplan" path (e.g. bodyplans/bird.json while Tripo rigs with
# topology "avian"); older settings without it fall back to bodyplans/<topology>.json.
T = json.loads((HERE / (S.get("bodyplan") or f"bodyplans/{S['topology']}.json")).read_text())
R = S["rig"]
OUT = Path(args[1]) if len(args) > 1 else Path(S["work"]) / "tripo-rig"
OUT.mkdir(parents=True, exist_ok=True)
NAME = S["name"]
SPU = R["studs_per_unit"]
SIDE_SIGN = {"L": 1 if T["sides"]["L"] == "+X" else -1}
SIDE_SIGN["R"] = -SIDE_SIGN["L"]


def expand_regions(specs):
    out = []
    for r in specs:
        assert str(r.get("reason", "")).strip(), ("region bone needs a reason (owner rule: only when needed)", r.get("bone"))
        sides = [("L", 1), ("R", -1)] if r.get("mirror") or "{S}" in r["bone"] else [(None, 1)]
        for side, m in sides:
            q = dict(r)
            q["bone"] = r["bone"].replace("{S}", side or "")
            q["parent"] = r["parent"].replace("{S}", side or "")
            boxes = [{k: list(v) for k, v in b.items()} for b in (r.get("boxes") or [r["box"]])]
            piv = list(r["pivot"])
            if side and m < 0:  # mirror x about the centre line
                for b in boxes:
                    if "x" in b: b["x"] = [-b["x"][1], -b["x"][0]]
                piv[0] = -piv[0]
            box = boxes[0]
            q["boxes"] = boxes
            q["box"], q["pivot"], q["side"] = box, piv, side
            q["take_from"] = [t.replace("{S}", side or "") for t in r.get("take_from", [q["parent"]])]
            out.append(q)
    return out


REGIONS = expand_regions(T.get("regions", []) + S.get("rig", {}).get("regions", []))
BONES = dict(T["bones"])
for _r in REGIONS:
    # A region may supply an OPTIONAL template bone that no Tripo rule maps (e.g. hopper
    # forelimbs when Tripo builds no forelimb chain); a required template bone never.
    assert _r["bone"] not in BONES or BONES[_r["bone"]].get("optional") or BONES[_r["bone"]].get("region"), ("region bone collides with a required template bone", _r["bone"])
    BONES[_r["bone"]] = {"parent": _r["parent"], "region": True, **({"side": _r["side"]} if _r["side"] else {})}

AXES = {  # Blender (Z up) -> game frame (+Y up, -Z front); all proper rotations
    "-Y": np.array([[-1, 0, 0], [0, 0, 1], [0, 1, 0]], float),
    "+Y": np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float),
    "+X": np.array([[0, -1, 0], [0, 0, 1], [-1, 0, 0]], float),
    "-X": np.array([[0, 1, 0], [0, 0, 1], [1, 0, 0]], float),
}
G = AXES[R.get("blender_front", "-Y")]


def fingerprint(o):
    h = hashlib.sha256()
    for v in o.data.vertices: h.update(struct.pack("3f", *v.co))
    for f in o.data.polygons: h.update(struct.pack("I" * len(f.vertices), *f.vertices))
    if o.data.uv_layers.active:  # production sources always have UVs; dry runs may not
        for uv in o.data.uv_layers.active.data: h.update(struct.pack("2f", *uv.uv))
    return h.hexdigest()


def load(path):
    before = set(bpy.data.objects)
    if path.lower().endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


bpy.ops.wm.read_factory_settings(use_empty=True)
src_objs = load(R["source_fbx"])
src = next(o for o in src_objs if o.type == "MESH")
for o in src_objs:
    if o is not src and o.type != "MESH": pass
fp_before = fingerprint(src)
src_world = np.array([src.matrix_world @ v.co for v in src.data.vertices])
tri_objs = load(R["tripo_rigged"])
arm = next(o for o in tri_objs if o.type == "ARMATURE")
tmesh = [o for o in tri_objs if o.type == "MESH" and o.vertex_groups]
assert tmesh, "Tripo model has no skinned mesh"

# --- Tripo surface vs approved surface (diagnostic: Tripo may renormalise or remesh) ---
tri_world, tri_w = [], []
for m in tmesh:
    names = {g.index: g.name for g in m.vertex_groups}
    for v in m.data.vertices:
        tri_world.append(m.matrix_world @ v.co)
        tri_w.append({names[g.group]: g.weight for g in v.groups if g.weight > 1e-4})
tri_world = np.array(tri_world)
lo_s, hi_s = src_world.min(0), src_world.max(0)
lo_t, hi_t = tri_world.min(0), tri_world.max(0)
scale = float(np.median((hi_s - lo_s) / np.maximum(hi_t - lo_t, 1e-9)))
shift = (lo_s + hi_s) / 2 - (lo_t + hi_t) / 2 * scale
aligned = tri_world * scale + shift  # identity when Tripo kept the import transform
from mathutils.kdtree import KDTree
kd = KDTree(len(aligned))
for i, p in enumerate(aligned): kd.insert(p, i)
kd.balance()
near = np.array([kd.find(Vector(p))[1] for p in src_world])
drift = np.linalg.norm(aligned[near] - src_world, axis=1) * SPU  # studs
kd_s = KDTree(len(src_world))
for i, p in enumerate(src_world): kd_s.insert(p, i)
kd_s.balance()
back = np.array([kd_s.find(Vector(p))[2] for p in aligned]) * SPU

# --- game frame helpers -------------------------------------------------------------
def game(p):  # Blender world (source units) -> game studs, origin later
    return G @ np.asarray(p) * SPU


gv = np.array([game(p) for p in src_world])
glo, ghi = gv.min(0), gv.max(0)
gsize = ghi - glo


def frac(p):
    q = (np.asarray(p) - glo) / gsize
    return np.array([q[0] - .5, q[1], q[2] - .5])


# --- Tripo skeleton in game fractions ---------------------------------------------
def to_game_bone(p):
    return game(np.asarray(arm.matrix_world @ p) * scale + shift)


bones = {b.name: b for b in arm.data.bones}
head = {n: frac(to_game_bone(b.head_local)) for n, b in bones.items()}
tail = {n: frac(to_game_bone(b.tail_local)) for n, b in bones.items()}


def subtree(n):
    out = [n]
    for c in bones[n].children: out += subtree(c.name)
    return out


stats = {}
# weight rules: Tripo bone weighted centroids in game fractions
TM = T["tripo_map"]
WRULES = TM.get("weight_rules", []) + R.get("extra_weight_rules", [])
RC = np.array(TM.get("radial_centre", [0, 0, 0]), float)
_tf = ((aligned @ G.T) * SPU - glo) / gsize - np.array([.5, 0, .5])
_cw = {}
for _j, _ws in enumerate(tri_w):
    for _b, _w in _ws.items():
        _a = _cw.setdefault(_b, [0.0, np.zeros(3)]); _a[0] += _w; _a[1] += _w * _tf[_j]
CEN = {b: (a[1] / a[0]) for b, a in _cw.items() if a[0] > 0}
for n in bones:
    pts = np.array([head[k] for k in subtree(n)] + [tail[k] for k in subtree(n)])
    stats[n] = {"x": head[n][0], "absx": abs(head[n][0]), "y": head[n][1], "z": head[n][2],
                "leaf_min_y": pts[:, 1].min(), "leaf_max_y": pts[:, 1].max(),
                "leaf_max_z": pts[:, 2].max(), "leaf_absx": np.abs(pts[:, 0]).max()}
    c = CEN.get(n)
    if c is not None:  # weighted centroid; caz = azimuth about radial_centre, 0 front, 90 side, 180 back
        stats[n].update({"cx": c[0], "cabsx": abs(c[0]), "cy": c[1], "cz": c[2],
                         "caz": float(np.degrees(np.arctan2(abs(c[0] - RC[0]), -(c[2] - RC[2]))))})


def matches(n, where):
    s = stats[n]
    return all(k in s and lo <= s[k] <= hi for k, (lo, hi) in where.items())


def longest_path(n):
    kids = [longest_path(c.name) for c in bones[n].children]
    return [n] + (max(kids, key=len) if kids else [])


roots = [n for n, b in bones.items() if b.parent is None]
mapping = {}  # tripo bone -> game bone
starts = {}   # game bone -> tripo bone whose head is its pivot
rules = T["tripo_map"]["rules"] + R.get("extra_rules", [])


def side_of(n):
    return "L" if np.sign(stats[n]["x"]) == SIDE_SIGN["L"] else "R"


def assign(n, current):
    g = current
    for rule in rules:
        if rule.get("within") and rule["within"] != current:
            continue
        if not matches(n, rule["where"]):
            continue
        name = rule["bone"].replace("{S}", side_of(n))
        if "segments" in rule:
            path = longest_path(n)
            split = None
            if rule.get("split_at_branch"):  # second segment starts where the chain fans out (bat wrist)
                split = next((i for i, k in enumerate(path) if i > 0 and len(bones[k].children) >= 2), None)
            for i, k in enumerate(path):
                if split is not None:
                    seg = rule["segments"][0 if i < split else 1][0]
                else:
                    t = i / max(1, len(path))
                    seg = next(s for s, upto in rule["segments"] if t < upto or upto >= 1.0)
                seg = seg.replace("{S}", side_of(n))
                mapping[k] = seg
                starts.setdefault(seg, k)
            onpath = set(path)
            for i, k in enumerate(path):
                for c in bones[k].children:
                    if c.name not in onpath:
                        sib = rule.get("branch_inherit") == "sibling" and i + 1 < len(path)
                        assign_inherit(c.name, mapping[path[i + 1]] if sib else mapping[k])
            return
        g = name
        starts.setdefault(g, n)
        break
    mapping[n] = g
    for c in bones[n].children:
        assign(c.name, g)


def assign_inherit(n, g):
    mapping[n] = g
    for c in bones[n].children: assign_inherit(c.name, g)


body = "Body"


def hub(n):  # Body pivots at the first branching bone below the root (Tripo's pelvis/chest hub)
    while len(bones[n].children) == 1: n = bones[n].children[0].name
    return n


for r in roots:
    starts.setdefault(body, R.get("body_bone") or hub(r))
    assign(r, body)
if R.get("body_bone"):
    starts["Body"] = R["body_bone"]

GEO, PIVOT_RULE, weight_mapped = {}, {}, {}
for n in bones:
    for rule in WRULES:
        if not matches(n, rule["where"]):
            continue
        sd = "L" if np.sign(stats[n]["cx"]) == SIDE_SIGN["L"] else "R"
        name = rule["bone"].replace("{S}", sd)
        mapping[n] = weight_mapped[n] = name
        starts.setdefault(name, n)
        if "segments_geometric" in rule:
            GEO[name] = [(a.replace("{S}", sd), upto) for a, upto in rule["segments_geometric"]]
        if "pivot" in rule:
            PIVOT_RULE[name] = dict(rule["pivot"])
        break
geo_names = {a for segs in GEO.values() for a, _ in segs}

required = [b for b, d in T["bones"].items() if not d.get("optional") and not d.get("synthetic")]
missing = [b for b in required if b not in set(mapping.values()) | geo_names]
assert not missing, ("required game bones not found by template rules", missing)

# --- merged weights on the source mesh (nearest Tripo vertex) -----------------------
_clash = [_r["bone"] for _r in REGIONS if _r["bone"] in set(mapping.values())]
assert not _clash, ("region bone is also mapped by a Tripo rule; drop one", _clash)
for _r in REGIONS:
    assert _r["parent"] in set(mapping.values()) or BONES[_r["parent"]].get("region"), ("region parent not mapped", _r["bone"], _r["parent"])
gnames = [b for b in BONES if b in set(mapping.values()) | geo_names or BONES[b].get("synthetic") or BONES[b].get("region")]
gidx = {b: i for i, b in enumerate(gnames)}
W = np.zeros((len(src_world), len(gnames)))
for i, j in enumerate(near):
    for tb, w in tri_w[j].items():
        if tb in mapping: W[i, gidx[mapping[tb]]] += w
unweighted = int((W.sum(1) < 1e-6).sum())
W[W.sum(1) < 1e-6, gidx["Body"]] = 1
# geometric segments: split each weight-mapped limb by horizontal distance from its root
POS_OVERRIDE, geo_report = {}, []
_top = np.argmax(W, axis=1)
_rcg = glo + (RC + np.array([.5, 0, .5])) * gsize
for first, segs in GEO.items():
    own = _top == gidx[first]
    pts = gv[own]
    rc = np.hypot(pts[:, 0] - _rcg[0], pts[:, 2] - _rcg[2])
    band = (rc >= np.percentile(rc, 10)) & (rc <= np.percentile(rc, 25))  # skip stray centre-line vertices
    root = np.median(pts[band], axis=0)
    d_all = np.hypot(gv[:, 0] - root[0], gv[:, 2] - root[2])
    dmax = float(np.percentile(d_all[own], 99))
    t_all = d_all / dmax
    POS_OVERRIDE[first] = root
    bins = np.linspace(0, 1, 21)
    t_own = t_all[own]
    prof = np.array([float(pts[(t_own >= b0) & (t_own < b1), 1].mean()) if ((t_own >= b0) & (t_own < b1)).any() else np.nan
                     for b0, b1 in zip(bins[:-1], bins[1:])])
    rep_segs = []
    for (a, f), (b, _) in zip(segs[:-1], segs[1:]):
        if f == "break":  # the knee: where the level upper limb turns down (steepest drop of the height profile)
            sm = np.convolve(np.nan_to_num(prof, nan=np.nanmean(prof)), np.ones(3) / 3, mode="same")
            drop, edge = sm[1:] - sm[:-1], bins[1:-1]
            ok = (edge > 0.35) & (edge < 0.85)
            f = float(edge[ok][np.argmin(drop[ok])]) - 0.025
        k = np.clip((t_all - (f - 0.04)) / 0.08, 0, 1)
        k = k * k * (3 - 2 * k)
        moved = k * W[:, gidx[a]]
        W[:, gidx[b]] += moved
        W[:, gidx[a]] -= moved
        ring = own & (np.abs(t_all - f) < 0.03)
        POS_OVERRIDE[b] = gv[ring].mean(0) if ring.any() else root
        rep_segs.append({"from": a, "to": b, "at": round(f, 3), "ring_vertices": int(ring.sum()), "weight_moved": round(float(moved.sum()), 2)})
    geo_report.append({"limb": first, "vertices": int(own.sum()), "reach_studs": round(dmax, 3),
                       "height_profile": [None if np.isnan(v) else round(float(v), 2) for v in prof], "splits": rep_segs})
for g, spec in PIVOT_RULE.items():
    top_now = np.argmax(W, axis=1)
    own = gv[top_now == gidx[g]]
    if "direction" in spec:  # extreme along a game-frame direction, e.g. [0,-1,-1] = front-bottom
        dv = np.asarray(spec["direction"], float); dv /= np.linalg.norm(dv)
        k = own @ dv
        pv = np.median(own[k >= np.percentile(k, 100 - spec.get("pct", 4))], axis=0)
        if spec.get("centre_x", True): pv[0] = (glo[0] + ghi[0]) / 2
    elif "boundary" in spec:  # the ring where this bone's vertices meet another bone's (waist, neck)
        oth = gv[top_now == gidx[spec["boundary"]]]
        kd_o = KDTree(len(oth))
        for i, p in enumerate(oth): kd_o.insert(Vector(p), i)
        kd_o.balance()
        ring = np.array([kd_o.find(Vector(p))[2] <= spec.get("radius_studs", 0.12) for p in own])
        pv = np.median(own[ring], axis=0) if ring.any() else own.mean(0)
        spec["ring_vertices"] = int(ring.sum())
    elif "nearest" in spec:  # the bone's vertices closest to another bone's pivot
        ref = to_game_bone(bones[starts[spec["nearest"]]].head_local)
        dd = np.linalg.norm(own - ref, axis=1)
        pv = np.median(own[dd <= np.percentile(dd, spec.get("pct", 4))], axis=0)
    else:
        ax = "xyz".index(spec["extreme"][1]); sgn = 1 if spec["extreme"][0] == "+" else -1
        k = own[:, ax] * sgn
        pv = own[k >= np.percentile(k, 100 - spec.get("pct", 5))].mean(0)
    POS_OVERRIDE[g] = pv
# region bones: move the take_from weight inside each box to the region bone
gf = np.array([frac(p) for p in gv]) if REGIONS else None
SHELL, NSHELL = None, 0
if any(r.get("shells_only") for r in REGIONS):  # connected components of the source mesh
    _parent = np.arange(len(gv))
    def _find(i):
        while _parent[i] != i:
            _parent[i] = _parent[_parent[i]]; i = _parent[i]
        return i
    for _e in src.data.edges:
        _a, _b = _find(_e.vertices[0]), _find(_e.vertices[1])
        if _a != _b: _parent[_a] = _b
    _roots = np.array([_find(i) for i in range(len(gv))])
    _u, SHELL = np.unique(_roots, return_inverse=True)
    NSHELL = len(_u)
region_report = []
for r in REGIONS:
    fe = float(r.get("feather", 0.02))
    k = np.zeros(len(gv))
    for bx in r.get("boxes", [r["box"]]):  # union of boxes
        kb = np.ones(len(gv))
        for ax, key in enumerate("xyz"):
            lo, hi = bx.get(key, [-9, 9])
            d = np.minimum(gf[:, ax] - lo, hi - gf[:, ax])
            t = np.clip(d / fe, 0, 1) if fe > 0 else (d >= 0).astype(float)
            kb *= t * t * (3 - 2 * t)
        k = np.maximum(k, kb)
    if r.get("shells_only"):
        # Keep only whole mesh shells (connected components) that lie mostly inside the box,
        # e.g. a cheek sac or shell modelled as its own part; the body surface around it stays.
        inside = (k > 0.5).astype(float)
        share = np.bincount(SHELL, weights=inside, minlength=NSHELL) / np.bincount(SHELL, minlength=NSHELL)
        k = (share[SHELL] >= float(r.get("shell_min_inside", 0.9))).astype(float)
    src_cols = [gidx[b] for b in r["take_from"] if b in gidx]
    assert src_cols, ("region take_from bones not mapped", r["bone"], r["take_from"])
    moved = k * W[:, src_cols].sum(1)
    W[:, src_cols] *= (1 - k)[:, None]
    W[:, gidx[r["bone"]]] += moved
    region_report.append({"bone": r["bone"], "parent": r["parent"], "reason": r["reason"], "box": r["box"], "pivot": r["pivot"],
                          "vertices_full": int((k > 0.999).sum()), "vertices_partial": int(((k > 1e-3) & (k <= 0.999)).sum()),
                          "weight_moved": round(float(moved.sum()), 2)})
    assert (k > 0.999).sum() > 0, ("region box holds no vertices", r["bone"], r["box"])
# keep the four strongest, renormalise
order = np.argsort(-W, axis=1)
W4 = np.take_along_axis(W, order[:, :4], 1)
W4 /= W4.sum(1, keepdims=True)

# --- pivots and joint layout --------------------------------------------------------
centre = (glo + ghi) / 2


def start_pos(g):
    return to_game_bone(bones[starts[g]].head_local)


pos = {g: start_pos(g) for g in gnames if g in starts}
pos.update({g: np.asarray(p, float) for g, p in POS_OVERRIDE.items() if g in gnames})
for r in REGIONS:
    pos[r["bone"]] = glo + (np.array(r["pivot"], float) + np.array([.5, 0, .5])) * gsize
if R.get("mirror_pivots"):  # symmetric species: average each L/R pivot pair across the centre line
    for g in list(pos):
        h = g[:-1] + "R"
        if g.endswith("L") and h in pos and BONES.get(g, {}).get("side") == "L":
            a, b = pos[g] - centre, pos[h] - centre
            m = np.array([(abs(a[0]) + abs(b[0])) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2])
            pos[g] = centre + m * np.array([SIDE_SIGN["L"], 1, 1])
            pos[h] = centre + m * np.array([SIDE_SIGN["R"], 1, 1])
body_pivot_note = "tripo hub bone"
if (pos["Body"][1] - glo[1]) / gsize[1] < 0.2:  # hub on the floor (Tripo quadruped Root): use the body's centre
    own = gv[order[:, 0] == gidx["Body"]]
    pos["Body"] = np.array([centre[0], float(np.median(own[:, 1])), float(np.median(own[:, 2]))])
    body_pivot_note = "median of Body-weighted vertices (Tripo hub below 20% height)"
if "Root" in gnames:
    pos["Root"] = np.array([pos["Body"][0] * 0, glo[1], pos["Body"][2]])
pivot = np.array([0.0, glo[1], pos["Body"][2]])  # floor under the body, x on the centre line
pivot[0] = centre[0]

side_checks = []
for g in gnames:
    d = BONES[g]
    if "side" not in d: continue
    idx = W4[:, 0] > 0.5
    own = gv[(order[:, 0] == gidx[g]) & idx]
    cx = float(own[:, 0].mean() - centre[0]) if len(own) else 0.0
    jx = float(pos[g][0] - centre[0])
    want = SIDE_SIGN[d["side"]]
    ok = np.sign(cx) == want and np.sign(jx) == want
    side_checks.append({"bone": g, "want_x_sign": want, "joint_x": round(jx, 3), "weighted_centroid_x": round(cx, 3), "ok": bool(ok)})
assert all(c["ok"] for c in side_checks), ("SIDE MISMATCH", side_checks)

# Mirror pairs: joint |x| and height within 15% of the body width
pairs = []
for g in gnames:
    if g.endswith("L") and g[:-1] + "R" in pos:
        a, b = pos[g] - centre, pos[g[:-1] + "R"] - centre
        pairs.append({"pair": g[:-1], "dx": round(float(abs(a[0]) - abs(b[0])), 3), "dy": round(float(a[1] - b[1]), 3), "dz": round(float(a[2] - b[2]), 3)})

# --- sockets ------------------------------------------------------------------------
def socket_pos(spec):
    at = spec["at"]
    if at == "frac":
        f = np.array(spec["frac"])
        return glo + (f + np.array([.5, 0, .5])) * gsize
    if at == "above_top":
        return np.array([centre[0], ghi[1] + spec.get("clearance_studs", 0.6), pivot[2]])
    if at == "floor_centre":
        return np.array([pivot[0], glo[1], pivot[2]])
    own = gv[order[:, 0] == gidx[spec["bone"]]]
    if at == "centroid":
        return own.mean(0)
    if at == "extreme":
        ax = "xyz".index(spec["axis"][1]); sgn = 1 if spec["axis"][0] == "+" else -1
        k = own[:, ax] * sgn
        top = own[k >= np.percentile(k, 98)]
        return top.mean(0)
    if at == "bone_tail":
        return to_game_bone(bones[spec["tripo_bone"]].tail_local)
    raise ValueError(at)


sockets = {}
for name, spec in {**T["sockets"], **R.get("sockets", {})}.items():
    assert name not in gnames, ("socket name collides with a bone", name)
    if spec.get("parent") not in gnames:
        if spec.get("optional"): continue
        raise AssertionError(("socket parent missing", name, spec))
    sockets[name] = {"parent": spec["parent"], "pos": socket_pos(spec)}

# --- rest error: evaluated skinned rest vs approved source ---------------------------
# Build the game armature on the source mesh in Blender (game -> Blender inverse map).
Gi = np.linalg.inv(G)
def blender(p): return Vector(Gi @ (np.asarray(p) / SPU))
for o in list(bpy.data.objects):
    if o is not src: bpy.data.objects.remove(o)
ad = bpy.data.armatures.new(NAME + "Game")
rig = bpy.data.objects.new(NAME + "Rig", ad)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for g in gnames:
    eb = ad.edit_bones.new(g)
    eb.head = blender(pos[g])
    eb.tail = blender(pos[g] + np.array([0, 0.25, 0]))
for g in gnames:
    p = BONES[g]["parent"]
    if p: ad.edit_bones[g].parent = ad.edit_bones[p]
for name, s in sockets.items():
    eb = ad.edit_bones.new(name); eb.head = blender(s["pos"]); eb.tail = blender(s["pos"] + np.array([0, 0.15, 0]))
    eb.parent = ad.edit_bones[s["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")
mw = src.matrix_world.copy()
src.parent = rig; src.matrix_world = mw
for g in gnames: src.vertex_groups.new(name=g)
for i in range(len(src_world)):
    for k in range(4):
        w = float(W4[i, k])
        if w > 0: src.vertex_groups[gnames[order[i, k]]].add([i], w, "REPLACE")
mod = src.modifiers.new("skin", "ARMATURE"); mod.object = rig
assert fingerprint(src) == fp_before, "approved surface changed"
bpy.context.view_layer.update()
ev = src.evaluated_get(bpy.context.evaluated_depsgraph_get())
rest_err = max((ev.matrix_world @ ev.data.vertices[i].co - Vector(src_world[i])).length for i in range(len(src_world))) * SPU
bpy.ops.object.select_all(action="DESELECT"); src.select_set(True); rig.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT / f"{NAME}-game-rig.glb"), export_format="GLB", use_selection=True,
                          export_animations=False, export_morph=False, export_yup=True, export_skins=True)

# --- Roblox .mesh v4 (part frame = game frame, origin at the bounds centre) ----------
me = src.data
me.calc_loop_triangles()
R3 = G
def pt(v): return (game(np.asarray(mw @ v)) - centre)
def dirn(v):
    d = R3 @ np.asarray(mw.to_3x3() @ v); return d / max(1e-9, np.linalg.norm(d))
verts, skins, faces, cache = [], [], [], {}
if not me.uv_layers.active:
    assert S.get("dry_run"), "source mesh has no UVs"
    me.uv_layers.new()
uvl = me.uv_layers.active.data
me.calc_tangents()
for t in me.loop_triangles:
    ids = []
    for li in t.loops:
        loop = me.loops[li]; vi = loop.vertex_index
        p = pt(me.vertices[vi].co); n = dirn(me.corner_normals[li].vector); tg = dirn(loop.tangent)
        u, v = uvl[li].uv
        vert = struct.pack("<8f4b4B", *p, *n, u, 1 - v, *[round(c * 127) for c in tg], -round(loop.bitangent_sign * 127), 255, 255, 255, 255)
        bi = [int(order[vi, k]) for k in range(4)]; wb = [round(255 * float(W4[vi, k])) for k in range(4)]
        wb[0] += 255 - sum(wb)
        skin = bytes(bi + wb)
        key = (vert, skin)
        if key not in cache:
            cache[key] = len(verts); verts.append(vert); skins.append(skin)
        ids.append(cache[key])
    faces.append(struct.pack("<3I", *ids))
allb = gnames + list(sockets)
parent_of = {**{g: BONES[g]["parent"] for g in gnames}, **{s: sockets[s]["parent"] for s in sockets}}
bpos = {**pos, **{s: sockets[s]["pos"] for s in sockets}}
nm, bb = b"", []
for b in allb:
    pi = allb.index(parent_of[b]) if parent_of[b] else 65535
    bb.append(struct.pack("<IHH13f", len(nm), pi, pi, 12, 1, 0, 0, 0, 1, 0, 0, 0, 1, *(bpos[b] - centre)))
    nm += b.encode() + b"\0"
N, F, B = len(verts), len(faces), len(allb)
assert B <= 26, ("Roblox skinned mesh allows 26 bones including sockets", B, allb)
header = struct.pack("<HHIIHHIHBB", 24, 0, N, F, 2, B, len(nm), 1, 1, 0)
subset = struct.pack("<5I26H", 0, F, 0, N, B, *range(B), *[65535] * (26 - B))
(OUT / f"{NAME}.mesh").write_bytes(b"version 4.00\n" + header + b"".join(verts + skins + faces) + struct.pack("<II", 0, F) + b"".join(bb) + nm + subset)

# --- review rbxmx -------------------------------------------------------------------
def cf(name, p):
    x, y, z = (float(c) for c in p)
    return (f'<CoordinateFrame name="{name}"><X>{x}</X><Y>{y}</Y><Z>{z}</Z><R00>1</R00><R01>0</R01><R02>0</R02>'
            f'<R10>0</R10><R11>1</R11><R12>0</R12><R20>0</R20><R21>0</R21><R22>1</R22></CoordinateFrame>')
def ref(): return "RBX" + uuid.uuid4().hex.upper()
def vec(name, v): return f'<Vector3 name="{name}"><X>{v[0]}</X><Y>{v[1]}</Y><Z>{v[2]}</Z></Vector3>'
part_cf = centre - pivot  # model space, pivot at origin
kids = {}
for b in allb: kids.setdefault(parent_of[b], []).append(b)
def bone_xml(b, parent_world):
    w = bpos[b] - pivot
    rel = w - parent_world
    inner = "".join(bone_xml(c, w) for c in kids.get(b, []))
    return f'<Item class="Bone" referent="{ref()}"><Properties><string name="Name">{b}</string>{cf("CFrame", rel)}</Properties>{inner}</Item>'
local = R["local_content"]  # e.g. SuperheroPetBatchPilot
maps = R.get("maps", {})
# Studio does not render rbxasset:// SurfaceAppearance maps (checked 28 Nov 2026), so the local
# review rig carries the stud-finished colour map as TextureID. Production uses uploaded ids and a
# SurfaceAppearance with all three maps.
tex = f'<Content name="TextureID"><url>rbxasset://textures/{local}/{NAME}-Color.png</url></Content>' if maps.get("Color") else ""
sa = "".join(f'<Content name="{k}Map"><url>rbxasset://textures/{local}/{NAME}-{k}.png</url></Content>' for k in ("Color", "Normal", "Roughness") if maps.get(k))
anchors = ""
groups = {}
anchor_specs = list(R.get("anchors", []))
# PetPassives sizes its effects from BlockArt.Body "Torso Core" (else the largest Body part), so
# every converted rig gets a Torso Core sized to the Body-weighted vertices unless settings name one.
if not any(x.get("name") == "Torso Core" for x in anchor_specs):
    _own = gv[order[:, 0] == gidx["Body"]]
    if len(_own) < 20:  # synthetic or weightless Body (S45): size from the whole mesh instead
        _own = gv
    _lo, _hi = np.percentile(_own, 2, axis=0), np.percentile(_own, 98, axis=0)
    anchor_specs.append({"bone": "Body", "name": "Torso Core", "pos": ((_lo + _hi) / 2).tolist(), "size": (_hi - _lo).tolist(),
                         "note": "auto: Body-weighted vertex bounds (2-98th pct), for PetPassives sizing"})
for a in anchor_specs:
    groups.setdefault(a["bone"], []).append(a)
for g, items in groups.items():
    parts = ""
    for a in items:
        p = (np.asarray(a["pos"], float) if "pos" in a else sockets[a["socket"]]["pos"] if "socket" in a else socket_pos(a)) - pivot
        sz = a.get("size", [0.4, 0.4, 0.4])  # studs; anchors may set "size" (PetPassives reads part sizes)
        parts += (f'<Item class="Part" referent="{ref()}"><Properties><string name="Name">{a["name"]}</string><bool name="Anchored">true</bool>'
                  f'<bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CanQuery">false</bool><bool name="CastShadow">false</bool>'
                  f'<float name="Transparency">1</float>{cf("CFrame", p)}{vec("size", [float(c) for c in sz])}</Properties></Item>')
    anchors += f'<Item class="Folder" referent="{ref()}"><Properties><string name="Name">{g}</string></Properties>{parts}</Item>'
mref = ref()
roots_xml = "".join(bone_xml(b, part_cf) for b in kids.get("", []))
rbxmx = (f'<roblox version="4"><Item class="Model" referent="{ref()}"><Properties><string name="Name">{R["rig_name"]}</string><Ref name="PrimaryPart">{mref}</Ref></Properties>'
         f'<Item class="MeshPart" referent="{mref}"><Properties><string name="Name">{NAME}Skin</string>'
         f'<Content name="MeshId"><url>rbxasset://models/{local}/{NAME}.mesh</url></Content>{vec("InitialSize", gsize)}{vec("size", gsize)}'
         f'{cf("CFrame", part_cf)}{cf("PivotOffset", -part_cf)}<bool name="HasSkinnedMesh">true</bool><bool name="Anchored">true</bool>'
         f'<bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CanQuery">false</bool><bool name="Massless">true</bool>{tex}</Properties>'
         f'{roots_xml}</Item>'
         f'<Item class="Folder" referent="{ref()}"><Properties><string name="Name">BlockArt</string></Properties>{anchors}</Item>'
         f'<Item class="AnimationController" referent="{ref()}"><Properties><string name="Name">AnimationController</string></Properties>'
         f'<Item class="Animator" referent="{ref()}"><Properties><string name="Name">Animator</string></Properties></Item></Item></Item></roblox>')
(OUT / f"{R['rig_name']}.rbxmx").write_text(rbxmx)

# --- compare joint layout with the game's current template ---------------------------
layout = {}
tpl = R.get("game_template_joints")
if tpl:
    tj = {j["name"]: np.array(j["pos"]) for j in json.loads(Path(tpl).read_text())["joints"]}
    for b in allb:
        if b in tj:
            layout[b] = {"new": [round(float(c), 3) for c in bpos[b] - pivot], "template": [round(float(c), 3) for c in tj[b]]}

report = {
    "species": S["id"], "source_fbx": R["source_fbx"], "tripo_rigged": R["tripo_rigged"],
    "source_fingerprint": fp_before, "surface_unchanged": fingerprint(src) == fp_before,
    "source_vertices": len(src_world), "tripo_vertices": len(tri_world),
    "tripo_alignment": {"scale": round(scale, 6), "shift": [round(float(c), 6) for c in shift]},
    "tripo_surface_drift_studs": {"source_to_tripo_max": round(float(drift.max()), 4), "p99": round(float(np.percentile(drift, 99)), 4),
                                  "tripo_to_source_max": round(float(back.max()), 4)},
    "rest_error_studs": rest_err, "body_pivot": body_pivot_note, "size_studs": [round(float(c), 3) for c in gsize],
    "mesh": {"vertices": N, "triangles": F, "bones": allb},
    "mapping": mapping, "starts": starts, "unweighted_vertices": unweighted, "regions": region_report, "weight_mapped": weight_mapped,
    "geometric_segments": geo_report, "pivot_rules": PIVOT_RULE,
    "side_checks": side_checks, "mirror_pairs": pairs, "joints": {b: [round(float(c), 3) for c in bpos[b] - pivot] for b in allb},
    "layout_vs_template": layout,
    "tripo_skeleton": {n: {"parent": bones[n].parent.name if bones[n].parent else "", "head": [round(float(c), 3) for c in head[n]]} for n in bones},
}
(OUT / "convert-report.json").write_text(json.dumps(report, indent=1))
print("CONVERTED", NAME, "rest_error_studs", rest_err, "drift max", round(float(drift.max()), 4),
      "sides ok", all(c["ok"] for c in side_checks), "bones", allb, "unweighted", unweighted)
