shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 ray_color : source_color = vec3(1.0, 0.89, 0.56);
uniform float intensity = 0.085;
uniform float shimmer_speed = 0.55;

varying float v_ray_t;
varying float v_seed;

void vertex() {
	v_ray_t = clamp(UV.y, 0.0, 1.0);
	v_seed = UV.x * 6.2831;
}

void fragment() {
	float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	vec3 scene_view_pos = upos.xyz / upos.w;
	float scene_dist = -scene_view_pos.z;
	float ray_dist = -VERTEX.z;
	float depth_fade = smoothstep(0.0, 4.5, scene_dist - ray_dist);

	// Soft silhouette fade so beam edges look volumetric instead of hard cones.
	float fresnel = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.85);
	float length_fade = smoothstep(0.0, 0.14, v_ray_t) * pow(1.0 - v_ray_t, 1.65);
	float shimmer = 0.78 + 0.22 * sin(TIME * shimmer_speed + v_seed + v_ray_t * 3.8);

	float alpha = fresnel * length_fade * depth_fade * shimmer * intensity;
	ALBEDO = ray_color * alpha;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
