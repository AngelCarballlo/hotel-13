shader_type canvas_item;
render_mode unshaded;

// The centre stays clear. Broad bands of light travel across the roof while
// the lower rim falls into blue shadow. No screen copy or extra texture read.
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float sea_time = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.47)) * vec2(1.0, 1.09);
	float radius2 = dot(p, p);
	float rim = smoothstep(0.052, 0.44, radius2);
	float roof = 1.0 - smoothstep(-0.43, -0.07, p.y);
	float arc = p.y - 0.78 * p.x * p.x;
	float swell = sin(arc * 25.0 + sea_time * 2.4 + p.x * 5.0);
	float light = smoothstep(0.28, 1.0, sin(arc * 48.0 + swell - sea_time * 3.2));
	vec3 shade = mix(vec3(0.003, 0.055, 0.085), vec3(0.016, 0.26, 0.30), roof);
	shade += vec3(0.10, 0.25, 0.21) * (roof * light);
	float opacity = rim * amount * (0.54 - 0.24 * roof);
	COLOR = vec4(shade, opacity);
}
