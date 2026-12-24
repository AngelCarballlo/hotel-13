// Fixed world metres and seconds. x runs along the coast, +z travels towards the beach.
// The single nearest packet is enough: the compactly supported profile vanishes at cell edges.
const float V3_PERIOD = 54.0;
const float V3_SPEED = 5.1;
const float V3_REEF = -22.0;
const float V3_FIRST = -51.0;
float v3_refract(float x){float d=max(0.,x);return .42*(d-5.*(1.-exp(-d/5.)));}
vec2 v3_reef(float x){
    float q=mod(x+64.,256.)-64.,deriv=1.;
    if(q>64.){q=128.-q;deriv=-1.;}
    float a=abs(q)-52.;if(a<=0.) return vec2(q,deriv);
    float phase=a*(3.14159265/24.);
    return vec2(sign(q)*(52.+sin(phase)*(24./3.14159265)),deriv*cos(phase));
}
float v3_packet_id(float x,float z,float t) {
    return floor((z - V3_FIRST - V3_SPEED*t + 0.52*(sqrt(x*x+49.0)-7.0)-.26*x+v3_refract(x))/V3_PERIOD+0.5);
}
float v3_id(float x,float z,float t) {
    return v3_packet_id(v3_reef(x).x,z,t);
}
vec3 v3_crest_at(vec2 geo,float t,float id) {
    float x=geo.x;
    float bx=x-6.0*sin(2.15*id);float ax=sqrt(bx*bx+36.0), ph=.047*x+1.6*id;
    float c = V3_FIRST+V3_SPEED*t+id*V3_PERIOD-.52*(ax-6.0)+.26*x+1.35*sin(ph)-v3_refract(x);
    float giant = 1.0-step(0.5,abs(mod(id+3.0,7.0)));
    float a = (1.0+1.25*giant)*(0.97+0.05*cos(id*2.4));
    return vec3(c,a,geo.y*(-.52*bx/ax+.26+.06345*cos(ph)-.42*(1.-exp(-max(x,0.)/5.))));
}
vec2 v3_ramp(float lo,float hi,float v) {
    float a=clamp((v-lo)/(hi-lo),0.0,1.0);return vec2(a*a*(3.0-2.0*a),6.0*a*(1.0-a)/(hi-lo));
}
float v3_floor(float x,float z) {
    if(z>=0.) return .0224*z-.24*z*z;
    float d=-z, span=(d-32.-6.*sin(.024*x))/8.5;
    float bed=-(.22*d-1.2*(1.-exp(-d/8.))+.06*max(0.,d-55.))+(2.15+.62*sin(.032*x))*exp(-span*span)*smoothstep(12.,20.,d);
    float layer=max(0.,-bed)*.68,k=max(0.,1.-abs(layer-1.05)/.18);
    return bed+min(layer,1.05)-.045*k*k;
}
float v3_bank_offset(float x,float id) {
    return x-6.*sin(2.15*id)-7.*sin(1.7*id+.71);
}
vec2 v3_side(float xb,float dx) {
    vec2 outer=v3_ramp(24.,85.,abs(xb));
    return vec2(1.-.85*outer.x,-.85*outer.y*sign(xb)*dx);
}
float v3_life(float xb,float c,float side) {
    float age=c-.22*(sqrt(xb*xb+9.)-3.);
    return smoothstep(-48.,-29.,age)*(1.-smoothstep(-12.,6.,age))*(1.-smoothstep(-26.,-8.,c))*side;
}
float v3_pitch(float x,float id,float c,float xb) {
    float age=c-.23*(sqrt(xb*xb+9.)-3.)+4.2*tanh(.09*xb)*cos(2.4*id)+1.2*sin(.19*x+id)+.44*sin(.57*x-.14*c);
    return smoothstep(-51.,-31.,age);
}
float v3_throw(float x,float id,float scale,float life) {
    return sqrt(scale)*life*(7.15+.62*sin(.067*x+1.73*id)+.23*cos(.155*x-1.10*id));
}
// A lip samples the same packet at its root and toe. Share the crest, reef
// and lateral envelope instead of looking up two more nearest wave IDs.
vec3 v3_profile(float x,float z,float t,vec3 ca,vec2 flank,float xb,float dx) {
    float d=z-ca.x;
    float w=(d>=0.0)?0.034:0.009;
    float f=exp(-d*d*w), e=exp(-0.024*(d-10.0)*(d-10.0));
    float l=clamp((abs(d)-16.0)/5.5,0.0,1.0);
    float env=1.0-l*l*(3.0-2.0*l);
    float env_d=-6.0*l*(1.0-l)*sign(d)/5.5;
    float s=clamp((z+4.0)/22.0,0.0,1.0);
    float shoal=1.0-s*s*(3.0-2.0*s);
    float sz=-6.0*s*(1.0-s)/22.0;
    vec2 offshore=v3_ramp(-98.,-43.,z),inside=v3_ramp(-23.,-.5,z);
    float bank=(.16+.84*offshore.x)*(1.-.94*inside.x);
    float bz=.84*offshore.y*(1.-.94*inside.x)-(.16+.84*offshore.x)*.94*inside.y;
    float side=flank.x,sx=flank.y;
    float phase=.117*xb+.082*ca.x;
    float gain=1. + .085*cos(phase),gain_rate=-.085*sin(phase);
    float v=(10.45*f-1.65*e)*ca.y,dv=(-20.9*w*d*f+0.0792*(d-10.0)*e)*ca.y;
    float p=.075*x-.11*z+t*.68, rc=.12*cos(p);
    vec2 cross_gain=v3_ramp(14.,58.,-z);
    float q=.18*x+.21*z-1.42*t,cross_h=.28*sin(q),qc=.28*cross_gain.x*cos(q);
    float raw=v*env*bank*side*gain+.12*sin(p)+cross_gain.x*cross_h;
    float slope=(dv*env+v*env_d)*bank*side;
    float swell=v*env*bank*side*gain_rate;
    slope*=gain;
    float h=shoal*raw,gx=shoal*(-slope*ca.z+v*env*bank*sx*gain+swell*(.117*dx+.082*ca.z)+rc*.075+qc*.18);
    float gz=shoal*(slope+v*env*bz*side*gain-rc*.11+qc*.21-cross_gain.y*cross_h)+raw*sz;
    if(h<.15 && z<2. && z> -65.) {
        float low=v3_floor(x,z);
        if(h<low+.14) {
           vec2 grad=vec2(v3_floor(x+.06,z)-v3_floor(x-.06,z),v3_floor(x,z+.06)-v3_floor(x,z-.06))/.12;
           float a=clamp(.5+.5*(h-low)/.14,0.,1.);
           h=mix(low,h,a)+.14*a*(1.-a); gx=mix(grad.x,gx,a);gz=mix(grad.y,gz,a);
        }
    }
    return vec3(h,gx,gz);
}
vec4 v3_ocean_optics(vec2 xz,float t,out vec2 impact,out float front) {
    vec2 geo=v3_reef(xz.x);
    float id=v3_packet_id(geo.x,xz.y,t);
    vec3 ca=v3_crest_at(geo,t,id);
    float xb=v3_bank_offset(geo.x,id),d=xz.y-ca.x;
    front=d;
    vec2 flank=v3_side(xb,geo.y);
    float b=v3_life(xb,ca.x,flank.x);
    impact=vec2(d-v3_throw(xz.x,id,ca.y,b),b*smoothstep(.88,1.,v3_pitch(xz.x,id,ca.x,xb)));
    return vec4(v3_profile(xz.x,xz.y,t,ca,flank,xb,geo.y),b*exp(-.075*d*d));
}
vec4 v3_ocean_optics(vec2 xz,float t,out vec2 impact) {
    float front;
    return v3_ocean_optics(xz,t,impact,front);
}
vec4 v3_ocean(vec2 xz,float t){vec2 impact;return v3_ocean_optics(xz,t,impact);}
vec4 v3_lip_id(float x,float u,float t,float id,out vec3 n,out float material_u) {
    vec2 geo=v3_reef(x);
    vec3 ca=v3_crest_at(geo,t,id);
    float xb=v3_bank_offset(geo.x,id);
    vec2 flank=v3_side(xb,geo.y);
    float life=v3_life(xb,ca.x,flank.x);
    material_u=u*v3_pitch(x,id,ca.x,xb); u=material_u;
    if(life<=.001){n=vec3(0.,1.,0.);return vec4(x,0.,ca.x,0.);}
    float toe=v3_throw(x,id,ca.y,life);
    vec3 root=v3_profile(x,ca.x,t,ca,flank,xb,geo.y), endp=v3_profile(x,ca.x+toe,t,ca,flank,xb,geo.y);
    float arc=sin(3.14159265*u), da=3.14159265*cos(3.14159265*u);
    float half_a=1.57079633*u, blend=u*u*(2.-u), early_rise=ca.y*(3.6+1.6*life)*life;
    float curl=.95+.04*life;
    float z=ca.x+toe*(u+curl*arc*(.60+.40*sin(half_a)));
    float y=mix(root.x,endp.x,blend)+early_rise*u*(1.-u)*(1.-u);
    float dz=toe*(1.+curl*(da*(.60+.40*sin(half_a))+.40*1.57079633*arc*cos(half_a)));
    float dy=u*(4.-3.*u)*(endp.x-root.x)+early_rise*(1.-u)*(1.-3.*u);
    vec2 k=v3_ramp(.76,1.,u);
    float entry=endp.x+endp.z*(z-ca.x-toe)-.12*life;
    dy=mix(dy,endp.z*dz,k.x)+(entry-y)*k.y;
    y=mix(y,entry,k.x);
    vec3 du=vec3(0.,dy,dz);
    vec3 dx=vec3(1.0,mix(root.y+root.z*ca.z,endp.y+endp.z*ca.z,blend),ca.z);
    n=life>0.001 ? normalize(cross(du,dx)) : vec3(0.0,1.0,0.0);
    return vec4(x,y,z,life);
}
vec4 v3_lip_id(float x,float u,float t,float id,out vec3 n) {
    float material_u; return v3_lip_id(x,u,t,id,n,material_u);
}
vec4 v3_lip_with_normal(float x,float u,float t,int offset,out vec3 n,out float material_u) {
    return v3_lip_id(x,u,t,v3_id(0.0,V3_REEF,t)+float(offset),n,material_u);
}
vec4 v3_lip_with_normal(float x,float u,float t,int offset,out vec3 n) {
    return v3_lip_id(x,u,t,v3_id(0.0,V3_REEF,t)+float(offset),n);
}
vec4 v3_lip(float x,float u,float t,int offset) {
    vec3 n; return v3_lip_with_normal(x,u,t,offset,n);
}
