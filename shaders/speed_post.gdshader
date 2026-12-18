shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;
uniform float post_enabled = 1.0;
uniform float speed_fraction = 0.0;
uniform float boosting = 0.0;
uniform vec4 pulse_color : source_color = vec4(0.0);
void fragment() {
	vec2 delta = (SCREEN_UV - vec2(0.5)) * strength * 0.012;
	vec3 color = texture(screen_texture, SCREEN_UV).rgb * 0.4;
	color += texture(screen_texture, SCREEN_UV + delta).rgb * 0.2;
	color += texture(screen_texture, SCREEN_UV - delta).rgb * 0.2;
	color += texture(screen_texture, SCREEN_UV + delta * 2.0).rgb * 0.1;
	color += texture(screen_texture, SCREEN_UV - delta * 2.0).rgb * 0.1;
	float edge = smoothstep(0.25, 0.75, length(SCREEN_UV - vec2(0.5)));
	vec2 ray = SCREEN_UV - vec2(0.5);
	float angle = atan(ray.y, ray.x);
	float streak = pow(max(sin(angle * 43.0 + 0.3), 0.0), 24.0);
	streak *= smoothstep(0.30, 0.65, length(ray)) * speed_fraction;
	streak *= smoothstep(0.72, 1.0, fract(length(ray) * 5.0 - TIME * 2.3));
	color += vec3(0.15, 0.33, 0.37) * streak * (0.35 + boosting);
	color = mix(color, pulse_color.rgb, pulse_color.a * edge);
	COLOR = vec4(color * (1.0 - edge * 0.19 * post_enabled), 1.0);
}
