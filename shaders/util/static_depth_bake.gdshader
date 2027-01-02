shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform vec3 light_world_pos = vec3(0.0);
uniform float max_bake_dist = 135.0;
uniform float use_alpha_scissor = 0.0;
uniform float alpha_cutoff = 0.22;
uniform sampler2D alpha_tex : source_color, hint_default_white;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (use_alpha_scissor > 0.5) {
		if (texture(alpha_tex, UV).a < alpha_cutoff) {
			discard;
		}
	}
	float d = clamp(length(v_world_pos - light_world_pos) / max_bake_dist, 0.0, 1.0);
	float hi = floor(d * 255.0) / 255.0;
	float lo = fract(d * 255.0);
	ALBEDO = vec3(hi, lo, 0.0);
}
