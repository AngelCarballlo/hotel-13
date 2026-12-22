shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float inland_shift=0.;
uniform sampler2D grain_map : repeat_enable, filter_linear_mipmap;
uniform vec4 dry : source_color = vec4(.685,.645,.565,1.);
uniform vec4 dark_dry : source_color = vec4(.535,.511,.451,1.);
uniform vec4 wet : source_color = vec4(.385,.385,.348,1.);
uniform vec4 soaked : source_color = vec4(.449,.432,.367,1.);
varying vec3 world_p;
// Exact same dune profile and derivatives as Coast.sample_ground. With the home
// patch at its origin, its original baked vertex heights/normals are left alone.
#include "res://coast/linea/ground_vertex.gdshaderinc"
void fragment() {
	vec2 p=world_p.xz;
	float blotch=texture(grain_map,p*vec2(.044,.075)).b;
	float large=texture(grain_map,p*vec2(.097,.16)+.31).b;
	float grain=texture(grain_map,p*vec2(.70,.73)).r-.5;
	float small=texture(grain_map,p*vec2(.21,.33)).g-.5;
	float shore=p.y+.40*sin(p.x*.25)+.38*sin(p.x*.59+.5)+1.4*(blotch-.5);
	float wetness=1.-smoothstep(-.4,4.6,shore);
	float printline=(1.-smoothstep(.0,.44,abs(shore-3.1)))*.07;
	vec3 sand=mix(dry.rgb,dark_dry.rgb,clamp(.19+.39*blotch+.32*large,0.,1.));
	sand=mix(sand,mix(wet.rgb,soaked.rgb,blotch),wetness*.87+printline);
	float edge=smoothstep(.03,.34,fwidth(p.y));
	float light=1.+(.24*grain+.10*small)*(1.-edge)*(1.-wetness*.45);
	ALBEDO=sand*light;
	ROUGHNESS=mix(.93,.66,wetness);
	SPECULAR=mix(.14,.20,wetness);
	NORMAL_MAP=vec3(.50+.068*small*(1.-edge),.50+.041*grain*(1.-edge),1.);
	NORMAL_MAP_DEPTH=.5;
}
