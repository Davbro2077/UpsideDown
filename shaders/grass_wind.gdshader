shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, alpha_to_coverage;

#include "res://shaders/util/dither.gdshaderinc"

// Exact 3-stop palette synced 1:1 with sphere_ground.gdshader (Binbun palette_01.tres).
uniform vec3 binbun_light_color : source_color = vec3(0.46, 0.64, 0.21);
uniform vec3 binbun_mid_color : source_color = vec3(0.27, 0.49, 0.16);
uniform vec3 binbun_dark_color : source_color = vec3(0.14, 0.34, 0.11);

uniform sampler2D shape_atlas : hint_default_white;
uniform bool use_atlas = true;
uniform float alpha_cut_start : hint_range(0.0, 1.0, 0.02) = 0.28;
uniform float alpha_cut_end : hint_range(0.0, 1.0, 0.02) = 0.62;
uniform float random_variation : hint_range(0.0, 0.2) = 0.035;

uniform float noise_scale = 0.048;
uniform float detail_scale = 0.13;
uniform float wind_strength = 0.20;
uniform float wind_speed = 1.65;
uniform float wind_scale = 0.14;

uniform vec3 cel_shadow_tint : source_color = vec3(0.18, 0.38, 0.42);
uniform float cel_steps = 3.0;
uniform float cel_smoothness : hint_range(0.05, 0.48) = 0.30;
uniform float cel_shadow_amount : hint_range(0.0, 0.6) = 0.20;

varying vec3 v_sphere_up;
varying float v_noise;
varying float v_wave;
varying flat int v_inst_id;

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

vec2 atlas_uv(vec2 uv, int index, int size) {
	int tile_count = size * size;
	int i = index % tile_count;
	float x = float(i % size);
	float y = float(i / size);
	vec2 tile_size = 1.0 / vec2(float(size));
	return uv * tile_size + vec2(x, y) * tile_size;
}

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float inst_scale = length(MODEL_MATRIX[0].xyz);
	float cam_dist = distance(world_origin, CAMERA_POSITION_WORLD);
	float dist_scale = 1.0 - smoothstep(68.0, 108.0, cam_dist);

	vec3 sphere_up = normalize(-world_origin);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - world_origin);
	vec3 cam_up = normalize(MAIN_CAM_INV_VIEW_MATRIX[1].xyz);
	float steep = smoothstep(0.45, 0.92, abs(dot(to_cam, sphere_up)));
	vec3 up_axis = normalize(mix(sphere_up, cam_up, steep));

	vec3 right_raw = cross(up_axis, to_cam);
	vec3 right_axis = length(right_raw) > 0.001 ? normalize(right_raw) : normalize(MAIN_CAM_INV_VIEW_MATRIX[0].xyz);
	vec3 front_axis = normalize(cross(right_axis, up_axis));

	float s = inst_scale * dist_scale;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(right_axis * s, 0.0),
		vec4(up_axis * s, 0.0),
		vec4(front_axis * s, 0.0),
		vec4(world_origin, 1.0)
	);

	// Binbun traveling wind sway strongest at blade tips (UV.y = 0.0 at tip, 1.0 at root).
	float wind_affect = pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.0);
	float phase = dot(world_origin, vec3(wind_scale, wind_scale * 0.73, wind_scale * 1.19));
	float macro_wave = sin(TIME * wind_speed + phase);
	float gust = sin(TIME * (wind_speed * 0.45) + dot(world_origin, vec3(0.05, 0.04, 0.06))) * 0.65;
	float sway = (macro_wave + gust) * wind_strength * wind_affect;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.35;

	v_sphere_up = sphere_up;
	v_noise = binbun_meadow_noise(world_origin);
	v_wave = clamp(macro_wave * 0.5 + 0.5, 0.0, 1.0);
	v_inst_id = INSTANCE_ID;
}

void fragment() {
	// Transfer normal strictly toward central sun to match ground lighting seamlessly.
	NORMAL = normalize((VIEW_MATRIX * vec4(v_sphere_up, 0.0)).xyz);

	float h = clamp(1.0 - UV.y, 0.0, 1.0);

	if (use_atlas) {
		vec2 tuv = atlas_uv(clamp(UV, vec2(0.01), vec2(0.99)), v_inst_id, 2);
		float shape_val = texture(shape_atlas, tuv).r;
		float a = clamp((shape_val - alpha_cut_start) / max(alpha_cut_end - alpha_cut_start, 0.01), 0.0, 1.0);
		ALPHA = a;
		ALPHA_SCISSOR_THRESHOLD = 0.28;
	}

	// Exact ground color match at roots so tufts dissolve invisibly into the meadow carpet.
	vec3 base_col = sample_binbun_palette(v_noise);
	float rand_pick = fract(sin(float(v_inst_id + 1) * 12.9898) * 43758.5453);
	float tip_shift = v_noise - 0.18;
	if (rand_pick < random_variation) {
		tip_shift = 0.04;
	}
	vec3 tip_col = sample_binbun_palette(tip_shift);
	vec3 col = mix(base_col, tip_col, smoothstep(0.20, 0.92, h));
	col += vec3(0.03, 0.05, 0.01) * v_wave * h * h;

	ALBEDO = col;
	// Roughness 0.845 acts as clean marker for godot_shaders_outline.gdshader to suppress grass outlines.
	ROUGHNESS = 0.845;
	SPECULAR = 0.0;
}

void light() {
	// Identical Cel-Banded lighting model as sphere_ground.gdshader for zero root/ground seam.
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
