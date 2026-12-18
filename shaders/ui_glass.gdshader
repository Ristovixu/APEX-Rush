shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent : source_color = vec4(0.0, 1.0, 1.0, 1.0);
void fragment() {
	vec2 d = min(UV, vec2(1.0) - UV);
	float edge = 1.0 - smoothstep(0.001, 0.005, min(d.x, d.y));
	float sheen = pow(1.0 - UV.y, 6.0) * 0.05;
	vec3 tint = mix(vec3(0.023, 0.035, 0.075), vec3(0.055, 0.055, 0.13), UV.x);
	vec3 border = mix(accent.rgb, vec3(0.49, 0.25, 0.87), UV.x * 0.65);
	COLOR = vec4(mix(tint + sheen, border * 0.62, edge), mix(0.48, 0.72, edge));
}
