shader_type spatial;
render_mode cull_disabled;

uniform vec4 root_color : source_color = vec4(0.20, 0.46, 0.07, 1.0);
uniform vec4 tip_color : source_color = vec4(0.64, 0.90, 0.11, 1.0);
uniform vec4 warm_tip_color : source_color = vec4(0.88, 0.60, 0.13, 1.0);
uniform float wind_strength = 0.22;
uniform float wind_speed = 1.8;
uniform float wind_scale = 0.15;

varying float v_color_var;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = distance(world_origin, CAMERA_POSITION_WORLD);
	float dist_scale = 1.0 - smoothstep(72.0, 118.0, cam_dist);

	float tip_mask = clamp(COLOR.r, 0.0, 1.0);
	float phase = dot(world_origin, vec3(wind_scale, wind_scale * 0.73, wind_scale * 1.19));
	float macro_wave = sin(TIME * wind_speed + phase);
	float gust = sin(TIME * (wind_speed * 0.45) + dot(world_origin, vec3(0.05, 0.04, 0.06))) * 0.68;
	float flutter = cos(TIME * (wind_speed * 2.1) + phase * 1.43) * 0.42;
	float sway = (macro_wave + gust + flutter) * wind_strength * tip_mask * tip_mask;

	VERTEX *= dist_scale;
	VERTEX.x += sway * dist_scale;
	VERTEX.z += sway * 0.65 * dist_scale;
	v_color_var = smoothstep(0.32, 0.88, 0.5 + 0.5 * sin(dot(world_origin, vec3(0.075, 0.06, 0.095))));
}

void fragment() {
	float h = clamp(COLOR.r, 0.0, 1.0);
	vec3 varied_tip = mix(tip_color.rgb, warm_tip_color.rgb, v_color_var * 0.78);
	ALBEDO = mix(root_color.rgb, varied_tip, h);
	ROUGHNESS = 0.86;
	SPECULAR = 0.08;
	BACKLIGHT = mix(vec3(0.26, 0.38, 0.08), vec3(0.45, 0.28, 0.07), v_color_var * 0.55);
}
