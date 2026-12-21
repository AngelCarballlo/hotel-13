shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// One local instanced draw. Keep the physics clock (not TIME) so pause/photo freezes spray too.
uniform float ocean_time;
varying float progress;
varying float scatter;
varying float strength;

void vertex() {
	float life = mix(0.74, 1.53, INSTANCE_CUSTOM.g);
	progress = fract(ocean_time / life + INSTANCE_CUSTOM.r);
	scatter = INSTANCE_CUSTOM.b;
	strength = INSTANCE_CUSTOM.a;
	float secs = progress * life;
	float vapour = smoothstep(0.52,0.83,scatter);
	vec3 launch = MODEL_MATRIX[3].xyz;
	// Offshore wind shears fine droplets backwards while gravity brings larger beads back to the crest.
	launch += vec3(mix(-0.15,0.85,scatter)*secs, mix(1.75,2.38,scatter)*secs-1.42*secs*secs, -(0.52+1.01*scatter)*secs);
	vec3 v = (VIEW_MATRIX * vec4(launch,1.0)).xyz;
	float radius = mix(0.055+0.12*scatter,0.37+0.36*progress,vapour);
	vec2 card = VERTEX.xy * radius * vec2(mix(0.66,1.55,vapour),1.0);
	card.x += 0.21*card.y*(2.0*scatter-1.0);
	POSITION = PROJECTION_MATRIX*vec4(v.xy+card,v.z,1.0);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float angle = atan(p.y,p.x+.00001);
	float edge = 0.85+0.075*sin(3.0*angle+scatter*17.0)+0.06*sin(5.0*angle-progress*2.0);
	float w = 1.0-smoothstep(0.06,edge,length(p));
	float vapour = smoothstep(.52,.83,scatter);
	float life = smoothstep(0.0,0.13,progress)*(1.0-smoothstep(.35,1.0,progress));
	ALBEDO = mix(vec3(.69,.85,.82),vec3(.99,.97,.87),scatter*.67);
	ALPHA = w*w*strength*life*mix(.40,.16,vapour);
}
