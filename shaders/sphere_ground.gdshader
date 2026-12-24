shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

uniform vec3 grass_color : source_color = vec3(0.19, 0.47, 0.10);
uniform vec3 lush_color : source_color = vec3(0.38, 0.71, 0.14);
uniform vec3 highland_color : source_color = vec3(0.49, 0.67, 0.16);
uniform vec3 trail_color : source_color = vec3(0.76, 0.60, 0.31);
uniform vec3 trail_edge_color : source_color = vec3(0.44, 0.40, 0.20);
uniform vec3 rock_color : source_color = vec3(0.46, 0.50, 0.47);
uniform vec3 cel_shadow_tint : source_color = vec3(0.18, 0.38, 0.42);
uniform float noise_scale = 0.052;
uniform float detail_scale = 0.14;
uniform float cel_steps = 3.0;
uniform float cel_smoothness : hint_range(0.05, 0.48) = 0.30;
uniform float cel_shadow_amount : hint_range(0.0, 0.6) = 0.20;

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
	float patch_mix = clamp(macro * 0.72 + detail * 0.28, 0.0, 1.0);

	// Base Ghibli meadow with sunlit lime clearings and warm highland plateaus.
	vec3 col = mix(grass_color, lush_color, smoothstep(0.24, 0.78, patch_mix));
	float height_norm = v_terrain_data.g;
	float highland_mask = smoothstep(0.62, 0.90, height_norm) * smoothstep(0.35, 0.85, macro);
	col = mix(col, highland_color, highland_mask * 0.58);

	// Cool olive-gray cliff rock on steeper slopes.
	vec3 sphere_up = normalize(-v_world_pos);
	float slope = 1.0 - clamp(dot(normalize(v_world_normal), sphere_up), 0.0, 1.0);
	float rock_mask = smoothstep(0.15, 0.34, slope + (detail - 0.5) * 0.05);
	col = mix(col, rock_color * (0.93 + detail * 0.14), rock_mask);

	// Smooth warm ochre-sand winding trails with soft olive transition border.
	float trail_raw = v_terrain_data.r + (detail - 0.5) * 0.14;
	float edge_mask = smoothstep(0.20, 0.52, trail_raw) * (1.0 - rock_mask * 0.85);
	float core_mask = smoothstep(0.42, 0.76, trail_raw) * (1.0 - rock_mask * 0.85);
	col = mix(col, trail_edge_color, edge_mask * 0.76);
	col = mix(col, trail_color * (0.95 + detail * 0.10), core_mask * 0.94);

	// Damp golden shoreline sand and smooth mossy pebble lakebed.
	float wet_mask = clamp(v_terrain_data.b, 0.0, 1.0);
	vec3 shore_sand = vec3(0.66, 0.56, 0.36) * (0.94 + detail * 0.12);
	vec3 lakebed_col = vec3(0.32, 0.44, 0.38) * (0.90 + detail * 0.18);
	float deep_bed_mask = smoothstep(0.48, 0.92, wet_mask);
	float shore_rim_mask = wet_mask * (1.0 - smoothstep(0.55, 0.95, wet_mask)) * 2.0;
	col = mix(col, shore_sand, smoothstep(0.10, 0.58, wet_mask) * 0.88);
	col = mix(col, lakebed_col, deep_bed_mask * 0.85);

	// Soft cavity/crest tonal shading so rolling hills read cleanly without harsh facets or pits.
	float cavity = mix(0.89, 1.08, smoothstep(0.18, 0.78, height_norm) * (1.0 - slope * 0.45));
	col *= cavity;

	float cam_dist = distance(v_world_pos, CAMERA_POSITION_WORLD);
	// Soft distance meadow brightening so distant hills match the lush grass carpet.
	float dist_meadow = smoothstep(42.0, 82.0, cam_dist) * (1.0 - rock_mask) * (1.0 - core_mask) * (1.0 - deep_bed_mask);
	col = mix(col, lush_color * 1.03, dist_meadow * 0.24);

	ALBEDO = col;
	float base_rough = mix(0.93, 0.84, rock_mask);
	ROUGHNESS = mix(base_rough, 0.38, clamp(shore_rim_mask, 0.0, 1.0));
	SPECULAR = mix(0.05, 0.26, clamp(shore_rim_mask, 0.0, 1.0));
}

void light() {
	// Stylized Cel-Banded terrain lighting (Godot Shaders pattern) scaled per light energy.
	float wrap_ndotl = clamp(dot(NORMAL, LIGHT) * 0.65 + 0.35, 0.0, 1.0);
	float lit = wrap_ndotl * ATTENUATION;
	float light_lum = clamp(max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)) * ATTENUATION, 0.0, 2.0);
	float light_weight = clamp(light_lum / 1.95, 0.0, 1.0);

	float scaled = lit * cel_steps;
	float base_band = floor(scaled);
	float frac_band = smoothstep(0.5 - cel_smoothness, 0.5 + cel_smoothness, scaled - base_band);
	float banded = clamp((base_band + frac_band) / cel_steps, 0.0, 1.0);
	float final_lit = mix(lit, banded, 0.58);

	vec3 light_col_norm = LIGHT_COLOR / PI;
	vec3 diffuse = light_col_norm * final_lit;
	diffuse += cel_shadow_tint * (1.0 - final_lit) * cel_shadow_amount * light_weight;
	DIFFUSE_LIGHT += diffuse;
}
