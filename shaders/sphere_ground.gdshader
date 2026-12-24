shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

uniform vec3 grass_color : source_color = vec3(0.19, 0.47, 0.10);
uniform vec3 lush_color : source_color = vec3(0.38, 0.71, 0.14);
uniform vec3 highland_color : source_color = vec3(0.49, 0.67, 0.16);
uniform vec3 trail_color : source_color = vec3(0.76, 0.60, 0.31);
uniform vec3 trail_edge_color : source_color = vec3(0.44, 0.40, 0.20);
uniform vec3 rock_color : source_color = vec3(0.46, 0.50, 0.47);
uniform float noise_scale = 0.065;
uniform float detail_scale = 0.26;
uniform float bump_strength = 0.16;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_terrain_data;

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
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_terrain_data = COLOR.rgb;
}

void fragment() {
	float macro = value_noise_3d(v_world_pos * noise_scale);
	float detail = value_noise_3d(v_world_pos * detail_scale + vec3(17.3, 5.1, 11.7));
	float micro = value_noise_3d(v_world_pos * 1.1 + vec3(2.7, 13.9, 6.3));
	float patch_mix = clamp(macro * 0.62 + detail * 0.26 + micro * 0.12, 0.0, 1.0);

	// Base Ghibli meadow with sunlit lime clearings and warm highland plateaus.
	vec3 col = mix(grass_color, lush_color, smoothstep(0.24, 0.78, patch_mix));
	float height_norm = v_terrain_data.g;
	float highland_mask = smoothstep(0.62, 0.90, height_norm) * smoothstep(0.35, 0.85, macro);
	col = mix(col, highland_color, highland_mask * 0.62);

	// Cool olive-gray cliff rock on steeper slopes.
	vec3 sphere_up = normalize(-v_world_pos);
	float slope = 1.0 - clamp(dot(normalize(v_world_normal), sphere_up), 0.0, 1.0);
	float rock_mask = smoothstep(0.14, 0.32, slope + (detail - 0.5) * 0.06);
	col = mix(col, rock_color * (0.90 + detail * 0.20), rock_mask);

	// Warm ochre-sand winding trails with soft olive transition border.
	float trail_raw = v_terrain_data.r + (detail - 0.5) * 0.22;
	float edge_mask = smoothstep(0.22, 0.52, trail_raw) * (1.0 - rock_mask * 0.85);
	float core_mask = smoothstep(0.42, 0.74, trail_raw) * (1.0 - rock_mask * 0.85);
	col = mix(col, trail_edge_color, edge_mask * 0.78);
	col = mix(col, trail_color * (0.92 + micro * 0.16), core_mask * 0.94);

	// Damp golden shoreline sand and smooth mossy pebble lakebed.
	float wet_mask = clamp(v_terrain_data.b, 0.0, 1.0);
	vec3 shore_sand = vec3(0.66, 0.56, 0.36) * (0.90 + micro * 0.18);
	vec3 lakebed_col = vec3(0.32, 0.44, 0.38) * (0.88 + detail * 0.22);
	float deep_bed_mask = smoothstep(0.48, 0.92, wet_mask);
	float shore_rim_mask = wet_mask * (1.0 - smoothstep(0.55, 0.95, wet_mask)) * 2.0;
	col = mix(col, shore_sand, smoothstep(0.10, 0.58, wet_mask) * 0.88);
	col = mix(col, lakebed_col, deep_bed_mask * 0.85);

	// Soft cavity/crest tonal shading so rolling hills read cleanly without harsh facets.
	float cavity = mix(0.86, 1.10, smoothstep(0.18, 0.78, height_norm) * (1.0 - slope * 0.55));
	col *= cavity;

	// Subtle procedural micro-bump for sunlit texture depth (skipped beyond 44 m).
	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	// Soft distance meadow brightening so distant hills match the lush grass carpet.
	float dist_meadow = smoothstep(42.0, 82.0, cam_dist) * (1.0 - rock_mask) * (1.0 - core_mask) * (1.0 - deep_bed_mask);
	col = mix(col, lush_color * 1.04, dist_meadow * 0.24);
	if (cam_dist < 44.0) {
		float bump_fade = 1.0 - smoothstep(28.0, 44.0, cam_dist);
		float eps = 0.28;
		vec3 bp = v_world_pos * 0.85;
		float h0 = value_noise_3d(bp);
		float hx = value_noise_3d(bp + vec3(eps, 0.0, 0.0));
		float hy = value_noise_3d(bp + vec3(0.0, eps, 0.0));
		float hz = value_noise_3d(bp + vec3(0.0, 0.0, eps));
		vec3 grad = vec3(hx - h0, hy - h0, hz - h0) / eps;
		vec3 view_grad = (VIEW_MATRIX * vec4(grad, 0.0)).xyz;
		NORMAL = normalize(NORMAL - view_grad * (bump_strength * bump_fade * (1.0 - core_mask * 0.45) * (1.0 - deep_bed_mask * 0.5)));
	}

	ALBEDO = col;
	float base_rough = mix(0.93, 0.84, rock_mask);
	ROUGHNESS = mix(base_rough, 0.36, clamp(shore_rim_mask, 0.0, 1.0));
	SPECULAR = mix(0.06, 0.32, clamp(shore_rim_mask, 0.0, 1.0));
}
