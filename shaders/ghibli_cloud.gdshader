shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec3 sun_world_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 lit_color : source_color = vec3(1.03, 0.98, 0.90);
uniform vec3 shadow_color : source_color = vec3(0.60, 0.76, 0.93);
uniform vec3 rim_color : source_color = vec3(1.08, 0.96, 0.78);
uniform float emission_scale = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	float breathe = 1.0 + sin(TIME * 0.45 + VERTEX.x * 0.35 + VERTEX.z * 0.29) * 0.035;
	VERTEX *= breathe;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 sun_dir = normalize(sun_world_pos - v_world_pos);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);

	// Two-tone Ghibli stylized cloud shading with soft cel boundary.
	float ndl = dot(n, sun_dir);
	float cel_lit = smoothstep(-0.22, 0.38, ndl);
	vec3 col = mix(shadow_color, lit_color, cel_lit);

	// Warm golden forward-scatter rim glow toward the central sun.
	float fresnel = pow(1.0 - max(dot(n, view_dir), 0.0), 2.4);
	float forward_scatter = smoothstep(0.15, 0.95, dot(-view_dir, sun_dir));
	float rim = fresnel * (0.45 + forward_scatter * 0.85);
	col = mix(col, rim_color, clamp(rim * 0.65, 0.0, 0.8));

	ALBEDO = col;
	EMISSION = col * (0.28 + cel_lit * 0.14) * emission_scale;
	ROUGHNESS = 0.98;
	SPECULAR = 0.0;
}
