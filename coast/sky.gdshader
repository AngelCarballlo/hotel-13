shader_type sky;
uniform sampler2D horizon : source_color, repeat_enable, filter_linear_mipmap;
uniform float vertical_scale = 1.;
void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = vec2(0.5 + atan(d.x, -d.z) / (2.0 * PI), acos(clamp(d.y,-1.0,1.0)) / PI);
	uv.y = min(uv.y * vertical_scale, .999);
	COLOR = textureLod(horizon,uv,0.0).rgb;
}
