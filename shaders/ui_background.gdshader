shader_type canvas_item;
render_mode unshaded;
uniform float animation_enabled = 1.0;
void fragment() {
	vec2 uv = UV;
	float t = TIME * animation_enabled;
	vec3 color = mix(vec3(0.055, 0.018, 0.16), vec3(0.006, 0.02, 0.055), uv.y);
	float aura = exp(-length((uv - vec2(0.73 + sin(t * 0.12) * 0.08, 0.31)) * vec2(1.1, 1.6)) * 4.0);
	color += vec3(0.10, 0.08, 0.33) * aura;
	color += vec3(0.035, 0.08, 0.16) * exp(-length(uv - vec2(0.94, 0.65)) * 5.0);
	float depth = max(uv.y - 0.50, 0.001);
	float grid_x = abs(fract((uv.x - 0.68) / depth * 7.0) - 0.5);
	float grid_y = abs(fract(1.5 / depth + t * 0.35) - 0.5);
	float grid = (1.0 - smoothstep(0.008, 0.023, min(grid_x, grid_y))) * smoothstep(0.01, 0.17, depth);
	color += vec3(0.0, 0.32, 0.42) * grid * 0.34;
	float skyline = 0.42 + fract(sin(floor(uv.x * 31.0) * 17.87) * 148.21) * 0.10;
	float buildings = step(skyline, uv.y) * step(uv.y, 0.54) * step(0.43, uv.x);
	color = mix(color, vec3(0.012, 0.024, 0.055), buildings * 0.78);
	float windows = step(0.85, fract(uv.x * 190.0)) * step(0.80, fract(uv.y * 160.0));
	color += windows * buildings * vec3(0.015, 0.10, 0.15);
	float scan = 0.98 + sin(uv.y * 900.0) * 0.02;
	color *= scan * (1.0 - smoothstep(0.35, 0.90, length(uv - vec2(0.5))) * 0.45);
	COLOR = vec4(color, 1.0);
}
