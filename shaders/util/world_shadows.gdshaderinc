// Shared baked static cubemap shadow + 1:1 synchronized spherical cloud shadow sampler.
global uniform sampler2D baked_shadow_atlas : filter_nearest, repeat_disable;
global uniform vec3 baked_sun_light_pos;
global uniform vec4 baked_shadow_params; // x=enabled, y=opacity, z=max_dist, w=half_tan
global uniform sampler2D cloud_shadow_tex : filter_linear, repeat_enable;
global uniform vec3 cloud_sun_center;
global uniform vec4 cloud_shadow_params; // x=enabled, y=opacity, z=0, w=0

float sample_baked_static_shadow(vec3 world_pos, vec3 world_normal, float extra_bias) {
	float max_dist = max(baked_shadow_params.z, 1.0);
	float half_tan = max(baked_shadow_params.w, 1.0);
	vec3 to_light = baked_sun_light_pos - world_pos;
	float l_len = length(to_light);
	if (l_len < 0.001) {
		return 1.0;
	}
	vec3 l_dir = to_light / l_len;

	vec3 q_pos = world_pos + world_normal * (0.12 + 0.16 * (1.0 - abs(dot(world_normal, l_dir))));
	vec3 rel = q_pos - baked_sun_light_pos;
	float d_query = length(rel) - (0.12 + extra_bias);
	vec3 a = abs(rel);

	float xc = 0.0;
	float yc = 0.0;
	float zc = 1.0;
	vec2 tile_origin = vec2(0.0);

	if (a.x >= a.y && a.x >= a.z) {
		if (rel.x >= 0.0) {
			// Face 0 (+X, tile 0,0)
			xc = rel.z;
			yc = rel.y;
			zc = rel.x;
			tile_origin = vec2(0.0, 0.0);
		} else {
			// Face 1 (-X, tile 1,0)
			xc = -rel.z;
			yc = rel.y;
			zc = -rel.x;
			tile_origin = vec2(1024.0, 0.0);
		}
	} else if (a.y >= a.x && a.y >= a.z) {
		if (rel.y >= 0.0) {
			// Face 2 (+Y, tile 2,0)
			xc = rel.x;
			yc = rel.z;
			zc = rel.y;
			tile_origin = vec2(2048.0, 0.0);
		} else {
			// Face 3 (-Y, tile 0,1)
			xc = rel.x;
			yc = -rel.z;
			zc = -rel.y;
			tile_origin = vec2(0.0, 1024.0);
		}
	} else {
		if (rel.z >= 0.0) {
			// Face 4 (+Z, tile 1,1)
			xc = -rel.x;
			yc = rel.y;
			zc = rel.z;
			tile_origin = vec2(1024.0, 1024.0);
		} else {
			// Face 5 (-Z, tile 2,1)
			xc = rel.x;
			yc = rel.y;
			zc = -rel.z;
			tile_origin = vec2(2048.0, 1024.0);
		}
	}

	float inv_denom = 0.5 / max(zc * half_tan, 0.0001);
	float u_face = 0.5 + xc * inv_denom;
	float v_face = 0.5 - yc * inv_denom;
	vec2 base_px = tile_origin + vec2(u_face, v_face) * 1024.0;
	vec2 min_px = tile_origin + vec2(1.0);
	vec2 max_px = tile_origin + vec2(1023.0);
	vec2 inv_atlas = vec2(1.0 / 3072.0, 1.0 / 2048.0);

	float vis_sum = 0.0;
	vec2 p0 = clamp(base_px, min_px, max_px);
	vec2 rg0 = textureLod(baked_shadow_atlas, (floor(p0) + 0.5) * inv_atlas, 0.0).rg;
	vis_sum += smoothstep(d_query - 0.14, d_query + 0.05, (rg0.r + rg0.g / 255.0) * max_dist);

	vec2 p1 = clamp(base_px + vec2(0.9, 0.4), min_px, max_px);
	vec2 rg1 = textureLod(baked_shadow_atlas, (floor(p1) + 0.5) * inv_atlas, 0.0).rg;
	vis_sum += smoothstep(d_query - 0.14, d_query + 0.05, (rg1.r + rg1.g / 255.0) * max_dist);

	vec2 p2 = clamp(base_px + vec2(-0.4, 0.9), min_px, max_px);
	vec2 rg2 = textureLod(baked_shadow_atlas, (floor(p2) + 0.5) * inv_atlas, 0.0).rg;
	vis_sum += smoothstep(d_query - 0.14, d_query + 0.05, (rg2.r + rg2.g / 255.0) * max_dist);

	vec2 p3 = clamp(base_px + vec2(-0.9, -0.4), min_px, max_px);
	vec2 rg3 = textureLod(baked_shadow_atlas, (floor(p3) + 0.5) * inv_atlas, 0.0).rg;
	vis_sum += smoothstep(d_query - 0.14, d_query + 0.05, (rg3.r + rg3.g / 255.0) * max_dist);

	vec2 p4 = clamp(base_px + vec2(0.4, -0.9), min_px, max_px);
	vec2 rg4 = textureLod(baked_shadow_atlas, (floor(p4) + 0.5) * inv_atlas, 0.0).rg;
	vis_sum += smoothstep(d_query - 0.14, d_query + 0.05, (rg4.r + rg4.g / 255.0) * max_dist);

	return mix(1.0 - baked_shadow_params.y, 1.0, vis_sum * 0.2);
}

float sample_cloud_shadow(vec3 world_pos) {
	vec3 c_rel = world_pos - cloud_sun_center;
	if (dot(c_rel, c_rel) < 0.01) {
		return 1.0;
	}
	vec3 dir = normalize(c_rel);
	float u = atan(dir.z, dir.x) / (2.0 * PI) + 0.5;
	float v = 0.5 - asin(clamp(dir.y, -1.0, 1.0)) / PI;
	float tr = textureLod(cloud_shadow_tex, vec2(u, v), 0.0).r;
	return mix(1.0 - cloud_shadow_params.y, 1.0, tr);
}

float apply_world_sun_shadows(float hw_atten, vec3 light_view, mat4 view_mat, vec3 world_pos, vec3 world_normal, float extra_bias) {
	vec3 to_sun_w = baked_sun_light_pos - world_pos;
	float sun_dist_sq = dot(to_sun_w, to_sun_w);
	if (sun_dist_sq < 0.001) {
		return hw_atten;
	}
	vec3 sun_l_view = normalize((view_mat * vec4(to_sun_w, 0.0)).xyz);
	if (dot(normalize(light_view), sun_l_view) < 0.998) {
		return hw_atten;
	}
	float eff = hw_atten;
	if (baked_shadow_params.x > 0.5) {
		eff = min(eff, sample_baked_static_shadow(world_pos, world_normal, extra_bias));
	}
	if (cloud_shadow_params.x > 0.5) {
		eff = min(eff, sample_cloud_shadow(world_pos));
	}
	return eff;
}
