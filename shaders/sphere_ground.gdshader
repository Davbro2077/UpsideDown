shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

#include "res://shaders/util/world_shadows.gdshaderinc"

// Exact 3-stop palette from Binbun Godot Grass (palette_01.tres).
uniform vec3 binbun_light_color : source_color = vec3(0.40, 0.57, 0.21);
uniform vec3 binbun_mid_color : source_color = vec3(0.25, 0.45, 0.17);
uniform vec3 binbun_dark_color : source_color = vec3(0.14, 0.32, 0.12);

uniform vec3 arid_edge_color : source_color = vec3(0.56, 0.52, 0.27);
uniform vec3 arid_soil_color : source_color = vec3(0.68, 0.51, 0.28);
uniform vec3 arid_crack_color : source_color = vec3(0.46, 0.33, 0.17);
uniform sampler2D arid_detail_tex : hint_default_white;
uniform vec3 rock_color : source_color = vec3(0.46, 0.50, 0.47);
uniform vec3 cel_shadow_tint : source_color = vec3(0.18, 0.38, 0.42);
uniform float noise_scale = 0.048;
uniform float detail_scale = 0.13;
uniform float cel_steps = 3.0;
uniform float cel_smoothness : hint_range(0.05, 0.48) = 0.30;
uniform float cel_shadow_amount : hint_range(0.0, 0.6) = 0.20;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_terrain_data;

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

float binbun_meadow_noise(vec3 p) {
	float macro = value_noise_3d(p * noise_scale);
	float detail = value_noise_3d(p * detail_scale + vec3(17.3, 5.1, 11.7));
	return clamp(macro * 0.72 + detail * 0.28, 0.0, 1.0);
}

vec3 sample_binbun_palette(float t) {
	float ct = clamp(t, 0.0, 1.0);
	if (ct < 0.5) {
		float f = smoothstep(0.1667, 0.5, ct);
		return mix(binbun_light_color, binbun_mid_color, f);
	}
	float f = smoothstep(0.5, 0.8333, ct);
	return mix(binbun_mid_color, binbun_dark_color, f);
}

float sample_arid_triplanar(vec3 p, vec3 n) {
	vec3 an = abs(n);
	vec3 w = an / max(an.x + an.y + an.z, 0.0001);
	float sx = texture(arid_detail_tex, p.yz).r;
	float sy = texture(arid_detail_tex, p.xz).r;
	float sz = texture(arid_detail_tex, p.xy).r;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_terrain_data = COLOR;
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	float macro = value_noise_3d(v_world_pos * noise_scale);
	float detail = value_noise_3d(v_world_pos * detail_scale + vec3(17.3, 5.1, 11.7));
	float n_val = clamp(macro * 0.72 + detail * 0.28, 0.0, 1.0);

	// 1. Lush fertile meadow ground matching Binbun grass roots 1:1 (no cavity darkening!).
	vec3 meadow_col = sample_binbun_palette(n_val);
	vec3 col = meadow_col;

	// 2. Steep cliff rocks.
	vec3 sphere_up = normalize(-v_world_pos);
	float slope = 1.0 - clamp(dot(wn, sphere_up), 0.0, 1.0);
	float rock_mask = smoothstep(0.16, 0.34, slope + (detail - 0.5) * 0.04);

	// 3. Unified arid cracked earth & dry winding trails (skip 3-tap triplanar on lush meadow pixels!).
	float arid_raw = clamp(v_terrain_data.r, 0.0, 1.0);
	float arid_core = 0.0;
	if (arid_raw > 0.16) {
		float arid_edge = smoothstep(0.18, 0.42, arid_raw) * (1.0 - rock_mask * 0.85);
		arid_core = smoothstep(0.34, 0.68, arid_raw) * (1.0 - rock_mask * 0.85);
		float arid_grain = sample_arid_triplanar(v_world_pos * 0.24, wn);
		vec3 dry_soil = mix(arid_crack_color, arid_soil_color, smoothstep(0.70, 0.98, arid_grain));
		dry_soil *= (0.94 + detail * 0.12);
		col = mix(col, arid_edge_color, arid_edge * 0.78);
		col = mix(col, dry_soil, arid_core * 0.96);
	}

	col = mix(col, rock_color * (0.93 + detail * 0.14), rock_mask);

	// 4. Damp golden shoreline sand and smooth mossy pebble lakebed.
	float wet_mask = clamp(v_terrain_data.b, 0.0, 1.0);
	vec3 shore_sand = vec3(0.68, 0.57, 0.37) * (0.94 + detail * 0.12);
	vec3 lakebed_col = vec3(0.32, 0.44, 0.38) * (0.90 + detail * 0.18);
	float deep_bed_mask = smoothstep(0.48, 0.92, wet_mask);
	float shore_rim_mask = wet_mask * (1.0 - smoothstep(0.55, 0.95, wet_mask)) * 2.0;
	col = mix(col, shore_sand, smoothstep(0.10, 0.58, wet_mask) * 0.88);
	col = mix(col, lakebed_col, deep_bed_mask * 0.85);

	// Apply cavity shading ONLY on arid soil & cliff rocks so fertile meadow matches grass roots identically.
	float height_norm = v_terrain_data.g;
	float cavity = mix(0.90, 1.06, smoothstep(0.18, 0.78, height_norm) * (1.0 - slope * 0.42));
	col *= mix(1.0, cavity, clamp(max(arid_core, rock_mask), 0.0, 1.0));

	ALBEDO = col;
	// Keep meadow roughness (0.93) and arid (0.89) cleanly separated from grass blade marker (0.845).
	float base_rough = mix(0.93, 0.89, arid_core);
	base_rough = mix(base_rough, 0.80, rock_mask);
	ROUGHNESS = mix(base_rough, 0.38, clamp(shore_rim_mask, 0.0, 1.0));
	SPECULAR = mix(0.04, 0.24, clamp(shore_rim_mask, 0.0, 1.0));
}

void light() {
	// Stylized Cel-Banded lighting synced identically with grass_wind.gdshader.
	float eff_atten = apply_world_sun_shadows(ATTENUATION, LIGHT, VIEW_MATRIX, v_world_pos, normalize(v_world_normal), 0.0);
	float wrap_ndotl = clamp(dot(NORMAL, LIGHT) * 0.65 + 0.35, 0.0, 1.0);
	float lit = wrap_ndotl * eff_atten;
	float light_lum = clamp(max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)) * eff_atten, 0.0, 2.0);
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
