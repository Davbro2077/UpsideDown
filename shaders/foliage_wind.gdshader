shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert_wrap;

#include "res://shaders/util/world_shadows.gdshaderinc"

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_scissor = 0.20;
uniform float use_alpha_scissor = 1.0;
uniform float autumn_mix = 0.0;
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.75;
uniform float wind_height_factor = 0.24;
uniform float use_distance_fade = 0.0;
uniform float fade_dist_scale = 1.0;
uniform float fade_start = 66.0;
uniform float fade_end = 102.0;
uniform vec3 backlight_color : source_color = vec3(0.28, 0.40, 0.10);

varying vec3 v_dome_normal;
varying vec3 v_world_pos;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float df = 1.0;
	if (use_distance_fade > 0.5) {
		float cam_dist = distance(world_origin, CAMERA_POSITION_WORLD);
		df = 1.0 - smoothstep(fade_start * fade_dist_scale, fade_end * fade_dist_scale, cam_dist);
	}

	if (df <= 0.002) {
		VERTEX = vec3(0.0);
		MODELVIEW_MATRIX = mat4(0.0);
		v_dome_normal = vec3(0.0, 1.0, 0.0);
		v_world_pos = vec3(0.0);
	} else {
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_world_pos = world_pos;
		// Soft dome normal pointing radially up toward the central sun to eliminate harsh dark canopy interiors.
		v_dome_normal = normalize(-world_origin);

		float height_mask = clamp(max(VERTEX.y, 0.0) * wind_height_factor, 0.05, 1.0);
		float macro = sin(TIME * wind_speed + dot(world_pos, vec3(0.14, 0.11, 0.16)));
		float flutter = cos(TIME * (wind_speed * 2.3) + dot(world_pos, vec3(0.85, 0.65, 0.75))) * 0.35;
		float sway = (macro + flutter) * wind_strength * height_mask;

		VERTEX *= df;
		VERTEX.x += sway * df;
		VERTEX.z += sway * 0.7 * df;
		VERTEX.y += sin(TIME * wind_speed * 1.4 + world_pos.x) * wind_strength * 0.16 * height_mask * df;
	}
}

void fragment() {
	vec3 dome_view_n = normalize((VIEW_MATRIX * vec4(v_dome_normal, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, dome_view_n, 0.62));

	vec4 tex = texture(albedo_texture, UV);
	vec3 base_col = tex.rgb * tint_color.rgb;

	if (autumn_mix > 0.001) {
		float lum = dot(base_col, vec3(0.299, 0.587, 0.114));
		vec3 autumn_col = mix(vec3(0.86, 0.22, 0.04), vec3(1.0, 0.70, 0.14), clamp(lum * 1.45, 0.0, 1.0));
		base_col = mix(base_col, autumn_col, clamp(autumn_mix, 0.0, 1.0));
	}

	ALBEDO = base_col;
	if (use_alpha_scissor > 0.5) {
		ALPHA = tex.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	}
	ROUGHNESS = 0.84;
	SPECULAR = 0.12;
	BACKLIGHT = mix(backlight_color, vec3(0.52, 0.26, 0.06), clamp(autumn_mix, 0.0, 1.0));
}

void light() {
	float eff_atten = apply_world_sun_shadows(ATTENUATION, LIGHT, VIEW_MATRIX, v_world_pos, normalize(v_dome_normal), 1.25);
	float denom = (1.0 + ROUGHNESS) * (1.0 + ROUGHNESS);
	float wrap_ndotl = max(0.0, (dot(NORMAL, LIGHT) + ROUGHNESS) / denom);
	vec3 light_norm = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += light_norm * wrap_ndotl * eff_atten;
	DIFFUSE_LIGHT += light_norm * BACKLIGHT * max(0.0, dot(-NORMAL, LIGHT)) * eff_atten;
}
