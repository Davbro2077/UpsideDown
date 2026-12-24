shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform vec3 sun_world_pos = vec3(0.0, 0.0, 0.0);
uniform vec3 lit_color : source_color = vec3(0.99, 0.97, 0.92);
uniform vec3 mid_color : source_color = vec3(0.89, 0.93, 0.98);
uniform vec3 shadow_color : source_color = vec3(0.74, 0.84, 0.95);
uniform vec3 rim_color : source_color = vec3(1.04, 0.95, 0.78);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_local_y;

void vertex() {
	float breathe = 1.0 + sin(TIME * 0.45 + VERTEX.x * 0.35 + VERTEX.z * 0.29) * 0.03;
	VERTEX *= breathe;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 dome_n = normalize(VERTEX - vec3(0.0, -1.5, 0.0));
	vec3 smooth_n = normalize(mix(NORMAL, dome_n, 0.52));
	v_world_normal = normalize((MODEL_MATRIX * vec4(smooth_n, 0.0)).xyz);
	v_local_y = clamp((VERTEX.y + 0.6) / 3.4, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 sun_dir = normalize(sun_world_pos - v_world_pos);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);

	// Soft two-step Ghibli cloud shading without HDR blowout or harsh sphere seams.
	float ndl = dot(n, sun_dir);
	float light_val = ndl * 0.60 + (v_local_y - 0.35) * 0.55;
	float t_mid = smoothstep(-0.32, 0.14, light_val);
	float t_lit = smoothstep(0.10, 0.55, light_val);
	vec3 col = mix(shadow_color, mid_color, t_mid);
	col = mix(col, lit_color, t_lit);

	// Gentle warm rim glow toward the central sun.
	float fresnel = pow(1.0 - max(dot(n, view_dir), 0.0), 2.6);
	float forward_scatter = smoothstep(0.20, 0.96, dot(-view_dir, sun_dir));
	float rim = fresnel * (0.28 + forward_scatter * 0.65);
	col = mix(col, rim_color, clamp(rim * 0.52, 0.0, 0.62));

	ALBEDO = col;
}
