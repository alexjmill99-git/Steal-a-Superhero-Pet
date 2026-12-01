"""Foot-height sweeps for the travel gait and the recovery pose, on the game-frame rig arrays from
`blender_ops.py rigdump` (stage.py gait builds them). Pure numpy, so a key search takes seconds.

Posing follows the runtime: each bone's [pitch, yaw, roll] (CFrame.Angles, X*Y*Z, degrees) turns it about
its own head in its parent's frame, children inherit; skin is linear blend. Heights are studs relative
to each foot's own rest height (the lowest vertex the foot bone dominates).

Kinds replicate their BodyPlanKinds module's limb maths (no springs, travel weight 1):
  quadruped_jointed  (from template-check/gaitsim.py; b03)   feet FrontPaw{S}, HindPaw{S}
  sprawler           (from S16/S23 gait_sweep.py; b03-b04)    feet FrontPaw{S}, HindPaw{S}
  hexapod            (from S37 gait_foot.py; b05)            feet Blade{S}|Forearm{S}, MidLower{S}, HindLower{S}
A kind without a replica can still check its recovery pose (any kind).

Rule of thumb from the batches (quadruped b03): swinging feet clear +0.04, planted feet stay within
-0.03..+0.08 of their rest height.
"""
import json, math, random
import numpy as np


def rot(p, y, r):
    p, y, r = (math.radians(v) for v in (p, y, r))
    cx, sx, cy, sy, cz, sz = math.cos(p), math.sin(p), math.cos(y), math.sin(y), math.cos(r), math.sin(r)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return X @ Y @ Z


class Rig:
    def __init__(self, path):
        z = np.load(path)
        self.V, self.W, self.H, self.P = z["V"], z["W"], z["H"], z["P"]
        self.names = [str(n) for n in z["names"]]
        self.dom = self.W.argmax(1)
        self.floor = self.V[:, 1].min()

    def owned(self, bone):
        return np.where(self.dom == self.names.index(bone))[0] if bone in self.names else np.array([], int)

    def heights(self, pose, sets, body_offset=(0, 0, 0)):
        """pose {bone: (p, y, r)}; sets {label: vertex indices}; returns lowest y per set (studs)."""
        n = len(self.names); Q = [None] * n; T = [None] * n
        for i, name in enumerate(self.names):
            p = self.P[i]
            if p >= 0:
                Qp, pos = Q[p], T[p] + Q[p] @ (self.H[i] - self.H[p])
            else:
                Qp, pos = np.eye(3), self.H[i].copy()
            if name == "Body":
                pos = pos + np.asarray(body_offset, float)
            Q[i] = Qp @ rot(*pose.get(name, (0, 0, 0))); T[i] = pos
        out = {}
        for lab, idx in sets.items():
            if not len(idx): continue
            Vs, Ws = self.V[idx], self.W[idx]; acc = np.zeros(len(idx))
            for i in np.nonzero(Ws.sum(0))[0]:
                acc += Ws[:, i] * (T[i][1] + (Vs - self.H[i]) @ Q[i][1])
            out[lab] = float(acc.min())
        return out


# ------------------------------------------------------------------ kinds: frames(g, bob, N) -> [(pose, offset, swing{foot: bool|None})]
def qj_angles(g, phase):
    c, s = math.cos(phase), math.sin(phase); out = {}
    for side in "LR":
        sgn = 1 if side == "L" else -1
        fl, hl = max(0, c * sgn), max(0, -c * sgn)
        fp = max(0, -s * sgn) * max(0, -c * sgn); hp = max(0, s * sgn) * max(0, c * sgn)
        fu = g["front_swing_deg"] * s * sgn; hu = -g["hind_swing_deg"] * s * sgn
        fs = 1 - max(0, c * sgn); hs = 1 - max(0, -c * sgn); flat = g.get("paw_flat", 0)
        low_f = g["front_lower_flex_deg"] * fl - g.get("front_stance_comp", 0) * fu * fs
        low_h = g["hind_lower_flex_deg"] * hl - g.get("hind_stance_comp", 0) * hu * hs
        out["Front" + side] = fu; out["Hind" + side] = hu
        out["FrontLower" + side] = low_f; out["HindLower" + side] = low_h
        out["FrontPaw" + side] = g["front_paw_flex_deg"] * fl + g["front_toe_off_deg"] * fp - flat * (fu + low_f) * fs
        out["HindPaw" + side] = g["hind_paw_flex_deg"] * hl + g["hind_toe_off_deg"] * hp - flat * (hu + low_h) * hs
    return out


def qj_frames(g, bob, N):
    for k in range(N):
        ph = 2 * math.pi * k / N; c = math.cos(ph)
        pose = {b: (a, 0, 0) for b, a in qj_angles(g, ph).items()}
        sw = {}
        for f in ("FrontPawL", "FrontPawR", "HindPawL", "HindPawR"):
            sgn = 1 if f.endswith("L") else -1
            v = c * sgn if f.startswith("Front") else -c * sgn
            sw[f] = True if v > 0.15 else (False if v < -0.15 else None)
        yield pose, (0, bob * abs(math.sin(ph)), 0), sw


def sprawler_frames(g, bob, N):
    for k in range(N):
        ph = 2 * math.pi * k / N; s, c = math.sin(ph), math.cos(ph)
        pelvis = g["pelvis_yaw_deg"] * s; chest = -g["chest_yaw_deg"] * s; roll = g["trunk_roll_deg"] * c
        pose = {"Body": (0, pelvis, roll), "Chest": (0, chest - pelvis, -roll * 0.6)}; sw = {}
        for side in "LR":
            m = 1 if side == "L" else -1
            for pre, fwd, swing, key in (("Front", s * m, max(0, c * m), "front"), ("Hind", -s * m, max(0, -c * m), "hind")):
                yaw = -g[key + "_swing_deg"] * fwd; lift = -g[key + "_lift_deg"] * swing; tuck = g[key + "_lower_tuck_deg"] * swing
                push = max(0, -fwd) * (1 - swing)
                pose[pre + side] = (0, m * yaw, m * lift)
                pose[pre + "Lower" + side] = (0, 0, m * tuck)
                pose[pre + "Paw" + side] = (-g["toe_off_deg"] * push, -m * yaw * 0.5, -m * g["paw_level"] * (lift + tuck))
                sw[pre + "Paw" + side] = swing > 0.35
        yield pose, (0, -bob * abs(c), 0), sw


HEX_TRIP = {"ArmL", "MidR", "HindL"}


def hex_step(u, duty):
    if u < duty: return 1 - 2 * (u / duty), 0.0
    s = (u - duty) / (1 - duty); sm = s * s * (3 - 2 * s)
    return -1 + 2 * sm, math.sin(math.pi * s)


def hexapod_frames(g, bob, N, f=1.0):
    swing = g.get("leg_swing_deg", 22); lift = g.get("leg_lift_deg", 18); fold = g.get("lower_counter", 0.6)
    duty = g.get("duty", 0.5); pitch = g.get("travel_pitch_deg", -4); roll_k = g.get("stride_roll_deg", 3)
    ss = g.get("swing_scale", {}); raptorial = g.get("raptorial", True)
    for i in range(N):
        ph = 2 * math.pi * i / N
        b_off = bob * (0.5 - 0.5 * math.cos(2 * ph))
        pose = {"Body": (pitch * f, 0, roll_k * math.sin(ph) * f)}; sw = {}
        for b in ("Arm", "Mid", "Hind"):
            for s in "LR":
                u = (ph / (2 * math.pi) + (0 if (b + s) in HEX_TRIP else 0.5)) % 1
                foot = {"Arm": "Blade", "Mid": "MidLower", "Hind": "HindLower"}[b] + s
                sw[foot] = u >= duty
                if b == "Arm" and raptorial: continue
                m = 1 if s == "L" else -1
                pos, up = hex_step(u, duty)
                yaw = -swing * pos * ss.get(b, 1) * f; rl = -lift * up * f
                pose[b + s] = (0, m * yaw, m * rl)
                pose[("Forearm" + s) if b == "Arm" else (b + "Lower" + s)] = (0, 0, -m * fold * rl)
        yield pose, (0, -b_off, 0), sw


KINDS = {"quadruped_jointed": (qj_frames, ["FrontPawL", "FrontPawR", "HindPawL", "HindPawR"]),
         "sprawler": (sprawler_frames, ["FrontPawL", "FrontPawR", "HindPawL", "HindPawR"]),
         "hexapod": (hexapod_frames, ["BladeL", "BladeR", "MidLowerL", "MidLowerR", "HindLowerL", "HindLowerR"])}


def gait_params(kind, motion):
    return {"quadruped_jointed": motion.get("gait"), "sprawler": motion.get("sprawl"), "hexapod": motion.get("tripod")}.get(kind)


def measure(rig, kind, g, bob, N=48):
    frames, feet = KINDS[kind]
    sets = {f: rig.owned(f) for f in feet}
    rest = rig.heights({}, sets)
    res = {f: {"sw": [], "st": []} for f in rest}
    for pose, off, sw in frames(g, bob, N):
        h = rig.heights(pose, sets, off)
        for f, v in h.items():
            if sw.get(f) is True: res[f]["sw"].append(v - rest[f])
            elif sw.get(f) is False: res[f]["st"].append(v - rest[f])
    r3 = lambda x: round(x, 3)
    return {f: {"swing_min": r3(min(r["sw"])) if r["sw"] else None, "swing_max": r3(max(r["sw"])) if r["sw"] else None,
                "stance_min": r3(min(r["st"])) if r["st"] else None, "stance_max": r3(max(r["st"])) if r["st"] else None}
            for f, r in res.items()}


def recovery(rig, motion, feet=None):
    """Recovery pose at both breath extremes: each foot's height above the floor and the lowest non-foot vertex."""
    r = motion["recovery"]; pose = {}
    for key, v in r.get("pose", {}).items():
        for n in ([key.replace("{S}", s) for s in "LR"] if "{S}" in key else [key]):
            m = -1 if n.endswith("R") and n[:-1] + "L" in rig.names else 1
            pose[n] = (v[0], v[1] * m, v[2] * m)
    feet = feet or [n for n in rig.names if any(t in n for t in ("Paw", "Foot", "Blade", "Hoof"))]
    sets = {f: rig.owned(f) for f in feet}
    others = np.setdiff1d(np.arange(len(rig.V)), np.concatenate([s for s in sets.values()] or [np.array([], int)]))
    sets["~body"] = others
    out = {}
    for br in (-1, 1):
        drop = -r.get("body_drop", 0) + br * r.get("breath_amp", 0)
        h = rig.heights(pose, sets, (0, drop, 0))
        out["breath_out" if br < 0 else "breath_in"] = {k: round(float(v - rig.floor), 3) for k, v in h.items()}
    return out


SEARCH_STEPS = dict(lower_flex_deg=(10, -60, 60), paw_flex_deg=(8, -40, 40), toe_off_deg=(6, -24, 24), stance_comp=(0.4, 0, 2.4))


def search_qj(rig, g0, bob, swing_clear=0.04, stance_lo=-0.03, stance_hi=0.08, seed=1):
    """Coordinate search of the quadruped_jointed lower / paw / toe-off / stance keys (S21 gait_sweep.py),
    per end, from the given keys plus 8 random starts."""
    locked = {"hind_lower_flex_deg": 0, "hind_stance_comp": 0} if "HindLowerL" not in rig.names else {}
    _, feet = KINDS["quadruped_jointed"]

    def score(g, end):
        m = {f: v for f, v in measure(rig, "quadruped_jointed", g, bob, 24).items() if f.startswith(end)}
        pen = 0
        for v in m.values():
            pen += 6 * max(0, swing_clear - v["swing_min"]) + 8 * max(0, stance_lo - v["stance_min"]) \
                + 3 * max(0, v["stance_max"] - stance_hi) + 1.0 * max(0, v["swing_max"] - 0.6)
        low = end.lower()
        return pen + 0.004 * sum(abs(g[f"{low}_{k}"]) for k in ("lower_flex_deg", "paw_flex_deg", "toe_off_deg")) \
            + 0.05 * abs(g[f"{low}_stance_comp"])
    out = {**g0, **locked}; best_scores = {}
    for end in ("Front", "Hind"):
        low = end.lower(); best = None
        keys = {k: v for k, v in SEARCH_STEPS.items() if f"{low}_{k}" not in locked}
        random.seed(seed)
        starts = [dict(out)] + [{**out, **{f"{low}_{k}": random.choice(np.arange(v[1], v[2] + 1e-6, v[0])).item() for k, v in keys.items()}} for _ in range(8)]
        for g in starts:
            cur = score(g, end); scale = 1.0
            while scale >= 0.25:
                improved = False
                for k, v in keys.items():
                    for d in (v[0] * scale, -v[0] * scale):
                        cand = dict(g); key = f"{low}_{k}"; cand[key] = round(min(v[2], max(v[1], cand[key] + d)), 3)
                        s = score(cand, end)
                        if s < cur - 1e-3:
                            g, cur, improved = cand, s, True; break
                if not improved: scale /= 2
            if best is None or cur < best[0]: best = (cur, g)
        out.update({k: v for k, v in best[1].items() if k.startswith(low)}); best_scores[end] = round(best[0], 3)
    return out, locked, best_scores
