"""Procedural shapes for the shared VFX mesh kit (pet ability overhaul, package 3).

Pure Python, no bpy. Every builder works in Roblox space: X right, Y up, forward is -Z.
A builder returns (Mesh, info). info carries the pivot and named anchors in the same
builder coordinates; build_kit.py normalises everything so the largest bounding-box
dimension is 1 and writes the manifest numbers relative to the bounding-box centre,
which is where Roblox places a MeshPart's CFrame.

Conventions shared by every shape (repeat them in MeshKit.luau):
- Radially symmetric shapes (funnels, domes, rings, discs, cones, pillars) turn about +Y.
- Planar shapes (cuts, claws, starburst, crack plane, pane) lie in the XY plane, facing -Z.
- Crescents and blades lie in the XZ plane and bulge toward -Z.
- Lane shapes (streaks, cut line) run along X or Z as noted per shape.
"""
import math
from math import sin, cos, pi, sqrt

TAU = 2 * pi


# ---------------------------------------------------------------- vector helpers
def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def length(a): return sqrt(dot(a, a))
def norm(a):
    l = length(a)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-12 else (0.0, 1.0, 0.0)
def lerp(a, b, t): return a + (b - a) * t
def lerp3(a, b, t): return (lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t))
def taper(t, p=1.0):
    s = sin(pi * min(max(t, 0.0), 1.0))
    return s ** p if s > 0 else 0.0
def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def rot_y(p, a):
    c, s = cos(a), sin(a)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)
def rot_x(p, a):
    c, s = cos(a), sin(a)
    return (p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)
def rot_z(p, a):
    c, s = cos(a), sin(a)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2])


class Rand:
    """Deterministic LCG so every build is byte-for-byte repeatable."""
    def __init__(self, seed): self.s = seed & 0xFFFFFFFF
    def next(self):
        self.s = (1664525 * self.s + 1013904223) & 0xFFFFFFFF
        return self.s / 4294967296.0
    def range(self, a, b): return a + (b - a) * self.next()


# ---------------------------------------------------------------- mesh accumulator
class Mesh:
    def __init__(self):
        self.v = []        # vertices (x, y, z)
        self.f = []        # faces, tuples of vertex indices
        self.uv = []       # per face, list of (u, v) per corner
        self.flat = []     # per face, True = flat shaded

    def vert(self, p):
        self.v.append((float(p[0]), float(p[1]), float(p[2])))
        return len(self.v) - 1

    def face(self, idx, uv=None, flat=False):
        idx = tuple(idx)
        if len(set(idx)) < 3:
            return
        self.f.append(idx)
        self.uv.append(list(uv) if uv else [(0.0, 0.0)] * len(idx))
        self.flat.append(flat)

    def triangles(self):
        return sum(len(f) - 2 for f in self.f)

    def transform(self, fn):
        self.v = [fn(p) for p in self.v]
        return self


def merge(*meshes):
    out = Mesh()
    for m in meshes:
        base = len(out.v)
        out.v.extend(m.v)
        out.f.extend(tuple(i + base for i in f) for f in m.f)
        out.uv.extend(m.uv)
        out.flat.extend(m.flat)
    return out


# ---------------------------------------------------------------- grid / lathe / sweep
def grid(m, rings, wrap_j=True, wrap_i=False, vparam=None, flat=False):
    """Connect consecutive rings. A ring with one point is a pole.
    UVs: u runs around the ring (0..1), v along the ring sequence (0..1 by arc length)."""
    idx = [[m.vert(p) for p in ring] for ring in rings]
    count = len(rings)
    if vparam is None:
        cents = [tuple(sum(c[k] for c in ring) / len(ring) for k in range(3)) for ring in rings]
        acc = [0.0]
        for i in range(1, count):
            acc.append(acc[-1] + length(sub(cents[i], cents[i - 1])) + 1e-9)
        total = acc[-1] if acc[-1] > 0 else 1.0
        vparam = [a / total for a in acc]
    pairs = [(i, i + 1) for i in range(count - 1)]
    if wrap_i:
        pairs.append((count - 1, 0))
    for a, b in pairs:
        ra, rb = idx[a], idx[b]
        va, vb = vparam[a], (vparam[b] if b != 0 or not wrap_i else 1.0)
        if len(ra) == 1 and len(rb) == 1:
            continue
        if len(ra) == 1 or len(rb) == 1:
            pole, ring, pole_first = (ra[0], rb, True) if len(ra) == 1 else (rb[0], ra, False)
            n = len(ring)
            span = n if wrap_j else n - 1
            for j in range(span):
                j2 = (j + 1) % n
                u1, u2 = j / (n if wrap_j else n - 1), (j + 1) / (n if wrap_j else n - 1)
                if pole_first:
                    m.face((pole, ring[j2], ring[j]), [((u1 + u2) / 2, va), (u2, vb), (u1, vb)], flat)
                else:
                    m.face((ring[j], ring[j2], pole), [(u1, va), (u2, va), ((u1 + u2) / 2, vb)], flat)
            continue
        n = len(ra)
        assert len(rb) == n, "rings must match"
        span = n if wrap_j else n - 1
        for j in range(span):
            j2 = (j + 1) % n
            u1, u2 = j / (n if wrap_j else n - 1), (j + 1) / (n if wrap_j else n - 1)
            m.face((ra[j], ra[j2], rb[j2], rb[j]), [(u1, va), (u2, va), (u2, vb), (u1, vb)], flat)
    return idx


def cap(m, ring_idx, flat=True):
    """Fan-cap an open ring of vertex indices around its centroid."""
    pts = [m.v[i] for i in ring_idx]
    c = tuple(sum(p[k] for p in pts) / len(pts) for k in range(3))
    ci = m.vert(c)
    n = len(ring_idx)
    for j in range(n):
        m.face((ci, ring_idx[j], ring_idx[(j + 1) % n]), None, flat)


def lathe(m, profile, segs, wrap_profile=False, mod=None, flat=False, vparam=None):
    """Surface of revolution about +Y. profile = [(r, y)]; r == 0 makes a pole.
    mod(i, theta, r, y) -> (r_mult, y_add) shapes flutes, lips and crenellations."""
    rings = []
    for i, (r, y) in enumerate(profile):
        if r <= 1e-9:
            rings.append([(0.0, y, 0.0)])
            continue
        ring = []
        for j in range(segs):
            th = TAU * j / segs
            rm, ya = mod(i, th, r, y) if mod else (1.0, 0.0)
            ring.append((r * rm * cos(th), y + ya, r * rm * sin(th)))
        rings.append(ring)
    return grid(m, rings, wrap_j=True, wrap_i=wrap_profile, vparam=vparam, flat=flat)


def frames(path, up=(0.0, 1.0, 0.0)):
    """Rotation-minimising frames along a polyline. Returns (tangent, normal, binormal)."""
    n = len(path)
    tans = []
    for i in range(n):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, n - 1)]
        tans.append(norm(sub(b, a)))
    t0 = tans[0]
    ref = up if abs(dot(up, t0)) < 0.95 else (1.0, 0.0, 0.0)
    nrm = norm(cross(cross(t0, ref), t0))
    out = []
    for i in range(n):
        t = tans[i]
        nrm = norm(sub(nrm, mul(t, dot(nrm, t))))
        out.append((t, nrm, cross(t, nrm)))
    return out


def sweep(m, path, section, frame_list=None, flat=False, cap_ends=True, up=(0.0, 1.0, 0.0)):
    """Sweep a closed 2D section along a path.
    section(i, t) -> list of (a, b) in the (normal, binormal) plane, or [] for a pole."""
    fr = frame_list or frames(path, up)
    rings = []
    n = len(path)
    for i, p in enumerate(path):
        t = i / (n - 1) if n > 1 else 0.0
        sec = section(i, t)
        if not sec:
            rings.append([p])
            continue
        _, nn, bb = fr[i]
        rings.append([add(p, add(mul(nn, a), mul(bb, b))) for a, b in sec])
    idx = grid(m, rings, wrap_j=True, flat=flat)
    if cap_ends:
        if len(idx[0]) > 1:
            cap(m, list(reversed(idx[0])), flat=True)
        if len(idx[-1]) > 1:
            cap(m, idx[-1], flat=True)
    return idx


def lens(k, wa, wb, hb, sharp=1.0):
    """k-point lens: +a half-width wa (sharp leading edge), -a half-width wb, half-height hb."""
    pts = []
    for q in range(k):
        al = TAU * q / k
        c, s = cos(al), sin(al)
        a = (wa if c > 0 else wb) * c
        b = hb * (abs(s) ** sharp) * (1 if s >= 0 else -1)
        pts.append((a, b))
    return pts


def circle2(k, r, rb=None):
    rb = r if rb is None else rb
    return [(r * cos(TAU * q / k), rb * sin(TAU * q / k)) for q in range(k)]


def thick_sheet(m, P, T, ns, nv, flat=False):
    """Closed solid around a mid-surface P(s, v) with thickness T(s, v), s, v in [0, 1]."""
    mids, nrms = [], []
    e = 1e-3
    for i in range(ns):
        s = i / (ns - 1)
        row_p, row_n = [], []
        for j in range(nv):
            v = j / (nv - 1)
            p = P(s, v)
            ds = sub(P(min(s + e, 1), v), P(max(s - e, 0), v))
            dv = sub(P(s, min(v + e, 1)), P(s, max(v - e, 0)))
            row_p.append(p)
            row_n.append(norm(cross(ds, dv)))
        mids.append(row_p)
        nrms.append(row_n)
    front = [[None] * nv for _ in range(ns)]
    back = [[None] * nv for _ in range(ns)]
    for i in range(ns):
        for j in range(nv):
            t = T(i / (ns - 1), j / (nv - 1)) * 0.5
            if t < 1e-6:
                front[i][j] = back[i][j] = m.vert(mids[i][j])
            else:
                front[i][j] = m.vert(add(mids[i][j], mul(nrms[i][j], t)))
                back[i][j] = m.vert(sub(mids[i][j], mul(nrms[i][j], t)))
    for i in range(ns - 1):
        for j in range(nv - 1):
            uv = [(i / (ns - 1), j / (nv - 1)), ((i + 1) / (ns - 1), j / (nv - 1)),
                  ((i + 1) / (ns - 1), (j + 1) / (nv - 1)), (i / (ns - 1), (j + 1) / (nv - 1))]
            m.face((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]), uv, flat)
            m.face((back[i][j + 1], back[i + 1][j + 1], back[i + 1][j], back[i][j]), list(reversed(uv)), flat)
    border = [(i, 0) for i in range(ns)] + [(ns - 1, j) for j in range(1, nv)] + \
             [(i, nv - 1) for i in range(ns - 2, -1, -1)] + [(0, j) for j in range(nv - 2, 0, -1)]
    for k in range(len(border)):
        a, b = border[k], border[(k + 1) % len(border)]
        fa, fb = front[a[0]][a[1]], front[b[0]][b[1]]
        ba, bb = back[a[0]][a[1]], back[b[0]][b[1]]
        quad = [q for q in (fa, fb, bb, ba)]
        uniq = []
        for q in quad:
            if q not in uniq:
                uniq.append(q)
        if len(uniq) >= 3:
            m.face(uniq, None, True)


def cbox(m, center, half, c, rot=None, flat=True):
    """Chamfered box. rot(p) rotates a local offset before translation."""
    hx, hy, hz = half
    c = min(c, hx * 0.45, hy * 0.45, hz * 0.45)
    idx = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                local = {
                    'x': (sx * hx, sy * (hy - c), sz * (hz - c)),
                    'y': (sx * (hx - c), sy * hy, sz * (hz - c)),
                    'z': (sx * (hx - c), sy * (hy - c), sz * hz),
                }
                for k, p in local.items():
                    q = rot(p) if rot else p
                    idx[(sx, sy, sz, k)] = m.vert(add(center, q))
    S = (-1, 1)
    for s in S:   # main faces
        m.face([idx[(s, a, b, 'x')] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], None, flat)
        m.face([idx[(a, s, b, 'y')] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], None, flat)
        m.face([idx[(a, b, s, 'z')] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], None, flat)
    for sx in S:  # edge bevels
        for sy in S:
            m.face((idx[(sx, sy, -1, 'x')], idx[(sx, sy, 1, 'x')], idx[(sx, sy, 1, 'y')], idx[(sx, sy, -1, 'y')]), None, flat)
        for sz in S:
            m.face((idx[(sx, -1, sz, 'x')], idx[(sx, 1, sz, 'x')], idx[(sx, 1, sz, 'z')], idx[(sx, -1, sz, 'z')]), None, flat)
    for sy in S:
        for sz in S:
            m.face((idx[(-1, sy, sz, 'y')], idx[(1, sy, sz, 'y')], idx[(1, sy, sz, 'z')], idx[(-1, sy, sz, 'z')]), None, flat)
    for sx in S:  # corner triangles
        for sy in S:
            for sz in S:
                m.face((idx[(sx, sy, sz, 'x')], idx[(sx, sy, sz, 'y')], idx[(sx, sy, sz, 'z')]), None, flat)


def prism(m, base, top_center, poly_base, poly_top, flat=True):
    """Prism between two parallel-ish rings (lists of points), capped."""
    rings = [poly_base, poly_top]
    idx = grid(m, rings, wrap_j=True, flat=flat)
    cap(m, list(reversed(idx[0])), flat)
    cap(m, idx[1], flat)


def stud(m, center, normal, r, h, k=8, flat=False):
    """Cylindrical stud standing on a surface along its normal, with a small top chamfer."""
    n = norm(normal)
    ref = (1.0, 0.0, 0.0) if abs(n[0]) < 0.9 else (0.0, 0.0, 1.0)
    u = norm(cross(n, ref))
    w = cross(n, u)
    def ring(radius, height):
        return [add(center, add(mul(n, height), add(mul(u, radius * cos(TAU * q / k)), mul(w, radius * sin(TAU * q / k)))))
                for q in range(k)]
    rings = [ring(r, -h * 0.25), ring(r, h * 0.82), ring(r * 0.86, h), [add(center, mul(n, h))]]
    idx = grid(m, rings, wrap_j=True, flat=flat)
    cap(m, list(reversed(idx[0])), True)


def components(m):
    parent = list(range(len(m.v)))
    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for f in m.f:
        ra = find(f[0])
        for k in f[1:]:
            rb = find(k)
            if ra != rb:
                parent[rb] = ra
    groups = {}
    for fi, f in enumerate(m.f):
        groups.setdefault(find(f[0]), []).append(fi)
    return list(groups.values())


def signed_volume(m, faces):
    vol = 0.0
    for fi in faces:
        f = m.f[fi]
        p0 = m.v[f[0]]
        for q in range(1, len(f) - 1):
            vol += dot(p0, cross(m.v[f[q]], m.v[f[q + 1]])) / 6.0
    return vol


def make_consistent(m):
    """Flip faces so neighbours traverse each shared edge in opposite directions."""
    from collections import deque
    edges = {}
    for fi, f in enumerate(m.f):
        for q in range(len(f)):
            a, b = f[q], f[(q + 1) % len(f)]
            edges.setdefault((min(a, b), max(a, b)), []).append(fi)
    def directed(fi, a, b):
        f = m.f[fi]
        for q in range(len(f)):
            if f[q] == a and f[(q + 1) % len(f)] == b:
                return True
        return False
    seen = [False] * len(m.f)
    for start in range(len(m.f)):
        if seen[start]:
            continue
        seen[start] = True
        queue = deque([start])
        while queue:
            fi = queue.popleft()
            f = m.f[fi]
            for q in range(len(f)):
                a, b = f[q], f[(q + 1) % len(f)]
                for nb in edges[(min(a, b), max(a, b))]:
                    if nb == fi or seen[nb]:
                        continue
                    if directed(nb, a, b):
                        m.f[nb] = tuple(reversed(m.f[nb]))
                        m.uv[nb] = list(reversed(m.uv[nb]))
                    seen[nb] = True
                    queue.append(nb)


def orient(m):
    """Make every closed component wind consistently and outward (positive signed volume)."""
    make_consistent(m)
    flipped = 0
    for comp in components(m):
        if signed_volume(m, comp) < 0:
            for fi in comp:
                m.f[fi] = tuple(reversed(m.f[fi]))
                m.uv[fi] = list(reversed(m.uv[fi]))
            flipped += 1
    return flipped


def add_studs(m, pitch, r, h, min_up=0.5, margin=None, faces=None):
    """Place studs on every face whose normal points up (n.y >= min_up), on a grid of
    the given pitch in the face plane, keeping a margin from the face edges."""
    orient(m)
    margin = r * 1.25 if margin is None else margin
    source = list(range(len(m.f))) if faces is None else faces
    snapshot = [(m.f[i], [m.v[k] for k in m.f[i]]) for i in source]
    for f, pts in snapshot:
        if len(pts) < 3:
            continue
        nrm = (0.0, 0.0, 0.0)
        for q in range(1, len(pts) - 1):
            nrm = add(nrm, cross(sub(pts[q], pts[0]), sub(pts[q + 1], pts[0])))
        if length(nrm) < 1e-9:
            continue
        n = norm(nrm)
        if n[1] < min_up:
            continue
        # face plane basis aligned to world X where possible
        ux = sub((1.0, 0.0, 0.0), mul(n, n[0]))
        if length(ux) < 0.3:
            ux = sub((0.0, 0.0, 1.0), mul(n, n[2]))
        ux = norm(ux)
        uz = cross(n, ux)
        c = tuple(sum(p[k] for p in pts) / len(pts) for k in range(3))
        loc = [(dot(sub(p, c), ux), dot(sub(p, c), uz)) for p in pts]
        def inside(x, z):
            sign = 0
            k = len(loc)
            for q in range(k):
                ax, az = loc[q]
                bx, bz = loc[(q + 1) % k]
                ex, ez = bx - ax, bz - az
                cr = ex * (z - az) - ez * (x - ax)
                el = sqrt(ex * ex + ez * ez) + 1e-12
                if abs(cr) / el < margin:
                    return False
                s = 1 if cr > 0 else -1
                if sign == 0:
                    sign = s
                elif s != sign:
                    return False
            return True
        xs = [p[0] for p in loc]
        zs = [p[1] for p in loc]
        nx = int((max(xs) - min(xs)) / pitch) + 1
        nz = int((max(zs) - min(zs)) / pitch) + 1
        ox = (min(xs) + max(xs)) / 2 - (nx - 1) * pitch / 2
        oz = (min(zs) + max(zs)) / 2 - (nz - 1) * pitch / 2
        for a in range(nx):
            for b in range(nz):
                x, z = ox + a * pitch, oz + b * pitch
                if inside(x, z):
                    stud(m, add(c, add(mul(ux, x), mul(uz, z))), n, r, h)


def catmull(points, per_seg):
    """Catmull-Rom through 2D or 3D points."""
    out = []
    n = len(points)
    for i in range(n - 1):
        p0 = points[max(i - 1, 0)]
        p1, p2 = points[i], points[i + 1]
        p3 = points[min(i + 2, n - 1)]
        for s in range(per_seg):
            t = s / per_seg
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(len(p1))))
    out.append(tuple(points[-1]))
    return out


# ---------------------------------------------------------------- icosphere / goldberg panels
def icosphere(freq):
    t = (1 + sqrt(5)) / 2
    base = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
            (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    base = [norm(p) for p in base]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5),
             (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    verts, lookup, tris = [], {}, []
    def key(p): return (round(p[0], 6), round(p[1], 6), round(p[2], 6))
    def get(p):
        p = norm(p)
        k = key(p)
        if k not in lookup:
            lookup[k] = len(verts)
            verts.append(p)
        return lookup[k]
    for a, b, c in faces:
        A, B, C = base[a], base[b], base[c]
        grid_idx = {}
        for i in range(freq + 1):
            for j in range(freq + 1 - i):
                k = freq - i - j
                p = add(add(mul(A, k / freq), mul(B, i / freq)), mul(C, j / freq))
                grid_idx[(i, j)] = get(p)
        for i in range(freq):
            for j in range(freq - i):
                tris.append((grid_idx[(i, j)], grid_idx[(i + 1, j)], grid_idx[(i, j + 1)]))
                if i + j < freq - 1:
                    tris.append((grid_idx[(i + 1, j)], grid_idx[(i + 1, j + 1)], grid_idx[(i, j + 1)]))
    return verts, tris


def goldberg_panels(freq):
    """Dual of an icosphere: returns a list of (centre, [corner points]) on the unit sphere,
    corners ordered around the centre."""
    verts, tris = icosphere(freq)
    cents = [norm(add(add(verts[a], verts[b]), verts[c])) for a, b, c in tris]
    around = {}
    for fi, tri in enumerate(tris):
        for v in tri:
            around.setdefault(v, []).append(fi)
    panels = []
    for v, fl in around.items():
        c = verts[v]
        ref = norm(sub(cents[fl[0]], mul(c, dot(cents[fl[0]], c))))
        oth = cross(c, ref)
        def ang(fi):
            d = sub(cents[fi], c)
            return math.atan2(dot(d, oth), dot(d, ref))
        fl = sorted(fl, key=ang)
        panels.append((c, [cents[fi] for fi in fl]))
    return panels


def panel_shell(m, panels, r_out, r_in, shrink, keep=lambda c: True, clamp_y=None):
    for c, corners in panels:
        if not keep(c):
            continue
        def place(p, r):
            q = norm(lerp3(c, p, shrink))
            q = mul(q, r)
            if clamp_y is not None and q[1] < clamp_y:
                rad = sqrt(max(r * r - clamp_y * clamp_y, 0))
                h = sqrt(q[0] ** 2 + q[2] ** 2) or 1.0
                q = (q[0] / h * rad, clamp_y, q[2] / h * rad)
            return q
        outer = [place(p, r_out) for p in corners]
        inner = [place(p, r_in) for p in corners]
        prism(m, None, None, inner, outer, flat=True)


# ================================================================= the kit
# Each builder: def build_X() -> (Mesh, info)
# info keys: pivot, anchors, symmetric ('Y' or False), outline (fraction of max dim),
#            uv (True when UVs are clean enough for EditableMesh scrolling), flat (bool),
#            kind ('energy' | 'brick'), family, archetypes, notes, scale (how to size it)

def _crescent(m, R, span_deg, W, H, k=8, n=44, front_bias=0.62, sharp=1.35, y=0.0):
    half = math.radians(span_deg) / 2
    path = []
    for i in range(n):
        ph = -half + 2 * half * i / (n - 1)
        path.append((R * sin(ph), y, -R * cos(ph)))
    fr = []
    for i in range(n):
        ph = -half + 2 * half * i / (n - 1)
        radial = (sin(ph), 0.0, -cos(ph))
        tangent = (cos(ph), 0.0, sin(ph))
        fr.append((tangent, radial, (0.0, 1.0, 0.0)))
    def sec(i, t):
        if i == 0 or i == n - 1:
            return []
        w = W * taper(t, 0.75)
        h = H * taper(t, 0.55) + 0.002
        return lens(k, w * front_bias, w * (1 - front_bias), h / 2, sharp)
    sweep(m, path, sec, fr)
    tip = (R * sin(half), y, -R * cos(half))
    return {'root': (0.0, y, 0.0), 'front': (0.0, y, -R - W * front_bias), 'back': (0.0, y, -R + W * (1 - front_bias)),
            'tipR': tip, 'tipL': (-tip[0], tip[1], tip[2])}


def build_CrescentThin():
    m = Mesh()
    a = _crescent(m, 1.0, 150, 0.15, 0.035)
    return m, dict(pivot=a['root'], anchors=a, symmetric=False, outline=0.010, uv=False,
                   family='crescent', archetypes='WAVE, SPIN, RUSH (M1 slashes, finisher arcs, thrown sickle arcs)',
                   notes='Slash crescent in the XZ plane bulging to -Z; pivot is the curvature centre (swing root). Rotate 90 deg about Z for a vertical arc.',
                   scale='width = chord across the tips (X)')


def build_CrescentThick():
    m = Mesh()
    a = _crescent(m, 1.0, 124, 0.42, 0.13, k=10, front_bias=0.58, sharp=1.15)
    return m, dict(pivot=a['root'], anchors=a, symmetric=False, outline=0.016, uv=False,
                   family='crescent', archetypes='WAVE (F/E wave fronts, Slugger-E style), SPIN',
                   notes='Broad moon crescent with a sharp leading edge; pivot at the curvature centre.',
                   scale='width = chord across the tips (X)')


def build_CrescentNested():
    m = Mesh()
    a = _crescent(m, 1.0, 140, 0.13, 0.04)
    _crescent(m, 0.76, 128, 0.11, 0.036)
    _crescent(m, 0.53, 116, 0.09, 0.032)
    return m, dict(pivot=a['root'], anchors=a, symmetric=False, outline=0.010, uv=False,
                   family='crescent', archetypes='WAVE, NOVA (nested crescents 3-4 avatars across, stacked arcs)',
                   notes='Three concentric crescents sharing one root, separated by clear gaps wider than each ridge.',
                   scale='width = outer chord (X)')


def build_WaveFront():
    m = Mesh()
    R, half = 1.0, math.radians(56)
    def P(s, v):
        ph = -half + 2 * half * s
        sc = 2 * s - 1
        hgt = 0.62 * (1 - 0.5 * sc * sc)
        lean = 0.16 * v * v + (0.09 * ((v - 0.78) / 0.22) ** 2 if v > 0.78 else 0)
        drop = 0.035 * ((v - 0.82) / 0.18) ** 2 if v > 0.82 else 0
        r = R + lean
        return (r * sin(ph), hgt * v - drop * hgt, -r * cos(ph))
    def T(s, v):
        sc = 2 * s - 1
        return (0.075 * (1 - v) ** 0.8 + 0.008) * (1 - 0.85 * abs(sc) ** 4)
    thick_sheet(m, P, T, 31, 13)
    anchors = {'root': (0.0, 0.0, 0.0), 'front': (0.0, 0.0, -R), 'crest': (0.0, 0.62, -R - 0.25)}
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors=anchors, symmetric=False, outline=0.014, uv=True,
                   family='wave', archetypes='WAVE, WALL, DIVE (crescent wave fronts and walls of air, starlight, water)',
                   notes='Curved standing front on the ground whose crest leans and curls toward -Z. Pivot = curvature centre on the floor. UV: u along the front, v up the face.',
                   scale='height = Y; width = chord (X)')


def build_WaveCurl():
    m = Mesh()
    prof = [(0.17, 0.0), (0.12, 0.11), (0.065, 0.24), (0.015, 0.34), (-0.06, 0.41), (-0.14, 0.415),
            (-0.20, 0.36), (-0.215, 0.29), (-0.19, 0.25)]
    curve = catmull(prof, 3)
    nv = len(curve)
    def P(s, v):
        x = s - 0.5
        k = v * (nv - 1)
        i = min(int(k), nv - 2)
        f = k - i
        z = lerp(curve[i][0], curve[i + 1][0], f)
        y = lerp(curve[i][1], curve[i + 1][1], f)
        sc = 0.82 + 0.18 * cos(pi * x * 1.6)
        return (x, y * sc, z * (0.9 + 0.1 * sc) + 0.08 * (2 * x) ** 2)
    def T(s, v):
        x = 2 * s - 1
        return (0.08 * (1 - v) ** 0.9 + 0.01) * (1 - 0.8 * abs(x) ** 6)
    thick_sheet(m, P, T, 25, nv)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'lip': (0.0, 0.25, -0.19)},
                   symmetric=False, outline=0.014, uv=True,
                   family='wave', archetypes='WALL, WAVE (breaking wave walls, fog/ash/dune banks, slab surf)',
                   notes='Breaking wave wall along X that curls over toward -Z. Pivot at the floor under its back. UV: u along X, v up and over the curl.',
                   scale='width = X, height = Y')


def build_BladeSickle():
    m = Mesh()
    n = 40
    path = []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(205) * t
        r = 0.55 * (1 - 0.38 * t)
        path.append((r * (1 - cos(a)) - 0.25, 0.0, -r * sin(a) + 0.12))
    fr = frames(path, up=(0.0, 1.0, 0.0))
    fr2 = []
    for t_, n_, b_ in fr:
        side = norm(cross((0.0, 1.0, 0.0), t_))   # in-plane perpendicular
        fr2.append((t_, side, (0.0, 1.0, 0.0)))
    def sec(i, t):
        if i == n - 1:
            return []
        w = 0.17 * (1 - t) ** 0.75 + 0.004
        h = 0.035 * (1 - t) ** 0.5 + 0.003
        return lens(8, w * 0.35, w * 0.65, h / 2, 1.3)
    sweep(m, path, sec, fr2)
    return m, dict(pivot=None, anchors={'root': path[0], 'tip': path[-1]}, symmetric=False, outline=0.012, uv=False,
                   family='blade', archetypes='RETURN, SPIN, WAVE (sickles, scythe arcs, thrown blades)',
                   notes='Sickle blade in the XZ plane; pivot at the bounding-box centre so a thrown blade spins about Y on the spot. anchors.root is the heel.',
                   scale='width = X')


def _strip(m, a, b, w, d, bulge=0.0, n=24, k=6, up=(0.0, 0.0, 1.0), sharp=1.0):
    """Tapered blade strip from a to b in a plane with normal `up`, bulging sideways."""
    ab = sub(b, a)
    side = norm(cross(up, ab))
    path = []
    for i in range(n):
        t = i / (n - 1)
        path.append(add(lerp3(a, b, t), mul(side, bulge * sin(pi * t))))
    fr = []
    tg = frames(path)
    for t_, _, _ in tg:
        s_ = norm(cross(up, t_))
        fr.append((t_, s_, norm(up)))
    def sec(i, t):
        if i == 0 or i == n - 1:
            return []
        return lens(k, w * taper(t, 0.7) / 2, w * taper(t, 0.7) / 2, d * taper(t, 0.5) / 2 + 0.001, sharp)
    sweep(m, path, sec, fr)


def build_ClawCut3():
    m = Mesh()
    for x0, ln, w in ((-0.24, 0.86, 0.075), (0.0, 1.0, 0.085), (0.24, 0.86, 0.075)):
        h = ln / 2
        _strip(m, (x0 - 0.33 * h, h, 0.0), (x0 + 0.33 * h, -h, 0.0), w, 0.028, bulge=0.05)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.010, uv=False,
                   family='blade', archetypes='WAVE, BLINK, RUSH (three-claw slash marks, claw trenches when laid flat)',
                   notes='Three parallel diagonal claw cuts in the XY plane facing -Z.', scale='height = Y')


def build_CutX():
    m = Mesh()
    _strip(m, (-0.5, 0.5, 0.0), (0.5, -0.5, 0.0), 0.095, 0.03, bulge=0.04)
    _strip(m, (0.5, 0.5, -0.012), (-0.5, -0.5, -0.012), 0.095, 0.03, bulge=0.04)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.010, uv=False,
                   family='blade', archetypes='WAVE finisher, MARK, BLINK (X cuts, crossing slashes)',
                   notes='Two crossing slashes in the XY plane facing -Z.', scale='width = X')


def build_CutLine():
    m = Mesh()
    _strip(m, (-0.5, 0.0, 0.0), (0.5, 0.0, 0.0), 0.034, 0.022, bulge=0.0, n=20, k=4, up=(0.0, 0.0, 1.0))
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'start': (-0.5, 0.0, 0.0), 'finish': (0.5, 0.0, 0.0)},
                   symmetric=False, outline=0.004, uv=False, family='blade',
                   archetypes='RUSH, BLINK, CHAIN (hair-thin cut lines, lane cuts, strike lines)',
                   notes='Needle-thin tapered line along X. Scale X for length and Y/Z together for weight.',
                   scale='length = X')


def build_ConeShock():
    m = Mesh()
    rings = 14
    prof = []
    for i in range(rings + 1):
        y = 0.02 + 0.98 * i / rings
        r = 0.5 * y ** 0.85
        prof.append((r, y))
    outer = [(0.0, 0.0)] + prof + [(0.535, 0.985)]
    inner = [(r - 0.022 * (0.4 + 0.6 * y), y) for r, y in reversed(prof)] + [(0.0, 0.035)]
    profile = outer + inner
    rib_rows = {4, 7, 10, 12}
    lip = len(outer) - 1
    def mod(i, th, r, y):
        if i in rib_rows:
            return 1.05, 0.0
        if i in (lip - 1, lip, lip + 1):
            return 1 + 0.035 * cos(16 * th), -0.045 * (0.5 + 0.5 * cos(16 * th))
        return 1.0, 0.0
    lathe(m, profile, 32, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'apex': (0.0, 0.0, 0.0), 'mouth': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.012, uv=False, family='cone',
                   archetypes='DIVE, RUSH, CHARGE, NOVA (sonic boom and shock cones trailing a dash)',
                   notes='Hollow Mach cone, apex at the pivot, opening along +Y, ribbed with a scalloped lip so spinning reads. Point +Y backward along the travel line.',
                   scale='length = Y, mouth diameter = X/Z')


def build_ConeRings():
    m = Mesh()
    for k in range(5):
        y = 0.16 + 0.205 * k
        R = 0.5 * y ** 0.9
        rr = 0.018 + 0.006 * k
        prof = [(R + rr * cos(TAU * q / 8), y + rr * 0.55 * sin(TAU * q / 8)) for q in range(8)]
        lathe(m, prof, 32, wrap_profile=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'apex': (0.0, 0.0, 0.0), 'mouth': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.008, uv=False, family='cone',
                   archetypes='WAVE, BEAM, CHARGE (sonic cone of stacked rings, psi ring beams)',
                   notes='Five separated rings growing along +Y; apex (pivot) sits below the first ring.',
                   scale='length = Y')


def build_ConeSpeed():
    m = Mesh()
    rings = 14
    prof = [(0.35 * (0.03 + 0.97 * i / rings) ** 0.7, 0.03 + 0.97 * i / rings) for i in range(rings + 1)]
    outer = [(0.0, 0.0)] + prof
    inner = [(r * 0.94 - 0.008, y) for r, y in reversed(prof)] + [(0.0, 0.05)]
    profile = outer + inner
    top_o, top_i = len(outer) - 1, len(outer)
    def mod(i, th, r, y):
        flute = 1 + 0.16 * cos(12 * (th + 1.1 * pi * y))
        ya = -0.07 * (0.5 + 0.5 * cos(12 * th + 2.0)) if i in (top_o, top_i) else 0.0
        return flute, ya
    lathe(m, profile, 48, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'apex': (0.0, 0.0, 0.0), 'mouth': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.010, uv=False, family='cone',
                   archetypes='BEAM, NOVA, WAVE (speed cones, breath and frost cones, wide light cones)',
                   notes='Twisted fluted cone with a jagged mouth; spinning about Y reads as streaks pouring forward.',
                   scale='length = Y')


def build_BeamCylinder():
    m = Mesh()
    r = 0.06
    prof = [(0.0, 0.0), (r * 0.7, 0.004), (r * 0.95, 0.014), (r, 0.03)]
    body = [(r, 0.03 + 0.94 * i / 18) for i in range(1, 18)]
    prof += body + [(r, 0.97), (r * 0.95, 0.986), (r * 0.7, 0.996), (0.0, 1.0)]
    first, last = 3, len(prof) - 4
    def mod(i, th, rr, y):
        if first <= i <= last:
            return 1 + 0.07 * cos(6 * th + 9 * TAU * y), 0.0
        return 1.0, 0.0
    lathe(m, prof, 24, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'start': (0.0, 0.0, 0.0), 'finish': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.006, uv=True, family='beam',
                   archetypes='BEAM, PILLAR, CHAIN (beam cores and shells; stack a thin hot core inside a wider shell)',
                   notes='Capped beam along +Y from the pivot. Six twisted flutes make spin read as flow. UV: u around, v = 0..1 along the length.',
                   scale='length = Y, width = X/Z')


def build_RingTorus():
    m = Mesh()
    rr = 0.065
    R = 0.5 - rr
    prof = [(R + rr * cos(TAU * q / 12), rr * 0.8 * sin(TAU * q / 12)) for q in range(12)]
    lathe(m, prof, 48, wrap_profile=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.010,
                   uv=True, family='ring',
                   archetypes='BEAM tunnels, RUSH piercing rings, ORBIT, NOVA, portal rings',
                   notes='Torus about Y. Line several up along a beam for a tunnel of rings.', scale='diameter = X/Z')


def build_FunnelTornado():
    m = Mesh()
    rings = 18
    prof = [(0.07 + 0.43 * (i / rings) ** 1.7, 0.03 + 0.97 * i / rings) for i in range(rings + 1)]
    outer = [(0.0, 0.0)] + prof
    inner = [(r * 0.95 - 0.006, y) for r, y in reversed(prof)] + [(0.0, 0.05)]
    profile = outer + inner
    lip = (len(outer) - 1, len(outer))
    def mod(i, th, r, y):
        ridge = 1 + 0.11 * cos(5 * th + 7.5 * y)
        if i in lip:
            return ridge * (1 + 0.04 * cos(20 * th)), -0.03 * (0.5 + 0.5 * cos(20 * th))
        return ridge, 0.0
    lathe(m, profile, 36, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.010, uv=True, family='funnel',
                   archetypes='ROAMER, SPIN, VORTEX (tornado funnels, waterspouts, dust devils, cyclone walls)',
                   notes='Open hollow funnel, tip at the pivot, five spiral ridges so a spin about Y reads as climbing wind. UV: u around, v up the outer wall.',
                   scale='height = Y, top diameter = X/Z')


def _funnel_r(y): return 0.07 + 0.43 * y ** 1.7


def build_FunnelBands():
    m = Mesh()
    for b in range(3):
        n = 64
        path, fr = [], []
        for i in range(n):
            t = i / (n - 1)
            y = 0.05 + 0.93 * t
            th = TAU * b / 3 + TAU * 1.35 * t
            r = _funnel_r(y) * 1.06 + 0.01
            path.append((r * cos(th), y, r * sin(th)))
        tg = frames(path)
        for i, (t_, _, _) in enumerate(tg):
            radial = norm((path[i][0], 0.0, path[i][2]))
            nn = norm(sub(radial, mul(t_, dot(radial, t_))))
            fr.append((t_, nn, cross(t_, nn)))
        def sec(i, t):
            if i == 0 or i == n - 1:
                return []
            w = 0.085 * taper(t, 0.45) * (0.5 + 0.5 * t)
            return [(-0.007, -w), (0.007, -w), (0.007, w), (-0.007, w)]
        sweep(m, path, sec, fr)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.008, uv=False, family='funnel',
                   archetypes='ROAMER, VORTEX, SPIN (open spiral bands; nest over FunnelTornado and counter-rotate)',
                   notes='Three spiral ribbons on a funnel 6% wider than FunnelTornado at the same scale, so the two nest without touching.',
                   scale='same Size as FunnelTornado')


def build_HelixRibbon():
    m = Mesh()
    for b in range(2):
        n = 90
        path = []
        for i in range(n):
            t = i / (n - 1)
            th = pi * b + TAU * 2.5 * t
            path.append((0.22 * cos(th), t, 0.22 * sin(th)))
        tg = frames(path)
        fr = []
        for i, (t_, _, _) in enumerate(tg):
            radial = norm((path[i][0], 0.0, path[i][2]))
            nn = norm(sub(radial, mul(t_, dot(radial, t_))))
            fr.append((t_, nn, cross(t_, nn)))
        def sec(i, t):
            if i == 0 or i == n - 1:
                return []
            w = 0.05 * taper(t, 0.3)
            return [(-0.008, -w), (0.008, -w), (0.012, 0.0), (0.008, w), (-0.008, w)]
        sweep(m, path, sec, fr)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.008, uv=True, family='helix',
                   archetypes='PILLAR, BEAM, WAVE, RETURN (double helix columns and coiled beams)',
                   notes='Two ribbons, 2.5 turns up +Y. Spin about Y reads as the helix climbing. UV: u across the ribbon, v along it.',
                   scale='height = Y')


def build_HelixCoil():
    m = Mesh()
    n = 130
    path = [(0.28 * cos(TAU * 5 * i / (n - 1)), 0.035 + 0.93 * i / (n - 1), 0.28 * sin(TAU * 5 * i / (n - 1))) for i in range(n)]
    def sec(i, t):
        s = min(1.0, min(t, 1 - t) / 0.03)
        return circle2(8, 0.035 * (0.35 + 0.65 * s))
    sweep(m, path, sec)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.008, uv=True, family='helix',
                   archetypes='ERUPT, CHARGE, LEAP (spring columns, coiled charge, stretched springs)',
                   notes='Five-turn spring tube up +Y. Scale Y alone to stretch or compress it.', scale='height = Y')


_PANELS = None
def _panels():
    global _PANELS
    if _PANELS is None:
        _PANELS = goldberg_panels(3)
    return _PANELS


def build_DomeHex():
    m = Mesh()
    panel_shell(m, _panels(), 0.5, 0.47, 0.9, keep=lambda c: c[1] > -0.06, clamp_y=0.0)
    prof = [(0.465, 0.0), (0.52, 0.0), (0.52, 0.03), (0.465, 0.03)]
    lathe(m, prof, 48, wrap_profile=True, flat=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0), 'top': (0.0, 0.5, 0.0)},
                   symmetric='Y', outline=0.010, uv=False, family='dome', flat=True,
                   archetypes='DOMAIN, NOVA, CAGE (hex shield domes, force domes, Guard constructs)',
                   notes='Hemisphere of separate hex panels with clear seams (so Neon still reads facets) on a base ring. Panels have an inner face, so it shows from inside a DOMAIN too.',
                   scale='diameter = X/Z (height = half)')


def build_SphereHex():
    m = Mesh()
    panel_shell(m, _panels(), 0.5, 0.47, 0.9)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.010,
                   uv=False, family='sphere', flat=True,
                   archetypes='CAGE, CHARGE, NOVA (force bubbles, shield spheres, faceted orbs, Freeze shells)',
                   notes='Full sphere of separated hex panels with inner faces.', scale='diameter')


def build_DomeSmooth():
    m = Mesh()
    k = 12
    outer = [(0.5 * cos(pi / 2 * i / k), 0.5 * sin(pi / 2 * i / k)) for i in range(k)] + [(0.0, 0.5)]
    inner = [(0.0, 0.475)] + [(0.475 * cos(pi / 2 * i / k), 0.475 * sin(pi / 2 * i / k)) for i in range(k - 1, -1, -1)]
    profile = outer + inner
    def mod(i, th, r, y):
        if i < k:
            return 1 - 0.018 * max(0.0, cos(12 * th)) ** 6, 0.0
        return 1.0, 0.0
    lathe(m, profile, 48, wrap_profile=True, mod=mod)
    prof = [(0.47, 0.0), (0.53, 0.0), (0.53, 0.025), (0.47, 0.025)]
    lathe(m, prof, 48, wrap_profile=True, flat=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0), 'top': (0.0, 0.5, 0.0)},
                   symmetric='Y', outline=0.010, uv=True, family='dome',
                   archetypes='DOMAIN, TIME, NOVA (smooth domes, time bubbles, snow and gravity domes)',
                   notes='Thin double-walled hemisphere with twelve shallow meridian grooves and a base lip; visible from inside and outside. UV: u around, v from rim over the top.',
                   scale='diameter = X/Z')


def build_DomeScallop():
    m = Mesh()
    k = 14
    prof = [(0.0, 0.0)]
    for i in range(k + 1):
        t = i / k
        y = 0.56 * t
        r = 0.5 * sqrt(max(1 - t * t, 0)) * (1 + 0.07 * sin(3 * pi * t) ** 2)
        prof.append((r, y))
    prof[-1] = (0.0, 0.56)
    def mod(i, th, r, y):
        return 1 + 0.085 * abs(cos(4 * th)) - 0.04, 0.0
    lathe(m, prof, 40, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0), 'top': (0.0, 0.56, 0.0)},
                   symmetric='Y', outline=0.012, uv=False, family='dome',
                   archetypes='DOMAIN, NOVA, ERUPT (scalloped fog domes, mushroom caps, cloud tiers)',
                   notes='Solid eight-lobed, three-tier cloud dome. Put it on a PillarColumn for a mushroom cloud.',
                   scale='diameter = X/Z')


def build_SphereShell():
    m = Mesh()
    k = 16
    a0 = math.radians(5)
    angs = [a0 + (pi - a0) * i / k for i in range(k)]
    outer = [(0.5 * sin(a), -0.5 * cos(a)) for a in angs] + [(0.0, 0.5)]
    inner = [(0.0, 0.48)] + [(0.48 * sin(a), -0.48 * cos(a)) for a in reversed(angs)]
    lathe(m, outer + inner, 32, wrap_profile=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.010,
                   uv=True, family='sphere',
                   archetypes='CHARGE, NOVA, METEOR, ORBIT (orbs, bubbles, plasma shells; nest at 1.0/1.12/1.25)',
                   notes='Smooth thin-walled sphere, visible from inside. Stack three at scale steps of 12% and counter-rotate.',
                   scale='diameter')


def build_ShockDisc():
    m = Mesh()
    prof = [(0.29, 0.0), (0.5, 0.0), (0.5, 0.024), (0.47, 0.065), (0.43, 0.04), (0.37, 0.02), (0.29, 0.006)]
    crest = 3
    def mod(i, th, r, y):
        if i == crest:
            return 1 + 0.015 * cos(24 * th), -0.014 * (0.5 + 0.5 * cos(24 * th))
        return 1.0, 0.0
    lathe(m, prof, 64, wrap_profile=True, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.006,
                   uv=False, family='disc',
                   archetypes='NOVA, STAMP, LEAP, METEOR (ground shockwave rings with a raised crest)',
                   notes='Shockwave band on the floor (inner radius 58% of outer) with a toothed crest at the rim, so it reads as a ring even in flat Neon. Pivot at floor centre. Scale X/Z to expand, keep Y modest.',
                   scale='diameter = X/Z')


def build_RingWall():
    m = Mesh()
    prof = [(0.478, 0.0), (0.522, 0.0), (0.512, 0.2), (0.5035, 0.4), (0.4965, 0.4), (0.488, 0.2)]
    def mod(i, th, r, y):
        if i in (3, 4):
            return 1.0, -0.13 * (1 - max(0.0, cos(16 * th)) ** 2)
        return 1.0, 0.0
    lathe(m, prof, 64, wrap_profile=True, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.008,
                   uv=True, family='ring',
                   archetypes='NOVA, CAGE, COLOSSUS (upright ring walls of sound, fire, light; eyewalls)',
                   notes='Upright band with sixteen flame-tongue crests so a spin about Y reads. UV: u around, v up.',
                   scale='diameter = X/Z, height = Y')


def build_DiscRipple():
    m = Mesh()
    bands = [(0.06, 0.13), (0.2, 0.26), (0.32, 0.37), (0.43, 0.5)]
    for k, (r0, r1) in enumerate(bands):
        h = 0.03 - 0.005 * k
        mid = (r0 + r1) / 2
        prof = [(r0, 0.0), (r1, 0.0), (r1 - 0.006, h * 0.5), (mid, h), (r0 + 0.006, h * 0.5)]
        lathe(m, prof, 56, wrap_profile=True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.006,
                   uv=False, family='disc',
                   archetypes='NOVA, CHARGE, STAMP (concentric ripples on the floor; stand it upright as a gong shock plate)',
                   notes='Four separated concentric ripple bands (gaps read in flat Neon). Rotate 90 deg about X for an upright gong or shield-slam ripple.',
                   scale='diameter = X/Z')


def build_SpiralDisc():
    m = Mesh()
    arms = 5
    for a in range(arms):
        n = 40
        path, fr = [], []
        for i in range(n):
            t = i / (n - 1)
            r = 0.07 + 0.43 * t
            th = TAU * a / arms + math.radians(300) * t
            path.append((r * cos(th), 0.0, r * sin(th)))
        tg = frames(path, up=(0.0, 1.0, 0.0))
        for t_, _, _ in tg:
            side = norm(cross((0.0, 1.0, 0.0), t_))
            fr.append((t_, side, (0.0, 1.0, 0.0)))
        def sec(i, t):
            if i == n - 1:
                return []
            w = 0.03 + 0.075 * taper(min(t * 1.15, 1.0), 0.7)
            h = 0.022 * (1 - t) + 0.004
            return lens(6, w / 2, w / 2, h / 2, 1.0)
        sweep(m, path, sec, fr)
    prof = [(0.0, 0.0), (0.09, 0.0), (0.09, 0.02), (0.06, 0.03), (0.0, 0.032)]
    lathe(m, prof, 24)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.008,
                   uv=False, family='disc',
                   archetypes='VORTEX, DOMAIN (vortex and whirlpool discs, spiral pull fields)',
                   notes='Five tapered spiral arms around a hub, flat on the floor; spin about Y pulls inward or outward.',
                   scale='diameter = X/Z')


def build_SigilRing():
    m = Mesh()
    h = 0.014
    for r0, r1 in ((0.465, 0.5), (0.33, 0.35), (0.1, 0.12)):
        lathe(m, [(r0, 0.0), (r1, 0.0), (r1, h), (r0, h)], 64, wrap_profile=True, flat=True)
    for q in range(12):
        th = TAU * q / 12
        rot = (lambda a: (lambda p: rot_y(p, a)))(-th)
        c = (0.405 * cos(th), h / 2, 0.405 * sin(th))
        cbox(m, c, (0.05 if q % 3 == 0 else 0.028, h / 2, 0.012), 0.003, rot=rot)
    for tri in range(2):
        pts = [(0.33 * cos(TAU * q / 3 + pi * tri + pi / 2), 0.33 * sin(TAU * q / 3 + pi * tri + pi / 2)) for q in range(3)]
        for q in range(3):
            a, b = pts[q], pts[(q + 1) % 3]
            mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            ln = sqrt((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2)
            ang = math.atan2(b[1] - a[1], b[0] - a[0])
            rot = (lambda an: (lambda p: rot_y(p, -an)))(ang)
            cbox(m, (mx, h / 2 + 0.001 * tri, mz), (ln / 2, h / 2, 0.011), 0.003, rot=rot)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric='Y', outline=0.006,
                   uv=False, family='glyph', flat=True,
                   archetypes='MARK, DOMAIN, PILLAR, SKY (spell circles, sigils under pillars, Mark glyph rings)',
                   notes='Flat spell circle: three rings, twelve ticks and a hexagram. Spin about Y. Stand it upright for a floating glyph.',
                   scale='diameter = X/Z')


def build_PillarColumn():
    m = Mesh()
    rings = 16
    outer = [(0.17, 0.0), (0.175, 0.012)]
    body = [(0.135 - 0.012 * (i / rings), 0.05 + 0.8 * i / rings) for i in range(rings + 1)]
    crown = [(0.17, 0.9), (0.22, 0.965), (0.235, 1.0)]
    inner = [(0.2, 0.985), (0.15, 0.93)] + [(r * 0.86, y) for r, y in reversed(body[2:])] + [(0.0, 0.12)]
    profile = [(0.0, 0.0)] + outer + body + crown + inner
    first_body = 3
    last_body = first_body + len(body) - 1
    crown_idx = set(range(last_body + 2, last_body + 6))
    def mod(i, th, r, y):
        if first_body <= i <= last_body:
            return 1 + 0.12 * cos(6 * th + 10 * y), 0.0
        if i in crown_idx:
            tongue = max(0.0, cos(12 * th + 1.0)) ** 1.5
            return 1 + 0.06 * tongue, 0.07 * tongue - 0.03
        return 1.0, 0.0
    lathe(m, profile, 36, mod=mod)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric='Y', outline=0.008, uv=True, family='pillar',
                   archetypes='PILLAR, ERUPT, METEOR impact columns, TOTEM (light, fire, ash and stillness columns)',
                   notes='Erupting column: twisted fluted body that bursts open at the top into a hollow crown of twelve tongues; spin reads as rising. UV: u around, v up.',
                   scale='height = Y, diameter = X/Z')


def _crystal(m, base, direction, L, rad, sides=6, body=0.76, twist=0.0, flat=True):
    d = norm(direction)
    ref = (1.0, 0.0, 0.0) if abs(d[0]) < 0.9 else (0.0, 0.0, 1.0)
    u = norm(cross(d, ref))
    w = cross(d, u)
    def ring(t, r):
        out = []
        for q in range(sides):
            a = TAU * q / sides + twist
            out.append(add(add(base, mul(d, t * L)), add(mul(u, r * cos(a)), mul(w, r * sin(a)))))
        return out
    rings = [ring(0.0, rad), ring(body * 0.5, rad * 1.04), ring(body, rad * 0.92), [add(base, mul(d, L))]]
    idx = grid(m, rings, wrap_j=True, flat=flat)
    cap(m, list(reversed(idx[0])), True)


def build_SpikeCluster():
    m = Mesh()
    _crystal(m, (0.0, -0.03, 0.0), (0.0, 1.0, 0.0), 1.03, 0.085)
    rnd = Rand(7)
    for q in range(6):
        a = TAU * q / 6 + 0.3
        rr = rnd.range(0.11, 0.18)
        base = (rr * cos(a), -0.03, rr * sin(a))
        lean = math.radians(rnd.range(16, 34))
        d = (sin(lean) * cos(a), cos(lean), sin(lean) * sin(a))
        _crystal(m, base, d, rnd.range(0.42, 0.78), rnd.range(0.05, 0.07), twist=rnd.range(0, 1))
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric=False, outline=0.010, uv=False, family='spike', flat=True,
                   archetypes='FISSURE, ERUPT, CAGE (fissure spikes, crystal growths, ice spires, thorn rows)',
                   notes='Seven hexagonal crystal spikes from one base, the tallest in the middle. Base sits just below the floor.',
                   scale='height = Y')


def build_SpikeSingle():
    m = Mesh()
    _crystal(m, (0.0, -0.02, 0.0), (0.0, 1.0, 0.0), 1.02, 0.08, body=0.78)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'tip': (0.0, 1.0, 0.0)},
                   symmetric=False, outline=0.008, uv=False, family='spike', flat=True,
                   archetypes='FISSURE, ERUPT, BARRAGE, CAGE bars (single spires, quills, needles, spear sprouts)',
                   notes='One tall hexagonal spike, base at the pivot.', scale='height = Y')


def _bolt(m, pts, w0, w1, d, n_sub=3):
    path = []
    for i in range(len(pts) - 1):
        for s in range(n_sub):
            path.append(lerp3(pts[i], pts[i + 1], s / n_sub))
    path.append(pts[-1])
    n = len(path)
    tg = frames(path, up=(0.0, 0.0, 1.0))
    fr = []
    for t_, _, _ in tg:
        side = norm(cross((0.0, 0.0, 1.0), t_))
        fr.append((t_, side, (0.0, 0.0, 1.0)))
    def sec(i, t):
        if i == 0 or i == n - 1:
            return []
        w = lerp(w0, w1, t) * min(1.0, t / 0.06) * min(1.0, (1 - t) / 0.04)
        return [(w / 2, 0.0), (0.0, d / 2), (-w / 2, 0.0), (0.0, -d / 2)]
    sweep(m, path, sec, fr, flat=True)
    return path


_BOLT = [(0.0, 1.0, 0.0), (0.11, 0.88, 0.0), (-0.04, 0.76, 0.0), (0.09, 0.63, 0.0), (-0.08, 0.5, 0.0),
         (0.06, 0.38, 0.0), (-0.09, 0.25, 0.0), (0.04, 0.12, 0.0), (-0.02, 0.0, 0.0)]


def build_BoltStrip():
    m = Mesh()
    _bolt(m, _BOLT, 0.07, 0.04, 0.03)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'strike': (0.0, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric=False, outline=0.008, uv=False, family='bolt', flat=True,
                   archetypes='PILLAR, CHAIN, SKY, ERUPT (lightning strikes and arcs)',
                   notes='Zigzag bolt from the sky (+Y) to the strike point at the pivot, in the XY plane.',
                   scale='height = Y')


def build_BoltFork():
    m = Mesh()
    _bolt(m, _BOLT, 0.075, 0.045, 0.03)
    for (sx, sy), pts in (((0.09, 0.63), [(0.09, 0.63, 0.0), (0.2, 0.55, 0.0), (0.18, 0.45, 0.0), (0.3, 0.33, 0.0)]),
                          ((-0.08, 0.5), [(-0.08, 0.5, 0.0), (-0.2, 0.43, 0.0), (-0.17, 0.33, 0.0), (-0.3, 0.2, 0.0), (-0.27, 0.12, 0.0)]),
                          ((0.06, 0.38), [(0.06, 0.38, 0.0), (0.15, 0.3, 0.0), (0.12, 0.22, 0.0), (0.2, 0.12, 0.0)])):
        _bolt(m, pts, 0.04, 0.015, 0.02)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'strike': (-0.02, 0.0, 0.0), 'top': (0.0, 1.0, 0.0)},
                   symmetric=False, outline=0.008, uv=False, family='bolt', flat=True,
                   archetypes='CHAIN, PILLAR, SKY, ERUPT (forked lightning, branching arcs)',
                   notes='Main bolt with three thinner branches, XY plane.', scale='height = Y')


def build_WindLines():
    m = Mesh()
    rnd = Rand(11)
    for q in range(7):
        r = rnd.range(0.32, 0.5)
        y0 = 0.05 + 0.85 * q / 6
        span = math.radians(rnd.range(70, 130))
        th0 = rnd.range(0, TAU)
        n = 30
        path = [(r * cos(th0 + span * i / (n - 1)), y0 + 0.1 * i / (n - 1), r * sin(th0 + span * i / (n - 1))) for i in range(n)]
        def sec(i, t, rr=rnd.range(0.014, 0.022)):
            if i == 0 or i == n - 1:
                return []
            return circle2(6, rr * taper(t, 0.6))
        sweep(m, path, sec)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.006,
                   uv=False, family='wind',
                   archetypes='aura flare, SPIN, NOVA, WALL (rising and wrapping wind lines around a caster or target)',
                   notes='Seven tapered strands curling around +Y at rising heights; spin about Y for swirling wind.',
                   scale='height = Y, diameter = X/Z')


def build_StreakSheaf():
    m = Mesh()
    rnd = Rand(5)
    for q in range(9):
        a = TAU * q / 9 + rnd.range(-0.2, 0.2)
        rr = rnd.range(0.03, 0.12)
        x, y = rr * cos(a) * 1.6, rr * sin(a)
        ln = rnd.range(0.55, 1.0)
        z0 = -0.5 + rnd.range(0.0, 0.3)
        n = 14
        path = [(x, y, z0 + ln * i / (n - 1)) for i in range(n)]
        def sec(i, t, w=rnd.range(0.012, 0.02)):
            if i == 0 or i == n - 1:
                return []
            s = min(1.0, t / 0.12) * (1 - t) ** 0.8
            return [(w * s, 0.0), (0.0, w * s), (-w * s, 0.0), (0.0, -w * s)]
        sweep(m, path, sec, up=(0.0, 1.0, 0.0))
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'front': (0.0, 0.0, -0.5)}, symmetric=False, outline=0.004,
                   uv=False, family='wind',
                   archetypes='RUSH, BARRAGE, DIVE (parallel speed streaks, afterimage wakes, Push skids)',
                   notes='Nine needle streaks along Z with sharp heads at -Z and long fading tails toward +Z.',
                   scale='length = Z')


def build_StarBurst():
    m = Mesh()
    rnd = Rand(3)
    k = 10
    outline = []
    for q in range(2 * k):
        a = TAU * q / (2 * k) + pi / 2
        r = (0.5 * rnd.range(0.78, 1.0)) if q % 2 == 0 else 0.2 + rnd.range(-0.02, 0.03)
        outline.append((r * cos(a), r * sin(a)))
    front = [m.vert((x, y, -0.03)) for x, y in outline]
    back = [m.vert((x, y, 0.03)) for x, y in outline]
    cf, cb = m.vert((0.0, 0.0, -0.06)), m.vert((0.0, 0.0, 0.05))
    n = len(outline)
    for q in range(n):
        q2 = (q + 1) % n
        m.face((cf, front[q2], front[q]), None, True)
        m.face((cb, back[q], back[q2]), None, True)
        m.face((front[q], front[q2], back[q2], back[q]), None, True)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.010,
                   uv=False, family='burst', flat=True,
                   archetypes='contact accent for any slot, BARRAGE, TIME (comic impact stars, starbursts)',
                   notes='Ten-point comic impact star in the XY plane, domed toward -Z.', scale='diameter')


def build_CrackPlane():
    m = Mesh()
    rnd = Rand(19)
    def crack(start, ang, ln, w, depth=0):
        pts = [start]
        p = start
        segs = 5
        for s in range(segs):
            ang += rnd.range(-0.45, 0.45)
            step = ln / segs
            p = (p[0] + step * cos(ang), p[1] + step * sin(ang), 0.0)
            pts.append(p)
        _bolt(m, pts, w, w * 0.15, 0.012, n_sub=2)
        if depth == 0:
            for b in range(2):
                i = 2 + b
                crack(pts[i], ang + (0.8 if b else -0.8), ln * 0.4, w * 0.55, 1)
    for q in range(6):
        crack((0.0, 0.0, 0.0), TAU * q / 6 + rnd.range(-0.3, 0.3), rnd.range(0.36, 0.5), 0.05)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.006,
                   uv=False, family='crack', flat=True,
                   archetypes='FISSURE, MARK, ERUPT, TIME (cracks hanging in the air, glowing crack webs, broken-glass cracks)',
                   notes='Branching crack web in the XY plane facing -Z. Lay it flat (rotate -90 deg about X) for a glowing floor web.',
                   scale='diameter = X/Y')


def _shard(m, center, direction, L, wmax, rnd, blunt=0.25):
    d = norm(direction)
    ref = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
    u = norm(cross(d, ref))
    w = cross(d, u)
    k = 4 if rnd.next() > 0.4 else 3
    angs = [TAU * q / k + rnd.range(-0.35, 0.35) for q in range(k)]
    rads = [rnd.range(0.55, 1.0) for _ in range(k)]
    def ring(t, s):
        base = add(center, mul(d, (t - 0.5) * L))
        return [add(base, add(mul(u, s * wmax * rads[q] * cos(angs[q])), mul(w, s * wmax * 0.75 * rads[q] * sin(angs[q])))) for q in range(k)]
    rings = [ring(0.0, blunt), ring(0.33, 1.0), [add(center, mul(d, 0.5 * L))]]
    idx = grid(m, rings, wrap_j=True, flat=True)
    cap(m, list(reversed(idx[0])), True)


def build_ShardCluster():
    m = Mesh()
    rnd = Rand(23)
    for q in range(11):
        a = TAU * q / 11 + rnd.range(-0.2, 0.2)
        e = rnd.range(-0.6, 0.7)
        d = (cos(a) * cos(e), sin(e), sin(a) * cos(e))
        L = rnd.range(0.22, 0.36)
        dist = rnd.range(0.1, 0.5 - L / 2)
        _shard(m, mul(d, dist + L / 2 - 0.05), d, L, rnd.range(0.035, 0.06), rnd)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0)}, symmetric=False, outline=0.008,
                   uv=False, family='shard', flat=True,
                   archetypes='NOVA, BLINK, CAGE shatter, Freeze break (shard bursts frozen mid-explosion)',
                   notes='Eleven angular shards radiating from the centre, points outward.', scale='diameter')


def build_Shard():
    m = Mesh()
    rnd = Rand(29)
    _shard(m, (0.0, 0.0, 0.0), (0.0, 1.0, 0.0), 1.0, 0.13, rnd, blunt=0.35)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'centre': (0.0, 0.0, 0.0), 'tip': (0.0, 0.5, 0.0)},
                   symmetric=False, outline=0.010, uv=False, family='shard', flat=True,
                   archetypes='BARRAGE, RAIN, BLINK, METEOR debris (single flying shards, glass or crystal fragments)',
                   notes='One irregular pointed shard along +Y with a broken back end.', scale='length = Y')


def build_GlassPane():
    m = Mesh()
    W, H, D = 0.8, 1.0, 0.026
    cbox(m, (0.0, H / 2, 0.0), (W / 2 - 0.03, H / 2 - 0.03, D / 2), 0.004)
    f = 0.035
    for cx, cy, hx, hy in ((0.0, f / 2, W / 2, f / 2), (0.0, H - f / 2, W / 2, f / 2),
                           (-W / 2 + f / 2, H / 2, f / 2, H / 2 - f), (W / 2 - f / 2, H / 2, f / 2, H / 2 - f)):
        cbox(m, (cx, cy, 0.0), (hx, hy, D), 0.012)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'hingeL': (-W / 2, 0.0, 0.0),
                                                   'hingeR': (W / 2, 0.0, 0.0), 'top': (0.0, H, 0.0)},
                   symmetric=False, outline=0.008, uv=False, family='pane', flat=True,
                   archetypes='WALL, CAGE, TIME, BLINK (mirror panes, force panes, hard-light walls, lens walls)',
                   notes='Upright pane in the XY plane with a raised frame; pivot at its bottom edge. Glass material in the centre reads as a mirror.',
                   scale='height = Y, width = X')


def _fist(m):
    cbox(m, (0.0, 0.0, 0.05), (0.26, 0.19, 0.2), 0.06)
    for q, x in enumerate((-0.18, -0.06, 0.06, 0.18)):
        dz = -0.01 if q in (1, 2) else 0.015
        cbox(m, (x, 0.07, -0.2 + dz), (0.056, 0.095, 0.085), 0.03, rot=lambda p: rot_x(p, 0.12))
        cbox(m, (x, -0.1, -0.17 + dz), (0.052, 0.075, 0.075), 0.028, rot=lambda p: rot_x(p, -0.35))
    cbox(m, (-0.27, -0.07, -0.1), (0.06, 0.065, 0.13), 0.03, rot=lambda p: rot_y(p, 0.45))
    cbox(m, (0.0, -0.01, 0.34), (0.17, 0.145, 0.14), 0.05)
    return {'wrist': (0.0, 0.0, 0.48), 'knuckles': (0.0, 0.07, -0.29), 'centre': (0.0, 0.0, 0.0)}


def build_FistGiant():
    m = Mesh()
    a = _fist(m)
    return m, dict(pivot=a['wrist'], anchors=a, symmetric=False, outline=0.012, uv=False, family='limb', flat=True,
                   archetypes='STAMP, RUSH, METEOR, COLOSSUS (giant spectral or stone fists, punching hands)',
                   notes='Blocky clenched fist, knuckles toward -Z; pivot at the wrist end (+Z). See FistGiantBrick for the studded build.',
                   scale='length = Z')


def build_FeatherBlade():
    m = Mesh()
    def half_width(v, right):
        w = 0.21 * sin(pi * min(max(v, 0.0), 1.0) ** 0.75) ** 0.65
        if right:
            w *= 1 - 0.22 * max(0.0, sin(TAU * 5.5 * v)) ** 2 * smooth(v / 0.2)
        else:
            w *= 0.62
        return w
    def P(s, v):
        right = s >= 0.5
        x = (s - 0.5) * 2 * half_width(v, right)
        bend = 0.1 * v * v
        z = -0.06 * sin(pi * v) + 0.035 * ((2 * s - 1) ** 2)
        return (x + bend, v, z)
    def T(s, v):
        return (0.022 * (1 - abs(2 * s - 1) ** 1.5) + 0.003) * (1 - 0.6 * v)
    thick_sheet(m, P, T, 13, 30)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'root': (0.0, 0.0, 0.0), 'tip': (0.1, 1.0, 0.0)},
                   symmetric=False, outline=0.010, uv=True, family='feather',
                   archetypes='WAVE, SPIN, DIVE, COLOSSUS wings (feather-shaped flames, wing sweeps, feather curtains)',
                   notes='Flat feather vane facing -Z, rising from its root at the pivot along +Y and bending to +X, with barb notches on the +X edge. Fan several for a wing.',
                   scale='length = Y')


def build_Tentacle():
    m = Mesh()
    n = 50
    path = []
    for i in range(n):
        t = i / (n - 1)
        x = 0.12 * sin(pi * t * 1.4) + 0.12 * smooth((t - 0.75) / 0.25) * 1.2
        z = -0.06 * sin(pi * t)
        path.append((x, t, z))
    def sec(i, t):
        if i == n - 1:
            return []
        r = 0.085 * (1 - t) ** 0.85 + 0.006
        r *= 1 + 0.06 * sin(TAU * 9 * t)
        return circle2(10, r)
    sweep(m, path, sec)
    return m, dict(pivot=(0.0, 0.0, 0.0), anchors={'base': (0.0, 0.0, 0.0), 'tip': path[-1]}, symmetric=False,
                   outline=0.010, uv=True, family='tentacle',
                   archetypes='ERUPT, STAMP, COLOSSUS, VORTEX (tentacles, vines, hydra necks, ink arms)',
                   notes='S-curved ringed tentacle from its base at the pivot up +Y, tip curling to +X.', scale='length = Y')


# ---------------------------------------------------------------- studded brick pieces (law 9)
B_STUD_R, B_STUD_H = 0.3, 0.2


def _studs_grid(m, nx, nz, top_y, pitch=1.0, cx=0.0, cz=0.0):
    for a in range(nx):
        for b in range(nz):
            x = cx + (a - (nx - 1) / 2) * pitch
            z = cz + (b - (nz - 1) / 2) * pitch
            stud(m, (x, top_y, z), (0.0, 1.0, 0.0), B_STUD_R, B_STUD_H)


def _brick_info(notes, archetypes, scale, anchors=None, pivot=(0.0, 0.0, 0.0)):
    return dict(pivot=pivot, anchors=anchors or {'centre': pivot}, symmetric=False, outline=0.008, uv=False,
                family='brick', kind='brick', flat=True, archetypes=archetypes, notes=notes, scale=scale)


def build_BrickStudSlab():
    m = Mesh()
    cbox(m, (0.0, 0.0, 0.0), (2.0, 0.3, 2.0), 0.06)
    _studs_grid(m, 4, 4, 0.3)
    return m, _brick_info('4 x 4 stud floor slab, studs up. Pivot at the slab centre.',
                          'STAMP, METEOR, FISSURE, WALL (thrown and lifted floor slabs, flipped tiles)', 'width = X')


def build_Brick2x4():
    m = Mesh()
    cbox(m, (0.0, 0.0, 0.0), (1.0, 0.6, 2.0), 0.05)
    _studs_grid(m, 2, 4, 0.6)
    return m, _brick_info('Classic 2 x 4 brick, studs up.', 'debris, constructs, BARRAGE, CAGE (bricks, arches, walls built in seconds)',
                          'length = Z')


def build_BrickPlate():
    m = Mesh()
    cbox(m, (0.0, 0.0, 0.0), (1.0, 0.2, 1.0), 0.04)
    _studs_grid(m, 2, 2, 0.2)
    return m, _brick_info('2 x 2 plate, one third of a brick tall, studs up.', 'debris, armour plates, NOVA plate rings',
                          'width = X')


def build_BrickChunk():
    m = Mesh()
    cbox(m, (0.0, 0.0, 0.0), (1.5, 0.6, 1.0), 0.07)
    start = len(m.f)
    cbox(m, (0.9, 0.85, 0.2), (0.6, 0.25, 0.65), 0.06, rot=lambda p: rot_z(rot_x(p, 0.18), -0.22))
    cbox(m, (-0.8, 0.82, -0.25), (0.55, 0.22, 0.5), 0.06, rot=lambda p: rot_z(p, 0.3))
    _studs_grid(m, 1, 2, 0.6, pitch=1.0, cx=0.0, cz=0.0)
    add_studs(m, 1.0, B_STUD_R, B_STUD_H, min_up=0.75, faces=list(range(start, len(m.f))))
    return m, _brick_info('Broken brick chunk: a base block with two tilted slabs sheared on top, studs on the up faces.',
                          'debris (14-30 pieces per Heavy/Ultimate), METEOR rubble, crater fill', 'width = X')


def build_StudCluster():
    m = Mesh()
    rnd = Rand(31)
    for q in range(6):
        a = TAU * q / 6 + rnd.range(-0.3, 0.3)
        r = rnd.range(0.25, 0.6)
        c = (r * cos(a) * 1.2, rnd.range(-0.25, 0.25), r * sin(a))
        nrm = norm((rnd.range(-0.7, 0.7), 1.0, rnd.range(-0.7, 0.7)))
        stud(m, c, nrm, B_STUD_R, 0.26, k=12, flat=False)
    return m, _brick_info('Six loose studs tumbling at different tilts.', 'debris sprinkles, Launch brick follow-ups, stud craters',
                          'width = X')


def build_BrickWall():
    m = Mesh()
    for row in range(3):
        y = 0.5 + row * 1.0
        off = 0.0 if row % 2 == 0 else 1.0
        x = -3.0 + off
        while x < 3.0 - 1e-6:
            w = min(2.0, 3.0 - x)
            cbox(m, (x + w / 2, y, 0.0), (w / 2 - 0.05, 0.47, 0.5), 0.05)
            x += w
        if row % 2 == 1:
            cbox(m, (-2.5, y, 0.0), (0.45, 0.47, 0.5), 0.05)
    for q, x in enumerate((-2.2, 0.0, 2.2)):
        cbox(m, (x, 3.4, 0.0), (0.6, 0.4, 0.5), 0.05)
        _studs_grid(m, 1, 1, 3.8, cx=x - 0.25)
        _studs_grid(m, 1, 1, 3.8, cx=x + 0.25)
    for x in (-1.1, 1.1):
        _studs_grid(m, 1, 1, 3.0, cx=x)
    return m, _brick_info('Battlement wall segment: three staggered brick courses and three studded merlons. Pivot at the floor centre.',
                          'WALL, CAGE, TOTEM, Guard constructs (battlements, toppling walls, fortress sections)',
                          'width = X, height = Y', anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 3.8, 0.0)})


def build_CraterRim():
    m = Mesh()
    rnd = Rand(37)
    start = 0
    for q in range(14):
        a = TAU * q / 14 + rnd.range(-0.08, 0.08)
        tilt = rnd.range(0.45, 0.95)
        hx, hy, hz = rnd.range(0.7, 0.95), 0.24, rnd.range(0.48, 0.7)
        r = 2.0 + rnd.range(-0.1, 0.15)
        c = (r * cos(a), hz * sin(tilt) * 0.9 + 0.05, r * sin(a))
        def rot(p, a=a, tilt=tilt):
            p = rot_z(p, tilt)           # raise the outer edge; the old top face turns toward the crater
            return rot_y(p, -a)
        cbox(m, c, (hz, hy, hx), 0.04, rot=rot)
    add_studs(m, 0.55, 0.16, 0.1, min_up=0.35)
    return m, _brick_info('Ring of fourteen broken studded slabs leaning outward around a crater. Pivot at floor centre.',
                          'METEOR, LEAP, STAMP, Ultimate debris (the raised crater rim)', 'diameter = X/Z')


def build_HexColumns():
    m = Mesh()
    rnd = Rand(41)
    cells = [(0.0, 0.0)] + [(0.92 * cos(TAU * q / 6 + pi / 6), 0.92 * sin(TAU * q / 6 + pi / 6)) for q in range(6)]
    tops = []
    for q, (x, z) in enumerate(cells):
        h = 3.0 if q == 0 else rnd.range(1.2, 2.6)
        base = [(x + 0.48 * cos(TAU * s / 6), 0.0, z + 0.48 * sin(TAU * s / 6)) for s in range(6)]
        top = [(x + 0.48 * cos(TAU * s / 6), h, z + 0.48 * sin(TAU * s / 6)) for s in range(6)]
        prism(m, None, None, base, top, flat=True)
        stud(m, (x, h, z), (0.0, 1.0, 0.0), B_STUD_R, B_STUD_H)
    return m, _brick_info('Seven basalt hex columns of mixed height, one stud on each top. Pivot at the floor centre.',
                          'FISSURE, PILLAR, STAMP (basalt organ rows, stone fists of columns, mountain strata)',
                          'height = Y', anchors={'base': (0.0, 0.0, 0.0), 'top': (0.0, 3.0, 0.0)})


def build_ChevronSlabs():
    m = Mesh()
    slabs = [(0.0, -1.6, 0.0, 2.2), (-1.2, -0.6, 0.6, 1.9), (1.2, -0.6, -0.6, 1.9), (-2.3, 0.5, 0.75, 1.5), (2.3, 0.5, -0.75, 1.5)]
    start = 0
    for x, z, yaw, h in slabs:
        tilt = math.radians(52)
        def rot(p, yaw=yaw, tilt=tilt):
            p = rot_x(p, -tilt)
            return rot_y(p, yaw)
        c = (x, h * 0.5 * sin(tilt) * 0.95, z)
        cbox(m, c, (0.75, 0.16, h * 0.55), 0.04, rot=rot)
    add_studs(m, 0.62, 0.17, 0.11, min_up=0.5)
    return m, _brick_info('Five ruptured floor slabs in a chevron pointing to -Z, studs on their old top faces.',
                          'FISSURE, WAVE, STAMP (chevron slabs, ridges thrown up along a lane)', 'width = X',
                          anchors={'base': (0.0, 0.0, 0.0), 'tip': (0.0, 0.0, -2.2)})


def build_FistGiantBrick():
    m = Mesh()
    a = _fist(m)
    add_studs(m, 0.1, 0.03, 0.022, min_up=0.85)
    info = _brick_info('Studded build of FistGiant (identical size and pivot) for stone and brick fists.',
                       'STAMP, RUSH, COLOSSUS (summoned stone or brick fists)', 'length = Z', anchors=a, pivot=a['wrist'])
    info['outline'] = 0.012
    return m, info


ORDER = [
    'CrescentThin', 'CrescentThick', 'CrescentNested', 'WaveFront', 'WaveCurl',
    'BladeSickle', 'ClawCut3', 'CutX', 'CutLine',
    'ConeShock', 'ConeRings', 'ConeSpeed', 'BeamCylinder', 'RingTorus',
    'FunnelTornado', 'FunnelBands', 'HelixRibbon', 'HelixCoil',
    'DomeHex', 'DomeSmooth', 'DomeScallop', 'SphereShell', 'SphereHex',
    'ShockDisc', 'RingWall', 'DiscRipple', 'SpiralDisc', 'SigilRing',
    'PillarColumn', 'SpikeCluster', 'SpikeSingle', 'BoltStrip', 'BoltFork',
    'WindLines', 'StreakSheaf', 'StarBurst', 'CrackPlane', 'ShardCluster', 'Shard', 'GlassPane',
    'FistGiant', 'FeatherBlade', 'Tentacle',
    'BrickStudSlab', 'Brick2x4', 'BrickPlate', 'BrickChunk', 'StudCluster', 'BrickWall',
    'CraterRim', 'HexColumns', 'ChevronSlabs', 'FistGiantBrick',
]


def build(name):
    m, info = globals()['build_' + name]()
    info.setdefault('kind', 'energy')
    info.setdefault('flat', False)
    return m, info
