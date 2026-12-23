shader_type spatial;
render_mode cull_disabled;

uniform vec4 root_color : source_color = vec4(0.14, 0.34, 0.11, 1.0);
uniform vec4 tip_color : source_color = vec4(0.42, 0.72, 0.22, 1.0);
uniform float wind_strength : float = 0.14;
uniform float wind_speed : float = 1.65;
uniform float wind_scale : float = 0.18;

void vertex() {
	float tip_mask = clamp(COLOR.r, 0.0, 1.0);
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = dot(world_origin, vec3(wind_scale, wind_scale * 0.73, wind_scale * 1.19));
	float gust = sin(TIME * wind_speed + phase);
	float flutter = cos(TIME * (wind_speed * 1.7) + phase * 1.43) * 0.45;
	float sway = (gust + flutter) * wind_strength * tip_mask * tip_mask;

	VERTEX.x += sway;
	VERTEX.z += sway * 0.65;
}

void fragment() {
	float h = clamp(COLOR.r, 0.0, 1.0);
	ALBEDO = mix(root_color.rgb, tip_color.rgb, h);
	ROUGHNESS = 0.85;
	SPECULAR = 0.18;
}
