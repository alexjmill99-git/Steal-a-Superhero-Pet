"""Animated acoustic membranes and wavefronts for Echowing's five Niagara sprites."""
MATERIAL = """
float2 p=(UV-0.5)*2.0;
float t=saturate(Age);
float k=1.0-pow(1.0-t,2.0);
float a=atan2(p.y,p.x);
float r=length(p);
float body=0, lip=0, trace=0;
PATTERN
float fade=(1-smoothstep(0.70,1.0,t));
float alpha=saturate(body*0.87+lip+trace*0.85)*fade;
float3 color=lerp(float3(0.043,0.12,0.26),float3(0.08,0.78,0.77),saturate(body*0.65+trace*0.65));
color=lerp(color,float3(0.79,1.0,0.94),saturate(lip+trace*0.24));
return float4(color,alpha);
"""

PATTERNS = {
    "EchoSweep": """
float x=p.x/(0.54+0.31*k);
float top=0.13+0.48*(1-x*x)+x*0.16;
float cut=0.11+0.17*abs(sin((x+1)*5.4));
float y=top-p.y;
float ends=1-smoothstep(0.82,1.0,abs(x));
body=ends*smoothstep(-0.03,0.02,y)*(1-smoothstep(cut-0.025,cut+0.025,y));
lip=ends*exp(-38*abs(y));
float wake=smoothstep(0.16,0.57,t)*smoothstep(-0.75,0.32,x+1.5*t);
trace=ends*wake*0.64*exp(-74*abs(y-cut-0.19*wake));
body*=1-0.62*smoothstep(0.36,0.88,t);
""",
    "ResonantBurst": """
float angle=a-0.30+0.23*t;
float front=0.16+0.65*k+0.035*cos(3*angle);
float d=r-front;
float sweep=smoothstep(-0.75,0.44,cos(angle-0.7));
float peel=smoothstep(0.21,0.82,t);
float width=lerp(0.13,0.025,peel);
body=sweep*exp(-abs(d+width*0.46)/width)*(1-0.62*peel);
lip=sweep*exp(-78*abs(d));
float separation=0.04+0.17*peel;
float filament=exp(-105*abs(d+separation));
float outer=exp(-95*abs(d+separation*1.75));
trace=peel*(filament*smoothstep(-0.70,0.24,cos(angle+0.35))+
    outer*0.56*smoothstep(-0.34,0.48,cos(angle-1.28)));
""",
    "NeedleNote": """
float u=(p.x+0.78)/1.56;
float mask=smoothstep(0,0.08,u)*(1-smoothstep(0.90,1.0,u));
float wave=0.46*sin(u*29-7*k)*pow(max(0,sin(3.14159*saturate(u))),2);
float d=abs(p.y-wave);
body=mask*exp(-11*d);
lip=mask*exp(-56*d);
float wake=smoothstep(0.08,0.51,t)*(1-smoothstep(0.47,0.90,u));
trace=mask*wake*exp(-81*abs(p.y-wave*(1-0.53*wake)-0.16*wake))*0.69;
lip*=0.36+0.64*smoothstep(0.1,0.85,u);
""",
    "EchoFan": """
for(int i=0;i<3;i++){float j=i-1.;float side=abs(j);float trail=smoothstep(0.12+0.10*i,0.56+0.07*i,t);
float2 q=p-float2(j*0.49*trail,0.31*k-0.20-0.21*side*trail);
float x=q.x/lerp(0.34,0.21,side);float mask=(1-smoothstep(0.83,1.0,abs(x)))*lerp(1,trail*0.68,side);
float wing=0.24*sin(abs(x)*2.5)-0.10;float d=q.y-wing;
lip=max(lip,mask*exp(-53*abs(d)));body=max(body,mask*exp(-14*abs(d+0.07)));trace=max(trace,mask*exp(-46*abs(d+0.19+0.10*k)));}
""",
    "OverdriveChorus": """
float3 lobes=float3(cos(3*a-4*k),cos(3*a-4*k+2.094),cos(3*a-4*k-2.094));
float3 shell=(0.40+0.23*k)+0.145*lobes;
float3 d=abs(r-shell);
float split=smoothstep(0.12,0.68,t);
lip=exp(-64*d.x);
body=exp(-12*d.x)*(1-0.56*split);
trace=split*(0.67*exp(-86*d.y)+0.43*exp(-96*d.z));
""",
}
MOVES = {key: MATERIAL.replace("PATTERN", value) for key, value in PATTERNS.items()}
