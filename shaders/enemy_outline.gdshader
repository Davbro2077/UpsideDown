shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque, shadows_disabled, fog_disabled;

// Inverted-hull silhouette for remote players (used via Material.next_pass).
// Thickness grows with camera distance so the contour stays readable at 100 m
// and does not bloat the model at point-blank range.

uniform vec4 outline_color : source_color = vec4(1.0, 0.16, 0.16, 1.0);
uniform float width_min = 0.022;
uniform float width_max = 0.50;
uniform float distance_k = 0.0058;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	float width_world = clamp(dist * distance_k, width_min, width_max);
	float model_scale = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	VERTEX += normalize(NORMAL) * (width_world / model_scale);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
