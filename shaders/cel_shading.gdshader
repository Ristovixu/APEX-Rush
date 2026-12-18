shader_type spatial;
render_mode diffuse_toon, specular_toon, cull_disabled;
uniform vec4 paint_color : source_color = vec4(0.05, 0.9, 1.0, 1.0);
void fragment() {
	ALBEDO = paint_color.rgb;
	ROUGHNESS = 0.65;
	METALLIC = 0.08;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0);
	EMISSION = paint_color.rgb * rim * 0.12;
}
void light() {
	float value = dot(NORMAL, LIGHT);
	float band = value > 0.62 ? 1.0 : (value > 0.12 ? 0.66 : 0.24);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * band * ATTENUATION / 3.141593;
	SPECULAR_LIGHT += LIGHT_COLOR * step(0.97, dot(NORMAL, normalize(LIGHT + VIEW))) * ATTENUATION * 0.18;
}
