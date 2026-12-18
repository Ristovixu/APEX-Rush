shader_type spatial;
render_mode cull_disabled;
uniform sampler2D aggregate : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world_position.xz;
	float fine = texture(aggregate, p * 0.32).r;
	float patches = texture(aggregate, p * 0.013).r;
	float seams = 1.0 - smoothstep(0.0, 0.025, abs(fract(p.x * 0.027 + patches * 0.015) - 0.5));
	float wear = fine * 0.025;
	ALBEDO = vec3(0.145, 0.15, 0.162) * (0.78 + fine * 0.3 + patches * 0.38) - seams * 0.03 + wear;
	ROUGHNESS = 0.86 - patches * 0.1;
	NORMAL_MAP = vec3(0.5 + dFdx(fine) * 0.6, 0.5 + dFdy(fine) * 0.6, 1.0);
	NORMAL_MAP_DEPTH = 0.28;
}
