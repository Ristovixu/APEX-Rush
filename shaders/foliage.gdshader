shader_type spatial;
render_mode diffuse_toon;
uniform vec4 leaf_color : source_color = vec4(0.2, 0.5, 0.3, 1.0);
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.4 + world.x * 0.06 + world.z * 0.03) * 0.035 * max(VERTEX.y + 0.5, 0.0);
}
void fragment() {
	ALBEDO = leaf_color.rgb;
	ROUGHNESS = 0.95;
}
