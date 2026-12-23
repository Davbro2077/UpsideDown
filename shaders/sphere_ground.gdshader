shader_type spatial;
render_mode cull_disabled;

uniform vec3 grass_color : source_color = vec3(0.18, 0.48, 0.12);
uniform vec3 lush_color : source_color = vec3(0.28, 0.60, 0.16);
uniform vec3 moss_color : source_color = vec3(0.10, 0.30, 0.08);
uniform vec3 dirt_color : source_color = vec3(0.36, 0.25, 0.14);
uniform float noise_scale : float = 0.075;
uniform float detail_scale : float = 0.28;

varying vec3 v_world_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise_3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);

	return mix(nxy0, nxy1, f.z);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float macro = value_noise_3d(v_world_pos * noise_scale);
	float detail = value_noise_3d(v_world_pos * detail_scale + vec3(17.3, 5.1, 11.7));
	float patch_mix = clamp(macro * 0.7 + detail * 0.3, 0.0, 1.0);

	vec3 col = mix(moss_color, grass_color, smoothstep(0.18, 0.62, patch_mix));
	col = mix(col, lush_color, smoothstep(0.60, 0.90, patch_mix));

	float dirt_mask = smoothstep(0.75, 0.90, value_noise_3d(v_world_pos * (noise_scale * 0.65) + vec3(3.4, 9.2, 2.1)));
	col = mix(col, dirt_color, dirt_mask * 0.78);

	ALBEDO = col;
	ROUGHNESS = 0.96;
	SPECULAR = 0.05;
}
