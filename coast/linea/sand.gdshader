shader_type spatial;
render_mode cull_back, specular_disabled;
uniform float inland_shift=0.;
uniform vec4 dry : source_color=vec4(.71,.64,.54,1.);
uniform vec4 damp : source_color=vec4(.52,.53,.49,1.);
uniform vec4 strand : source_color=vec4(.66,.615,.54,1.);
varying vec3 world_p;
#include "res://coast/linea/ground_vertex.gdshaderinc"
void fragment(){
	vec2 p=world_p.xz;
	float line=p.y+.66*sin(p.x*.095)+.24*sin(p.x*.23);
	vec3 clay=mix(damp.rgb,strand.rgb,smoothstep(.15,2.4,line));
	clay=mix(clay,dry.rgb,smoothstep(2.4,4.4,line));
	float dune=sin(.11*p.x+.19*p.y+sin(.18*p.y))*.5+.5;
	// Last tide deposits a narrow strandline; only two broad curves live on
	// this intertidal strip. Neither the dry dunes nor the whole beach repeats.
	float rinsed=line+.19*sin(.35*p.x);
	float runnel=1.-smoothstep(.04,.18,abs(rinsed-2.0));
	float second=1.-smoothstep(.035,.14,abs(rinsed-3.1-.18*sin(.26*p.x)));
	clay=mix(clay,damp.rgb,.30*runnel+.19*second);
	ALBEDO=clay*(.96+.04*dune);
	ROUGHNESS=.96;
}
