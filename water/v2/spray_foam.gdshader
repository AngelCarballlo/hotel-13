shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Flecks attach to the same physical surface as the wake. Noise only breaks up opacity.
varying vec3 foam_data;
void vertex() { foam_data = INSTANCE_CUSTOM.rgb; }

float hash_cell(vec2 p) {
	p = fract(p*vec2(0.1031,0.11369));
	p += dot(p,p.yx+19.19);
	return fract((p.x+p.y)*p.x);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(
		mix(hash_cell(cell),hash_cell(cell+vec2(1.0,0.0)),f.x),
		mix(hash_cell(cell+vec2(0.0,1.0)),hash_cell(cell+vec2(1.0,1.0)),f.x), f.y
	);
}

uniform bool pixel_art = false;

void fragment() {
	vec2 uv = pixel_art ? (floor(UV*8.0)+0.5)/8.0 : UV;
	vec2 p = uv*2.0-1.0;
	vec2 salt = vec2(foam_data.g*27.3,foam_data.g*17.9);
	float n0 = grain(p*vec2(2.8,4.6)+salt);
	float n1 = grain(vec2(p.x*8.6+p.y*2.0,p.y*10.4)+salt*1.71);
	float reach = smoothstep(-1.0,-0.65,p.y)*(1.0-smoothstep(0.38,0.98,p.y));
	float branch = 0.26*(n0-0.5)+0.08*p.y;
	float center = abs(p.x-branch);
	float taper = mix(0.79,0.29,0.5+0.5*p.y);
	float ribbon = (1.0-smoothstep(taper*0.22,taper,center))*reach;
	float rim = length(vec2(p.x*1.01,p.y*0.89)) + 0.18*(n0-0.5);
	float swell = (1.0-smoothstep(0.12,0.96,rim))*reach;
	float film = 0.64*n0+0.36*n1;
	float lace = smoothstep(0.23,0.73,film);
	float deposit = mix(swell*swell,0.72*ribbon+0.27*swell,foam_data.b);
	ALBEDO = mix(vec3(0.51,0.75,0.74),vec3(0.89,0.95,0.88),0.21+0.66*lace);
	ALPHA = foam_data.r*deposit*(0.25+0.66*lace)*mix(1.0,0.78,foam_data.b);
	if (pixel_art) { ALPHA = floor(ALPHA*5.0+0.5)/5.0; }
}
