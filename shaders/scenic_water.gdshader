shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_position.x * 0.12 + TIME * 0.9) * 0.055;
	VERTEX.y += cos(world_position.z * 0.17 - TIME * 0.7) * 0.035;
}
void fragment() {
	float wave = sin(world_position.x * 0.18 + world_position.z * 0.14 + TIME);
	float glint = smoothstep(0.95, 1.0, wave) * 0.19;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	ALBEDO = mix(vec3(0.08, 0.35, 0.43), vec3(0.30, 0.65, 0.64), rim) + glint;
	ROUGHNESS = 0.24;
	METALLIC = 0.22;
}
