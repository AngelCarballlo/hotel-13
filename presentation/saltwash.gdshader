shader_type spatial;
render_mode diffuse_lambert;
uniform float roughness = .78;
void vertex() {
	if (OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(12.92*c, 1.055*pow(c,vec3(1./2.4))-.055, step(vec3(.0031308), c));
	}
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	SPECULAR = .28;
}
