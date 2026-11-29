"""Animated Niagara sprite materials for the S04-S13 cast takes.

The native 3D front owns the harmful footprint. These sprites supply the posed
source, wake and contact details. UV origin is top left and +Y in local art is up.
"""

from enemy_vfx_shaders import lin


STAGES = {
    "source": [0, 3],
    "release": [4, 5],
    "travel": [6, 9],
    "contact": [10, 11],
    "decay": [12, 15],
}

PALETTES = {
    "S04": ((11, 34, 43), (33, 146, 128), (122, 249, 198), (255, 254, 208)),
    "S05": ((27, 27, 31), (58, 102, 66), (133, 189, 109), (217, 249, 166)),
    "S06": ((40, 23, 34), (164, 98, 67), (121, 164, 225), (255, 232, 190)),
    "S07": ((20, 19, 48), (56, 80, 150), (125, 235, 217), (238, 253, 196)),
    "S08": ((36, 23, 24), (114, 79, 65), (218, 145, 77), (255, 236, 166)),
    "S09": ((23, 49, 84), (64, 128, 192), (160, 222, 255), (244, 255, 255)),
    "S10": ((30, 19, 53), (97, 52, 167), (205, 178, 92), (255, 250, 210)),
    "S11": ((29, 25, 54), (58, 111, 113), (159, 192, 223), (235, 255, 214)),
    "S12": ((20, 42, 79), (38, 102, 158), (76, 210, 225), (224, 255, 249)),
    "S13": ((47, 29, 31), (128, 64, 53), (212, 120, 92), (255, 226, 166)),
}

PRELUDE = """
struct Brush {
    float ink(float distance, float width) {
        return 1-smoothstep(0.19*width, width, abs(distance));
    }
    float segment(float2 p, float2 a, float2 b, float width) {
        float2 q=p-a, ab=b-a;
        return ink(length(q-ab*saturate(dot(q,ab)/max(dot(ab,ab),0.00001))),width);
    }
    float oval(float2 p, float2 center, float2 radii, float width) {
        return ink(length((p-center)/max(radii,0.005))-1,width);
    }
    float bead(float2 p, float2 center, float2 radii) {
        float2 q=(p-center)/max(radii,0.005);
        return exp(-dot(q,q)*2.2);
    }
    float plate(float2 p, float2 center, float2 halfsize, float bevel) {
        float2 q=abs(p-center)-halfsize+bevel;
        float d=length(max(q,0))+min(max(q.x,q.y),0)-bevel;
        return 1-smoothstep(-0.012,0.012,d);
    }
    float notch(float2 p, float2 center, float2 radii, float edge) {
        float2 q=abs((p-center)/max(radii,0.005));
        return ink(q.x+q.y-1,edge);
    }
    float2 turn(float2 p, float a) {
        float c=cos(a),s=sin(a);
        return float2(c*p.x-s*p.y,s*p.x+c*p.y);
    }
    float2 direction(float a) {return float2(cos(a),sin(a));}
} brush;
float2 p = (UV - 0.5) * float2(2,-2);
float t = saturate(Age);
float charge = smoothstep(0.0,0.24,t);
float approach = 1-smoothstep(0.23,0.37,t);
float u = smoothstep(0.10,0.63,t);
float contact = smoothstep(0.49,0.68,t);
float fall = smoothstep(0.63,1,t);
float core = 0, bevel = 0, wake = 0, debris = 0;
float r = length(p), a = atan2(p.y,p.x);
"""

FINISH = """
// The leading contour peaks on release, a bent ridge stays after it, and fine
// fragments cool last. Separate alpha layers keep the dark backing visible.
float flash = 0.63 + 0.37*exp(-pow((t-0.31)/0.11,2));
float live = 1-smoothstep(0.74,0.98,t);
float trim = (1-smoothstep(0.89,0.99,max(abs(p.x),abs(p.y))));
float under = saturate(max(core*0.85, wake*0.35));
float4 bg = float4(DARK, under*0.72);
float4 body = float4(BODY, saturate(core*0.61+wake*0.45)*live);
float4 rim = float4(RIM, saturate(bevel*flash)*live);
float4 top = float4(HOT, saturate(debris*0.93+bevel*flash*0.25)*(1-smoothstep(0.88,1,t)));
float3 C = bg.rgb*bg.a;
float A = bg.a;
C = lerp(C,body.rgb,body.a); A = lerp(A,1,body.a);
C = lerp(C,rim.rgb,rim.a); A = lerp(A,1,rim.a);
C = lerp(C,top.rgb,top.a); A = lerp(A,1,top.a);
return float4(C/max(A,0.0001),A*trim*(1-smoothstep(0.94,1,t)));
"""


def palette(species_id):
    labels = ("DARK", "BODY", "RIM", "HOT")
    return {label: lin(*channels) for label, channels in zip(labels, PALETTES[species_id])}


def shader(species_id, action):
    result = FINISH
    for label, color in palette(species_id).items():
        result = result.replace(label, color)
    return PRELUDE + LOOKS[species_id][action] + result


# Zipjack: heel rakes, asymmetric outrunning wakes and scuffed air.
LOOKS = {
    "S04": {
        "WindKick": """
float2 q=brush.turn(p,-0.40); float sweep=abs(q.y+0.28-0.65*u+q.x*q.x*0.59);
float cuts=smoothstep(-0.72,-0.56,q.x)*(1-smoothstep(0.58,0.85,q.x));
core=brush.ink(sweep,0.20)*cuts; bevel=brush.ink(sweep,0.052)*cuts;
wake=brush.ink(sweep+q.x*0.08-0.20*u,0.065)*cuts*u;
debris=max(brush.segment(p,float2(-0.48,0.08),float2(-0.24,0.1+0.30*u),0.027),brush.segment(p,float2(0.33,-0.13),float2(0.64,0.12+0.24*u),0.020))*contact;
""",
        "SlipstreamDash": """
float head=-0.67+1.34*u;
for (int i=0;i<4;i++){float j=i-1.5; float y=j*.23; float2 nose=float2(head-(abs(j)-.5)*.17,y);
float2 tail=nose-float2(.12+.31*u+.07*abs(j),.17*j);
float streak=brush.segment(p,tail,nose,.055+.04*(1-u)); core=max(core,streak);
bevel=max(bevel,brush.segment(p,lerp(tail,nose,.69),nose,.039));
wake=max(wake,brush.segment(p,tail-float2(.17*u,.07*j),tail+float2(.24,.02),.037)*u);
debris=max(debris,brush.oval(p,nose+float2(.1*contact,0),float2(.045,.035),.29)*contact);}
""",
        "Turnstile": """
float angle = atan2(p.x,-p.y);
float shoulder=0.23+0.47*u;
float crest=0.15+0.85*smoothstep(-0.49,0.79,cos(angle-9.7*u));
core=brush.ink(r-shoulder,.14)*crest;
bevel=brush.ink(r-shoulder,.040)*crest;
wake=brush.ink(r-.17-0.33*u,.037)*(0.6+0.4*sin(angle*3+6*u))*u;
for (int k=0;k<7;k++){float a0=0.42+6.28*k/7.;float2 d=brush.direction(a0+2.8*u);
debris=max(debris,brush.segment(p,d*(shoulder-.12),d*shoulder+brush.direction(a0+2.8*u-1.57)*.10,.022)*contact);}
""",
        "Overtake": """
for(int k=0;k<2;k++){float signx=2.*k-1.; float2 q=p*float2(signx,1);
float head=0.84-0.91*u; float y=0.31*signx; float rel=q.x-head;
float wing=q.y-y-0.13*signx*sin(rel*5.4); float clip=smoothstep(-.14,.03,rel)*(1-smoothstep(.42,.90,rel));
core=max(core,brush.ink(wing,.16)*clip);
bevel=max(bevel,brush.ink(wing,.055)*clip*(1-smoothstep(.11,.43,rel)));
wake=max(wake,brush.ink(wing-.11*signx*u,.045)*clip*u);
debris=max(debris,brush.notch(p,float2(-.20*signx,y*.52),float2(.09,.04),.26)*contact);}
""",
        "LastLap": """
float spin=a-10.3*u; float lapR=.30+.38*charge;
float lap = smoothstep(-.72,.86,cos(spin));
float ovalR=length(p*float2(1.02,1.38));
float gate=1-smoothstep(.69,.88,u);
float sweep=abs(p.y+0.28-0.69*contact+p.x*.25);
float across=1-smoothstep(.50,.77,abs(p.x));
core=max(brush.ink(ovalR-lapR,.13)*lap*gate,brush.ink(sweep,.20)*across*contact);
bevel=max(brush.ink(ovalR-lapR,.042)*lap*gate,brush.ink(sweep,.056)*across*contact);
wake=brush.ink(ovalR-lapR+.13*u,.045)*(1-lap*.4)*u;
debris=brush.ink(sweep-.15*fall,.045)*across*contact;
""",
    },
    "S05": {
        "MistDart": """
float2 seed=float2(-.62+1.02*u,-.38+.17*sin(3.14*u));
float2 plume=p-float2(seed.x,-.28); float bloom=.12+.38*contact;
float scallop=length(plume/float2(1,.52))-.068*cos(atan2(plume.y,plume.x)*5.0);
core=brush.bead(p,seed,float2(.21,.07))*approach + brush.bead(plume,float2(0,0),float2(bloom,bloom*.6))*contact;
bevel=brush.notch(p,seed,float2(.11,.06),.22)*(1-contact)+brush.ink(scallop-bloom,.049)*contact;
wake=brush.bead(p,seed-float2(.22,.04),float2(.32,.11))*(1-contact)*u;
debris=brush.bead(p,seed+float2(-.22,.23*fall),float2(.03,.05))*contact;
""",
        "VaporCloak": """
for(int i=0;i<4;i++){float j=i/3.; float2 q=p-float2(-.53+1.03*u-j*.19,-.15+j*.23);
float wave=length(q/float2(.94,.52))-.065*sin(atan2(q.y,q.x)*6+t*5+j);
float cover=.31+.13*j+.08*u;
core=max(core,(1-smoothstep(cover-.12,cover+.06,wave))*(.83-.14*j));
bevel=max(bevel,brush.ink(wave-cover,.070)*smoothstep(-.35,.04,q.x));
wake=max(wake,brush.ink(wave-cover+.13*u,.084)*step(q.x,0)*u);
debris=max(debris,brush.bead(p,float2(-.42+j*.25,.10+j*.07+.13*fall),float2(.035,.041))*contact);}
""",
        "CondensationTrap": """
float shelf=.39-.21*u+cos(p.x*4)*.045;
float curtain=(1-smoothstep(.59,.83,abs(p.x)))*brush.ink(p.y-shelf,.19);
core=curtain*(1-contact); bevel=brush.ink(p.y-shelf+.08,.043)*curtain;
wake=brush.oval(p,float2(0,-.49),float2(.73,.17),.15)*contact;
for(int i=0;i<8;i++){float n=i/7.; float delay=smoothstep(.40+n*.097,.78+n*.08,t);
float2 q=float2(-.62+1.24*n,shelf-.08-.72*delay);
debris=max(debris,brush.bead(p,q,float2(.039,.095+.04*delay))*(.34+.65*u));}
""",
        "TailwindInversion": """
for(int i=0;i<2;i++){float s=2.*i-1.; float2 q=brush.turn(p,float(i)*1.53+s*3.4*u);
float coil=.62-.31*contact+sin(atan2(q.y,q.x)*2.7+s*t*8)*.17;
float flap=smoothstep(-.46,.12,q.x*s);
core=max(core,brush.ink(length(q/float2(1,.69))-coil,.18)*flap);
bevel=max(bevel,brush.ink(length(q/float2(1,.69))-coil,.061)*flap);
wake=max(wake,brush.ink(length(q/float2(1,.69))-coil-.13*u,.065)*flap*u);
debris=max(debris,brush.bead(q,float2(.16*s,.13*fall),float2(.044,.056))*contact);}
""",
        "ClosedWeather": """
for(int i=0;i<3;i++){float n=i/2.; float down=smoothstep(.27+.10*n,.66+.16*n,t);
float dome=(.52+.12*n)*(1-.29*down); float2 q=p-float2(0,.34-.49*down-.10*n);
float lobe=length(q/float2(1,.66))-.057*cos(atan2(q.y,q.x)*9+1.4*i);
core=max(core,brush.ink(lobe-dome,.17)*step(-.13,q.y)*(.83-.19*n));
bevel=max(bevel,brush.ink(lobe-dome,.069)*step(-.13,q.y)*(.91-.20*n));
for(int k=0;k<5;k++){float x=(k-2.)*(.19-.033*n); float y=.20-.61*down+.061*sin(k*2.4+i);
debris=max(debris,brush.bead(p,float2(x,y),float2(.027,.055+.05*down))*u);}}
wake=brush.oval(p,float2(0,-.53),float2(.79,.15),.24)*contact;
""",
    },
    "S06": {
        "ForkFlick": """
for(int i=0;i<2;i++){float s=2.*i-1.; float2 q=brush.turn(p-float2(s*(.32-.23*u),.02+s*.12),s*(.45-.55*u));
float wave=q.y-.24*sin(q.x*6.4+s*t*7.2); float span=1-smoothstep(.40,.69,abs(q.x));
core=max(core,brush.ink(wave,.14)*span);
bevel=max(bevel,brush.ink(wave,.047)*span);
wake=max(wake,brush.ink(wave-s*.13*u,.037)*span*u);
debris=max(debris,brush.notch(q,float2(s*.09,0),float2(.09,.12),.23)*contact);}
""",
        "TremoloBurst": """
for(int i=0;i<3;i++){float n=i/2.; float tick=smoothstep(.071+.12*n,.38+.36*n,t);
float2 q=p-float2((n-.5)*.27*(1-tick),.11*n);
float petal=length(q/float2(1,.69))+.068*sin(atan2(q.y,q.x)*4+n*1.6);
float rim=.11+.62*tick;
core=max(core,brush.ink(petal-rim,.14)*(.90-n*.15));
bevel=max(bevel,brush.ink(petal-rim,.037)*(.90-n*.13));
wake=max(wake,brush.ink(petal-rim+.13*tick,.043)*tick);
debris=max(debris,brush.bead(p,float2((n-.5)*.53,-.22),float2(.055,.033))*contact);}
""",
        "SilentInterval": """
float2 q=p*float2(1,1.39);
float hole=.51+.16*sin(3.14*charge)-.52*contact;
float stepEdge=length(q)+.048*cos(atan2(q.y,q.x)*4+1.57*t);
float lip=brush.ink(stepEdge-hole,.074);
core=brush.ink(stepEdge-hole-.015,.20)*(1-.50*contact);
bevel=lip*(.72+.28*cos(a*4+u*2));
wake=brush.oval(p,float2(0,0),float2(.64,.45),.08)*contact;
debris=brush.notch(p,float2(0,0),float2(.12,.09),.24)*contact;
""",
        "Countertone": """
float x=p.x, t1=1.8-u*5.9;
float outWave=.28*sin(7.3*x+t1); float backWave=.30*sin(-7.3*x+t1+.9);
float reach=1-smoothstep(.67,.88,abs(x));
core=(brush.ink(p.y-outWave,.12)+brush.ink(p.y-backWave,.12))*reach*.71;
bevel=max(brush.ink(p.y-outWave,.035),brush.ink(p.y-backWave,.039))*reach;
float cut=brush.ink(x-.64+1.28*u,.18);
float mixy=(outWave+backWave)*.5;
debris=brush.ink(p.y-mixy,.076)*brush.ink(outWave-backWave,.18)*cut;
wake=brush.ink(p.y+mixy,.042)*reach*contact;
""",
        "StandingChoir": """
float first=.24*sin(8.4*p.x+1.46)+.22*p.x; float second=.26*sin(-8.4*p.x+2.4*u)-.22*p.x;
float near=brush.ink(p.y-first,.13); float far=brush.ink(p.y-second,.12);
float side=1-smoothstep(.58,.83,abs(p.x)); float traveling=sin((p.x+.20*u)*10.7+u*8.1);
core=(near+far)*side*.62;
bevel=max(brush.ink(p.y-first,.037),brush.ink(p.y-second,.035))*side;
wake=brush.ink(p.y-((first+second)*.4-.2),.041)*side*contact;
debris=brush.ink(first-second,.13)*brush.ink(p.y-((first+second)*.5),.08)*smoothstep(.22,1,traveling)*side;
""",
    },
    "S07": {
        "PadSweep": """
for(int i=0;i<4;i++){float j=(i-1.5)/1.5; float2 c=float2(j*(.23+.43*u),-.37+.52*u-abs(j)*.22);
float2 q=brush.turn(p-c,-.62*j); float close=smoothstep(.41+i*.039,.72+i*.054,t);
float shell=brush.plate(q,float2(0,0),float2(.10,.24)*(1-.65*close),.037);
float inner=brush.plate(q,float2(0,0),float2(.068,.16)*(1-.77*close),.026);
core=max(core,shell*(1-.68*inner));
bevel=max(bevel,brush.ink(q.x,.033)*shell*smoothstep(-.1,.06,q.y));
wake=max(wake,brush.segment(q,float2(0,-.24),float2(-.18*j,-.43),.065)*u);
debris=max(debris,brush.notch(q,float2(0,.06),float2(.07,.08),.26)*contact);}
""",
        "SwitchbackSpool": """
float2 s0=float2(-.75,-.50), s1=float2(-.19,.18), s2=float2(.16,-.19), s3=float2(.73,.50);
float2 head=lerp(lerp(s0,s1,saturate(u*3)),lerp(s2,s3,saturate((u-.64)*2.78)),smoothstep(.32,.67,u));
float path=max(max(brush.segment(p,s0,s1,.076),brush.segment(p,s1,s2,.076)),brush.segment(p,s2,s3,.076));
core=path*(.34+.66*brush.bead(p,head,float2(.42,.25)));
bevel=brush.segment(p,head-float2(.09,.12),head+float2(.13,.16),.039);
wake=brush.plate(p,head-float2(.18,u*.15),float2(.22,.06),.03)*u;
debris=max(brush.notch(p,s0,float2(.12,.17),.19),brush.notch(p,s3,float2(.12,.17),.19))*max(approach,contact);
""",
        "SwapPrint": """
for(int i=0;i<2;i++){float s=2.*i-1; float orbit=u*3.14159;
float2 c=float2(s*cos(orbit)*.39,s*sin(orbit)*.40);
float2 q=brush.turn(p-c,.48*s+orbit);
float l=brush.plate(q,float2(0,0),float2(.23,.19),.057);
float h=brush.plate(q,float2(0,0),float2(.16,.12),.035);
core=max(core,l-h*.75);
bevel=max(bevel,brush.notch(q,float2(0,0),float2(.17,.22),.094));
wake=max(wake,brush.oval(p,c*.72,float2(.29+.11*u,.23),.17)*u);
debris=max(debris,brush.bead(q,float2(-.12,.12),float2(.059,.057))*contact);}
""",
        "UpsideStep": """
float z=.53-1.02*contact; float2 q=brush.turn(p-float2(.045,z),.14+u*.73);
float face=brush.plate(q,float2(0,0),float2(.48,.14),.04);
float cut=brush.plate(q,float2(0,0),float2(.38,.075),.03);
core=face-cut*.74;
bevel=brush.ink(q.y,.037)*face;
wake=brush.segment(p,float2(.04,z),float2(.03,.54),.090)*u;
debris=brush.oval(p,float2(.04,-.52),float2(.47,.12),.18)*contact;
""",
        "FourCornerTransit": """
float slide=-.67+1.34*u;
for(int i=0;i<4;i++){float sx=2.*(i%2)-1,sy=2.*(i/2)-1;
float2 c=float2(sx*.56,sy*.52);
float2 q=brush.turn(p-c,sx*sy*.17);
float pad=brush.plate(q,float2(0,0),float2(.19,.12),.042);
float window=brush.plate(q,float2(0,0),float2(.13,.067),.026);
core=max(core,(pad-window*.73)*(1-.64*fall));
bevel=max(bevel,brush.notch(q,float2(0,0),float2(.17,.14),.16)*(1-.8*fall));
debris=max(debris,brush.oval(q,float2(0,0),float2(.08+.09*fall,.055+.05*fall),.22)*contact);}
float teeth=abs(frac(p.y*8+.13)-.5)*.14;
float zip=abs(p.x-slide+teeth);
core=max(core,brush.ink(zip,.16)*(1-smoothstep(.43,.64,abs(p.y)))*u);
bevel=max(bevel,brush.ink(zip,.045)*(1-smoothstep(.43,.61,abs(p.y)))*u);
wake=brush.ink(p.x-slide+.22*u,.055)*(1-smoothstep(.41,.57,abs(p.y)))*contact;
""",
    },
    "S08": {
        "RivetJab": """
float2 q=brush.turn(p,.25-.34*u);
float2 c=float2(-.21+.49*u,-.05);
float mass=brush.plate(q,c,float2(.38,.36)*(0.62+0.38*charge),.072);
core=mass;
bevel=brush.segment(q,c+float2(.23,-.30),c+float2(.23,.31),.068)*mass;
wake=brush.segment(q,c-float2(.54,.19),c-float2(.20,.19),.079)*contact;
for(int i=0;i<3;i++){debris=max(debris,brush.bead(q,c+float2(.16,-.22+i*.22),float2(.054,.057))*u);}
""",
        "PileDriverWave": """
for(int i=0;i<5;i++){float n=i/4.; float cx=-.51+u*.73+n*.16-.13*sin(n*2);
float2 c=float2(cx,-.41+.82*n);
float panel=brush.plate(p,c,float2(.25-.09*n,.12),.036);
core=max(core,panel*(.88-.16*n));
bevel=max(bevel,brush.segment(p,c+float2(.17,-.07),c+float2(.17,.08),.057)*panel);
wake=max(wake,brush.segment(p,c-float2(.48,.08),c-float2(.14,.04),.051)*u);
debris=max(debris,brush.bead(p,c+float2(.22+fall*.08,.02),float2(.029,.030))*contact);}
""",
        "CatchAndSet": """
for(int i=0;i<2;i++){float s=2.*i-1.; float2 q=brush.turn(p,float(i)*3.14);
float2 c=float2(.48-.32*charge+.44*contact,.08);
float jaw=brush.plate(q,c,float2(.23,.37),.063); float gap=brush.plate(q,c-float2(.21,0),float2(.10,.22),.031);
core=max(core,jaw-gap*.88);
bevel=max(bevel,brush.ink(abs(q.x-c.x)-.18,.049)*jaw);
debris=max(debris,brush.notch(q,float2(.08,.09*s),float2(.10+.16*fall,.08),.19)*contact);}
wake=brush.oval(p,float2(0,-.37),float2(.55+.26*contact,.13),.24)*contact;
""",
        "ReversePeen": """
float crease=.72-1.26*u; float y=.13*sin(p.x*12)*(1-.71*u);
float slab=brush.plate(p,float2(.05,-.15),float2(.76,.35),.073);
float punch=brush.ink(p.x-crease+.34*p.y,.16);
core=slab*(.43+.45*punch);
bevel=brush.ink(p.y-y,.057)*slab*(1-smoothstep(.14,.57,p.x-crease));
wake=brush.ink(p.x-crease-.22*fall,.06)*slab*contact;
for(int i=0;i<4;i++){debris=max(debris,brush.bead(p,float2(crease,-.34+i*.20),float2(.047,.046))*slab*u);}
""",
        "PressureVessel": """
for(int i=0;i<3;i++){float n=i/2.; float2 c=float2((n-.5)*(.26+.72*u),.35-.50*u+n*.10);
float bevelBox=brush.plate(p,c,float2(.32,.31-.13*u),.11);
core=max(core,bevelBox*(.89-.28*n));
bevel=max(bevel,brush.segment(p,c+float2(-.24,.24-.10*u),c+float2(.25,.15-.09*u),.070)*bevelBox);
wake=max(wake,brush.segment(p,c-float2(.21,.21),c+float2(.29,-.13),.075)*fall);
debris=max(debris,brush.bead(p,c+float2((n-.5)*.34,.22+.09*fall),float2(.051,.062))*contact);}
""",
    },
    "S09": {
        "FrostFang": """
float2 q=brush.turn(p,.62);
float tip=-.52+.84*u; float2 q1=q-float2(tip,0);
float fang=brush.notch(q1,float2(0,0),float2(.34,.13),.31);
core=fang*.8+brush.bead(q1,float2(.05,0),float2(.29,.12))*(1-contact);
bevel=brush.segment(q1,float2(-.23,0),float2(.19,0),.052)*(1-.49*contact)+fang*.39;
for(int i=0;i<4;i++){float n=i/3.; float2 d=brush.direction(.4+2.8*n);
debris=max(debris,brush.segment(p,float2(tip,-.2),float2(tip,-.2)+d*(.14+.37*contact),.030)*contact);}
wake=brush.oval(p,float2(tip,-.33),float2(.20+.32*contact,.06+.16*contact),.20)*contact;
""",
        "GlacierVeil": """
for(int i=0;i<7;i++){float n=i/6.; float x=n*1.21-.60; float drop=smoothstep(.12+.15*n,.66+.18*n,t);
float top=.71-drop*.34; float base=top-.25-.49*drop;
float shiver=.028*sin(t*22+i);
core=max(core,brush.segment(p,float2(x,top),float2(x+shiver,base),.10+.02*drop)*(.62+.34*sin(1.6*n+1.2)));
bevel=max(bevel,brush.segment(p,float2(x+.032,top-.045),float2(x+shiver+.014,base+.11),.034));
wake=max(wake,brush.oval(p,float2(x,base),float2(.14+.057*fall,.086),.18)*contact);
debris=max(debris,brush.notch(p,float2(x,base),float2(.028,.081),.24)*contact);}
""",
        "ColdSink": """
float draw=.76-1.41*u; float bed=1-smoothstep(.36,.56,abs(p.y));
float vein=sin(p.x*12+7*p.y)*.055;
float front=brush.ink(p.x-draw-p.y*.26,.21);
core=front*bed+wake*.2; bevel=brush.ink(p.x-draw-p.y*.26,.054)*bed;
wake=brush.ink(p.y-vein,.072)*bed*step(draw,p.x)*u;
for(int i=0;i<4;i++){float y=(i-1.5)*.19;
debris=max(debris,brush.segment(p,float2(draw,y),float2(draw+.22+.07*sin(i),y-.09),.023)*contact);}
""",
        "WhiteBreath": """
float2 start=float2(-.60,-.15);
for(int i=0;i<6;i++){float n=i/5.; float2 d=brush.direction(-.59+1.17*n);
float length1=.19+.98*u*(1-.22*abs(n-.5));
float2 edge=start+d*length1;
core=max(core,brush.segment(p,start+d*.05,edge,.11)*(.8-.4*abs(n-.5)));
bevel=max(bevel,brush.segment(p,edge-d*.17,edge,.042));
wake=max(wake,brush.notch(p,edge,float2(.12,.09),.16)*contact);
debris=max(debris,brush.bead(p,edge+d*.13*fall,float2(.037,.029))*contact);}
""",
        "HeatEclipse": """
float shrink=.78-.56*charge;
for(int i=0;i<7;i++){float n=i/6.; float2 d=brush.direction(.31+i*.8976); float2 q=brush.turn(p,-(.31+i*.8976));
float2 inward=d*shrink; float outward=.16+.41*contact;
float blade=brush.notch(q,float2(outward,0),float2(.23+.14*contact,.11),.30)*contact;
core=max(core,blade+brush.segment(p,inward,inward+d*.21,.064)*approach*.57);
bevel=max(bevel,brush.segment(q,float2(outward-.19,.03),float2(outward+.26,0),.045)*contact);
wake=max(wake,brush.notch(q,float2(outward+.10*fall,0),float2(.27,.08),.14)*fall);
debris=max(debris,brush.bead(p,d*(outward+.22+.06*fall),float2(.037,.028))*contact);}
""",
    },
    "S10": {
        "StaticQuill": """
float jitter=.06*sin(floor(t*24)*3.14+12*p.x); float2 near0=float2(-.62,.34), far0=float2(.63,.16);
float2 z0=float2(-.2,.03+jitter), z1=float2(.19,.30-jitter), z2=float2(.46,-.19);
float bolt=max(max(brush.segment(p,near0,z0,.065),brush.segment(p,z0,z1,.057)),max(brush.segment(p,z1,z2,.063),brush.segment(p,z2,far0,.042)));
core=bolt*(1-contact*.7);
bevel=bolt*.76;
debris=brush.bead(p,z2+float2(.07*fall,-.07),float2(.11,.057))*contact;
wake=brush.oval(p,z2+float2(.08,-.10),float2(.14+.34*contact,.12),.16)*contact;
""",
        "ArcVolley": """
for(int i=0;i<4;i++){float n=i/3.; float x=-.67+1.28*saturate(u-.076*i), y=n*.67-.38;
float2 p0=float2(x-.23,y-.15), p1=float2(x-.02,y+.11), p2=float2(x+.19,y-.043);
float beam=max(brush.segment(p,p0,p1,.072),brush.segment(p,p1,p2,.054));
core=max(core,beam*(1-.16*n));
bevel=max(bevel,brush.segment(p,lerp(p1,p2,.31),p2,.030));
wake=max(wake,brush.segment(p,p0-float2(.28,.04),p1-float2(.19,.08),.043)*u);
debris=max(debris,brush.notch(p,p2+float2(.06*fall,-.08),float2(.053,.078),.24)*contact);}
""",
        "InductionBed": """
float magnet = sin(12*p.x + u*7)*.075; float rise=.62*contact;
wake=brush.oval(p,float2(0,-.34),float2(.70,.20),.20)*u;
for(int i=0;i<11;i++){float n=i/10.;float x=(n-.5)*1.39;float y=-.32+.17*sin(i*3.1)+rise*(.4+.6*sin(i*2.2)*sin(i*2.2));
float tilt=.10*cos(i*2.3+t*11);
float filament=brush.segment(p,float2(x,y),float2(x+tilt,y+.14+.034*cos(i)),.044);
core=max(core,filament*.76);
bevel=max(bevel,brush.segment(p,float2(x+tilt*.7,y+.11),float2(x+tilt,y+.17),.027));
debris=max(debris,brush.bead(p,float2(x+tilt,y+.22),float2(.024,.037))*contact);}
bevel=max(bevel,brush.ink(p.y-magnet+.38,.034)*(1-smoothstep(.63,.77,abs(p.x)))*approach);
""",
        "OpposedPoles": """
for(int i=0;i<2;i++){float sg=2.*i-1.; float2 q=p*float2(sg,1);
float x=.77-.64*u; float2 c=float2(x,-.1);
float jag=abs(frac(3.8*q.y+floor(t*23)*.25)-.5)*.19;
float field=brush.ink(q.x-x+jag,.13)*(1-smoothstep(.46,.71,abs(q.y)));
core=max(core,field*.8);
bevel=max(bevel,brush.ink(q.x-x+jag,.040)*(1-smoothstep(.43,.69,abs(q.y))));
wake=max(wake,brush.ink(q.x-x+jag-.16*u,.052)*field*u);
debris=max(debris,brush.segment(p,c*float2(sg,1),float2(.05*sg,-.31-.16*fall),.031)*contact);}
""",
        "FaradayFan": """
for(int i=0;i<7;i++){float n=i/6.; float x=n*1.43-.71; float top=.18+.47*sin(n*3.14)*charge;
float foot=-.45+.17*abs(n-.5);
float2 a0=float2(x,foot), a1=float2(x*.83,top*.77), a2=float2(x*.54,top);
float rib=max(brush.segment(p,a0,a1,.052),brush.segment(p,a1,a2,.049));
core=max(core,rib*.81);
wake=max(wake,rib*.51*fall);
debris=max(debris,brush.bead(p,a2,float2(.049,.038))*contact);}
float tick1=.54-1.13*smoothstep(.15,.56,t); float tick2=.52-1.12*smoothstep(.54,.90,t);
float liveRib=(brush.ink(p.y-tick1,.045)*(1-smoothstep(.52,.64,t))+brush.ink(p.y-tick2,.058)*contact);
bevel=liveRib*(1-smoothstep(.53,.74,abs(p.x)))*(.65+.35*cos(3.4*sin(9*p.x+t*13)));
""",
    },
    "S11": {
        "CheekPop": """
float2 c=float2(-.52+.96*u,-.14);
float2 radii=float2(.12+.25*contact,.10+.31*contact);
float glass=brush.oval(p,c,radii,.16);
core=brush.bead(p,c,radii)*.64;
bevel=glass*(.65+.35*sin(2*p.y+4*p.x));
wake=brush.oval(p,c-float2(.12*fall,.07),radii+float2(.11,.04),.12)*u;
for(int i=0;i<5;i++){float2 d=brush.direction(i*1.37);debris=max(debris,brush.notch(p,c+d*(.31+.22*fall),float2(.046,.072),.18)*contact);}
""",
        "FogbankRoll": """
for(int i=0;i<4;i++){float u1=smoothstep(.08+.087*i,.65+.07*i,t); float phase=i*.71;
float2 c=float2(-.63+1.28*u1-.12*i,.33*sin(phase+u1*1.9));
float2 s=float2(.21,.17+.09*sin(phase+u*3.3));
float edge=brush.oval(p,c,s,.14);
core=max(core,brush.bead(p,c,s)*.73);
bevel=max(bevel,edge*(.65+.35*smoothstep(-.05,.13,p.y-c.y)));
wake=max(wake,brush.oval(p,c-float2(.17,.13),s,.09)*u);
debris=max(debris,brush.bead(p,c+float2(.1,0),float2(.041,.052))*contact);}
""",
        "FalseShore": """
float disc=.32-.72*u;
float horizon=disc+.21*p.x*p.x-.10*sin(p.x*7.1+4.1*t);
float surf=brush.ink(p.y-horizon,.14)*(1-smoothstep(.59,.83,abs(p.x)));
core=surf;
bevel=brush.ink(p.y-horizon,.043)*surf;
wake=brush.ink(p.y-horizon+.14*u,.055)*surf*contact;
float points=smoothstep(.5,.98,sin(17*p.x+3*contact));
debris=brush.ink(p.y-horizon+.09*fall,.05)*points*surf*contact;
""",
        "DoubleExposure": """
float separation=.36*sin(3.14159*u);
for(int i=0;i<2;i++){float s=2.*i-1.; float2 center=float2(s*separation,s*separation*.33);
float2 q=brush.turn(p-center,s*.5*sin(3.14*u)); float2 ext=float2(.45,.23);
float lens=brush.oval(q,float2(0,0),ext,.16);
core=max(core,brush.bead(q,float2(0,0),ext)*.65);
bevel=max(bevel,lens*(.70+.30*smoothstep(-.23,.22,s*q.x)));
wake=max(wake,brush.oval(q,float2(s*.11*fall,-.14*fall),ext+float2(.088,.23*fall),.13)*contact);}
debris=brush.notch(p,float2(0,0),float2(.22,.067),.27)*contact;
""",
        "HallOfDew": """
for(int i=0;i<6;i++){float n=i/6.; float phi=6.283*n+.5+u*3.4;
float2 offset=brush.direction(phi)*float2(.49,.29)*(1-.41*contact);
float2 q=brush.turn(p-offset,-phi*.61); float2 lens=float2(.10+.11*cos(phi)*cos(phi),.28);
float body=brush.bead(q,float2(0,0),lens);
core=max(core,body*(1-.47*fall));
bevel=max(bevel,brush.oval(q,float2(0,0),lens,.16)*(1-.41*fall));
wake=max(wake,brush.oval(q,float2(.08,.04),lens+float2(.03,.11),.09)*u);
debris=max(debris,brush.notch(q,float2(0,.17-.12*contact),float2(.08,.06),.30)*contact);}
""",
    },
    "S12": {
        "KeelShove": """
for(int i=0;i<2;i++){float sg=2*i-1.; float2 q=p*float2(sg,1);
float wall=q.x-.12-.58*u+.31*q.y*q.y;
float reach=smoothstep(-.36,-.13,q.y)*(1-smoothstep(.48,.76,q.y));
core=max(core,brush.ink(wall,.20)*reach);
bevel=max(bevel,brush.ink(wall,.064)*reach);
wake=max(wake,brush.ink(wall+.22*u,.078)*reach*contact);
for(int j=0;j<3;j++){float y=-.19+.23*j;
debris=max(debris,brush.bead(q,float2(.24+.49*u-.28*y*y,y+.18*fall),float2(.023,.056))*contact);}}
""",
        "Bowbreaker": """
float2 c=float2(0,-.23+.1*u); float2 q=p-c;
float embankment=.20+.51*charge-.31*contact; float curl=length(q/float2(1,.62))-.063*sin(5*a+t*4);
core=brush.ink(curl-embankment,.22);
bevel=brush.ink(curl-embankment,.045)*(.71+.29*sin(a*7+6*u));
wake=brush.ink(curl-embankment-.13*u,.065)*contact;
for(int i=0;i<7;i++){float2 d=brush.direction(i*.8976);float2 foam=c+d*float2(1,.65)*(embankment+.12+.13*fall);
debris=max(debris,brush.bead(p,foam,float2(.025,.065))*contact);}
""",
        "BilgeSurge": """
float advance=-.70+1.40*abs(2*u-1);
float bank=p.y-.24*cos(p.x*3.1)+.044*sin(p.x*13+3*u);
float lane=1-smoothstep(.35,.66,abs(bank)); float crest=p.x-advance;
core=brush.ink(crest,.22)*lane;
bevel=brush.ink(crest,.057)*lane;
wake=brush.ink(crest-.22*u,.089)*lane*contact;
for(int j=0;j<4;j++){float n=j/3.;float y=(n-.5)*.78;
debris=max(debris,brush.bead(p,float2(advance-.095*fall,y),float2(.071,.038))*lane*contact);}
""",
        "HullRoll": """
float2 q=brush.turn(p,-.39);float spine=q.y+.44-.91*u-.16*cos(q.x*4.8);
float girth=1-smoothstep(.45,.76,abs(q.x)); float curl=brush.ink(spine,.19)*girth;
core=curl;
bevel=brush.ink(spine,.061)*girth;
wake=brush.ink(spine-.25*u,.084)*girth*contact;
for(int i=0;i<5;i++){float x=(i-2.)*.24;float y=-.40+.89*u+.16*cos(x*4.8);
debris=max(debris,brush.bead(q,float2(x-.07*fall,y+.17*fall),float2(.043,.029))*contact);}
""",
        "DryDock": """
float r1=length(p*float2(1,1.45))-.052*cos(a*6+6*u);
float edge=.40+.30*charge-.57*contact;
float basin=brush.ink(r1-edge,.20);
core=basin;
bevel=brush.ink(r1-edge,.049)*(0.70+.30*cos(a*9+5*u));
wake=brush.oval(p,float2(0,0),float2(.30+.32*charge,.25+.22*charge),.087)*u;
for(int i=0;i<8;i++){float2 d=brush.direction(i*.7854+.15);
debris=max(debris,brush.bead(p,d*float2(1,.69)*(edge+.06+.22*fall),float2(.039,.027))*contact);}
""",
    },
    "S13": {
        "ChiselTap": """
float2 origin=float2(-.55,-.37);
for(int i=0;i<4;i++){float n=i/3.;float2 end=origin+brush.direction(.17+n*.72)*(.28+.86*u*(1-.28*n));
float2 q=lerp(origin,end,.55)+float2(.04,.088*(.5+n));
float crack=max(brush.segment(p,origin,q,.063),brush.segment(p,q,end,.058));
core=max(core,crack);
bevel=max(bevel,brush.segment(p,lerp(q,end,.61),end,.036)*crack);
wake=max(wake,brush.segment(p,q-float2(0,.12),end-float2(.09,.16),.051)*u);
debris=max(debris,brush.notch(p,end+float2(.07,.13*fall),float2(.04,.07),.24)*contact);}
""",
        "HollowRoll": """
for(int i=0;i<3;i++){float n=i/2.;float rip=smoothstep(.09+.13*n,.58+.08*n,t);
float x=-.63+1.12*rip;float y=p.y+.33-n*.35;
float seam=p.x-x+.09*sin(p.y*14+4*i);
float section=1-smoothstep(.14,.27,abs(y));
core=max(core,brush.ink(seam,.15)*section);
bevel=max(bevel,brush.ink(seam,.039)*section);
wake=max(wake,brush.ink(seam+.20*rip,.055)*section*rip);
debris=max(debris,brush.bead(p,float2(x+.12*fall,-.22+n*.41),float2(.041,.052))*contact);}
""",
        "SoundingBore": """
float hole=.52-.34*contact;float r1=length(p*float2(1,1.46))+.046*cos(a*7+6*u);
core=brush.ink(r1-hole,.17)*(1-.41*fall);
bevel=brush.ink(r1-hole,.043)*(.81+.19*cos(a*9));
wake=brush.oval(p,float2(0,-.16),float2(.54,.19),.16)*contact;
for(int i=0;i<7;i++){float2 d=brush.direction(i*.8976);float st=1-.53*contact;
debris=max(debris,brush.segment(p,d*float2(1,.69)*hole*st,d*float2(1,.69)*(hole*.21+.047),.022)*contact);}
""",
        "HeartwoodBeat": """
float2 q=brush.turn(p,.785);float h=.10+.47*u; float span=1-smoothstep(.43,.62,max(abs(q.x),abs(q.y)));
for(int i=0;i<2;i++){float2 po=lerp(q,q.yx,float(i));float wave=abs(po.x)-h+.05*sin(po.y*15+t*6);
core=max(core,brush.ink(wave,.18)*span);
bevel=max(bevel,brush.ink(wave,.056)*span);
wake=max(wake,brush.ink(wave+.15*u,.054)*span*contact);
debris=max(debris,brush.notch(po,float2(.31*i,.21),float2(.05,.09),.24)*contact);}
""",
        "FaultDrum": """
float head=-.78+1.38*u;
for(int i=0;i<5;i++){float n=i/4.; float x=p.x-head+n*.21; float y=p.y+.14*cos((i-2.)*.67);
float corr=x+.063*cos(y*19+.42*i);float reach=1-smoothstep(.25,.51,abs(y));
core=max(core,brush.ink(corr,.14-.055*n)*reach*(.92-.27*n));
bevel=max(bevel,brush.ink(corr,.048-.019*n)*reach*(.95-.45*n));
wake=max(wake,brush.ink(corr+.22*fall,.036)*reach*u);
debris=max(debris,brush.notch(p,float2(head+.06-n*.30,.08*sin(i*3.2)+.15*fall),float2(.038,.06),.26)*contact);}
""",
    },
}
