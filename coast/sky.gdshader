shader_type sky;
uniform sampler2D horizon : source_color, repeat_enable, filter_linear_mipmap;
uniform float vertical_scale = 1.;
uniform vec2 light_style = vec2(0.);
void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = vec2(0.5 + atan(d.x, -d.z) / (2.0 * PI), acos(clamp(d.y,-1.0,1.0)) / PI);
	uv.y = min(uv.y * vertical_scale, .999);
	vec3 sky_color = textureLod(horizon,uv,0.0).rgb;
	// Keep the sun registered with the panorama, the water and cast shadows.
	float sun = max(0., dot(d, normalize(vec3(-.257,.285,-.953))));
	float glow = smoothstep(.83,1.,sun);
	float belt = 1.-smoothstep(.05,.61,d.y);
	vec3 gold = sky_color * vec3(1.02,.86,.75) + vec3(.24,.065,.01)*belt*glow;
	vec3 blue = sky_color * vec3(.48,.63,.85) + vec3(.24,.06,.085)*belt*glow;
	COLOR = mix(mix(sky_color, gold, light_style.x), blue, light_style.y);
}
