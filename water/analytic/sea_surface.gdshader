shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;
#include "res://water/analytic/sea_ink.gdshaderinc"
void vertex(){
 vec2 uv=UV*2.-1.;
 vec2 a=abs(uv);
 vec2 a2=a*a;
 vec2 a6=a2*a2*a2;
 // Dense where you can surf, long cells toward the horizon. Keep geometry
 // positions independent of the detail/wake UVs so neither swims with the camera.
 vec2 xz=focus+uv*(vec2(33.,24.)+vec2(130.,158.)*a2+vec2(690.)*a6*a6);
 xz.y=min(xz.y,18.);
 vec2 impact;
 vec4 w=v3_ocean_optics(xz,sea_time,impact);
 landing=impact;
 sea_n=normalize(vec3(-w.y,1.,-w.z));
 sea_p=vec3(xz.x,w.x,xz.y);
 // Only a nearshore optical depth approximation, not a second collision field.
 float sandy_bed=xz.y>=0. ? .07*xz.y : .22*xz.y+1.2*(1.-exp(xz.y*.125));
 crossed_depth=max(.0,w.x-sandy_bed);
 crest_break=vec2(smoothstep(-.4,6.1,w.x),w.w);
 VERTEX=sea_p;
}
