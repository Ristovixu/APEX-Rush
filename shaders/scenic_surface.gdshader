shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color = vec4(0.3, 0.4, 0.3, 1);
uniform int surface_kind = 0;
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
varying vec3 world_position;
varying vec3 world_normal;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 p = world_position;
	vec2 uv = abs(world_normal.y) > 0.65 ? p.xz : (abs(world_normal.x) > 0.65 ? p.zy : p.xy);
	float grit = texture(detail_noise, uv * 0.42).r;
	float broad = texture(detail_noise, uv * 0.014).r;
	vec3 color = tint.rgb * (0.82 + broad * 0.28 + grit * 0.12);
	if (surface_kind == 0) {
		float tufts = texture(detail_noise, uv * 0.14).r;
		color *= 0.78 + tufts * 0.4;
		color = mix(color, vec3(0.24, 0.21, 0.12), smoothstep(0.65, 0.87, broad) * 0.45);
	} else if (surface_kind == 1) {
		vec2 brick = uv * vec2(1.4, 3.0);
		brick.x += mod(floor(brick.y), 2.0) * 0.5;
		vec2 f = fract(brick);
		float mortar = step(0.935, f.x) + step(0.88, f.y);
		color *= 0.85 + hash(floor(brick)) * 0.18;
		color = mix(color, tint.rgb * 0.65, min(mortar, 1.0) * 0.5);
	} else if (surface_kind == 2) {
		float ribs = smoothstep(0.12, 0.22, abs(fract(uv.x * 2.5) - 0.5));
		color *= 0.72 + ribs * 0.28;
		color = mix(color, vec3(0.25, 0.12, 0.055), smoothstep(0.76, 0.92, broad) * 0.4);
	} else {
		vec2 f = fract(uv / 2.0);
		color *= 1.0 - (step(0.985, f.x) + step(0.985, f.y)) * 0.14;
	}
	ALBEDO = color;
	ROUGHNESS = surface_kind == 2 ? 0.63 : 0.93;
}
