"""Niagara sprite scores for the post-starter roster.

Each row picks five ordered pairs of main stroke and after-image. Components
share primitive math. The authored pair, motion axes, event count, sweep direction
and timing resolve from the move's own actions and footprint in the species atlas.
"""

import hashlib
import re

from enemy_vfx_shaders import lin
from pet_cast_shaders import PRELUDE, FINISH


PALETTES = {
    "air": ("192E43", "4F9AAD", "B3F5E5", "FFF9CE"),
    "dawn": ("46283C", "D67042", "FFCE78", "FFF6CC"),
    "patina": ("152F31", "338C79", "9CD5A6", "F2EAD0"),
    "water": ("182A49", "346DB2", "68D5E9", "EDFEF4"),
    "refraction": ("2A2045", "8F5ABC", "C4C4FF", "FBF9FF"),
    "ice": ("142B54", "5C9AD8", "B2E1FF", "F4FFFF"),
    "rain": ("122C48", "478AB8", "B0D8DB", "F0FAF0"),
    "stone": ("302B36", "957967", "EDAA83", "FFDCAC"),
    "clock": ("352441", "996681", "EFBBAD", "FFEDC0"),
    "seed": ("253735", "6B9F45", "CFE287", "FCFFD0"),
    "storm": ("211D4B", "7057B1", "E6C672", "FFFEBD"),
    "depth": ("132644", "3D7D92", "89DEC4", "E1FDF2"),
    "ink": ("201F34", "56538E", "AAA1D3", "E8DCFD"),
    "whiteout": ("303754", "8798C0", "D8DDF5", "F7F2FE"),
    "flash": ("192240", "486FC5", "9BDFFF", "F5FFF0"),
    "sand": ("412D25", "B87846", "E8B86D", "FFF1A8"),
    "brass": ("372833", "AC7847", "DBBD73", "FFF5CF"),
    "tide": ("162442", "4D79A8", "91B7EB", "EEECFF"),
    "shadow": ("241F3F", "584077", "BA86BE", "FFDBD2"),
    "aurora": ("252544", "605DB6", "ACF1BB", "FFF1FA"),
    "orbit": ("401B38", "AD4E66", "F3A772", "FFF1D9"),
    "kiln": ("422A3E", "B06A82", "E8B9CA", "FFF4D9"),
    "foil": ("3B2736", "B07946", "F9CF66", "FFF5AA"),
    "ash": ("392A3C", "96596B", "E0A479", "FFEDCB"),
    "wind": ("263650", "557FB7", "C5EFFA", "FDFCE8"),
}


# Five slots in atlas order. In each pair the first motif leads, then sheds the second.
SCORES = {
    "S14": ("air", "slash:hairline jet:comet sling:track hinge:slash sail:fold"),
    "S15": ("dawn", "flare:orb coil:branch prism:lace cascade:tower echo:vanish"),
    "S16": ("patina", "spray:spores backwash:grains veil:stain rewind:shards snow:stain"),
    "S17": ("water", "brace:dunes echo:backwash gates:veil tower:backwash basin:sail"),
    "S18": ("refraction", "slash:shards prism:track hinge:hairline split:shards orb:prism"),
    "S19": ("ice", "shards:snow lens:orb veil:prism parallax:shards orbit:lens"),
    "S20": ("rain", "track:spray helix:rain drop:backwash cross:veil basin:rain"),
    "S21": ("stone", "brace:shards press:fault tower:stamp fault:dunes collapse:grains"),
    "S22": ("clock", "slash:track gears:stamp vanish:hairline rewind:echo cascade:orbit"),
    "S23": ("seed", "pod:spores veil:seeds canopy:pod leaves:track roots:seeds"),
    "S24": ("ice", "shards:snow sail:shards split:spray tilt:prism drift:veil"),
    "S25": ("storm", "branch:hairline grid:branch gates:track rewind:branch canopy:grid"),
    "S26": ("air", "sling:slash arc:track brakes:spray cross:jet canopy:arc"),
    "S27": ("depth", "echo:orb tower:echo rebound:backwash cascade:echo basin:dunes"),
    "S28": ("ink", "pod:stain veil:backwash grid:vanish rewind:veil canopy:stain"),
    "S29": ("whiteout", "slash:snow parallax:lash track:vanish split:stain canopy:parallax"),
    "S30": ("air", "brace:slash press:jet drop:tower rewind:backwash collapse:canopy"),
    "S31": ("flash", "flare:orb jet:branch vanish:stamp parallax:flare constellation:stamp"),
    "S32": ("stone", "slash:dunes fault:grains tunnel:track split:fault collapse:shards"),
    "S33": ("stone", "brace:grains orbit:press counterweight:track collapse:brace tilt:orbit"),
    "S34": ("flash", "flare:branch cross:branch vanish:echo sweep:lash constellation:echo"),
    "S35": ("ice", "gears:shards orbit:snow hinge:hairline brakes:veil cascade:stain"),
    "S36": ("sand", "slash:grains coil:dunes sink:grains parallax:dunes track:hourglass"),
    "S37": ("stone", "brace:stain press:cross fold:fault tilt:lash vault:shards"),
    "S38": ("dawn", "echo:stamp cascade:echo slash:vanish cross:hairline calligraphy:stamp"),
    "S39": ("seed", "spray:spores veil:leaves grid:roots sweep:leaves grow:roots"),
    "S40": ("air", "lash:slash cross:lash rewind:track brakes:slash weave:jet"),
    "S41": ("tide", "press:spray brace:backwash sink:echo tilt:backwash spring:rain"),
    "S42": ("air", "sweep:split coil:track gates:vanish cross:track orbit:split"),
    "S43": ("shadow", "slash:vanish drop:lash edge:stain echo:hairline eclipse:flare"),
    "S44": ("water", "echo:hairline cascade:echo rebound:lash split:echo basin:orb"),
    "S45": ("flash", "branch:flare branch:track gates:vanish rewind:branch constellation:branch"),
    "S46": ("aurora", "pod:prism veil:flare edge:vanish cascade:shards dawn:weave"),
    "S47": ("orbit", "brace:orb comet:flare brakes:track sling:orbit constellation:comet"),
    "S48": ("ice", "comet:shards rain:comet jet:snow arc:shards drop:trail"),
    "S49": ("water", "press:spray edge:rain gates:backwash stamp:veil collapse:spray"),
    "S50": ("brass", "echo:flare constellation:echo cascade:stamp tower:echo eclipse:echo"),
    "S51": ("storm", "branch:flare grid:coil tower:branch fold:branch coil:constellation"),
    "S52": ("ice", "shards:orb orbit:prism tilt:ice crest:orbit conjunction:shards"),
    "S53": ("kiln", "pod:shards rain:lens prism:stain drop:veil kiln:shards"),
    "S54": ("air", "sweep:lash coil:sail cross:veer arc:trail hurricane:sail"),
    "S55": ("stone", "brace:flare press:branch drop:grains rewind:press tower:orbit"),
    "S56": ("shadow", "slash:snow drop:veil edge:vanish parallax:eclipse eclipse:canopy"),
    "S57": ("dawn", "track:flare gears:echo jet:flare cascade:track dawn:track"),
    "S58": ("air", "sweep:slash helix:slash rudder:track hinge:slash split:helix"),
    "L01": ("storm", "branch:flare helix:rain rewind:lash cascade:branch hurricane:branch"),
    "L02": ("water", "lash:spray helix:backwash rudder:trail sail:rain spring:veil"),
    "L03": ("ice", "sweep:snow brakes:lash sink:stain still:vanish eclipse:snow"),
    "L04": ("ash", "pod:grains veil:flare drift:pod grow:grain collapse:spray"),
    "L05": ("brass", "echo:stamp tower:echo rebound:hairline still:echo constellation:echo"),
    "L06": ("brass", "brace:grains jet:press slash:brace cross:press vault:grains"),
    "L07": ("seed", "track:leaves helix:grains tilt:seeds rewind:roots grow:grains"),
    "L08": ("dawn", "flare:hairline cascade:flare edge:track drop:flare dawn:grains"),
    "L09": ("ice", "brace:spray sail:shards grow:shards tilt:spray spring:snow"),
    "L10": ("ice", "brace:snow drop:shards fold:pads parallax:snow collapse:shards"),
    "L11": ("flash", "coil:branch jet:prism gates:hairline arc:branch canopy:weave"),
    "L12": ("depth", "echo:orb lens:echo rebound:backwash parallax:orb tunnel:echo"),
    "L13": ("ice", "lens:snow drop:shards hinge:prism iris:hairline eclipse:shards"),
    "L14": ("foil", "brace:flare fold:press rewind:fold weave:prism dawn:shards"),
    "L15": ("foil", "slash:track helix:trail track:flare cross:trail conjunction:track"),
    "L16": ("foil", "flare:slash cross:branch veil:spores parallax:flare eclipse:track"),
    "L17": ("foil", "brace:flare tower:fold fold:press gates:track vault:fold"),
    "L18": ("foil", "echo:flare cascade:echo grid:hairline canopy:echo vault:constellation"),
    "F01": ("wind", "coil:slash press:helix iris:track rewind:coil hurricane:echo"),
}


STROKES = {
    "slash": ("arc", 1.0, 0.60, 0.67, 0.50, -0.16),
    "hairline": ("stream", 1.0, 0.22, 0.41, 0.08, 0.09),
    "jet": ("stream", 3.0, 0.45, 0.78, 0.22, -0.06),
    "comet": ("stream", 4.0, 0.62, 0.71, 0.48, -0.41),
    "sling": ("arc", 2.0, 0.83, 0.58, 0.76, 0.21),
    "track": ("stream", 4.0, 0.77, 0.73, 0.32, 0.14),
    "hinge": ("plate", 2.0, 0.68, 0.54, 0.92, 0.09),
    "sail": ("plate", 2.0, 0.58, 0.71, 0.59, -0.54),
    "fold": ("plate", 4.0, 0.68, 0.60, 0.77, 0.17),
    "flare": ("radial", 5.0, 0.34, 0.49, 0.50, 0.37),
    "orb": ("bubble", 1.0, 0.54, 0.66, 0.32, -0.09),
    "coil": ("orbit", 2.0, 0.61, 0.57, 0.90, 0.07),
    "branch": ("grid", 3.0, 0.51, 0.73, 0.59, 0.34),
    "prism": ("prisms", 4.0, 0.67, 0.68, 0.69, 0.29),
    "lace": ("veil", 5.0, 0.58, 0.66, 0.58, 0.18),
    "cascade": ("fall", 5.0, 0.70, 0.78, 0.42, 0.11),
    "tower": ("pillars", 4.0, 0.63, 0.64, 0.49, -0.08),
    "echo": ("wave", 3.0, 0.33, 0.57, 0.41, -0.08),
    "vanish": ("puncture", 2.0, 0.44, 0.56, 0.38, -0.05),
    "spray": ("fall", 7.0, 0.74, 0.48, 0.18, -0.23),
    "spores": ("bubble", 7.0, 0.65, 0.52, 0.52, 0.12),
    "backwash": ("wave", 3.0, 0.61, 0.73, 0.64, -0.21),
    "grains": ("fall", 9.0, 0.82, 0.58, 0.23, 0.29),
    "veil": ("veil", 4.0, 0.78, 0.67, 0.49, -0.26),
    "stain": ("puncture", 4.0, 0.54, 0.75, 0.19, 0.07),
    "rewind": ("stream", 2.0, 0.58, 0.68, 0.27, 0.28),
    "shards": ("prisms", 6.0, 0.74, 0.74, 0.81, 0.14),
    "snow": ("fall", 9.0, 0.53, 0.58, 0.50, 0.26),
    "brace": ("plate", 2.0, 0.58, 0.61, 0.31, -0.09),
    "dunes": ("fault", 4.0, 0.61, 0.59, 0.24, 0.12),
    "gates": ("gate", 2.0, 0.75, 0.74, 0.71, 0.15),
    "basin": ("ring", 2.0, 0.59, 0.76, 0.68, -0.27),
    "split": ("divider", 2.0, 0.65, 0.72, 0.71, -0.09),
    "lens": ("bubble", 2.0, 0.55, 0.62, 0.72, 0.12),
    "parallax": ("divider", 3.0, 0.51, 0.70, 0.15, -0.12),
    "rain": ("fall", 6.0, 0.76, 0.76, 0.20, -0.17),
    "helix": ("orbit", 3.0, 0.74, 0.77, 0.85, 0.33),
    "drop": ("fall", 3.0, 0.59, 0.70, 0.18, -0.13),
    "cross": ("grid", 2.0, 0.62, 0.54, 0.82, 0.44),
    "press": ("plate", 3.0, 0.74, 0.70, 0.39, 0.08),
    "fault": ("fault", 5.0, 0.76, 0.67, 0.81, 0.11),
    "stamp": ("puncture", 2.0, 0.55, 0.55, 0.35, 0.43),
    "collapse": ("canopy", 5.0, 0.61, 0.78, 0.55, -0.20),
    "gears": ("ring", 4.0, 0.69, 0.72, 0.62, 0.23),
    "orbit": ("orbit", 3.0, 0.65, 0.77, 0.71, -0.34),
    "pod": ("bubble", 3.0, 0.59, 0.63, 0.71, 0.21),
    "seeds": ("fall", 7.0, 0.56, 0.63, 0.21, -0.11),
    "canopy": ("canopy", 5.0, 0.76, 0.73, 0.56, 0.31),
    "leaves": ("prisms", 5.0, 0.63, 0.62, 0.41, -0.57),
    "roots": ("grid", 6.0, 0.55, 0.62, 0.37, 0.07),
    "tilt": ("plate", 2.0, 0.70, 0.70, 0.89, 0.23),
    "drift": ("veil", 3.0, 0.68, 0.63, 0.56, 0.37),
    "grid": ("grid", 5.0, 0.62, 0.71, 0.83, -0.35),
    "arc": ("arc", 2.0, 0.61, 0.74, 0.65, -0.31),
    "brakes": ("divider", 2.0, 0.75, 0.61, 0.34, -0.30),
    "rebound": ("wave", 3.0, 0.60, 0.77, 0.70, 0.27),
    "lash": ("stream", 3.0, 0.77, 0.66, 0.87, 0.25),
    "sink": ("ring", 2.0, 0.71, 0.75, 0.35, 0.03),
    "tunnel": ("gate", 4.0, 0.67, 0.68, 0.62, -0.36),
    "counterweight": ("divider", 2.0, 0.56, 0.68, 0.59, 0.42),
    "sweep": ("arc", 3.0, 0.75, 0.76, 0.44, 0.08),
    "hourglass": ("divider", 3.0, 0.74, 0.62, 0.35, 0.42),
    "vault": ("canopy", 5.0, 0.71, 0.77, 0.81, -0.10),
    "calligraphy": ("weave", 6.0, 0.65, 0.77, 0.66, 0.23),
    "grow": ("pillars", 6.0, 0.70, 0.76, 0.51, 0.17),
    "weave": ("weave", 4.0, 0.76, 0.76, 0.74, -0.19),
    "spring": ("ring", 3.0, 0.76, 0.72, 0.59, 0.11),
    "edge": ("divider", 1.0, 0.72, 0.71, 0.57, -0.45),
    "eclipse": ("puncture", 2.0, 0.71, 0.80, 0.89, 0.20),
    "constellation": ("constellation", 7.0, 0.68, 0.74, 0.59, 0.51),
    "dawn": ("radial", 9.0, 0.72, 0.72, 0.66, -0.12),
    "trail": ("stream", 5.0, 0.52, 0.75, 0.48, 0.56),
    "ice": ("prisms", 5.0, 0.53, 0.65, 0.59, -0.18),
    "crest": ("wave", 3.0, 0.59, 0.74, 0.71, 0.17),
    "conjunction": ("constellation", 5.0, 0.71, 0.76, 0.84, -0.26),
    "kiln": ("canopy", 7.0, 0.72, 0.75, 0.36, 0.39),
    "veer": ("arc", 3.0, 0.70, 0.57, 0.72, -0.19),
    "hurricane": ("orbit", 6.0, 0.72, 0.77, 0.89, 0.21),
    "rudder": ("plate", 2.0, 0.74, 0.63, 0.67, -0.39),
    "still": ("puncture", 1.0, 0.65, 0.79, 0.57, -0.21),
    "grain": ("fall", 9.0, 0.74, 0.58, 0.28, 0.30),
    "pads": ("gate", 3.0, 0.63, 0.63, 0.35, 0.28),
    "iris": ("gate", 5.0, 0.64, 0.74, 0.88, 0.20),
}


# Each brush returns a filled base and a separate hard edge.
PATTERNS = {
    "arc": """
float angle=atan2(q.y,q.x);
float gate=smoothstep(-.38,.60,cos(angle-ph))*(1-smoothstep(.72,.89,abs(q.y)));
float shell=length(q*float2(1,1.2))-.22-.42*k-.06*bend*sin(angle*N);
form=max(form,brush.ink(shell,.13)*gate);
lip=max(lip,brush.ink(shell,.038)*gate);
""",
    "stream": """
float2 tip=float2(-.65+1.26*k+.08*j,j*span);
float2 back=tip-float2((.25+.26*k)*(1-.24*j*j),j*bend*.29)+float2(0,.12*sin(k*4.1+j));
form=max(form,brush.segment(q,back,tip,.077+.018*sin(ph)));
lip=max(lip,brush.segment(q,lerp(back,tip,.63),tip,.034));
""",
    "plate": """
float2 c=float2(-.28+.56*k,j*span*.72);
float2 w=brush.turn(q-c,ph*.46+j*bend);
float2 size=float2(.15+.20*span,.11+.09*(1-abs(j)));
float face=brush.plate(w,float2(0,0),size,.041);
form=max(form,face);
lip=max(lip,brush.segment(w,float2(size.x-.027,-size.y*.68),float2(size.x-.027,size.y*.78),.043));
""",
    "radial": """
float2 d=brush.direction(j*3.14159+ph*.45);
float from=.067+k*.20+abs(j)*.074;
float to=from+.19+.31*span*(1-abs(j)*.40);
form=max(form,brush.segment(q,d*from,d*to,.077));
lip=max(lip,brush.segment(q,d*from,d*lerp(from,to,.61),.036));
""",
    "bubble": """
float2 c=float2((-.38+.76*k)*(1-abs(j)*.34)+j*.21,j*span*.54+.18*sin(ph+j*2.3));
float2 ext=float2(.12+.23*k,.09+.16*k)*(1-.32*abs(j));
float b=brush.oval(q,c,ext,.22);
form=max(form,brush.bead(q,c,ext)*.72+b*.32);
lip=max(lip,b*smoothstep(-.21,.06,q.y-c.y+.15*sin(j*3.2)));
""",
    "orbit": """
float angle=j*3.14159+ph;
float2 d=brush.direction(angle);
float radius=.19+span*.32+.075*sin(4.2*k+2*j);
float2 tip=d*float2(radius,radius*.67);
float2 back=brush.direction(angle-bend)*float2(radius*.75,radius*.49);
form=max(form,brush.segment(q,back,tip,.096));
lip=max(lip,brush.segment(q,lerp(back,tip,.68),tip,.043));
""",
    "grid": """
float y=j*span;
float2 lo=float2(-.70,y+.17*sin(ph+j));
float2 mid=float2(-.03+.24*sin(ph+j*3.8),y*.62-.10*cos(ph+j*5.2));
float2 hi=float2(.68,y*.81+.17*sin(ph-j*3.7));
float width=.069+.023*sin(j*4);
form=max(form,max(brush.segment(q,lo,mid,width),brush.segment(q,mid,hi,width*.81)));
float2 eye=lerp(lo,hi,k);
lip=max(lip,form*brush.bead(q,eye,float2(.26,.21)));
""",
    "prisms": """
float2 d=brush.direction((j*1.88+ph)*bend);
float2 c=d*(.12+.53*k)*span+float2(j*.16,j*.10);
float2 w=brush.turn(q-c,-atan2(d.y,d.x));
float2 ext=float2(.20+.094*span,.082+.064*k)*(1-.30*abs(j));
float rhombus=abs(w.x)/ext.x+abs(w.y)/ext.y;
form=max(form,1-smoothstep(.74,1.02,rhombus));
lip=max(lip,brush.notch(w,float2(0,0),ext,.22)*(0.57+0.43*smoothstep(-.12,.09,w.x)));
""",
    "veil": """
float x=q.x-j*.17;
float edge=q.y-j*span*.68-.21*cos(4.1*x+ph)-.09*sin(x*8+j*4);
float gate=1-smoothstep(.47,.74,abs(x));
form=max(form,brush.ink(edge,.16)*gate);
lip=max(lip,brush.ink(edge,.046)*gate*(.71+.29*sin(9*x+j)));
""",
    "fall": """
float slide=frac(i*.618+seed)-.5;
float2 head=float2(j*span+slide*.15,.62-1.18*k+slide*.29);
float2 tail=head+float2(-slide*bend*.33,(.13+.28*pace)*(1-.37*slide));
form=max(form,brush.segment(q,head,tail,.052+abs(slide)*.045));
lip=max(lip,brush.bead(q,head,float2(.049,.058)));
""",
    "pillars": """
float x=j*span;
float height=(.24+.76*k)*(.77-.22*abs(j));
float2 lo=float2(x,-.49+.14*j*j);
float2 hi=lo+float2(bend*.14*sin(ph+j*2),height);
form=max(form,brush.segment(q,lo,hi,.085));
lip=max(lip,brush.segment(q,lerp(lo,hi,.58),hi,.039));
""",
    "wave": """
float2 p1=q-float2(0,j*.20*span);
float radius=.17+.40*k+j*.09;
float scalloped=length(p1*float2(1,1.25))+.058*sin(atan2(p1.y,p1.x)*5.1+ph+j*2.1);
float gate=smoothstep(-.49,-.03,dot(p1,brush.direction(ph*.21)));
form=max(form,brush.ink(scalloped-radius,.12)*gate);
lip=max(lip,brush.ink(scalloped-radius,.041)*gate);
""",
    "puncture": """
float2 at=float2(j*span*.40+.14*sin(ph),j*span*.23-.063*k);
float2 size=float2(.18+.31*(1-k),.10+.24*(1-k))*(1-.30*abs(j));
float rim=brush.oval(q,at,size,.18);
form=max(form,rim+brush.bead(q,at,size)*.37);
lip=max(lip,rim*(.84+.16*sin(4*atan2(q.y-at.y,q.x-at.x)+ph)));
""",
    "fault": """
float x=q.x-(-.60+1.20*k-j*.24);
float y=q.y+j*.19;
float seam=x+.09*cos(y*17.0+ph+j*2.3);
float reach=1-smoothstep(.32,.56,abs(y));
form=max(form,brush.ink(seam,.107)*reach);
lip=max(lip,brush.ink(seam,.037)*reach);
""",
    "gate": """
float2 c=float2(j*span,.11*j*sin(ph));
float2 w=brush.turn(q-c,ph*.33+j*bend*.53);
float2 ext=float2(.24-.11*k,.28+.09*k);
float h=brush.plate(w,float2(0,0),ext,.045);
float hole=brush.plate(w,float2(0,0),ext*.64,.036);
form=max(form,h-hole);
lip=max(lip,brush.notch(w,float2(0,0),ext,.13)*h);
""",
    "ring": """
float a1=atan2(q.y,q.x);
float edge=length(q*float2(1,1.24))-.21-.38*k-j*.092;
float ripple=edge+.055*sin(a1*(N+2)+ph);
form=max(form,brush.ink(ripple,.11));
lip=max(lip,brush.ink(ripple,.036)*(0.77+.23*sin(a1*(N+3)+ph)));
""",
    "divider": """
float s=sin(j*1.571);
float x=q.x-s*(.12+.40*sin(3.14*k))+.34*q.y*cos(ph+j*1.9);
float wall=(1-smoothstep(.47,.70,abs(q.y)))*(0.8+.2*cos(q.y*16+j*7));
form=max(form,brush.ink(x,.107)*wall);
lip=max(lip,brush.ink(x,.041)*wall);
""",
    "canopy": """
float2 c=float2(j*span*.21,.33*(1-k)-j*.18);
float2 w=q-c;
float dome=length(w*float2(1,1.48))-.39-j*.10+.047*cos(7*atan2(w.y,w.x)+ph+j);
float roof=smoothstep(-.19,-.01,w.y);
form=max(form,brush.ink(dome,.125)*roof);
lip=max(lip,brush.ink(dome,.045)*roof);
""",
    "weave": """
float x=q.x;
float line1=q.y-j*.19-.19*sin(9.2*x+j*3.17+ph);
float ends=smoothstep(-.79,-.53,x)*(1-smoothstep(.58,.83,x));
form=max(form,brush.ink(line1,.106)*ends);
lip=max(lip,brush.ink(line1,.035)*ends*(.66+.34*cos(x*7.9-ph+j*2)));
""",
    "constellation": """
float angle=i*2.399963+ph*.23;
float2 a0=brush.direction(angle)*(.16+.55*k)*float2(1,.66);
float2 a1=brush.direction(angle+2.399963)*(.19+.42*k)*float2(1,.73);
float rays=brush.segment(q,a0,a1,.052);
form=max(form,rays*.88+brush.bead(q,a0,float2(.070,.064))*.42);
lip=max(lip,brush.notch(q,a0,float2(.048,.062),.27));
""",
}


REVERSE = {"backwash", "rewind", "sink", "collapse", "brakes", "vanish", "rebound", "eclipse", "still", "puncture"}


def slug(name):
    return "".join(word[0].upper() + word[1:] for word in re.findall(r"[A-Za-z0-9]+", name))


def linearly_colored(hex_color):
    return lin(*(int(hex_color[i:i + 2], 16) for i in (0, 2, 4)))


def stroke(name, signature, wake=False):
    pattern, count, span, extent, bend, lean = STROKES[name]
    a, b, c, d = signature
    order = int(count)
    if order > 2:
        order = max(2, min(10, order + int(a * 3) - 1))
    pace = (0.58 + c * 0.30) if wake else (0.77 + c * 0.41)
    offset = 0.22 if wake else 0.0
    time_axis = "1-k" if name in REVERSE else "k"
    formulas = PATTERNS[pattern].replace("N", str(order) + ".0")
    return f"""
{{
float form=0,lip=0;
float seed={a:.5f};
float span={span*(.84+b*.31):.5f};
float bend={bend*(.75+c*.44):.5f};
float pace={pace:.5f};
float v=smoothstep({.04+offset:.4f},{.74+offset*.5:.4f},t);
for(int i=0;i<{order};i++){{
   float j={f"(i*2.0/{order-1}-.999)" if order>1 else "0.0"};
   float k=pow(saturate(v+i*{(d-.5)*.049:.5f}),pace);
   k={time_axis};
   float ph=k*(2.3+bend*6.4)+seed*2.7+i*.19;
   float2 q=brush.turn(p,{lean+(d-.5)*.37:.5f})/{extent+.23:.5f};
   {formulas}
}}
{("wake=max(wake,saturate(form*.63+lip*.61)*smoothstep(.27,.66,t));"
  "debris=max(debris,lip*.57*smoothstep(.52,.78,t));") if wake else
   "core=max(core,form); bevel=max(bevel,lip);"}
}}
"""


def recipe(species_id, pet, move, index):
    palette, scores = SCORES[species_id]
    main, tail = scores.split()[index].split(":")
    # The atlas grammar carries distinct movement wording for every action.
    # The four values vary tempo, leading contour spacing, angle and inter-beat
    # phase. They never substitute for the manually chosen stroke pair.
    parts = [species_id, move["name"], move["shape"], move["action"], pet["power"]]
    stable = hashlib.sha256("|".join(parts).encode("utf-8")).digest()
    timing = tuple(byte / 255 for byte in stable[:4])
    source = stroke(main, timing)
    after = stroke(tail, timing[::-1], wake=True)
    final = FINISH
    for label, color in zip(("DARK", "BODY", "RIM", "HOT"), PALETTES[palette]):
        final = final.replace(label, linearly_colored(color))
    return PRELUDE + source + after + final, {
        "palette": palette, "primaryStroke": main, "separatedWake": tail,
        "shape": move["shape"], "footprint": move["footprint"],
    }
