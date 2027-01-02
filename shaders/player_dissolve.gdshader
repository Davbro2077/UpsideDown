shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform vec4 base_color : source_color = vec4(0.14, 0.20, 0.28, 1.0);
uniform vec4 edge_color : source_color = vec4(0.18, 0.90, 1.0, 1.0);
uniform float dissolve_amount : hint_range(0.0, 1.0) = 0.0;
uniform float voxel_density : hint_range(4.0, 48.0) = 16.0;
uniform float edge_width : hint_range(0.02, 0.30) = 0.13;
uniform float vertical_span : hint_range(0.2, 3.0) = 2.0;
uniform float float_drift : hint_range(0.0, 0.6) = 0.22;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
	float h01 = clamp((VERTEX.y + 0.25) / max(vertical_span, 0.2), 0.0, 1.0);
	float lift = smoothstep(0.0, 1.0, dissolve_amount);
	VERTEX += NORMAL * (0.045 * lift) + vec3(0.0, float_drift * lift * (0.35 + 0.65 * h01), 0.0);
}

void fragment() {
	vec3 cell = floor(v_local_pos * voxel_density);
	float n = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float h01 = clamp((v_local_pos.y + 0.25) / max(vertical_span, 0.2), 0.0, 1.0);
	float threshold = clamp(n * 0.68 + h01 * 0.32, 0.0, 0.999);
	float cutoff = dissolve_amount * 1.14;
	if (cutoff >= 1.12 || threshold < cutoff - edge_width) {
		discard;
	}
	float edge_t = 1.0 - clamp((cutoff - threshold) / max(edge_width, 0.001), 0.0, 1.0);
	float is_edge = step(threshold, cutoff);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = mix(base_color.rgb, edge_color.rgb, is_edge * 0.85);
	ROUGHNESS = 0.35;
	EMISSION = edge_color.rgb * (is_edge * (2.2 + 1.6 * edge_t) + rim * 0.55);
}
