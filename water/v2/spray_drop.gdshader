shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// A velocity-stretched, perspective-size droplet. CPU effect age is in INSTANCE_CUSTOM.r.
varying vec3 particle;
varying float view_fade;
void vertex() {
	particle = INSTANCE_CUSTOM.rgb;
	vec3 center = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	view_fade = smoothstep(0.20,0.84,-center.z);
	vec2 direction = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xy;
	float mag = length(direction);
	vec2 up = mag > 0.001 ? direction / mag : vec2(0.0,1.0);
	vec2 side = vec2(up.y, -up.x);
	float radius = length(MODEL_MATRIX[0].xyz);
	float mist = smoothstep(0.48,1.0,particle.b);
	vec2 shape = side * VERTEX.x * mix(0.79,1.38,mist) + up * VERTEX.y * mix(1.47,0.96,mist);
	POSITION = PROJECTION_MATRIX * vec4(center.xy + shape * radius, center.z, 1.0);
}

uniform bool pixel_art = false;

void fragment() {
	vec2 uv = pixel_art ? (floor(UV*8.0)+0.5)/8.0 : UV;
	vec2 p = uv*2.0-1.0;
	float mist = smoothstep(0.48,1.0,particle.b);
	float irregularity = sin(p.x*7.0+p.y*6.0+particle.g*28.0)
		* sin(p.y*9.0-p.x*5.0+particle.g*17.0);
	float radius = length(p) + mist*irregularity*0.14;
	float body = 1.0-smoothstep(mix(0.16,0.03,mist),mix(0.84,0.99,mist),radius);
	float glint = exp(-12.0*dot(p-vec2(-0.15,-0.23),p-vec2(-0.15,-0.23)));
	ALBEDO = mix(vec3(0.57,0.78,0.79), vec3(0.96,0.99,0.91), clamp((1.0-mist)*glint+mist*0.28,0.0,1.0));
	ALPHA = body*body*particle.r*(1.0-0.64*mist)*view_fade;
	if (pixel_art) { ALPHA = floor(ALPHA*5.0+0.5)/5.0; }
}
