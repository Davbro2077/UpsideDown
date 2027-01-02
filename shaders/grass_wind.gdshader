shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/util/world_shadows.gdshaderinc"

// Exact 3-stop palette synced 1:1 with sphere_ground.gdshader (Binbun palette_01.tres).
uniform vec3 binbun_light_color : source_color = vec3(0.40, 0.57, 0.21);
uniform vec3 binbun_mid_color : source_color = vec3(0.25, 0.45, 0.17);
uniform vec3 binbun_dark_color : source_color = vec3(0.14, 0.32, 0.12);

uniform sampler2D shape_atlas : hint_default_white;
uniform bool use_atlas = true;
uniform float alpha_cut_start : hint_range(0.0, 1.0, 0.02) = 0.28;
uniform float alpha_cut_end : hint_range(0.0, 1.0, 0.02) = 0.62;
uniform float random_variation : hint_range(0.0, 0.2) = 0.035;

uniform float wind_strength = 0.20;
uniform float wind_speed = 1.65;
uniform float fade_dist_scale = 1.0;

uniform vec3 cel_shadow_tint : source_color = vec3(0.18, 0.38, 0.42);
uniform float cel_steps = 3.0;
uniform float cel_smoothness : hint_range(0.05, 0.48) = 0.30;
uniform float cel_shadow_amount : hint_range(0.0, 0.6) = 0.20;

varying vec3 v_sphere_up;
varying vec3 v_sample_world_pos;
varying float v_noise;
varying float v_rand;
varying float v_wave;
varying flat int v_tile_idx;

vec3 sample_binbun_palette(float t) {
	float ct = clamp(t, 0.0, 1.0);
	if (ct < 0.5) {
		float f = smoothstep(0.1667, 0.5, ct);
		return mix(binbun_light_color, binbun_mid_color, f);
	}
	float f = smoothstep(0.5, 0.8333, ct);
	return mix(binbun_mid_color, binbun_dark_color, f);
}

vec2 atlas_uv(vec2 uv, int index) {
	int i = index & 3;
	float x = float(i & 1);
	float y = float(i >> 1);
	return uv * 0.5 + vec2(x, y) * 0.5;
}

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float cam_dist = distance(world_origin, CAMERA_POSITION_WORLD);
	float dist_scale = 1.0 - smoothstep(46.0 * fade_dist_scale, 74.0 * fade_dist_scale, cam_dist);

	// Fast hardware clip discard beyond draw distance before billboard & wind math.
	if (dist_scale <= 0.002) {
		VERTEX = vec3(0.0);
		MODELVIEW_MATRIX = mat4(0.0);
		v_sphere_up = vec3(0.0, 1.0, 0.0);
		v_sample_world_pos = vec3(0.0);
		v_noise = 0.5;
		v_rand = 0.5;
		v_wave = 0.0;
		v_tile_idx = 0;
	} else {
		float inst_scale = length(MODEL_MATRIX[0].xyz);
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

		// Precomputed wind phase (INSTANCE_CUSTOM.b) avoids dot/noise work per vertex.
		float wind_affect = clamp(1.0 - UV.y, 0.0, 1.0);
		wind_affect *= wind_affect;
		float phase = INSTANCE_CUSTOM.b;
		float macro_wave = sin(TIME * wind_speed + phase);
		float gust = sin(TIME * (wind_speed * 0.45) + phase * 0.36) * 0.65;
		float sway = (macro_wave + gust) * wind_strength * wind_affect;
		VERTEX.x += sway;
		VERTEX.z += sway * 0.35;

		v_sphere_up = sphere_up;
		v_sample_world_pos = world_origin + sphere_up * 0.34;
		// Prebaked CPU meadow noise & random highlight (eliminates 13.4M hashes/frame!).
		v_noise = INSTANCE_CUSTOM.r;
		v_rand = INSTANCE_CUSTOM.g;
		v_wave = clamp(macro_wave * 0.5 + 0.5, 0.0, 1.0);
		v_tile_idx = INSTANCE_ID & 3;
	}
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(v_sphere_up, 0.0)).xyz);
	float h = clamp(1.0 - UV.y, 0.0, 1.0);

	if (use_atlas) {
		vec2 tuv = atlas_uv(clamp(UV, vec2(0.01), vec2(0.99)), v_tile_idx);
		float shape_val = texture(shape_atlas, tuv).r;
		ALPHA = clamp((shape_val - alpha_cut_start) / max(alpha_cut_end - alpha_cut_start, 0.01), 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = 0.30;
	}

	vec3 base_col = sample_binbun_palette(v_noise);
	float tip_shift = (v_rand < random_variation) ? 0.04 : (v_noise - 0.18);
	vec3 tip_col = sample_binbun_palette(tip_shift);
	vec3 col = mix(base_col, tip_col, smoothstep(0.20, 0.92, h));
	col += vec3(0.03, 0.05, 0.01) * v_wave * h * h;

	ALBEDO = col;
	ROUGHNESS = 0.845;
	SPECULAR = 0.0;
}

void light() {
	float eff_atten = apply_world_sun_shadows(ATTENUATION, LIGHT, VIEW_MATRIX, v_sample_world_pos, normalize(v_sphere_up), 0.06);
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
