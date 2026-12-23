shader_type spatial;
render_mode cull_disabled;

uniform vec4 root_color : source_color = vec4(0.06, 0.22, 0.05, 1.0);
uniform vec4 tip_color : source_color = vec4(0.32, 0.72, 0.14, 1.0);
uniform vec4 warm_tip_color : source_color = vec4(0.48, 0.76, 0.18, 1.0);
uniform float wind_strength = 0.20;
uniform float wind_speed = 1.75;
uniform float wind_scale = 0.16;

varying float v_color_var;

void vertex() {
	float tip_mask = clamp(COLOR.r, 0.0, 1.0);
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(world_origin, vec3(wind_scale, wind_scale * 0.73, wind_scale * 1.19));
	float macro_wave = sin(TIME * wind_speed + phase);
	float gust = sin(TIME * (wind_speed * 0.45) + dot(world_origin, vec3(0.05, 0.04, 0.06))) * 0.65;
	float flutter = cos(TIME * (wind_speed * 2.1) + phase * 1.43) * 0.42;
	float sway = (macro_wave + gust + flutter) * wind_strength * tip_mask * tip_mask;

	VERTEX.x += sway;
	VERTEX.z += sway * 0.65;
	v_color_var = 0.5 + 0.5 * sin(dot(world_origin, vec3(0.09, 0.07, 0.11)));
}

void fragment() {
	float h = clamp(COLOR.r, 0.0, 1.0);
	vec3 varied_tip = mix(tip_color.rgb, warm_tip_color.rgb, v_color_var);
	ALBEDO = mix(root_color.rgb, varied_tip, h);
	ROUGHNESS = 0.88;
	SPECULAR = 0.08;
	BACKLIGHT = vec3(0.22, 0.32, 0.08);
}
