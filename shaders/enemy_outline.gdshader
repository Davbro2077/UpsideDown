shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_front, unshaded, shadows_disabled, fog_disabled;

// Soft distance-adaptive inverted-hull silhouette for enemies (occluded normally by walls).
uniform vec4 outline_color : source_color = vec4(0.80, 0.22, 0.22, 0.62);
uniform float width_min = 0.016;
uniform float width_max = 0.19;
uniform float distance_k = 0.0029;

varying float v_dist;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_dist = length(world_pos - CAMERA_POSITION_WORLD);
	float width_world = clamp(v_dist * distance_k, width_min, width_max);
	float model_scale = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	VERTEX += normalize(NORMAL) * (width_world / model_scale);
}

void fragment() {
	float far_fade = mix(1.0, 0.74, smoothstep(42.0, 115.0, v_dist));
	ALBEDO = outline_color.rgb;
	ALPHA = outline_color.a * far_fade;
}
