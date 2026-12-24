shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float inland_shift=0.;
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
	float grain=texture(drift,p*1.37).r-.5;
	float gloss=1.-smoothstep(.25,2.2+.65*drift_ink,line);
	ALBEDO=clay*(1.+drift_ink*(.38+.64*dry_amount)+grain*.32*near_detail*(1.-gloss));
	// Use the existing environment reflection and late sun rather than a fixed
	// blue emissive band: wet sand should change with the camera's heading.
	ROUGHNESS=mix(.96,.27,gloss);
	SPECULAR=mix(.16,.68,gloss);
}
