shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_texture : source_color, filter_nearest;
uniform vec4 paint_color : source_color = vec4(0, 1, 1, 1);
uniform bool is_body = true;
uniform bool braking = false;
uniform vec4 source_paint : source_color = vec4(0.1, 0.8, 1.0, 1.0);
void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	float chroma = max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b));
	vec3 hue = normalize(base + vec3(0.0001));
	vec3 original_hue = normalize(source_paint.rgb + vec3(0.0001));
	bool painted = is_body && chroma > 0.12 && distance(hue, original_hue) < 0.22;
	ALBEDO = painted ? paint_color.rgb * (0.55 + max(base.r, max(base.g, base.b)) * 0.45) : base;
	METALLIC = painted ? 0.40 : 0.08;
	ROUGHNESS = painted ? 0.26 : 0.55;
	CLEARCOAT = painted ? 0.85 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.20;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0);
	if (painted) { EMISSION += paint_color.rgb * rim * 0.07; }
	if (base.r > 0.5 && base.r > base.g * 1.6 && base.r > base.b * 1.6) {
		EMISSION = base * (braking ? 2.6 : 0.25);
	}
	if (min(base.r, min(base.g, base.b)) > 0.75 && is_body) {
		EMISSION = base * 0.18;
	}
}
