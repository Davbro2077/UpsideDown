shader_type canvas_item;

uniform vec4 fill_bright : source_color = vec4(0.94, 0.98, 1.0, 0.98);
uniform vec4 fill_dark : source_color = vec4(0.30, 0.44, 0.60, 0.94);
uniform vec4 rim_color : source_color = vec4(0.36, 0.94, 1.0, 1.0);
uniform float reload_progress : hint_range(0.0, 1.0) = 0.0;
uniform float is_reloading : hint_range(0.0, 1.0) = 0.0;
uniform float empty_alert : hint_range(0.0, 1.0) = 0.0;
uniform float locked_dim : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE * 1.6;

	float dilated_a = tex.a;
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(px.x, px.y) * 0.72).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(-px.x, px.y) * 0.72).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(px.x, -px.y) * 0.72).a);
	dilated_a = max(dilated_a, texture(TEXTURE, UV + vec2(-px.x, -px.y) * 0.72).a);

	float outer_rim = clamp(dilated_a - tex.a, 0.0, 1.0);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float cel = smoothstep(0.30, 0.52, luma);

	vec3 body_col = mix(fill_dark.rgb, fill_bright.rgb, cel);
	float body_a = mix(fill_dark.a, fill_bright.a, cel) * tex.a;
	vec3 rim_rgb = rim_color.rgb;
	float rim_a = rim_color.a;

	if (is_reloading > 0.5) {
		float wave = smoothstep(reload_progress + 0.03, reload_progress - 0.03, UV.x);
		float scan_edge = exp(-abs(UV.x - reload_progress) * 28.0);
		vec3 filled_col = mix(body_col, rim_rgb, 0.35 + scan_edge * 0.55);
		vec3 dimmed_col = body_col * 0.32;
		body_col = mix(dimmed_col, filled_col, wave);
		body_a = mix(body_a * 0.55, body_a, wave);
	}

	if (empty_alert > 0.01) {
		vec3 alert_col = vec3(1.0, 0.28, 0.24);
		body_col = mix(body_col, mix(alert_col * 0.55, alert_col, cel), empty_alert * 0.75);
		rim_rgb = mix(rim_rgb, alert_col, empty_alert);
	}

	if (locked_dim > 0.5) {
		body_col = mix(vec3(0.14, 0.17, 0.22), vec3(0.28, 0.34, 0.42), cel);
		body_a = tex.a * 0.48;
		rim_rgb = vec3(0.40, 0.48, 0.58);
		rim_a = 0.42;
	}

	vec4 out_col = vec4(body_col, body_a);
	if (outer_rim > 0.01) {
		float ra = outer_rim * rim_a;
		vec3 rgb = mix(rim_rgb, body_col, clamp(body_a, 0.0, 1.0));
		out_col = vec4(rgb, max(body_a, ra));
	}

	COLOR = out_col;
}
