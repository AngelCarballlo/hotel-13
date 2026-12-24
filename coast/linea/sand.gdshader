shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float inland_shift=0.;
uniform float tide_time=0.;
uniform sampler2D sand_grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D drift : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec4 dry : source_color=vec4(.67,.575,.445,1.);
uniform vec4 damp : source_color=vec4(.335,.322,.283,1.);
uniform vec4 strand : source_color=vec4(.54,.455,.352,1.);
varying vec3 world_p;
#include "res://coast/linea/ground_vertex.gdshaderinc"
void fragment(){
	vec2 p=world_p.xz;
	float curve=sin(p.x*.31+p.y*.13);
	vec2 uv=vec2(.12*p.x+.049*p.y,.22*p.y+.019*p.x)+.07*curve;
	float drift_ink=texture(drift,uv).r-.5;
	float line=p.y+.74*sin(p.x*.11)+.24*curve;
	float dry_amount=smoothstep(1.7,5.4,line);
	vec3 clay=mix(damp.rgb,strand.rgb,smoothstep(-.7,2.7,line));
	clay=mix(clay,dry.rgb,dry_amount);

	// Overlapping scallops left by the last swash. Broken umber rims reveal the
	// shore's direction at board height, without drawing a continuous white stripe.
	float scallop=abs(fract(p.x*.094+.075*curve)-.5);
	float rim_dist=abs(line-(2.2-3.*scallop*scallop));
	float aa=max(fwidth(rim_dist),.035);
	float rim=(1.-smoothstep(.055,.055+aa,rim_dist))
		*smoothstep(-.42,.35,curve)*.23;
	clay=mix(clay,damp.rgb,rim);
	float near_detail=1.-smoothstep(8.,32.,length(CAMERA_POSITION_WORLD-world_p));
	// Sand granules, long wind ripples and the glossy backwash sit at
	// different scales. The wet front follows the time of the shore swell.
	vec3 grains=texture(sand_grain,p*vec2(.65,.94)).rgb-.5;
	float dune=texture(sand_grain,uv*.45).b-.5;
	float band=sin(dot(p,vec2(2.4,8.7))+4.8*dune+1.35*curve);
	float ridges=band*.031*near_detail*dry_amount*smoothstep(-.38,.22,dune+.15*curve);
	float tide=sin(.075*p.x-.11*p.y+tide_time*.68);
	float gloss=1.-smoothstep(.4,3.8+.65*drift_ink,line-1.08*tide-.7*dune);
	clay=mix(clay,clay*vec3(.68,.77,.82),gloss);
	float grain=(grains.r*.24+grains.g*.11)*near_detail*(1.-.7*gloss);
	ALBEDO=clay*(.94+.28*dune+drift_ink*(.38+.64*dry_amount)+grain+ridges);
	NORMAL_MAP=vec3(.5+.063*grains.g,.5+.055*grains.r+.48*ridges,1.);
	NORMAL_MAP_DEPTH=near_detail*(.61-.36*gloss);
	// Use the existing environment reflection and late sun rather than a fixed
	// blue emissive band: wet sand should change with the camera's heading.
	ROUGHNESS=mix(.96,.27,gloss);
	SPECULAR=mix(.16,.68,gloss);
}
