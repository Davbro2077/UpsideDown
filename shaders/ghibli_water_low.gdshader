shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// Lightweight water shader for integrated laptop GPUs: NO hint_depth_texture backbuffer copy.
uniform vec4 shallow_color : source_color = vec4(0.28, 0.86, 0.80, 0.52);
uniform vec4 deep_color : source_color = vec4(0.07, 0.42, 0.64, 0.88);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 0.95);
uniform vec3 sky_reflect_color : source_color = vec3(0.58, 0.84, 0.98);
uniform vec3 sun_world_pos = vec3(0.0, 4.0, 0.0);
uniform float wave_speed = 1.25;
uniform float wave_height = 0.035;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_water_depth;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

void vertex() {
	v_water_depth = UV.x;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float shore_pin = smoothstep(0.04, 0.28, v_water_depth);
	float w1 = sin(TIME * wave_speed + dot(wp, vec3(0.45, 0.22, 0.38)));
	VERTEX += NORMAL * (w1 * wave_height * shore_pin);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 t1 = vec3(TIME * 0.22 * wave_speed, -TIME * 0.12 * wave_speed, TIME * 0.16 * wave_speed);
	float w_a = vnoise(v_world_pos * 0.62 + t1);
	float depth_t = smoothstep(0.05, 1.05, v_water_depth);
	vec4 base_col = mix(shallow_color, deep_color, depth_t);

	float animated_edge = max(v_water_depth, 0.0) + (w_a - 0.5) * 0.12;
	float foam_mask = clamp(1.0 - smoothstep(0.04, 0.16, animated_edge), 0.0, 1.0);
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	vec3 water_rgb = mix(base_col.rgb, sky_reflect_color, fresnel * 0.28);

	vec3 sun_dir_w = normalize(sun_world_pos - v_world_pos);
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndh = max(dot(v_world_normal, normalize(sun_dir_w + view_dir_w)), 0.0);
	float glint = smoothstep(0.978, 0.995, ndh);
	water_rgb = mix(water_rgb, vec3(0.95, 0.93, 0.84), glint * 0.45);

	ALBEDO = mix(water_rgb, foam_color.rgb, foam_mask * foam_color.a);
	ALPHA = clamp(mix(base_col.a, foam_color.a, foam_mask * 0.85) + fresnel * 0.12, 0.0, 0.96);
	ROUGHNESS = 0.36;
	SPECULAR = 0.22;
}
