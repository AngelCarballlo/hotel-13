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
float v3_id(float x,float z,float t) {
    x=v3_reef(x).x;
    return floor((z - V3_FIRST - V3_SPEED*t + 0.52*(sqrt(x*x+49.0)-7.0)-.26*x+v3_refract(x))/V3_PERIOD+0.5);
}
vec3 v3_crest(float x,float t,float id) {
    vec2 geo=v3_reef(x);x=geo.x;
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
    float d=-z, span=(d-32.-6.*sin(.024*x))/8.5;
    float bed=-(.22*d-1.2*(1.-exp(-d/8.))+.06*max(0.,d-55.))+(2.15+.62*sin(.032*x))*exp(-span*span)*smoothstep(12.,20.,d);
    float layer=max(0.,-bed)*.68,k=max(0.,1.-abs(layer-1.05)/.18);
    return bed+min(layer,1.05)-.045*k*k;
}
float v3_side(float x,float id) {
    x=v3_reef(x).x;
    return 1.-.85*smoothstep(24.,85.,abs(x-6.*sin(2.15*id)-7.*sin(1.7*id+.71)));
}
float v3_life(float x,float id,float c){float bx=v3_reef(x).x-6.*sin(2.15*id)-7.*sin(1.7*id+.71);float age=c-.22*(sqrt(bx*bx+9.)-3.);return smoothstep(-48.,-29.,age)*(1.-smoothstep(-12.,6.,age))*(1.-smoothstep(-26.,-8.,c));}
float v3_pitch(float x,float id,float c){
    float bx=v3_reef(x).x-6.*sin(2.15*id)-7.*sin(1.7*id+.71);
    float age=c-.31*(sqrt(bx*bx+9.)-3.)+.55*sin(.065*x+id);
    return smoothstep(-48.,-29.,age);
}
float v3_throw(float x,float id,float scale,float life){return sqrt(scale)*life*(7.15+.45*sin(.067*x+1.73*id));}
vec4 v3_ocean_optics(vec2 xz,float t,out vec2 impact) {
    float x=xz.x, z=xz.y, id=v3_id(x,z,t);
    vec3 ca=v3_crest(x,t,id);
    float d=z-ca.x;
    float w=(d>=0.0)?0.034:0.012;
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
    vec2 geo=v3_reef(x);float xbank=geo.x-6.*sin(2.15*id)-7.*sin(1.7*id+.71);
    vec2 outer=v3_ramp(24.,85.,abs(xbank));
    float side=1.-.85*outer.x,sx=-.85*outer.y*sign(xbank)*geo.y;
    float v=(10.45*f-1.65*e)*ca.y,dv=(-20.9*w*d*f+0.0792*(d-10.0)*e)*ca.y;
    float p=.075*x-.11*z+t*.68, rc=.12*cos(p);
    float raw=v*env*bank*side+.12*sin(p),slope=dv*env+v*env_d;
    float h=shoal*raw,gx=shoal*(-slope*ca.z*bank*side+v*env*bank*sx+rc*.075);
    float gz=shoal*(slope*bank*side+v*env*bz*side-rc*.11)+raw*sz;
    if(h<0. && z<0. && z> -65.) {
        float low=v3_floor(x,z);
        if(h<low+.14) {
           vec2 grad=vec2(v3_floor(x+.06,z)-v3_floor(x-.06,z),v3_floor(x,z+.06)-v3_floor(x,z-.06))/.12;
           float a=clamp(.5+.5*(h-low)/.14,0.,1.);
           h=mix(low,h,a)+.14*a*(1.-a); gx=mix(grad.x,gx,a);gz=mix(grad.y,gz,a);
        }
    }
    float b=v3_life(x,id,ca.x);
    impact=vec2(d-v3_throw(x,id,ca.y,b*side),b*side*smoothstep(.88,1.,v3_pitch(x,id,ca.x)));
    return vec4(h,gx,gz,b*exp(-.075*d*d)*side);
}
vec4 v3_ocean(vec2 xz,float t){vec2 impact;return v3_ocean_optics(xz,t,impact);}
vec4 v3_lip_id(float x,float u,float t,float id,out vec3 n,out float material_u) {
    vec3 ca=v3_crest(x,t,id);
    float life=v3_life(x,id,ca.x)*v3_side(x,id);
    material_u=u*v3_pitch(x,id,ca.x); u=material_u;
    if(life<=.001){n=vec3(0.,1.,0.);return vec4(x,0.,ca.x,0.);}
    float toe=v3_throw(x,id,ca.y,life);
    vec4 root=v3_ocean(vec2(x,ca.x),t), endp=v3_ocean(vec2(x,ca.x+toe),t);
    float arc=sin(3.14159265*u), da=3.14159265*cos(3.14159265*u);
    float half_a=1.57079633*u, blend=u*u*(2.-u), early_rise=ca.y*3.6*life;
    float z=ca.x+toe*(u+.95*arc*(.60+.40*sin(half_a)));
    float y=mix(root.x,endp.x,blend)+early_rise*u*(1.-u)*(1.-u);
    float dz=toe*(1.+.95*(da*(.60+.40*sin(half_a))+.40*1.57079633*arc*cos(half_a)));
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
