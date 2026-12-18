shader_type canvas_item;
render_mode unshaded;
uniform vec2 texel = vec2(0.00156, 0.00278);
void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb * 0.20;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			col += texture(TEXTURE, UV + vec2(float(x), float(y)) * texel * 7.0).rgb * 0.0888889;
		}
	}
	col = mix(col, vec3(0.012, 0.03, 0.085), 0.65);
	COLOR = vec4(col, 0.83);
}
