shader_type canvas_item;
render_mode unshaded;
uniform float glow_strength = 0.75;
void fragment() {
	vec4 ink = COLOR;
	float alpha = texture(TEXTURE, UV).a;
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.785398;
		halo += texture(TEXTURE, UV + vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE * 2.5).a;
	}
	float pulse = 0.85 + sin(TIME * 1.6) * 0.15;
	vec3 neon = mix(vec3(0.0, 0.95, 1.0), vec3(0.55, 0.35, 1.0), UV.y);
	COLOR = vec4(mix(neon, ink.rgb, alpha), max(alpha, halo * 0.125 * glow_strength * pulse) * ink.a);
}
