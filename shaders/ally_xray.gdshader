shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, depth_test_disabled, shadows_disabled, fog_disabled;

// Renders calm, non-glaring teammate blue Fresnel silhouette even behind opaque buildings, hills, and props.
uniform vec4 xray_color : source_color = vec4(0.18, 0.48, 0.80, 1.0);
uniform float fill_alpha = 0.10;
uniform float rim_alpha = 0.38;

void fragment() {
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 1.5);
	ALBEDO = mix(xray_color.rgb, vec3(0.40, 0.66, 0.86), fresnel * 0.28);
	ALPHA = mix(fill_alpha, rim_alpha, fresnel);
}
