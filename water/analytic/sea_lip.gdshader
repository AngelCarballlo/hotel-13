shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;

#define V3_LIP
#include "res://water/analytic/sea_ink.gdshaderinc"
void vertex(){
 int offset=int(round(INSTANCE_CUSTOM.r*2.))-1;
 // Higher lateral density along the player's rail, fixed outer reach.
 float column=2.*UV.x-1.;
 float x=focus.x+column*(42.+53.*column*column);
 float u=UV.y;
 vec3 n;
 float material_u;
 vec4 p=v3_lip_with_normal(x,u,sea_time,offset,n,material_u);
 u=material_u;
 sheet_u=u;
 vec2 impact;
 // Adjacent strips often sit entirely outside the break. Avoid a full
 // second field evaluation for all those degenerate columns.
 vec4 bed=vec4(0.);
 impact=vec2(0.);
 if(p.w>.001){bed=v3_ocean_optics(p.xz,sea_time,impact);}
 landing=impact;
 // A feather only where physical headroom closes removes coplanar glass rims.
 over_bulk=p.y-bed.x;
 vec3 foot_n=normalize(vec3(-bed.y,1.,-bed.z));
 float join=max(1.-smoothstep(.0,.13,u),smoothstep(.66,1.,u));
 // Preserve the rolling normal underneath the overhang; a forced flip makes a seam.
 sea_n=normalize(mix(n,foot_n*(dot(foot_n,n)<0. ? -1. : 1.),join));
 crossed_depth=20.;
 sea_p=p.xyz;
 crest_break=vec2((.38+.58*(1.-u))*p.w,p.w*(.14+.80*smoothstep(.57,1.,u)));
 crest_break=mix(crest_break,vec2(smoothstep(-.4,6.1,p.y),bed.w),join);
 lip_visibility=p.w;
 VERTEX=sea_p;
}
