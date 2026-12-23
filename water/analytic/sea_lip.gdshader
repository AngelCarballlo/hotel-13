shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;

#define V3_LIP
#include "res://water/analytic/sea_ink.gdshaderinc"
void vertex(){
 int offset=int(round(INSTANCE_CUSTOM.r*2.))-1;
 float x=focus.x+(UV.x-.5)*190.;
 float u=UV.y;
 vec3 n;
 vec4 p=v3_lip_with_normal(x,u,sea_time,offset,n);
 sheet_u=u;
 vec4 bed=v3_ocean(p.xz,sea_time);
 vec3 foot_n=normalize(vec3(-bed.y,1.,-bed.z));
 float join=max(1.-smoothstep(.0,.13,u),smoothstep(.66,1.,u));
 if(dot(foot_n,n)<0.) n=-n;
 sea_n=mix(n,foot_n,join);
 crossed_depth=20.;
 sea_p=p.xyz;
 crest_break=vec2((.38+.58*(1.-u))*p.w,p.w*(.14+.80*smoothstep(.57,1.,u)));
 crest_break=mix(crest_break,vec2(smoothstep(-.4,6.1,p.y),bed.w),join);
 lip_visibility=p.w;
 VERTEX=sea_p;
}
