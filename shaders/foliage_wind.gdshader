shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_scissor = 0.45;
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.7;
uniform float wind_height_factor = 0.22;
uniform vec3 backlight_color : source_color = vec3(0.26, 0.36, 0.10);

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float height_mask = clamp(max(VERTEX.y, 0.0) * wind_height_factor, 0.05, 1.0);
	float macro = sin(TIME * wind_speed + dot(world_pos, vec3(0.14, 0.11, 0.16)));
	float flutter = cos(TIME * (wind_speed * 2.3) + dot(world_pos, vec3(0.85, 0.65, 0.75))) * 0.35;
	float sway = (macro + flutter) * wind_strength * height_mask;

	VERTEX.x += sway;
	VERTEX.z += sway * 0.7;
	VERTEX.y += sin(TIME * wind_speed * 1.4 + world_pos.x) * wind_strength * 0.18 * height_mask;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * tint_color.rgb;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	BACKLIGHT = backlight_color;
}
