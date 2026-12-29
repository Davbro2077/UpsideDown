shader_type spatial;
// Adapted from Godot Shaders: Depth + Normal Edge Detection Outline (Forward+ Reverse-Z).
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, skip_vertex_transform, blend_mix;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_rough_tex : hint_normal_roughness_texture, filter_nearest;

uniform vec3 outline_color : source_color = vec3(0.09, 0.14, 0.18);
uniform float outline_opacity : hint_range(0.0, 1.0) = 0.38;
uniform float outline_thickness : hint_range(0.5, 2.5) = 1.05;
uniform float depth_threshold : hint_range(0.02, 0.5) = 0.13;
uniform float normal_threshold : hint_range(0.15, 2.0) = 0.74;
uniform float viewmodel_cutoff : hint_range(0.2, 3.0) = 0.85;
uniform float fade_start : hint_range(15.0, 100.0) = 42.0;
uniform float fade_end : hint_range(40.0, 180.0) = 88.0;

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
		ALBEDO = outline_color;
		ALPHA = 0.0;
	} else {
		vec2 texel = (1.0 / VIEWPORT_SIZE) * outline_thickness;
		float vz = INV_PROJECTION_MATRIX[2][2] * raw_depth + INV_PROJECTION_MATRIX[3][2];
		float vw = INV_PROJECTION_MATRIX[2][3] * raw_depth + INV_PROJECTION_MATRIX[3][3];
		float center_depth = max(-vz / max(abs(vw), 0.00001), 0.0);

		// Skip FPS arms/weapon up close and fade cleanly into atmospheric fog in the distance.
		float near_mask = smoothstep(viewmodel_cutoff, viewmodel_cutoff + 0.60, center_depth);
		float far_mask = 1.0 - smoothstep(fade_start, fade_end, center_depth);
		float dist_mask = near_mask * far_mask;

		if (dist_mask < 0.005) {
			ALBEDO = outline_color;
			ALPHA = 0.0;
		} else {
			vec4 nr_center = texture(normal_rough_tex, SCREEN_UV);
			vec3 center_normal = normalize(nr_center.xyz * 2.0 - 1.0);
			float roughness = nr_center.w;

			// Softly reduce noisy normal-edges on the matte grass carpet.
			float grass_damp = 1.0 - (1.0 - smoothstep(0.015, 0.045, abs(roughness - 0.845))) * 0.72;
			float grazing = 1.0 - clamp(abs(center_normal.z), 0.0, 1.0);
			float adaptive_depth_thresh = depth_threshold * (1.0 + grazing * 1.45);

			vec2 offsets[4] = vec2[](
				vec2(texel.x, 0.0),
				vec2(-texel.x, 0.0),
				vec2(0.0, texel.y),
				vec2(0.0, -texel.y)
			);

			float depth_edge = 0.0;
			float normal_edge = 0.0;
			float near_rough = roughness;
			float near_depth = center_depth;

			for (int i = 0; i < 4; i++) {
				vec2 uv = clamp(SCREEN_UV + offsets[i], vec2(0.001), vec2(0.999));
				float n_depth = get_linear_depth(uv, INV_PROJECTION_MATRIX);
				float rel_diff = abs(n_depth - center_depth) / max(min(center_depth, n_depth), 1.0);
				depth_edge = max(depth_edge, rel_diff);

				vec4 nr_n = texture(normal_rough_tex, uv);
				if (n_depth < near_depth) {
					near_depth = n_depth;
					near_rough = nr_n.w;
				}
				vec3 n_normal = normalize(nr_n.xyz * 2.0 - 1.0);
				float n_diff = 1.0 - clamp(dot(center_normal, n_normal), 0.0, 1.0);
				normal_edge = max(normal_edge, n_diff);
			}

			// Suppress BOTH depth & normal outlines around Binbun grass blades (roughness marker ~0.845).
			float grass_self = smoothstep(0.008, 0.022, abs(roughness - 0.845));
			float grass_near = smoothstep(0.008, 0.022, abs(near_rough - 0.845));
			float grass_suppress = min(grass_self, grass_near);

			float d_mask = smoothstep(adaptive_depth_thresh, adaptive_depth_thresh * 1.65, depth_edge) * grass_suppress;
			float n_mask = smoothstep(normal_threshold, normal_threshold * 1.55, normal_edge) * grass_damp * grass_suppress;
			float edge = clamp(max(d_mask, n_mask * 0.78), 0.0, 1.0);

			ALBEDO = outline_color;
			ALPHA = edge * outline_opacity * dist_mask;
		}
	}
}
