shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled;
#include "res://water/v3/wave_math.gdshaderinc"
uniform float sea_time;
uniform vec2 focus;
#include "res://water/analytic/sea_ink.gdshaderinc"
void vertex(){
 vec2 uv=UV*2.-1.;
 vec2 a=abs(uv);
 // Carry the dense patch out to the reef when seen from dry sand. The
 // coarse tail only begins beyond the last breakers. At the board we
 // keep sub-metre cells even on the compact mesh.
 vec2 far_band=max(vec2(0.),(a-.73)/.27);
 vec2 stretch=vec2(34.,24.)+vec2(84.,72.)*a;
 stretch+=vec2(735.,776.)*far_band*far_band*far_band;
 vec2 centre=focus;
 // Near the beach, spend fewer rows under dry sand and resolve the
 // forming peaks several metres out. Blend back to a rider-centred grid.
 float beach=smoothstep(-14.,13.,focus.y);
 centre.y-=min(41.,max(0.,focus.y+21.))*beach;
 stretch.y=mix(stretch.y,57.+815.*far_band.y*far_band.y*far_band.y,beach);
 vec2 xz=centre+uv*stretch;
 xz.y=min(xz.y,18.);
 vec2 impact;
 float front;
 vec4 w=v3_ocean_optics(xz,sea_time,impact,front);
 crest_distance=front;
 packet_edge=abs(front);
 landing=impact;
 sea_n=normalize(vec3(-w.y,1.,-w.z));
 sea_p=vec3(xz.x,w.x,xz.y);
 // Only a nearshore optical depth approximation, not a second collision field.
 float sandy_bed=xz.y>=0. ? .07*xz.y : .22*xz.y+1.2*(1.-exp(xz.y*.125));
 crossed_depth=max(.0,w.x-sandy_bed);
 crest_break=vec2(smoothstep(-.4,6.1,w.x),w.w);
 VERTEX=sea_p;
}
