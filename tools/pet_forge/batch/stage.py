"""One command per batch stage for a pet, driven by its settings file. Prints a short summary; the full
reports go to disk next to the outputs. Replaces the per-pet helper scripts of batches b03-b05.

python tools/pet_forge/batch/stage.py <command> <ID> [options]      (re-runs itself under uv when numpy is missing)

S2 mesh QA
  unzip   <zip> <empty dir>                 extract a Tripo download, refusing paths that leave the folder
  glb     <in.fbx> <out.glb>                FBX to GLB
  mesh    <ID> --glb M [--views D] [--limbs F]
                                            silhouette_qa.py + clay limb renders + foot slices into <glb dir>/qa;
                                            with --limbs (your by-eye count file) also runs gate.py mesh
  stray   <ID> --src FBX [--dst F] [--max-verts 8] [--expect 1]
                                            delete detached sliver parts (owner ruling 1 Dec), verify the rest
S4 texture, studs, rig
  init    <ID> --work DIR --fit y=8.0 [--front +X] [--local-content X] [--batch b05 --worker ID] [--force]
                                            fill the path and size boilerplate of game/studs/rig (finds the FBX and
                                            Tripo basecolor under DIR), read the surface, write studs_per_unit
  settings <ID> merge FRAGMENT.json | show [key ...]
                                            deep-merge your judgment blocks (colour rules, sockets, anchors,
                                            regions, rig.fixes, motion) into the settings file in canonical order
  surface <ID> [--src FBX]                  re-read the surface npz pair (native + front-at-low-Y bake frame)
  studs   <ID> [--out D]                    bake_studs.py
  fix     <ID> [--out D]                    apply rig.fixes (free weight/pivot fixes) rig.tripo_rigged_raw -> rig.tripo_rigged
  rig     <ID> [--out D] [--gate] [--no-fix]
                                            fix chain (if rig.fixes) + convert_rig.py + deform (template and casts)
                                            [+ gate.py rig]; explains any pose over the limits by bone pair
  deform  <ID> [--out D] [--only template|casts] [--poses F] [--explain]
S5 motion
  gait    <ID> [--bob B] [--set k=v ...] [--search] [--write]
                                            foot heights of the settings gait over the cycle and the recovery pose
                                            (quadruped_jointed, sprawler, hexapod; recovery for any kind)
Reviews
  views   <ID> [--plain] [--src M]          six textured EEVEE renders (stud maps; --plain = Tripo basecolor)
  weights <ID> [--src M] [--groups F]       dominant-bone colour renders of the game rig
  gaps    <ID> [--glb M] [--res 420]        see-through rays and open boundary loops
S6/S7
  contact <ID> [--play D]                   contact sheet from the saved Play phases (move, recovery, casts)

Common: --settings PATH (default tools/pet_forge/batch/settings/<ID>.json), PET_FORGE_REPO to use another
checkout's settings and tools, BLENDER for the Blender executable.
"""
import argparse, json, os, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent))
try:
    import numpy as np  # noqa: F401
except ImportError:
    if os.environ.get("PF_REEXEC"):
        sys.exit("numpy missing")
    os.environ["PF_REEXEC"] = "1"
    sys.exit(subprocess.call(["uv", "run", "-q", "--with", "numpy", "--with", "pillow", "--with", "opencv-python-headless",
                              "python", "-I", __file__, *sys.argv[1:]]))
import pf  # noqa: E402

P99_MAX, EDGES_MAX = 1.7, 2.0  # gate.py rig limits
AXIS_BAKE = {"x": 0, "z": 1, "y": 2}  # game fit axis -> axis of the bake frame (front at low Y, Z up)


# ---------------------------------------------------------------- helpers
def S(a):
    return pf.load_settings(a.id, a.settings)


def run_py(args, ok=(0,)):
    r = subprocess.run([sys.executable, *map(str, args)], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode not in ok:
        sys.exit(f"FAIL {Path(str(args[0])).name}\n" + "\n".join((r.stdout + r.stderr).strip().splitlines()[-15:]))
    return r


def gate_line(r):
    try:
        v = json.loads(r.stdout)
        print(f"GATE {v.get('stage')} {v.get('verdict')}  fails {v.get('fails')}  deviations {v.get('deviations')}")
    except ValueError:
        print("GATE", (r.stdout or r.stderr).strip()[-400:])


def deep_merge(a, b):
    for k, v in b.items():
        if isinstance(v, dict) and isinstance(a.get(k), dict) and not k.endswith("pose") and k not in ("windup", "follow"):
            deep_merge(a[k], v)
        else:
            a[k] = v
    return a


# ---------------------------------------------------------------- S2
def cmd_unzip(a):
    out = Path(a.rest[0]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    assert not any(out.iterdir()), "out dir must be empty"
    z = zipfile.ZipFile(a.id)
    for i in z.infolist():
        p = PurePosixPath(i.filename.replace("\\", "/"))
        assert not p.is_absolute() and ".." not in p.parts and ":" not in i.filename, i.filename
    z.extractall(out)
    print(f"UNZIP {len(z.infolist())} files -> {out}: " + ", ".join(i.filename for i in z.infolist()[:6]))


def cmd_glb(a):
    r = pf.ops("glb", a.id, a.rest[0])
    print("GLB", r["out"], [(m["name"], m["verts"], m["faces"]) for m in r["meshes"]])


def cmd_mesh(a):
    s = S(a); glb = Path(a.glb)
    qa = Path(a.out) if a.out else glb.parent / "qa"
    views = Path(a.views) if a.views else pf.WORK / a.id / "kit" / "views"
    cmd = [pf.blender(), "-b", "--factory-startup", "--python-exit-code", "2", "-P", str(pf.REPO / "tools/pet_forge/silhouette_qa.py"),
           "--", str(glb), str(views), str(qa)]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    (qa / "silhouette.log").write_text(r.stdout[-20000:] + r.stderr[-5000:], encoding="utf-8")
    if not (qa / "silhouette-qa.json").exists():
        sys.exit("FAIL silhouette_qa.py wrote no report\n" + "\n".join((r.stdout + r.stderr).splitlines()[-12:]))
    q = json.loads((qa / "silhouette-qa.json").read_text())
    print("SILHOUETTE " + "  ".join(f"{v} {q[v]['iou']:.3f}/ar{q[v].get('aspect_error', 0):.3f}" for v in ("front", "left", "back", "right") if v in q)
          + f"  parts {q.get('mesh_parts', [])[:4]}  gate {'pass' if q.get('gate', {}).get('pass') else 'FAILED ' + str(q.get('gate', {}).get('failed'))}")
    front = (s.get("rig") or {}).get("blender_front", a.front)
    c = pf.ops("clay", glb, qa, front)
    print("CLAY " + "  ".join(f"{k} {v['components']} parts {v['largest'][:5]}" for k, v in c.items())
          + f"\n  renders {qa}/clay-limb-*.png: count every limb vs the card, then write {qa}/limb-check.json")
    if a.limbs:
        g = run_py([pf.BATCH / "gate.py", "mesh", "--id", a.id, "--qa", qa / "silhouette-qa.json", "--limbs", a.limbs] + (["--no-ledger"] if a.no_ledger else []), ok=(0, 2))
        gate_line(g)


def cmd_stray(a):
    src = Path(a.src); dst = Path(a.dst) if a.dst else src.parent.parent / "source" / f"{pf.load_settings(a.id, a.settings)['name']}-source-nostray{src.suffix}"
    dst.parent.mkdir(parents=True, exist_ok=True)
    rep = dst.parent / "delete-stray.json"
    r = pf.ops("stray", src, dst, rep, a.max_verts, a.expect)
    print(f"STRAY removed {r['stray_vertices']} verts / {r['stray_faces']} faces; parts {r['parts_before']} -> {r['parts_after']}; "
          f"drift {r['drift']:.1e}\n  -> {dst} (set rig.source_fbx to it); report {rep}")


# ---------------------------------------------------------------- S4
def find_fbx(work):
    fb = sorted(p for p in Path(work).rglob("*.fbx") if "tripo-rig" not in p.parts and "source" not in p.parts)
    assert fb, f"no textured FBX under {work}"
    tex = sorted(fb[0].with_suffix(".fbm").glob("tripo_rgb_*")) if fb[0].with_suffix(".fbm").exists() else []
    return fb[0], (tex[0] if tex else None)


def cmd_init(a):
    s = S(a); W = Path(a.work).resolve(); name = s["name"]
    axis, fit = a.fit.split("="); fit = float(fit)
    fbx, tex = find_fbx(W)
    front = a.front
    setdef = (lambda d, k, v: d.__setitem__(k, v)) if a.force else (lambda d, k, v: d.setdefault(k, v))
    s["work"] = W.as_posix()
    if a.batch or a.worker:
        s.setdefault("batch", {}).update({k: v for k, v in (("batch", a.batch), ("worker", a.worker)) if v})
    rig = s.setdefault("rig", {})
    setdef(rig, "source_fbx", fbx.as_posix())
    src = Path(rig["source_fbx"])
    r = pf.ops("surface", src, W / "surface-native.npz", W / "surface-for-bake-yfront.npz", front)
    lo, hi = r["bake_min"], r["bake_max"]
    ext = [h - l for l, h in zip(lo, hi)]
    spu = round(fit / ext[AXIS_BAKE[axis]], 4)
    game = s.setdefault("game", {})
    game.update({"fit_axis": axis, "studs_per_unit": spu, "fit_studs": fit})
    st = s.setdefault("studs", {})
    for k, v in (("basecolor", tex.as_posix() if tex else None), ("surface", (W / "surface-for-bake-yfront.npz").as_posix()),
                 ("surface_note", f"stage.py surface: read_surface output rotated so the front (Blender {front}) sits at low Y; UVs unchanged."),
                 ("out", (W / "stud-finish").as_posix()), ("fit_axis_blender", AXIS_BAKE[axis]), ("fit_studs", fit), ("front", "low_y")):
        setdef(st, k, v)
    st["fit_studs"] = fit; st["fit_axis_blender"] = AXIS_BAKE[axis]
    for k, v in (("blender_front", front), ("rig_name", f"{name}Rig"), ("local_content", a.local_content),
                 ("tripo_rigged", (W / "tripo-rig" / f"{name}-tripo-rigged.fbx").as_posix()),
                 ("maps", {k: (W / "stud-finish" / f"{name}-{m}.png").as_posix() for k, m in (("Color", "BaseColor"), ("Normal", "Normal"), ("Roughness", "Roughness"))})):
        if v is not None: setdef(rig, k, v)
    rig["studs_per_unit"] = spu
    pf.save_settings(a.id, s, a.settings)
    size = [round(e * spu, 2) for e in ext]
    print(f"INIT {a.id} {name}: fbx {fbx.name}, basecolor {tex.name if tex else 'NOT FOUND (set studs.basecolor)'}\n"
          f"  studs_per_unit {spu}; size w {size[0]} x h {size[2]} x l {size[1]} studs; surface {r['triangles']} tris\n"
          f"  still yours to write (settings merge): game.fit_note/palette, studs.colour + studded|smooth, rig sockets/anchors/regions/fixes")


def cmd_settings(a):
    s = S(a)
    if a.rest and a.rest[0] == "merge":
        frag = json.loads(Path(a.rest[1]).read_text(encoding="utf-8"))
        deep_merge(s, frag)
        if isinstance(s.get("motion", {}).get("casts"), dict):
            s["casts"] = list(s["motion"]["casts"])
        s = pf.save_settings(a.id, s, a.settings)
        print(f"MERGED {', '.join(frag)} into {pf.settings_path(a.id, a.settings).name}; casts {s.get('casts')}")
    else:
        keys = a.rest[1:] if a.rest and a.rest[0] == "show" else []
        for k in keys or list(s):
            v = s
            for part in k.split("."): v = v.get(part) if isinstance(v, dict) else None
            print(f"{k}: {pf.short(v, 400) if keys else (list(v) if isinstance(v, dict) else pf.short(v, 90))}")


def cmd_surface(a):
    s = S(a); W = Path(s["work"])
    src = a.src or s["rig"]["source_fbx"]
    r = pf.ops("surface", src, W / "surface-native.npz", s["studs"]["surface"], s["rig"].get("blender_front", "+X"))
    print(f"SURFACE {r['triangles']} tris, bake frame min {r['bake_min']} max {r['bake_max']} -> {r['bake']}")


def cmd_studs(a):
    s = S(a)
    path = pf.settings_path(a.id, a.settings)
    r = run_py([pf.BATCH / "bake_studs.py", path] + ([a.out] if a.out else []))
    print("STUDS", r.stdout.strip().splitlines()[-1], "->", a.out or s["studs"]["out"])


def convert_mapping(s, glb, tmp):
    """convert_rig on an intermediate rigged file, for the Tripo->game bone mapping a fix needs."""
    t = json.loads(json.dumps(s)); t["rig"]["tripo_rigged"] = str(glb); t["rig"].pop("fixes", None)
    sp = Path(tmp) / "settings.json"; sp.write_text(json.dumps(t), encoding="utf-8")
    pf.run_blender(pf.BATCH / "convert_rig.py", [sp, Path(tmp) / "convert"])
    return json.loads((Path(tmp) / "convert" / "convert-report.json").read_text())["mapping"]


def cmd_fix(a, s=None):
    s = s or S(a); R = s["rig"]; fixes = R.get("fixes") or []
    if not fixes:
        print("FIX none (rig.fixes empty)"); return
    src = Path(R.get("tripo_rigged_raw") or sys.exit("FAIL rig.fixes needs rig.tripo_rigged_raw (Tripo's rigged file)"))
    final = Path(R["tripo_rigged"]) if not a.out else Path(a.out) / Path(R["tripo_rigged"]).name
    final.parent.mkdir(parents=True, exist_ok=True)
    cur = src
    with tempfile.TemporaryDirectory(dir=pf.WORK / a.id if (pf.WORK / a.id).exists() else None) as tmp:
        for i, f in enumerate(fixes):
            op = f["op"]; params = {k: v for k, v in f.items() if k not in ("op", "why", "note")}
            if op in ("smooth", "shells_to_bone"):
                params["mapping"] = convert_mapping(s, cur, tmp)
                params.setdefault("spu", R["studs_per_unit"]); params.setdefault("front", R.get("blender_front", "+X"))
                if op == "smooth" and "split" in params: params["split"].setdefault("spu", R["studs_per_unit"])
            pp = Path(tmp) / f"p{i}.json"; pp.write_text(json.dumps(params), encoding="utf-8")
            out = final if i == len(fixes) - 1 else final.with_name(f"{final.stem}-step{i + 1}-{op}.glb")
            rep = final.parent / f"fix{i + 1}-{op}-report.json"
            r = pf.ops("fix", op, cur, out, rep, pp)
            print(f"FIX {i + 1} {op}: {pf.short(r, 220)}")
            cur = out
    print(f"  -> {final}")


def deform_run(s, plan, glb, extremes, out):
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / "bodyplans").mkdir()
        shutil.copy2(pf.BATCH / "deform_check.py", Path(tmp) / "deform_check.py")
        (Path(tmp) / "bodyplans" / "species.json").write_text(json.dumps({**plan, "extremes": extremes}), encoding="utf-8")
        pf.run_blender(Path(tmp) / "deform_check.py", [glb, "species", out, s["rig"]["blender_front"], s["rig"]["studs_per_unit"]])
    return json.loads(Path(out).read_text())["poses"]


def cast_poses(M, bones):
    poses = []
    for name, c in M.get("casts", {}).items():
        poses += [{"name": f"{name} windup", "pose": pf.known(c.get("windup", {}), bones)},
                  {"name": f"{name} follow", "pose": pf.known(c.get("follow", {}), bones)}]
    if M.get("recovery", {}).get("pose"): poses.append({"name": "recovery", "pose": pf.known(M["recovery"]["pose"], bones)})
    if M.get("idle_accent", {}).get("pose"): poses.append({"name": "idle accent", "pose": pf.known(M["idle_accent"]["pose"], bones)})
    return poses


def cmd_deform(a, s=None):
    s = s or S(a); rd = pf.rig_dir(s, a.out); glb = pf.game_rig(s, a.out)
    plan = pf.bodyplan(s)
    bones = set(json.loads((rd / "convert-report.json").read_text())["joints"])
    runs = []
    if a.poses:
        runs.append(("deform-custom.json", [{"name": n, "pose": p} for n, p in json.loads(Path(a.poses).read_text()).items()]))
    else:
        if a.only in (None, "template"):
            runs.append(("deform.json", [{"name": e["name"], "pose": pf.known(e["pose"], bones)} for e in plan["extremes"]]))
        if a.only in (None, "casts") and s.get("motion"):
            runs.append(("deform-casts.json", cast_poses(s["motion"], bones)))
    over, files, ranked = [], [], []
    for fname, ex in runs:
        poses = deform_run(s, plan, glb, ex, rd / fname); files.append(rd / fname)
        worst = max(poses, key=lambda q: max(q["stretch_p99"] / P99_MAX, q["edges_beyond_50pct"] / EDGES_MAX))
        bad = [q for q in poses if q["stretch_p99"] > P99_MAX or q["edges_beyond_50pct"] > EDGES_MAX or q["missing_bones"]]
        flips = [f"{q['name']} {q['flipped_tris']}" for q in poses if q["flipped_tris"] > 0.005 * q["tris"]]
        print(f"DEFORM {fname}: {len(poses)} poses, worst {worst['name']} p99 {worst['stretch_p99']} / {worst['edges_beyond_50pct']}%"
              + (f"; OVER {[(q['name'], q['stretch_p99'], q['edges_beyond_50pct'], q['missing_bones']) for q in bad]}" if bad else "")
              + (f"; flipped>0.5%: {flips}" if flips else ""))
        over += [next(e for e in ex if e["name"] == q["name"]) for q in bad]
        ranked += [(max(q["stretch_p99"] / P99_MAX, q["edges_beyond_50pct"] / EDGES_MAX), next(e for e in ex if e["name"] == q["name"])) for q in poses]
    if over or a.explain:
        sel = over or [e for _, e in sorted(ranked, key=lambda r: -r[0])[:4]]  # else the four worst
        pp = rd / "explain-poses.json"; pp.write_text(json.dumps({e["name"]: e["pose"] for e in sel}), encoding="utf-8")
        r = pf.ops("explain", glb, pp, s["rig"]["blender_front"], s["rig"]["studs_per_unit"], rd / "deform-explain.json")
        for n, v in r.items():
            print(f"  EXPLAIN {n}: p99 {v['p99']} {v['pct']}% edges past 50% by bone pair {v['top']}")
    return files


def cmd_rig(a):
    s = S(a); R = s["rig"]
    if R.get("fixes") and not a.no_fix:
        cmd_fix(a, s)
    sp = pf.settings_path(a.id, a.settings)
    if a.out:  # convert against the fixed file written under --out
        t = json.loads(json.dumps(s))
        if R.get("fixes") and not a.no_fix: t["rig"]["tripo_rigged"] = str(Path(a.out) / Path(R["tripo_rigged"]).name)
        sp = Path(a.out) / f"{a.id}-settings-run.json"; Path(a.out).mkdir(parents=True, exist_ok=True)
        sp.write_text(json.dumps(t, indent=1), encoding="utf-8")
    rd = pf.rig_dir(s, a.out)
    pf.run_blender(pf.BATCH / "convert_rig.py", [sp] + ([rd] if a.out else []))
    c = json.loads((rd / "convert-report.json").read_text())
    sides = all(x.get("ok") for x in c.get("side_checks", []))
    print(f"CONVERT {s['name']}: sides ok {sides}, rest error {c['rest_error_studs']:.2g}, surface unchanged {c['surface_unchanged']}, "
          f"unweighted {c.get('unweighted_vertices')}, bones+sockets {len(c['mesh']['bones'])}, size {c.get('size_studs')}")
    files = cmd_deform(a, s)
    if a.gate:
        g = run_py([pf.BATCH / "gate.py", "rig", "--id", a.id, "--convert", rd / "convert-report.json",
                    *sum((["--deform", f] for f in files), [])] + (["--no-ledger"] if a.no_ledger else []), ok=(0, 2))
        gate_line(g)


# ---------------------------------------------------------------- S5
def cmd_gait(a):
    import gait as G
    s = S(a); M = s["motion"]; kind = M.get("kind"); rd = pf.rig_dir(s, a.out); glb = pf.game_rig(s, a.out)
    npz = rd / "rig-game.npz"
    if not npz.exists() or npz.stat().st_mtime < glb.stat().st_mtime:
        pf.ops("rigdump", glb, npz, s["rig"]["blender_front"], s["rig"]["studs_per_unit"])
    rig = G.Rig(npz)
    g = dict(G.gait_params(kind, M) or {})
    for kv in a.set or []:
        k, v = kv.split("="); g[k] = float(v)
    bob = a.bob if a.bob is not None else (M.get("bob", {}).get("travel", 0) if kind != "hexapod" else g.get("bob", 0.03))
    out = {"kind": kind, "bob": bob}
    if kind in G.KINDS and g:
        if a.search and kind == "quadruped_jointed":
            g, locked, sc = G.search_qj(rig, g, bob)
            print(f"SEARCH scores {sc} locked {locked}\n  keys {json.dumps({k: v for k, v in g.items() if k.endswith(('_deg', '_comp')) or k == 'paw_flat'})}")
        h = G.measure(rig, kind, g, bob)
        out.update(gait=g, heights=h)
        for f, v in h.items():
            flag = "" if (v["swing_min"] is None or v["swing_min"] >= 0.04) and v["stance_min"] >= -0.03 and v["stance_max"] <= 0.08 else "  <- outside b03 rule"
            print(f"GAIT {f:10} swing {v['swing_min']}..{v['swing_max']}  stance {v['stance_min']}..{v['stance_max']}{flag}")
        if a.write:
            key = {"quadruped_jointed": "gait", "sprawler": "sprawl", "hexapod": "tripod"}[kind]
            M[key] = g
            if kind != "hexapod": M.setdefault("bob", {})["travel"] = bob
            pf.save_settings(a.id, s, a.settings); print(f"  wrote motion.{key}")
    else:
        print(f"GAIT no travel replica for kind {kind!r}; recovery only (travel is checked in Play by play_probe)")
    if M.get("recovery"):
        rec = G.recovery(rig, M); out["recovery"] = rec
        for k, v in rec.items():
            feet = {f: h for f, h in v.items() if f != "~body"}
            print(f"RECOVERY {k}: feet above floor {feet}  lowest body {v.get('~body')}")
    (rd / "gait-check.json").write_text(json.dumps(out, indent=1), encoding="utf-8")


# ---------------------------------------------------------------- reviews
def cmd_views(a):
    s = S(a); R = s["rig"]
    src = a.src or R["source_fbx"]
    out = Path(a.out or Path(s["work"]) / "renders"); out.mkdir(parents=True, exist_ok=True)
    if a.plain:
        r = pf.ops("views", src, out / "tex", R.get("blender_front", "+X"), s["studs"]["basecolor"])
    else:
        m = R["maps"]; r = pf.ops("views", src, out / "stud", R.get("blender_front", "+X"), m["Color"], m["Normal"], m["Roughness"])
    print("VIEWS", " ".join(Path(f).name for f in r["renders"]), "->", out)


def cmd_weights(a):
    s = S(a); src = a.src or pf.game_rig(s, a.out)
    prefix = pf.rig_dir(s, a.out) / "weights"
    r = pf.ops("weights", src, prefix, s["rig"].get("blender_front", "+X"), a.groups or "-")
    print("WEIGHTS colours", r["colours"], "\n  dominant vertices", r["dominant_vertices"], "\n  ->", f"{prefix}-*.png")


def cmd_gaps(a):
    s = S(a); glb = a.glb or pf.game_rig(s, a.out)
    out = pf.rig_dir(s, a.out) / "gaps"
    r = pf.ops("gaps", glb, out, a.res)
    print(f"GAPS open edges {r['open_edges']} loops {r['loops']} see-through directions {r['directions']} worst extent {r['worst_extent']} -> {out}/gap-check.json")


def cmd_contact(a):
    s = S(a); play = Path(a.play) if a.play else pf.WORK / a.id / "play"
    r = subprocess.run([sys.executable, str(pf.HERE / "contact_sheet.py"), a.id, str(play), json.dumps(s.get("gate", {}).get("contact", {}))],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    print((r.stdout.strip() or r.stderr.strip()[-800:]))


CMDS = {"unzip": cmd_unzip, "glb": cmd_glb, "mesh": cmd_mesh, "stray": cmd_stray, "init": cmd_init, "settings": cmd_settings,
        "surface": cmd_surface, "studs": cmd_studs, "fix": cmd_fix, "rig": cmd_rig, "deform": cmd_deform, "gait": cmd_gait,
        "views": cmd_views, "weights": cmd_weights, "gaps": cmd_gaps, "contact": cmd_contact}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=CMDS)
    ap.add_argument("id")
    ap.add_argument("rest", nargs="*")
    ap.add_argument("--settings")
    ap.add_argument("--out")
    ap.add_argument("--glb"); ap.add_argument("--views"); ap.add_argument("--limbs"); ap.add_argument("--front", default="+X")
    ap.add_argument("--src"); ap.add_argument("--dst"); ap.add_argument("--max-verts", default=8); ap.add_argument("--expect", default=1)
    ap.add_argument("--work"); ap.add_argument("--fit"); ap.add_argument("--local-content"); ap.add_argument("--batch"); ap.add_argument("--worker")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--gate", action="store_true"); ap.add_argument("--no-ledger", action="store_true"); ap.add_argument("--no-fix", action="store_true")
    ap.add_argument("--only", choices=("template", "casts")); ap.add_argument("--poses"); ap.add_argument("--explain", action="store_true")
    ap.add_argument("--bob", type=float); ap.add_argument("--set", action="append"); ap.add_argument("--search", action="store_true")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--plain", action="store_true"); ap.add_argument("--groups"); ap.add_argument("--res", default=420)
    ap.add_argument("--play")
    a = ap.parse_args()
    CMDS[a.cmd](a)


if __name__ == "__main__":
    main()
