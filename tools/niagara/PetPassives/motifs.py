"""Authored Niagara sprite masks. p spans -1..1 with +y up; t is normalized particle age."""
from enemy_vfx_shaders import lin
from contours import contour
from species import ROWS

# Two separate materials and Niagara emitters for each species, in idle / travel order.
RECIPES = {
    "F01": (("flames", "FFC24A", "FFF2AC"), ("helix", "39EDFF", "2765E6")),
    "L01": (("gates", "F7C35F", "EF5550"), ("arcade", "E9A342", "FFF0AC")),
    "L02": (("notches", "292037", "FF5AA4"), ("shears", "ED344A", "21192F")),
    "L03": (("satellites", "56B6FF", "F750D1"), ("filaments", "68C9FF", "EF63F2")),
}

SHAPES = {
"flames": """
for(int j=0;j<5;j++){
    float k=j-2, rise=0.06*sin(w+k*1.3);
    float2 q=p-float2(k*0.27,-0.27+rise+0.07*abs(k));
    q.x-=0.19*q.y+0.075*sin(6*q.y+w+k);
    float v=saturate((q.y+0.23)/(0.90-0.11*abs(k)));
    d=min(d,max(abs(q.x)-0.15*(1-v)*sin(0.45+v*2.5),max(-0.23-q.y,q.y-(0.67-0.11*abs(k)))));
    b=min(b,length(q-float2(0.015,-0.02))/1.1-0.073);
}""",
"helix": """
float phase=p.x*7+w, radius=0.18+0.11*(1-UV.x);
d=max(abs(p.y-radius*sin(phase))-0.049,abs(p.x)-0.86);
b=max(abs(p.y-radius*sin(phase+1.15))-0.043,max(abs(p.x)-0.86,0.27-cos(phase)));
""",
"gates": """
for(int j=0;j<3;j++){
    float2 q=p-float2((j-1)*0.35,(j-1)*0.115);
    float rx=0.055+0.28*abs(cos(w+j*0.88));
    float rim=abs(length(q/float2(rx,0.48))-1)*min(rx,0.48)-0.037;
    d=min(d,rim);
    if(j==0) b=min(b,max(rim,abs(q.y+0.19)-0.068));
}""",
"arcade": """
for(int j=0;j<3;j++){
 float2 q=p-float2((j-1)*0.49,-0.24+0.03*sin(w+j));
 float cap=abs(length(q/float2(0.245,0.49))-1)*0.245-0.04;
 d=min(d,max(cap,-q.y));
 b=min(b,max(abs(abs(q.x)-0.245)-0.041,abs(q.y+0.09)-0.10));
}""",
"notches": """
for(int j=0;j<4;j++){
 float2 q=p-float2((j-1.5)*0.21,(j-1.5)*0.27+0.055*sin(w+j));
 q.y-=0.65*q.x;
 float edge=max(abs(q.y)-0.075,abs(q.x)-0.30);
 d=min(d,edge); b=min(b,max(edge,abs(q.y-0.052)-0.025));
}""",
"shears": """
for(int j=0;j<3;j++){
 float2 q=p-float2((j-1)*0.14,(j-1)*0.20);
 q.y-=sin(w)*q.x*0.26;
 float edge=max(abs(q.y)-0.081,abs(q.x+q.y*1.7)-0.64);
 d=min(d,edge); b=min(b,max(edge,abs(q.y+0.060)-0.031));
}""",
"satellites": """
float2 v=float2(0.52*cos(w),0.32*sin(w)+0.1*cos(w));
d=length(p-v)-0.145; b=length(p+v)-0.145;
""",
"filaments": """
float k=p.x*2.3+w;
d=max(abs(p.y-0.19*sin(k))-0.045,abs(p.x)-0.85);
b=max(abs(p.y+0.19*sin(k))-0.045,abs(p.x)-0.85);
b=min(b,length(p-float2(0,0.025))-0.080*(1-abs(sin(w))));
""",
}


for row in ROWS.strip().splitlines():
    species, idle, light, accent, trail, leading, trailing = row.split()
    RECIPES[species] = ((idle, light, accent), (trail, leading, trailing))


def color(hexcode):
    return lin(*(int(hexcode[i:i+2], 16) for i in (0,2,4)))


def shader(shape, first, second):
    paired = shape in ("satellites","filaments")
    return """
float2 p=(UV-0.5)*float2(2,-2);
float t=saturate(Age),w=t*6.2831853;
float d=8,b=8;
""" + ("p.x=frac(UV.x*2)*2-1;" if paired else "") + (SHAPES[shape] if shape in SHAPES else contour(shape)) + (
        "if(UV.x<0.5){b=8;}else{d=8;}" if paired else "") + f"""
float dist=min(d,b);
float a=1-smoothstep(0.034,0.068,dist);
float bright=1-smoothstep(-0.006,0.024,dist);
float3 fill=lerp({color(first)},{color(second)},1-smoothstep(-0.01,0.013,b));
float3 ink=fill*0.09+float3(0.009,0.005,0.015);
return float4(lerp(ink,fill,bright),a*(1-smoothstep(0.92,0.995,max(abs(p.x),abs(p.y)))));
"""

