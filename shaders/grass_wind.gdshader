shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, alpha_to_coverage;

uniform vec3 ground_grass_color : source_color = vec3(0.19, 0.47, 0.10);
uniform vec3 ground_lush_color : source_color = vec3(0.38, 0.71, 0.14);
uniform vec4 tip_color : source_color = vec4(0.58, 0.88, 0.16, 1.0);
uniform vec4 warm_tip_color : source_color = vec4(0.84, 0.68, 0.18, 1.0);
uniform sampler2D shape_atlas : hint_default_white;
uniform bool use_atlas = false;
uniform float random_highlight_chance : hint_range(0.0, 0.15) = 0.035;
uniform float noise_scale = 0.065;
uniform float detail_scale = 0.26;
uniform float wind_strength = 0.20;
uniform float wind_speed = 1.75;
uniform float wind_scale = 0.14;

varying vec3 v_ground_col;
varying vec3 v_world_up;
varying float v_color_var;
varying float v_wave_sheen;
varying flat int v_inst_id;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise_3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);

	return mix(nxy0, nxy1, f.z);
}

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = distance(world_origin, CAMERA_POSITION_WORLD);
	float dist_scale = 1.0 - smoothstep(58.0, 96.0, cam_dist);

	// Match exact 3D terrain noise so grass roots dissolve seamlessly into the ground.
	float macro = value_noise_3d(world_origin * noise_scale);
	float detail = value_noise_3d(world_origin * detail_scale + vec3(17.3, 5.1, 11.7));
	float micro = value_noise_3d(world_origin * 1.1 + vec3(2.7, 13.9, 6.3));
	float patch_mix = clamp(macro * 0.62 + detail * 0.26 + micro * 0.12, 0.0, 1.0);
	v_ground_col = mix(ground_grass_color, ground_lush_color, smoothstep(0.24, 0.78, patch_mix));

	// Radial up toward the central sun inside the hollow sphere (Normal Transfer).
	v_world_up = normalize(-world_origin);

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
	v_wave_sheen = clamp(macro_wave * 0.5 + 0.5, 0.0, 1.0);
	v_inst_id = INSTANCE_ID;
}

void fragment() {
	// Force upward transferred normal regardless of triangle facing to eliminate dark backface silhouettes.
	NORMAL = normalize((VIEW_MATRIX * vec4(v_world_up, 0.0)).xyz);

	float h = clamp(COLOR.r, 0.0, 1.0);
	float blade_var = clamp(COLOR.g, 0.0, 1.0);

	if (use_atlas) {
		int tile_idx = (v_inst_id + int(round(COLOR.b * 3.0))) % 4;
		vec2 tile_uv = clamp(UV, vec2(0.02), vec2(0.98)) * 0.5 + vec2(float(tile_idx % 2), float(tile_idx / 2)) * 0.5;
		float shape_a = texture(shape_atlas, tile_uv).r;
		// Keep bottom roots dense and seamless while carving Binbun hand-drawn tips above.
		float root_fill = 1.0 - smoothstep(0.0, 0.24, h);
		ALPHA = clamp(max(shape_a, root_fill), 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = 0.22;
	}

	vec3 varied_tip = mix(tip_color.rgb, warm_tip_color.rgb, v_color_var * 0.62 + blade_var * 0.16);
	float sun_pick = fract(sin(float(v_inst_id) * 12.9898) * 43758.5453);
	if (sun_pick < random_highlight_chance) {
		varied_tip = mix(varied_tip, vec3(0.92, 0.90, 0.34), 0.52);
	}
	vec3 col = mix(v_ground_col, varied_tip, smoothstep(0.08, 0.96, h));
	// Soft sunlit wind wave ripple on upper tips.
	col += vec3(0.07, 0.11, 0.02) * v_wave_sheen * h * h;

	ALBEDO = col;
	ROUGHNESS = 0.84;
	SPECULAR = 0.07;
	BACKLIGHT = mix(vec3(0.24, 0.38, 0.08), vec3(0.40, 0.30, 0.08), v_color_var * 0.45);
}
