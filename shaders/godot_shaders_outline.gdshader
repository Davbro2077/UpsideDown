shader_type spatial;
// Adapted from Godot Shaders: Symmetric 4-tap Depth + Normal Edge Outline (Forward+ Reverse-Z).
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, skip_vertex_transform, blend_mix;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_rough_tex : hint_normal_roughness_texture, filter_nearest;

uniform vec3 outline_color : source_color = vec3(0.09, 0.14, 0.18);
uniform float outline_opacity : hint_range(0.0, 1.0) = 0.38;
uniform float outline_thickness : hint_range(0.5, 2.5) = 1.05;
uniform float depth_threshold : hint_range(0.02, 0.5) = 0.13;
uniform float normal_threshold : hint_range(0.15, 2.0) = 0.74;
uniform float viewmodel_cutoff : hint_range(0.2, 3.0) = 0.85;
uniform float fade_start : hint_range(15.0, 100.0) = 48.0;
uniform float fade_end : hint_range(40.0, 180.0) = 92.0;

float get_linear_depth(vec2 uv, mat4 inv_proj) {
	float raw_depth = texture(depth_tex, uv).r;
	float vz = inv_proj[2][2] * raw_depth + inv_proj[3][2];
	float vw = inv_proj[2][3] * raw_depth + inv_proj[3][3];
	return max(-vz / max(abs(vw), 0.00001), 0.0);
}

void vertex() {
	// Reverse-Z safe fullscreen clip quad (z = 0.5 stays strictly inside [0, 1]).
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	if (raw_depth <= 0.0001) {
		discard;
	}
	vec2 texel = (1.0 / VIEWPORT_SIZE) * outline_thickness;
	float vz = INV_PROJECTION_MATRIX[2][2] * raw_depth + INV_PROJECTION_MATRIX[3][2];
	float vw = INV_PROJECTION_MATRIX[2][3] * raw_depth + INV_PROJECTION_MATRIX[3][3];
	float center_depth = max(-vz / max(abs(vw), 0.00001), 0.0);

	// Skip FPS arms/weapon up close and fade cleanly into atmospheric fog in the distance.
	float near_mask = smoothstep(viewmodel_cutoff, viewmodel_cutoff + 0.60, center_depth);
	float far_mask = 1.0 - smoothstep(fade_start, fade_end, center_depth);
	float dist_mask = near_mask * far_mask;
	if (dist_mask < 0.01) {
		discard;
	}

	vec4 nr_center = texture(normal_rough_tex, SCREEN_UV);
	vec3 center_normal = normalize(nr_center.xyz * 2.0 - 1.0);
	float roughness = nr_center.w;

	float grass_damp = 1.0 - (1.0 - smoothstep(0.015, 0.045, abs(roughness - 0.845))) * 0.72;
	float grazing = 1.0 - clamp(abs(center_normal.z), 0.0, 1.0);
	float adaptive_depth_thresh = depth_threshold * (1.0 + grazing * 1.45);

	// Symmetric 4-neighbor cross sampling avoids left/bottom bias and staircase aliasing.
	vec2 uv_r = clamp(SCREEN_UV + vec2(texel.x, 0.0), vec2(0.001), vec2(0.999));
	vec2 uv_l = clamp(SCREEN_UV - vec2(texel.x, 0.0), vec2(0.001), vec2(0.999));
	vec2 uv_u = clamp(SCREEN_UV + vec2(0.0, texel.y), vec2(0.001), vec2(0.999));
	vec2 uv_d = clamp(SCREEN_UV - vec2(0.0, texel.y), vec2(0.001), vec2(0.999));

	float d_r = get_linear_depth(uv_r, INV_PROJECTION_MATRIX);
	float d_l = get_linear_depth(uv_l, INV_PROJECTION_MATRIX);
	float d_u = get_linear_depth(uv_u, INV_PROJECTION_MATRIX);
	float d_d = get_linear_depth(uv_d, INV_PROJECTION_MATRIX);
	float depth_edge = max(
		max(
			abs(d_r - center_depth) / max(min(center_depth, d_r), 1.0),
			abs(d_l - center_depth) / max(min(center_depth, d_l), 1.0)
		),
		max(
			abs(d_u - center_depth) / max(min(center_depth, d_u), 1.0),
			abs(d_d - center_depth) / max(min(center_depth, d_d), 1.0)
		)
	);

	vec4 nr_r = texture(normal_rough_tex, uv_r);
	vec4 nr_l = texture(normal_rough_tex, uv_l);
	vec4 nr_u = texture(normal_rough_tex, uv_u);
	vec4 nr_d = texture(normal_rough_tex, uv_d);
	float near_rough = roughness;
	float near_depth = center_depth;
	if (d_r < near_depth) {
		near_depth = d_r;
		near_rough = nr_r.w;
	}
	if (d_l < near_depth) {
		near_depth = d_l;
		near_rough = nr_l.w;
	}
	if (d_u < near_depth) {
		near_depth = d_u;
		near_rough = nr_u.w;
	}
	if (d_d < near_depth) {
		near_rough = nr_d.w;
	}

	float n_diff_r = 1.0 - clamp(dot(center_normal, normalize(nr_r.xyz * 2.0 - 1.0)), 0.0, 1.0);
	float n_diff_l = 1.0 - clamp(dot(center_normal, normalize(nr_l.xyz * 2.0 - 1.0)), 0.0, 1.0);
	float n_diff_u = 1.0 - clamp(dot(center_normal, normalize(nr_u.xyz * 2.0 - 1.0)), 0.0, 1.0);
	float n_diff_d = 1.0 - clamp(dot(center_normal, normalize(nr_d.xyz * 2.0 - 1.0)), 0.0, 1.0);
	float normal_edge = max(max(n_diff_r, n_diff_l), max(n_diff_u, n_diff_d));

	float grass_self = smoothstep(0.008, 0.022, abs(roughness - 0.845));
	float grass_near = smoothstep(0.008, 0.022, abs(near_rough - 0.845));
	float grass_suppress = min(grass_self, grass_near);

	float d_mask = smoothstep(adaptive_depth_thresh, adaptive_depth_thresh * 1.65, depth_edge) * grass_suppress;
	float n_mask = smoothstep(normal_threshold, normal_threshold * 1.55, normal_edge) * grass_damp * grass_suppress;
	float edge = clamp(max(d_mask, n_mask * 0.78), 0.0, 1.0);
	float final_alpha = edge * outline_opacity * dist_mask;
	if (final_alpha < 0.012) {
		discard;
	}

	ALBEDO = outline_color;
	ALPHA = final_alpha;
}
