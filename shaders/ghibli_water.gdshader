shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 shallow_color : source_color = vec4(0.28, 0.86, 0.80, 0.48);
uniform vec4 deep_color : source_color = vec4(0.07, 0.42, 0.64, 0.85);
uniform vec4 foam_color : source_color = vec4(0.96, 0.99, 1.0, 0.95);
uniform vec3 sky_reflect_color : source_color = vec3(0.58, 0.84, 0.98);
uniform vec3 sun_world_pos = vec3(0.0, 4.0, 0.0);
uniform float wave_speed = 1.35;
uniform float wave_height = 0.045;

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
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

void vertex() {
	v_water_depth = UV.x;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float shore_pin = smoothstep(0.04, 0.28, v_water_depth);
	float w1 = sin(TIME * wave_speed + dot(wp, vec3(0.45, 0.22, 0.38)));
	float w2 = cos(TIME * wave_speed * 0.78 + dot(wp, vec3(-0.32, 0.41, 0.27)));
	VERTEX += NORMAL * ((w1 + w2) * 0.5 * wave_height * shore_pin);

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	vec3 pixel_view_pos = upos.xyz / upos.w;
	float optical_depth = max(-pixel_view_pos.z + VERTEX.z, 0.0);

	// Dual-scroll 3D wave pattern (seam-free on the sphere).
	vec3 t1 = vec3(TIME * 0.24 * wave_speed, -TIME * 0.14 * wave_speed, TIME * 0.18 * wave_speed);
	vec3 t2 = vec3(-TIME * 0.19 * wave_speed, TIME * 0.16 * wave_speed, -TIME * 0.22 * wave_speed);
	float w_a = vnoise(v_world_pos * 0.58 + t1);
	float w_b = vnoise(v_world_pos * 1.12 + t2);
	float wave_mix = w_a * 0.55 + w_b * 0.45;

	// Ghibli turquoise-to-cobalt depth gradient.
	float depth_t = smoothstep(0.05, 1.05, v_water_depth);
	vec4 base_col = mix(shallow_color, deep_color, depth_t);

	// Stylized double-band shoreline and rock-contact foam.
	float contact_depth = min(optical_depth * 0.75, max(v_water_depth, 0.0));
	float animated_edge = contact_depth + (wave_mix - 0.5) * 0.12;
	float foam_inner = 1.0 - smoothstep(0.04, 0.15, animated_edge);
	float foam_ring = smoothstep(0.18, 0.24, animated_edge + sin(TIME * 2.1 + w_a * 4.5) * 0.04)
		* (1.0 - smoothstep(0.24, 0.34, animated_edge + sin(TIME * 2.1 + w_a * 4.5) * 0.04));
	float foam_mask = clamp(foam_inner + foam_ring * 0.65, 0.0, 1.0);

	// Subtle procedural caustics sparkle in shallow water.
	float caustic = smoothstep(0.66, 0.82, wave_mix) * (1.0 - depth_t * 0.65);

	// Perturb normal slightly for sky reflection and anime sun glints (distance LOD beyond 68 m).
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	float gx = 0.0;
	float gy = 0.0;
	float gz = 0.0;
	if (cam_dist < 68.0) {
		float nf = 1.0 - smoothstep(46.0, 68.0, cam_dist);
		float eps = 0.22;
		gx = (vnoise(v_world_pos * 0.85 + t1 + vec3(eps, 0.0, 0.0)) - w_a) * nf;
		gy = (vnoise(v_world_pos * 0.85 + t1 + vec3(0.0, eps, 0.0)) - w_a) * nf;
		gz = (vnoise(v_world_pos * 0.85 + t1 + vec3(0.0, 0.0, eps)) - w_a) * nf;
	}
	vec3 view_grad = (VIEW_MATRIX * vec4(vec3(gx, gy, gz) * 0.9, 0.0)).xyz;
	vec3 surf_n = normalize(NORMAL - view_grad * 0.28);

	float fresnel = pow(1.0 - clamp(abs(dot(surf_n, VIEW)), 0.0, 1.0), 3.4);
	vec3 water_rgb = mix(base_col.rgb, sky_reflect_color, fresnel * 0.32);
	water_rgb += vec3(0.20, 0.30, 0.25) * caustic * 0.36;

	// Calm stylized sun glint from central orbiting sun.
	vec3 sun_dir_w = normalize(sun_world_pos - v_world_pos);
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 half_w = normalize(sun_dir_w + view_dir_w);
	float ndh = max(dot(normalize(v_world_normal - vec3(gx, gy, gz) * 0.35), half_w), 0.0);
	float glint = smoothstep(0.974, 0.994, ndh);
	water_rgb = mix(water_rgb, vec3(0.95, 0.93, 0.84), glint * 0.52);

	vec3 final_col = mix(water_rgb, foam_color.rgb, foam_mask * foam_color.a);
	float final_alpha = clamp(mix(base_col.a, foam_color.a, foam_mask * 0.85) + fresnel * 0.16, 0.0, 0.96);

	ALBEDO = final_col;
	EMISSION = vec3(1.0, 0.95, 0.78) * glint * 0.26 + vec3(0.16, 0.40, 0.44) * caustic * 0.08;
	ALPHA = final_alpha;
	ROUGHNESS = 0.34;
	SPECULAR = 0.24;
}
