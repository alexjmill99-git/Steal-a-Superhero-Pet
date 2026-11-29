"""Author the starter Niagara systems and capture their deterministic sprites in UE 5.8.

Run via UnrealEditor -ExecutePythonScript with STARTER_TAKE set to a D-drive take directory.
Each contact frame is a camera-facing carrier. Roblox orients its enclosing attack geometry.
"""
import os
import sys
import traceback
from pathlib import Path

import unreal

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import echowing_shaders
import author_echowing_hit as author
import capture_echowing_hit as camera

# Copper armor, incandescent shear seams and detached chips. Each system has its
# own animated silhouette; none samples the sonic ring used by Echowing.
SCUTE = """
float t = saturate(Age);
float2 p = (UV - 0.5)*2;
float k = 1-pow(1-t,2);
float mass=0, seam=0, chip=0;
BODY
float fade = 1-smoothstep(0.62,1,t);
// A hot bevel runs across the scale; the thinner cooling seam survives the plate.
float shear = p.x*0.62+p.y*0.38;
float hot = exp(-5.5*abs(shear+0.47-0.98*k));
float peel = smoothstep(0.15,0.80,t);
float afterEdge = exp(-31*abs(shear+0.47-0.98*k+0.22*peel));
float alpha = saturate(mass*(0.90-0.58*peel)+seam*(0.37+0.63*hot)+chip*peel)*fade;
float3 base = lerp(float3(0.20,0.035,0.012),float3(0.88,0.24,0.035),saturate(mass*0.73+p.y*0.45));
return float4(lerp(base,float3(1,0.86,0.44),saturate(seam*(0.36+0.64*hot)+chip*peel+mass*afterEdge*peel*0.57)),alpha);
"""
SPRING = {
    "SpringJab": """
for(int i=0;i<4;i++){ float n=i/3.; float2 q=p-float2(-0.52+n*0.29,-0.29+n*0.18)*k;
float h=q.x*0.75+q.y; float w=0.20*(1-0.35*n); float d=max(abs(q.x)-w,abs(h)-(0.26-0.12*n)*k-0.05);
mass=max(mass,1-smoothstep(-0.015,0.015,d)); seam=max(seam,(1-smoothstep(0.015,0.047,abs(d)))*step(0,h)); }
""",
    "PressureWave": """
float a=atan2(p.y,p.x)+k*2.4; float r=length(p);
float tooth=0.5+0.5*cos(9*a); float edge=(0.52+0.18*tooth)*(0.6+0.4*k);
mass=(1-smoothstep(edge-0.025,edge+0.025,r))*smoothstep(0.09,0.22,r);
seam=mass*(1-smoothstep(0.02,0.14,abs(sin(4.5*a+r*3))))+ 0.65*(1-smoothstep(0.015,0.045,abs(r-edge)));
""",
    "RatchetReturn": """
float2 q=p; q.x+=0.24-0.4*k; float x=q.x+0.30;
float spine=max(abs(q.y+0.06)-0.075,abs(x-0.34)-0.55);
float hook=max(max(abs(x-0.71+q.y*0.63)-0.09,-q.y),q.y-0.52);
float d=min(spine,hook); mass=1-smoothstep(0,0.025,d);
seam=(1-smoothstep(0.012,0.045,abs(d)))*smoothstep(-0.24,0.15,q.y+q.x*0.4);
for(int i=0;i<3;i++){float v=x-0.2*i; float notch=max(abs(v+q.y*0.40)-0.048, abs(q.y+0.14)-0.16);
chip=max(chip,1-smoothstep(0.01,0.03,notch));}
""",
    "DoubleWind": """
for(int i=0;i<2;i++){float signx=2.*i-1.; float2 q=p-float2(signx*(0.10+0.23*k),0.);
q.y-=0.20*sin(3.14*t+i*0.7); q.x+=q.y*signx*0.32;
float d=max(abs(q.x)-0.15,abs(q.y)-0.4+abs(q.x)*0.8);
mass=max(mass,1-smoothstep(-0.015,0.02,d));seam=max(seam,(1-smoothstep(0.012,0.04,abs(d)))*step(-0.03,q.y));}
""",
    "Unstrung": """
for(int i=0;i<7;i++){ float n=(i-3.)/3.;
float2 q=p-float2(n*(0.38+0.28*k),-0.4+0.38*k);
float height=(0.78-0.43*abs(n))*(0.3+0.7*k); q.x-=q.y*n*0.35;
float d=max(max(abs(q.x)-0.11*(1-saturate(q.y/height))+0.008,-q.y),q.y-height);
mass=max(mass,1-smoothstep(0.0,0.025,d));seam=max(seam,(1-smoothstep(0.008,0.038,abs(d)))*smoothstep(0.05,0.48,q.y/height));}
"""
}
PRISM = """
float2 p = (UV-0.5)*2;
float t = saturate(Age);
float k = 1-pow(1-t,2);
float a = atan2(p.y,p.x);
float sides = SIDES;
float polygon = length(p)*cos(fmod(a+6.283185+3.14159/sides,6.283185/sides)-3.14159/sides);
float radius = 0.26 + 0.48*k;
float rim = 1-smoothstep(0.012,0.045,abs(polygon-radius));
float split = smoothstep(0.14,0.69,t);
float bevel = (1-smoothstep(0.006,0.021,abs(polygon-radius*(1.0-0.26*split))))*0.63*split;
float seam = 1-smoothstep(0.025,0.12,abs(sin(a*sides*0.5)));
float slice = exp(-14*abs(p.x*0.78+p.y*0.4+0.6-k*1.20));
float inside = smoothstep(radius,radius-0.035,polygon);
float fill = inside*(0.095 + 0.46*slice + 0.40*seam);
float alpha = saturate(rim*(1-0.52*split) + bevel + fill*(1-0.68*split))*(1-smoothstep(0.64,1,t));
float3 color = lerp(float3(0.29,0.17,0.91), float3(0.23,0.90,0.93),saturate(p.y+0.65));
return float4(lerp(color,float3(0.92,1,1),saturate(rim+slice*0.5)),alpha);
"""
MOVES = {
    "Echowing": echowing_shaders.MOVES,
    "Springback": {name: SCUTE.replace("BODY", body) for name, body in SPRING.items()},
    "Prismhorn": {
        "PrismRam": PRISM.replace("SIDES","3.0").replace("0.26 + 0.48*k","0.13 + 0.30*k"),
        "SplitBarrier": PRISM.replace("SIDES","6.0"),
        "FacetHinge": PRISM.replace("SIDES","4.0"),
        "BevelLock": PRISM.replace("SIDES","4.0").replace("0.26 + 0.48*k","0.59 - 0.40*k")
                          .replace("atan2(p.y,p.x)","atan2(p.y,p.x)+0.785398"),
        "VaultOfFacets": PRISM.replace("SIDES","8.0"),
    },
}

def bake(root):
    selected = os.environ.get("STARTER_MOVES","").split(",")
    for species, moves in MOVES.items():
        for name, shader in moves.items():
            if selected != [""] and name not in selected:
                continue
            author.FOLDER = "/Game/PetVFX/" + species
            author.SYSTEM_NAME = "NS_" + name
            author.MATERIAL_NAME = "M_" + name
            author.EMITTER = name
            author.CONTACT_SHADER = shader
            author.author()
            camera.SYSTEM = author.FOLDER + "/" + author.SYSTEM_NAME
            dest = root / name
            dest.mkdir(parents=True, exist_ok=True)
            yield from camera.capture_frames(dest, manual_step=True)
    (root / "complete.txt").write_text("Finished all requested systems, 16 RGBA samples each")

def start():
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    root = Path(os.environ["STARTER_TAKE"])
    root.mkdir(parents=True, exist_ok=True)
    sequence = bake(root)
    def tick(_dt):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            (root / "error.txt").write_text(traceback.format_exc())
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)

if __name__ == "__main__":
    start()

