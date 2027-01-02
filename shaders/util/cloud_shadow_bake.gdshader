shader_type canvas_item;
render_mode blend_disabled;

uniform int active_cloud_count = 18;
uniform vec4 cloud_dir_ax[24];
uniform vec4 cloud_right_az[24];
uniform vec4 cloud_fwd_seed[24];

void fragment() {
	float lon = (UV.x * 2.0 - 1.0) * PI;
	float lat = (0.5 - UV.y) * PI;
	float cl = cos(lat);
	vec3 dir = vec3(cos(lon) * cl, sin(lat), sin(lon) * cl);

	float transmittance = 1.0;
	for (int i = 0; i < 24; i++) {
		if (i >= active_cloud_count) {
			break;
		}
		vec3 c_dir = cloud_dir_ax[i].xyz;
		float cdot = dot(dir, c_dir);
		if (cdot < 0.80) {
			continue;
		}
		vec3 tang = dir - c_dir * cdot;
		float lx = dot(tang, cloud_right_az[i].xyz) / max(cloud_dir_ax[i].w, 0.01);
		float lz = dot(tang, cloud_fwd_seed[i].xyz) / max(cloud_right_az[i].w, 0.01);
		if (abs(lx) > 1.85 || abs(lz) > 1.85) {
			continue;
		}
		float seed = cloud_fwd_seed[i].w;
		float d0 = length(vec2(lx, lz));
		float d1 = length(vec2(lx - 0.46, lz + 0.14 * sin(seed))) * 1.26;
		float d2 = length(vec2(lx + 0.44, lz - 0.15 * cos(seed))) * 1.28;
		float shape_d = min(d0, min(d1, d2));
		// Co-moving cloud-local puff contour (strictly locked to cloud body, zero independent time drift).
		float fluff = sin(lx * 4.1 + seed) * cos(lz * 4.5 - seed * 0.7) * 0.09;
		float mask = 1.0 - smoothstep(0.36, 1.06, shape_d + fluff);
		transmittance *= (1.0 - mask * 0.90);
	}
	COLOR = vec4(vec3(clamp(transmittance, 0.0, 1.0)), 1.0);
}
