shader_type canvas_item;
// Inside the barrel the frame closes in: cool shade at the rim, the exit stays clear.
uniform float amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.47)) * vec2(1.0, 1.12);
	float rim = smoothstep(0.24, 0.70, length(p));
	COLOR = vec4(0.004, 0.075, 0.095, rim * amount * 0.62);
}
