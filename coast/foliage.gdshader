shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float wind_time=0.;
void vertex() {
	float w=UV.x;
	float gust=sin(wind_time*1.36+VERTEX.x*.244+VERTEX.z*.137)+.45*sin(wind_time*2.15+VERTEX.z*.42);
	VERTEX.x += .093*w*w*gust;
	VERTEX.z += .041*w*sin(wind_time*1.54+VERTEX.x*.31);
	VERTEX.y += .073*w*w*gust;
}
void fragment() {
	// Vertex pigment is authored in linear light and stored as a normalized glTF attribute.
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.88;
	BACKLIGHT=COLOR.rgb*.30;
}
