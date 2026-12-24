shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
uniform float inland_shift=0.;
uniform sampler2D drift : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec4 dry : source_color=vec4(.60,.515,.405,1.);
uniform vec4 damp : source_color=vec4(.305,.305,.275,1.);
uniform vec4 strand : source_color=vec4(.50,.43,.345,1.);
varying vec3 world_p;
#include "res://coast/linea/ground_vertex.gdshaderinc"
void fragment(){
	vec2 p=world_p.xz;
	float curve=sin(p.x*.31+p.y*.13);
	float line=p.y+.74*sin(p.x*.11)+.24*curve;
	float shore=smoothstep(.15,4.0,line);
	vec3 clay=mix(damp.rgb,strand.rgb,smoothstep(-.7,2.7,line));
	clay=mix(clay,dry.rgb,smoothstep(2.0,5.4,line));
	// Soft sand drifts and interrupted shell streaks, not fine grain or a repeating grid.
	vec2 uv=vec2(.12*p.x+.049*p.y,.22*p.y+.019*p.x)+.07*curve;
	float wind=texture(drift,uv).r-.5;
	float runnel=1.-smoothstep(.02,.18,abs(line-2.25-.10*curve));
	ALBEDO=mix(clay,damp.rgb,runnel*.29)*(1.+wind*(.34+.68*shore));
	// Grain and wind ripples up close; a glossy, sky-lit band where water just left.
	float eye=length(CAMERA_POSITION_WORLD-world_p);
	float close=1.-smoothstep(8.,32.,eye);
	float grain=texture(drift,p*1.37).r-.5;
	float ripple=texture(drift,vec2(.33*p.x+.05*p.y,.92*p.y)+.11*wind).r-.5;
	float gloss=1.-smoothstep(.3,2.3+.8*wind,line);
	ALBEDO*=1.+(grain*.20+ripple*.24)*close*(1.-gloss)+wind*.12;
	vec3 view=normalize(CAMERA_POSITION_WORLD-world_p);
	float graze=pow(1.-clamp(view.y,0.,1.),3.);
	EMISSION=vec3(.30,.40,.46)*gloss*graze*.34;
	ROUGHNESS=mix(.96,.20,gloss);
	SPECULAR=.5*gloss;
}
