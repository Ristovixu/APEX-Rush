shader_type sky;
void sky() {
	float elevation = EYEDIR.y;
	vec3 horizon = vec3(1.0, 0.478, 0.271);
	vec3 zenith = vec3(0.290, 0.169, 0.420);
	COLOR = mix(horizon, zenith, pow(clamp(elevation * 1.5, 0.0, 1.0), 0.6));
	vec2 cloud_uv = EYEDIR.xz / max(EYEDIR.y + 0.18, 0.06);
	float cloud = sin(cloud_uv.x * 2.2 + sin(cloud_uv.y * 1.1)) * sin(cloud_uv.y * 3.3 + cloud_uv.x * 0.3);
	cloud = smoothstep(0.15, 0.8, cloud) * smoothstep(0.0, 0.16, elevation) * (1.0 - smoothstep(0.35, 0.75, elevation));
	COLOR = mix(COLOR, vec3(0.76, 0.57, 0.63), cloud * 0.24);
	float sun = dot(normalize(vec3(-0.55, 0.22, -0.7)), EYEDIR);
	COLOR = mix(COLOR, vec3(1.0, 0.85, 0.49), smoothstep(0.995, 0.997, sun));
	if (elevation < 0.0) {
		COLOR = mix(horizon, vec3(0.34, 0.35, 0.42), clamp(-elevation * 7.0, 0.0, 1.0));
	}
}
