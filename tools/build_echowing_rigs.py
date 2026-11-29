"""Build portable Studio models and the bat-only audition place. Requires NumPy."""
import itertools
import math
from pathlib import Path
import xml.etree.ElementTree as ET

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "world" / "art" / "Echowing"
IDS = itertools.count()
I = np.identity(3)
V = np.array
STYLES = ("Moon Mochi", "Night Signal", "Vesperglass")


def item(parent, cls, name):
    obj = ET.SubElement(parent, "Item", {"class": cls, "referent": f"RBX{next(IDS)}"})
    props = ET.SubElement(obj, "Properties")
    ET.SubElement(props, "string", name="Name").text = name
    return obj


def prop(obj, kind, name, value):
    ET.SubElement(obj.find("Properties"), kind, name=name).text = str(value)


def number(x):
    return f"{x:.6f}".rstrip("0").rstrip(".") or "0"


def components(obj, kind, name, keys, values):
    el = ET.SubElement(obj.find("Properties"), kind, name=name)
    for k, v in zip(keys, values):
        ET.SubElement(el, k).text = number(v)


def frame(obj, name, p=(0, 0, 0), rot=I):
    components(obj, "CoordinateFrame", name,
               ["X", "Y", "Z"] + [f"R{r}{c}" for r in range(3) for c in range(3)],
               [*p, *rot.flat])


def ref(obj, key, target):
    prop(obj, "Ref", key, target.get("referent"))


def angles(x=0, y=0, z=0):
    x, y, z = np.radians([x, y, z])
    sx, sy, sz = np.sin([x, y, z])
    cx, cy, cz = np.cos([x, y, z])
    return V([[1,0,0],[0,cx,-sx],[0,sx,cx]]) @ V([[cy,0,sy],[0,1,0],[-sy,0,cy]]) @ V([[cz,-sz,0],[sz,cz,0],[0,0,1]])


def unit(x):
    return x / np.linalg.norm(x)


def solid(parent, name, p, size, color, rot=I, shape="Ball", material=272, anchored=False):
    obj = item(parent, "WedgePart" if shape == "Wedge" else "Part", name)
    for key, val in (("Anchored", anchored), ("CanCollide", False), ("CanTouch", False),
                     ("CanQuery", False), ("Massless", True)):
        prop(obj, "bool", key, str(val).lower())
    prop(obj, "token", "Material", material)
    prop(obj, "Color3uint8", "Color3uint8", int("ff"+color,16))
    for key in ("TopSurface", "BottomSurface"):
        prop(obj, "token", key, 0)
    if shape != "Wedge":
        prop(obj, "token", "shape", {"Ball":0,"Block":1,"Cylinder":2}[shape])
    components(obj, "Vector3", "size", "XYZ", size)
    frame(obj, "CFrame", p, rot)
    return obj


class Rig:
    def __init__(self, parent, style, origin):
        self.model = item(parent, "Model", style)
        self.style = style
        self.origin = V(origin)
        self.bones = {}
        self.joint("Root", None, (0,0,0))
        ref(self.model, "PrimaryPart", self.bones["Root"][0])
        controller = item(self.model, "AnimationController", "AnimationController")
        item(controller, "Animator", "Animator")

    def joint(self, name, parent, position):
        pos = V(position)
        node = solid(self.model, name, pos+self.origin, (.05,)*3, "ffffff", anchored=parent is None)
        prop(node,"float","Transparency",1)
        self.bones[name] = (node,pos,parent)
        if parent:
            pnode, pivot, _ = self.bones[parent]
            motor = item(pnode,"Motor6D",name)
            ref(motor,"Part0",pnode)
            ref(motor,"Part1",node)
            frame(motor,"C0",pos-pivot)
            frame(motor,"C1")
        return node

    def socket(self, name, bone, position):
        node, pivot, _ = self.bones[bone]
        frame(item(node,"Attachment",name),"CFrame",V(position)-pivot)

    def shape(self, bone, name, pos, size, color, rot=I, shape="Ball", material=272):
        node = self.bones[bone][0]
        obj = solid(node,name,self.origin+pos,size,color,rot,"Block" if shape=="Ball" else shape,material)
        if shape=="Ball":
            prop(item(obj,"SpecialMesh","Surface"),"token","MeshType",3)
        weld = item(obj,"Weld","Bind")
        ref(weld,"Part0",node)
        ref(weld,"Part1",obj)
        frame(weld,"C0",V(pos)-self.bones[bone][1],rot)
        frame(weld,"C1")
        return obj

    def line(self,bone,name,a,b,width,color,material=272):
        a,b = V(a),V(b)
        x = unit(b-a)
        y = unit(np.cross((0,0,1) if abs(x[2])<.9 else (0,1,0),x))
        rot = np.column_stack((x,y,np.cross(x,y)))
        self.shape(bone,name,(a+b)/2,(np.linalg.norm(b-a)+.012,width,width),color,rot,"Cylinder",material)

    def tris(self,bone,name,a,b,c,color,thickness=.024,material=272):
        a,b,c = map(lambda p: V(p,dtype=float),(a,b,c))
        # Split across the altitude to the longest edge. Both pieces are right wedges.
        a,b,c = max(((a,b,c),(b,c,a),(c,a,b)),key=lambda t: np.linalg.norm(t[2]-t[1]))
        back = unit(c-b)
        right = unit(np.cross(c-a,b-a))
        up = np.cross(back,right)
        h = abs((a-b) @ up)
        for end, axis, normal in ((b,back,right),(c,-back,-right)):
            length = abs((a-end) @ back)
            if min(h,length) > .002:
                self.shape(bone,name,(a+end)/2,(thickness,h,length),color,
                           np.column_stack((normal,up,axis)),"Wedge",material)

    def plaque(self,bone,name,points,color,thickness=.026):
        for i in range(1,len(points)-1):
            self.tris(bone,name,points[0],points[i],points[i+1],color,thickness)


def gem(r,bone,name,center,radii,palette,sides=8):
    x,y,z=center
    w,h,d=radii
    rings=[]
    for height,scale in ((-.52,.72),(.14,1),(.64,.74)):
        rings.append([(x+w*scale*math.sin(a),y+h*height,z-d*scale*math.cos(a))
                      for a in ((i+.5)*math.tau/sides for i in range(sides))])
    for i in range(sides):
        j=(i+1)%sides
        for level,(lo,hi) in enumerate(zip(rings,rings[1:])):
            r.plaque(bone,name,[lo[i],lo[j],hi[j],hi[i]],palette[(i+level)%len(palette)],.013)
        r.tris(bone,name,(x,y+h,z),rings[-1][i],rings[-1][j],palette[(i+2)%len(palette)],.013)
        r.tris(bone,name,(x,y-h,z),rings[0][i],rings[0][j],palette[i%len(palette)],.013)


def detail_signal(r):
    b,n="Body","Head"
    # The high mantle wraps the shoulders. Its split lining trails behind the feet.
    for s in (-1,1):
        def p(x,y,z): return V((s*x,y,z))
        r.shape(n,"Jaw guard",p(.245,1.415,-.411),(.313,.235,.173),"557489",angles(-8,-s*22,-s*17))
        r.plaque(n,"Hood cheek blade",[p(.43,1.60,-.429),p(.60,1.70,-.22),p(.515,1.43,-.297),p(.345,1.34,-.428)],"283F57",.044)
        r.line(n,"Cheek inlay",p(.379,1.39,-.439),p(.49,1.48,-.349),.023,"6797A2")
        r.plaque(n,"Lens reflection",[p(.155,1.65,-.596),p(.397,1.719,-.478),p(.31,1.655,-.527)],"FFFADE",.025)
        # Curved dark backing joins the mask to the side and back of the cowl.
        side=[p(.475,1.727,-.37),p(.513,1.737,-.16),p(.484,1.702,.065),p(.34,1.665,.185)]
        for j,(a,v) in enumerate(zip(side,side[1:])):
            drop=V((0,-.08,0))
            r.plaque(n,"Cowl band",[a,v,v+drop,a+drop],"1A2C40",.038)
            r.line(n,"Cowl seam",a,v,.019,"638C98")
        r.shape(n,"Muzzle plane",p(.078,1.428,-.558),(.188,.12,.104),"8396A1")
        r.tris(n,"Small ivory canine",p(.124,1.401,-.590),p(.076,1.396,-.606),p(.108,1.331,-.588),"F6E7BE")
        r.shape(b,"Hip",p(.197,.686,.052),(.30,.46,.37),"35465D",angles(-9,0,s*12))
        r.shape(b,"Boot cuff",p(.236,.559,-.04),(.30,.141,.312),"315A68",angles(-12,0,s*8))
        for j in (0,1):
            r.tris(b,"Toe claw",p(.166+.09*j,.397,-.173),p(.217+.09*j,.396,-.169),p(.204+.09*j,.338,-.215),"D7BB86",.026)
        lobes=[p(0,1.39,.39),p(.36,1.44,.32),p(.504,1.28,.264),
               p(.576,.59,.482),p(.40,.675,.514),p(.29,.415,.546),p(.16,.651,.562),p(0,.57,.566)]
        for j in range(1,len(lobes)-1):
            r.tris(b,"Mantle lining",lobes[0],lobes[j],lobes[j+1],"266479" if j<4 else "23576D",.034)
        for j in range(3,7):
            r.line(b,"Cape edge",lobes[j],lobes[j+1],.031,"D7A85F")
        r.line(b,"Back dart",p(.32,1.38,.36),p(.42,.71,.514),.032,"438492")
        r.shape(b,"Shoulder clasp",p(.36,1.362,-.248),(.155,.16,.092),"B58B4F",angles(0,-s*27))
        r.shape(b,"Clasp enamel",p(.365,1.369,-.283),(.092,.093,.051),"9EE0D6",angles(0,-s*27))
        r.plaque(b,"Chest chevron",[p(.018,1.23,-.350),p(.395,1.347,-.265),p(.329,1.238,-.32),p(.055,1.15,-.369)],"438390",.031)
        for j in (0,1):
            r.line(b,"Gorget trim",p(.143+.11*j,1.19+.041*j,-.363+.018*j),p(.212+.11*j,1.213+.041*j,-.354+.018*j),.020,"CDAA72")
    # A circular resonator reads like hardware in side view. The waveform repeats
    # at larger scale across the back, where a following player's camera sees it.
    r.shape(b,"Transmitter bezel",(0,1.005,-.320),(.403,.373,.101),"C69B5A")
    r.shape(b,"Transmitter enamel",(0,1.006,-.366),(.339,.307,.05),"1F394D")
    points=[(-.128,0),(-.080,0),(-.046,.045),(-.013,-.061),(.038,.096),(.063,0),(.13,0)]
    for a,v in zip(points,points[1:]):
        r.line(b,"Transmitter signal",(a[0],1.006+a[1],-.398),(v[0],1.006+v[1],-.398),.026,"FFE8AC")
        r.line(b,"Mantle signal",(a[0]*2.2,.982+a[1]*1.85,.518-a[1]*.39),
               (v[0]*2.2,.982+v[1]*1.85,.518-v[1]*.39),.039,"EFCA83")
    for s in (-1,1):
        for radius in (.14,.201):
            arc=[(s*(.242+radius*math.cos(a)),.982+radius*math.sin(a),.517-radius*math.sin(a)*.22)
                 for a in (-.66,-.33,0,.33,.66)]
            for a,v in zip(arc,arc[1:]): r.line(b,"Back echo",a,v,.021,"83B3B7")


def face(r,k):
    plush,hero=k==0,k==1
    b="Body"; n="Head"
    if plush:
        r.shape(b,"Bean belly",(0,.93,.06),(1.03,1.17,.83),"475587")
        r.shape(b,"Velvet bib",(0,.90,-.304),(.68,.79,.24),"C5CEE6")
        r.shape(n,"Stuffed head",(0,1.56,-.09),(1.36,1.06,1.05),"59699D")
        for s in (-1,1):
            r.shape(n,"Button eye",(s*.259,1.60,-.573),(.22,.245,.105),"201D37",angles(0,-s*12))
            r.shape(n,"Glass glint",(s*.259-.034,1.65,-.622),(.059,.061,.026),"FFF8E9")
            r.shape(n,"Embroidered blush",(s*.405,1.435,-.482),(.16,.075,.048),"F3A9B4",angles(0,-s*23))
            r.shape(n,"Cream muzzle",(s*.087,1.414,-.578),(.24,.171,.14),"F1DDCF")
            r.shape(b,"Soft paw",(s*.263,.46,-.09),(.34,.34,.43),"394575",angles(9,0,s*13))
            for j in range(2):
                r.line(b,"Paw embroidery",(s*(.20+j*.07),.47,-.29),(s*(.22+j*.07),.51,-.29),.016,"B9BACF")
        r.shape(n,"Plum nose",(0,1.477,-.653),(.135,.086,.082),"513449")
        for s in (-1,1):
            r.tris(n,"Milk tooth",(s*.111,1.37,-.623),(s*.06,1.37,-.64),(s*.087,1.31,-.622),"FFF1DF")
            r.shape(n,"Cheek tuft",(s*.56,1.43,-.12),(.27,.22,.42),"59699D",angles(0,0,s*18))
        for j in range(4):
            r.line(b,"Bib stitch",(.045,.67+.09*j,-.417),(.016,.704+.09*j,-.424),.017,"8291B5")
    elif hero:
        r.shape(b,"Tapered suit",(0,1.05,.06),(.87,1.34,.68),"23364E")
        r.shape(b,"Cape yoke",(0,1.31,.04),(1.13,.53,.78),"167384")
        r.shape(n,"Ink hood",(0,1.62,-.14),(1.06,.94,.82),"203249")
        r.shape(n,"Chin",(0,1.40,-.483),(.58,.37,.22),"567890")
        for s in (-1,1):
            def p(x,y,z): return (s*x,y,z)
            r.plaque(n,"Swept domino mask",[p(.025,1.68,-.573),p(.58,1.91,-.30),p(.49,1.53,-.44),p(.18,1.46,-.555)],"102233",.062)
            r.plaque(n,"Ivory lens",[p(.092,1.655,-.609),p(.455,1.755,-.444),p(.365,1.588,-.514),p(.18,1.566,-.579)],"FFF2C7",.04)
            r.line(n,"Ink brow",p(.06,1.69,-.61),p(.49,1.83,-.418),.043,"101D30")
            r.shape(b,"Boot",(s*.24,.46,-.015),(.29,.46,.37),"152338",angles(-18,0,s*7))
            r.plaque(b,"Forked collar",[p(0,1.28,-.392),p(.49,1.47,-.27),p(.26,1.15,-.393)],"F3AC4E")
        r.shape(n,"Nose",(0,1.50,-.592),(.17,.105,.098),"162235")
        detail_signal(r)
    else:
        gem(r,b,"Sapphire keel",(0,1.03,0),(.52,.75,.40),["19485F","285772","366C84","213C63"],7)
        gem(r,n,"Cut lapis mask",(0,1.65,-.10),(.60,.48,.49),["444B88","384978","54568F","5667A3","344D70"],8)
        for s in (-1,1):
            def p(x,y,z): return (s*x,y,z)
            r.plaque(n,"Gold eye bezel",[p(.07,1.64,-.563),p(.30,1.77,-.513),p(.455,1.70,-.38),p(.29,1.51,-.51)],"D9B675",.041)
            r.plaque(n,"Opal eye",[p(.12,1.64,-.583),p(.30,1.73,-.538),p(.40,1.68,-.437),p(.285,1.55,-.539)],"B8FFF0")
            r.line(n,"Slit pupil",p(.265,1.60,-.575),p(.28,1.69,-.56),.034,"1B2D50")
            gem(r,b,"Crystal talon",p(.23,.49,-.04),(.12,.24,.14),["334B7B","587597","2C435F"],4)
        gem(r,n,"Forehead opal",(0,1.90,-.47),(.098,.158,.058),["B1FFF6","69CBDE","EBEEFD"],4)
        gem(r,n,"Cut crystal muzzle",(0,1.47,-.47),(.196,.112,.094),["7073A4","898AB3","676E9C"],5)
        gem(r,n,"Obsidian nose",(0,1.54,-.55),(.101,.066,.061),["283653","30445E","395272"],4)
        gem(r,b,"Pendant",(0,1.05,-.36),(.23,.36,.105),["82E2DF","5388B6","B4FCED","5974B5"],4)


def ears(r,k,s,bone):
    def p(x,y,z): return (s*x,y,z)
    if k==0:
        r.shape(bone,"Padded ear rim",p(.441,2.065,-.04),(.49,.90,.31),"455887",angles(-7,0,-s*23))
        r.shape(bone,"Icy ear lining",p(.450,2.09,-.183),(.345,.68,.125),"BCE9EF",angles(-7,0,-s*23))
        r.shape(bone,"Acoustic fold",p(.388,1.976,-.240),(.113,.37,.049),"87B6CC",angles(-7,0,-s*26))
        return
    outline = ([(.22,1.88),(.29,2.19),(.71,2.61),(.64,2.15),(.49,1.89)]
               if k==1 else [(.19,1.93),(.20,2.16),(.53,2.59),(.71,2.43),(.67,2.14),(.44,1.91)])
    cx,cy=.445,2.15
    for i,(x,y) in enumerate(outline):
        nx,ny=outline[(i+1)%len(outline)]
        a,b=p(x,y,-.11),p(nx,ny,-.11)
        def inset(xx,yy): return p(cx+(xx-cx)*.73,cy+(yy-cy)*.79,-.155)
        ai,bi=inset(x,y),inset(nx,ny)
        r.tris(bone,"Rear ear facet",a,b,p(cx,cy,.15),"1D344E" if k==1 else "47577E")
        r.plaque(bone,"Ear rim",[a,b,bi,ai],"20364C" if k==1 else "DEBB81",.032)
        r.tris(bone,"Concave ear lining",ai,bi,p(cx,cy,-.062),
               (["D1F3EC","8BB7C3","ACCFCF"] if k==1 else ["A0F0DF","90C9E8","ABAFE7","C2F4EF"])[i%(3 if k==1 else 4)])
    if k==1:
        r.shape(bone,"Acoustic ridge",p(.409,2.063,-.134),(.065,.22,.048),"6B9CA8",angles(-6,0,-s*31))
        for j in range(3):
            a=p(.405+.034*j,2.06+.081*j,-.140)
            r.line(bone,"Receiver fold",a,a+V((s*(.073+.008*j),.044,.007)),.017,"779EA7")


def wing(r,k,s,bone,hand):
    def p(x,y,z): return V((s*x,y,z))
    shoulder=p(.36,1.35,.08)
    wrist=p(.91,1.59,-.035)
    inner=p(.47,.91,.32)
    seam=p(.91,.89,.42)
    leading=p(1.50,1.71 if k!=1 else 1.77,.025)
    tips=[seam,p(1.22,.76,.48),p(1.65,.92,.43),p(2.10,1.35,.24)]
    if k==0:
        leading=p(1.40,1.72,.075)
        tips=[seam,p(1.18,.90,.46),p(1.53,1.02,.38),p(1.93,1.48,.24)]
    if k==2:
        leading=p(1.40,1.94,.08)
        tips=[seam,p(1.19,.65,.54),p(1.74,.96,.48),p(2.12,1.65,.28)]
    edge=["48517B","142C41","BFA176"][k]
    panes=[["7581AD","818AB7","737BA9"],["17677B","207F8A","246875"],["608DC8","A18BC9","5FB0B6"]][k]
    r.plaque(bone,"Inner membrane",[shoulder,wrist,seam,inner],panes[0])
    r.line(bone,"Upper arm",shoulder,wrist,.119,edge)
    r.line(bone,"Membrane hem",inner,seam,.035,edge)
    for i,(a,b) in enumerate(zip(tips,tips[1:])):
        arc=[]
        for t in (0,.25,.5,.75,1):
            pt=a*(1-t)+b*t+V((0,(.105+.039*i)*math.sin(t*math.pi),-.035*math.sin(t*math.pi)))
            arc.append(pt)
        for j,(u,v) in enumerate(zip(arc,arc[1:])):
            if k==2:
                inner_u,inner_v=(wrist*.53+t*.47 for t in (u,v))
                r.tris(hand,"Rose window",wrist,inner_u,inner_v,["82D1CA","9DACE4","83C6DF"][i],.021)
                r.plaque(hand,"Jewel border",[inner_u,u,v,inner_v],panes[i],.021)
                r.line(hand,"Solder",inner_u,inner_v,.022,edge)
            else:
                r.tris(hand,"Scalloped pane",wrist,u,v,panes[i],.021)
            if k!=0: r.line(hand,"Scallop edging",u,v,.026,edge)
        r.line(hand,"Wing finger",wrist,a,.034 if k==2 else .047,edge)
        if k==0:
            for t in (.39,.56,.73):
                start=wrist*(1-t)+a*t+p(.027,0,-.024)
                r.line(hand,"Running stitch",start,start+(a-wrist)*.066,.014,"C6C5DD")
    r.tris(hand,"Leading panel",wrist,leading,tips[-1],panes[-1])
    r.line(hand,"Leading edge",wrist,leading,.086,edge)
    r.line(hand,"Tapered leading edge",leading,tips[-1],.050,edge)
    r.shape(hand,"Wrist cap",wrist,(.13,)*3,edge)
    if k==1:
        r.plaque(hand,"Wing flash",[p(1.035,1.58,-.043),p(1.50,1.705,-.004),p(1.79,1.528,.124),p(1.48,1.61,.025)],"D6AF6B")
        r.shape(hand,"Wrist hinge",wrist,(.156,.158,.162),"274251")
        r.shape(hand,"Hinge pin",wrist+p(0,0,-.076),(.085,.085,.038),"DAB16C")
        r.tris(hand,"Thumb claw",p(.87,1.625,-.063),p(.927,1.627,-.073),p(.915,1.768,-.102),"EDD8AA",.043)
        for i,tip in enumerate(tips[1:3]):
            for t in (.50,.65,.80):
                a=wrist*(1-t)+tip*t+p(.022,0,-.033)
                r.line(hand,"Rib piping",a,a+(tip-wrist)*.087,.014,"81B5B5")
    # Two concentric arcs sweep along the front face of the inner membrane.
    for radius in (.155,.242):
        prev=None
        for t in (0,.33,.66,1):
            a=.2+1.18*t
            cur=p(.48+radius*math.cos(a),1.36-radius*math.sin(a),.038+radius*.49*math.sin(a))
            if prev is not None: r.line(bone,"Echo arc",prev,cur,.024,["D9ECF3","FDE9AA","CEF9F1"][k])
            prev=cur


def build_rig(parent,k,origin=(0,0,0)):
    r=Rig(parent,STYLES[k],origin)
    r.joint("Body","Root",(0,1,.02))
    r.joint("Head","Body",(0,1.43,-.06))
    face(r,k)
    for s,side in ((-1,"L"),(1,"R")):
        ear,arm,hand=("Ear"+side,"Wing"+side,"Wrist"+side)
        r.joint(ear,"Head",(s*.31,1.89,-.045))
        r.joint(arm,"Body",(s*.36,1.35,.08))
        r.joint(hand,arm,(s*.91,1.59,-.035))
        ears(r,k,s,ear)
        wing(r,k,s,arm,hand)
        r.socket("Receiver"+side,ear,(s*.45,2.15,-.16))
    r.socket("CastOrigin","Head",(0,2.12,-.43))
    r.socket("PortraitAim","Head",(0,1.66,-.12))
    r.socket("Label","Root",(0,2.85,0))
    r.socket("GroundFX","Root",(0,0,0))
    clips(r,k)
    return r.model


def sample(mode,t,k):
    # Channel order: body lift, advance, pitch, head pitch/yaw, ear swivel,
    # shoulder lift/sweep and wrist fold. Positive advance moves toward -Z.
    if mode=="Idle":
        wave=math.sin(math.tau*t)
        wrist=math.sin(math.tau*t-.88)
        return (-.12*wave,0,2*wave,3*wave,0,4*wrist,9+42*wave,12+7*wrist,17+13*wrist)
    if mode=="Flight":
        w=math.sin(math.tau*t)
        lag=math.sin(math.tau*(t-.14))
        return (-.10*w,.07*lag,-13+4*lag,8-3*w,0,-11+4*lag,6+(34+3*k)*w,7+7*lag,10+15*lag)
    return {
        0:sample("Idle",0,k),
        .20:(.10,-.06,8,-5,0,-8,-27,7,9),
        .42:(-.10,-.19,17,-12,0,-23,37,21,32),
        .52:(-.15,-.20,19,-15,0,-26,51,26,39),
        .64:(.11,.41,-18,13,0,19,-13,0,-5),
        .78:(.14,.32,-13,10,0,14,-31,3,8),
        1:sample("Idle",0,k),
    }[t]


def clips(r,k):
    folder=item(r.model,"Folder","Animations")
    for mode,duration,points in (("Idle",.72,[j/12 for j in range(13)]),
                                  ("Flight",(.64,.58,.76)[k],[j/12 for j in range(13)]),
                                  ("Cast",1.05,[0,.20,.42,.52,.64,.78,1])):
        seq=item(folder,"KeyframeSequence",mode)
        prop(seq,"bool","Loop",str(mode!="Cast").lower())
        prop(seq,"token","Priority",{"Idle":0,"Flight":1,"Cast":2}[mode])
        for t in points:
            lift,advance,pitch,nod,yaw,ear,flap,sweep,fold=sample(mode,t,k)
            key=item(seq,"Keyframe","Release" if mode=="Cast" and t==.64 else "Keyframe")
            prop(key,"float","Time",number(t*duration))
            if mode=="Cast" and t==.64:
                item(key,"KeyframeMarker","Release")
            poses={}
            for name,(_,_,parent) in r.bones.items():
                pose=item(poses[parent] if parent else key,"Pose",name)
                poses[name]=pose
                transform=I
                delta=(0,0,0)
                sign=-1 if name.endswith("L") else 1
                if name=="Body":
                    delta=(0,lift,-advance)
                    transform=angles(pitch)
                elif name=="Head": transform=angles(nod,yaw)
                elif name.startswith("Ear"): transform=angles(-ear*.23,sign*ear,sign*ear*.46)
                elif name.startswith("Wing"): transform=angles(0,-sign*sweep,sign*flap)
                elif name.startswith("Wrist"): transform=angles(0,-sign*fold,-sign*flap*.22)
                frame(pose,"CFrame",delta,transform)
                prop(pose,"float","Weight",1)


def write_xml(path,xml):
    path.write_bytes(ET.tostring(xml,encoding="utf-8").replace(b"><Item",b">\n<Item"))


def build_place(indices,filename):
    OUT.mkdir(parents=True,exist_ok=True)
    xml=ET.Element("roblox",version="4")
    world=item(xml,"Workspace","Workspace")
    floor=solid(world,"Sweep",(0,-.63,0),(200,1,200),"79879A",shape="Block",anchored=True)
    floor.find("Properties/bool[@name='CanCollide']").text="true"
    solid(world,"Cyclorama",(0,6,11),(200,20,.5),"8594A7",shape="Block",anchored=True)
    camera=item(world,"Camera","Camera")
    camera_pos=V((0,3.4,-15)) if len(indices)>1 else V((1.0,2.55,-5.9))
    back=unit(camera_pos-V((0,1.55,0)))
    right=unit(np.cross((0,1,0),back))
    frame(camera,"CFrame",camera_pos,np.column_stack((right,np.cross(back,right),back)))
    frame(camera,"Focus",(0,1.55,0))
    prop(camera,"float","FieldOfView",36)
    ref(world,"CurrentCamera",camera)
    gallery=item(world,"Folder","Echowing")
    for k in indices:
        style=STYLES[k]
        x=(1-k)*4.85 if len(indices)>1 else 0
        solid(world,style+" base",(x,-.02,0),(.22,4.42,4.42),"39485D",angles(0,0,90),"Cylinder",anchored=True)
        solid(world,style+" top",(x,.10,0),(.06,4.38,4.38),"BDC9D0",angles(0,0,90),"Cylinder",anchored=True)
        build_rig(gallery,k,(x,.36,0))
        model_xml=ET.Element("roblox",version="4")
        build_rig(model_xml,k)
        write_xml(OUT/(style.replace(" ","")+".rbxmx"),model_xml)
    light=item(xml,"Lighting","Lighting")
    prop(light,"float","Brightness",2.4)
    prop(light,"float","ClockTime",13.5)
    for key,rgb in (("Ambient",(.46,.46,.51)),("OutdoorAmbient",(.62,.64,.70)),
                    ("ColorShift_Top",(.10,.075,.055))):
        components(light,"Color3",key,"RGB",rgb)
    player=item(xml,"StarterPlayer","StarterPlayer")
    scripts=item(player,"StarterPlayerScripts","StarterPlayerScripts")
    script=item(scripts,"LocalScript","Audition")
    prop(script,"ProtectedString","Source",(ROOT/"tools"/"echowing_audition.client.luau").read_text(encoding="utf-8"))
    players=item(xml,"Players","Players")
    prop(players,"bool","CharacterAutoLoads","false")
    write_xml(OUT/filename,xml)


if __name__=="__main__":
    build_place(range(3),"Echowing-Audition.rbxlx")
    build_place([1],"NightSignal-Review.rbxlx")
