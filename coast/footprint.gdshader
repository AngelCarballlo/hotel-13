shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float wind_time=0.;
uniform vec4 shadow_color : source_color=vec4(.248,.209,.163,1.);
uniform vec4 rim_color : source_color=vec4(.791,.716,.590,1.);
varying float freshness;
varying float flip_foot;
float oval(vec2 p,vec2 c,vec2 radii) { return length((p-c)/radii)-1.; }
float sole(vec2 p) {
	float shape=oval(p,vec2(.51,.265),vec2(.193,.155));
	shape=min(shape,oval(p,vec2(.43,.450),vec2(.122,.171)));
	shape=min(shape,oval(p,vec2(.51,.593),vec2(.263,.126)));
	shape=min(shape,oval(p,vec2(.63,.758),vec2(.074,.067)));
	shape=min(shape,oval(p,vec2(.48,.751),vec2(.056,.050)));
	shape=min(shape,oval(p,vec2(.37,.718),vec2(.050,.047)));
	return min(shape,oval(p,vec2(.28,.684),vec2(.046,.039)));
}
void vertex() {
	freshness=(1.-smoothstep(3.,16.,max(0.,wind_time-INSTANCE_CUSTOM.r)))*INSTANCE_CUSTOM.b;
	flip_foot=INSTANCE_CUSTOM.g;
}
void fragment() {
	vec2 p=vec2(mix(UV.x,1.-UV.x,flip_foot),1.-UV.y);
	float d=sole(p);
	float aa=max(.12,fwidth(d)*1.12);
	float body=1.-smoothstep(-.30,aa,d);
	float rim=(1.-smoothstep(.0,.30+aa,abs(d-.11)))*smoothstep(.47,.80,p.x);
	ALBEDO=mix(shadow_color.rgb,rim_color.rgb,rim);
	ALPHA=(body*.39+rim*.22)*freshness;
}
