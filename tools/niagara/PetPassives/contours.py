"""Brush paths on an 8-unit grid, centered at the attachment. '/' lifts the pen."""
import math

PATHS = {
    "flame": "-3,-3 -4,-1 -2,1 -2,3 0,1 1,4 3,2 2,0 4,1 3,-2 1,-3 -3,-3",
    "chevron": "-4,-2 0,2 4,-2 0,0 -4,-2",
    "spear": "-4,0 1,0 0,1 4,0 0,-1 1,0",
    "shaft": "-4,0 3,0",
    "brick": "-4,-2 2,-2 4,-1 4,2 -2,2 -4,1 -4,-2 / -4,1 2,1 4,2 / 2,1 2,-2",
    "horseshoe": "-3,2 -3,-1 -2,-3 0,-3 2,-3 3,-1 3,2 2,2 2,0 1,-2 -1,-2 -2,0 -2,2 -3,2",
    "zig": "-4,0 -2,2 0,-1 2,1 4,-1",
    "crack": "-4,-2 -2,0 -1,-1 1,2 2,1 4,3",
    "barb": "-4,-3 -1,0 2,1 4,3 / -2,-1 0,-1 2,0 / 0,1 1,2 1,3",
    "corner": "-3,3 -3,-2 3,-2",
    "facet": "-4,-1 -2,2 3,3 2,-1 -1,-3 -4,-1 / -2,2 2,-1",
    "plate": "-4,-1 2,-2 4,1 -2,2 -4,-1",
    "shard": "-3,-2 1,3 3,2 0,-2 -3,-2",
    "leaf": "-4,-2 -3,1 0,3 4,3 3,0 0,-2 -4,-2 / -4,-2 1,1 4,3",
    "cloud": "-4,-1 -4,0 -3,1 -2,1 -2,2 -1,3 1,3 2,2 2,1 3,1 4,0 4,-1 3,-2 -3,-2 -4,-1",
    "fan": "-4,1 -3,3 -1,4 1,4 3,3 4,1 0,-3 -4,1 / -2,3 0,-3 2,3 / 0,4 0,-3",
    "plume": "-4,-3 -2,1 0,3 4,4 3,1 1,-1 -2,-2 -4,-3 / -4,-3 2,2",
    "snow": "-4,0 4,0 / -2,-3 2,3 / -2,3 2,-3 / 2,1 3,0 2,-1 / -2,1 -3,0 -2,-1",
    "hex": "-4,0 -2,3 2,3 4,0 2,-3 -2,-3 -4,0",
    "pleat": "-4,0 -3,2 -2,-1 -1,2 0,-1 1,2 2,-1 3,2 4,0",
    "fork": "-4,0 -1,0 1,1 4,2 / -1,0 1,-1 3,-2",
    "parapet": "-4,-2 -4,2 -2,2 -2,0 -1,0 -1,2 1,2 1,0 2,0 2,2 4,2 4,-2 -4,-2",
    "comb": "-4,-2 4,-2 / -3,-2 -2,2 / -1,-2 0,3 / 1,-2 2,2 / 3,-2 4,1",
    "reed": "-3,-3 -3,1 -2,3 -2,-1 -3,-3 / 0,-3 0,2 2,4 1,0 0,-3 / 2,-3 3,1 4,2",
    "bell": "-4,-2 -3,-1 -2,2 -1,3 1,3 2,2 3,-1 4,-2 -4,-2 / -1,-3 1,-3",
    "lattice": "-4,0 -2,2 0,0 -2,-2 -4,0 / 0,0 2,2 4,0 2,-2 0,0",
    "hare": "-4,-2 -3,0 -2,1 -1,1 -2,4 -1,4 0,2 1,4 2,4 1,1 3,0 2,-1 1,-1 0,-3 -1,-2 -3,-3 -4,-2",
    "runner": "-4,1 -1,0 1,1 1,3 2,4 2,3 4,2 2,2 2,0 0,-1 -2,-1 -4,1 / 0,-1 0,-2 -2,-3 / 1,-1 2,-2 3,-2",
    "wing": "-4,3 -2,2 1,2 4,4 3,1 1,0 2,0 0,-2 -1,-2 -3,-3 -2,-1 -4,3",
    "beetle": "-2,-3 -3,-1 -2,2 -1,3 1,3 2,2 3,-1 2,-3 0,-4 -2,-3 / 0,-4 0,2 / -2,0 -4,1 / 2,0 4,1",
    "drop": "0,4 -1,2 -2,0 -2,-2 -1,-3 1,-3 2,-2 2,0 1,2 0,4",
    "diamond": "-4,0 0,3 4,0 0,-3 -4,0",
    "pad": "-2,-2 -2,-1 0,1 2,-1 2,-2 0,-3 -2,-2 / -3,1 -3,2 / -1,2 -1,3 / 1,2 1,3 / 3,1 3,2",
    "branch": "-4,-2 3,2 / -2,-1 -1,1 / 0,0 1,-1 / 1,1 2,3",
    "vee": "-4,2 0,-2 4,2",
    "rain": "-3,-2 -1,2 / -1,-3 1,1 / 1,-1 3,3",
    "seed": "-3,0 -1,2 2,2 3,1 2,-1 -1,-2 -3,0",
    "sprout": "0,-3 0,0 -2,2 -3,2 -2,0 0,0 2,2 3,2 2,0 0,0",
    "ruff": "-4,2 -3,-1 -2,0 -1,-2 0,-1 1,-3 2,-1 3,-2 4,1",
    "hock": "-2,3 1,1 0,-1 2,-2 3,-2 2,-3 -1,-3 -2,-1 -1,1 -3,2",
    "comet": "-4,2 -1,1 1,2 3,1 3,-1 1,-2 -1,-1 -4,-2 -2,0 -4,2",
    "crown": "-4,1 -2,0 -2,3 0,1 1,4 2,1 4,2 3,-2 -2,-2 -4,1",
    "shelf": "-4,1 -1,1 -1,0 2,0 2,-1 4,-1",
    "rib": "-3,-2 -2,1 0,3 2,2 3,-2",
    "star": "-4,0 -1,1 0,4 1,1 4,0 1,-1 0,-4 -1,-1 -4,0",
    "stroke": "-4,-1 -1,0 2,2 4,2 1,1 -1,-1 -4,-1",
    "tick": "-1,-2 1,2",
    "grain": "-1,0 0,1 1,0 0,-1 -1,0",
    "wheel": "-3,0 0,0 0,3 / 0,0 2,-2",
}
ALIASES = {
    "ray shaft line wire bar rail edge lip seam crease horizon index hand latitude belt filament needle scratch":"shaft",
    "spearhead":"spear", "notch notchmark":"chevron", "spark glint":"star", "bead node stud chip fleck ember tip":"grain",
    "cap bud":"seed", "platelet pane paver ledge sheet keystone":"plate", "flake crystal":"diamond",
    "diamondcell":"diamond", "shingle scale":"leaf", "spoke sector":"wheel", "wheat frond tassel":"plume",
    "arm fold spill":"shelf", "pendant":"drop", "crossing":"lattice", "gap dash":"shaft",
    "band broken echo halo rim loop loops lid eyelid meniscus foam lipcurve eye lens waist globe shell vault":"arc",
    "afterimage specter":"beetle", "whorl hook curl wisp":"coil", "bend bow scallop wave ripple ribbon":"sine",
    "dart":"shard", "globeRing":"orbit", "disc dial":"orbit", "field":"hex",
}
ALIASES = {item: shape for items, shape in ALIASES.items() for item in items.split()}


def points(name):
    name = ALIASES.get(name, name)
    if name in PATHS:
        return [[tuple(int(k)/4 for k in v.split(",")) for v in part.split()] for part in PATHS[name].split("/")]
    ts = [n/20 for n in range(21)]
    if name in ("orbit", "arc", "moon", "crescent"):
        span = {"orbit": 1, "arc": .69, "moon": .83, "crescent": .75}[name]
        ring = [(math.cos(6.283*(span*t+.12)), .64*math.sin(6.283*(span*t+.12))) for t in ts]
        if name in ("moon","crescent"):
            ring += [(x*.74, y*.64+.16) for x,y in reversed(ring)]
        return [ring]
    if name in ("coil","helix"):
        return [[((.18+.77*t)*math.cos(t*7.4), (.18+.70*t)*math.sin(t*7.4)) for t in ts]]
    if name == "arcade":
        return [[(-1,-.55),(-1,0)]+[(-math.cos(t*math.pi), .8*math.sin(t*math.pi)) for t in ts]+[(1,-.55)]]
    if name in ("sine","loopwave"):
        return [[(2*t-1,.46*math.sin(t*6.28-.5)) for t in ts]]
    raise KeyError(name)


def path_code(name, target, width):
    lines = []
    for path in points(name):
        for (ax,ay),(bx,by) in zip(path,path[1:]):
            dx,dy=bx-ax,by-ay
            ds=dx*dx+dy*dy
            if ds > .00001:
                lines.append(f"v=q-float2({ax:.4f},{ay:.4f}); ab=float2({dx:.4f},{dy:.4f}); "
                             f"{target}=min({target},length(v-ab*saturate(dot(v,ab)/{ds:.6f}))-{width});")
    return "\n".join(lines)


def contour(spec):
    shapes, repeat = spec.split(":")
    main, accent = shapes.split("+")
    n = int(repeat)
    return f"""
for(int j=0;j<{n};j++) {{
    float slot=j-({n}-1)*0.5, phase=w+j*1.17;
    float s={min(.72,1.30/(n+.6)):.4f}, tilt=0.14*sin(phase);
    float2 loc=float2(slot*{1.24/max(n,1):.4f},slot*0.12+0.07*sin(phase));
    float2 q=(p-loc)/s;
    q=float2(q.x*cos(tilt)-q.y*sin(tilt),q.x*sin(tilt)+q.y*cos(tilt));
    q.x/=0.83+0.17*cos(phase);
    float2 v,ab; float primary=9,secondary=9;
    {path_code(main,"primary",.075)}
    q=(q-float2(0.29*cos(phase),0.35+0.22*sin(phase)))/0.48;
    {path_code(accent,"secondary",.1)}
    d=min(d,primary*s); b=min(b,secondary*s*0.48);
}}
"""

