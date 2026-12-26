shader_type canvas_item;

uniform float cut_px = 14.0;
uniform float micro_cut_px = 4.0;
uniform vec4 bg_top : source_color = vec4(0.04, 0.09, 0.15, 0.84);
uniform vec4 bg_bottom : source_color = vec4(0.02, 0.05, 0.10, 0.90);
uniform vec4 border_color : source_color = vec4(0.28, 0.88, 0.96, 0.56);
uniform vec4 accent_color : source_color = vec4(0.32, 0.96, 1.0, 0.96);
uniform float border_px = 1.6;
uniform float scanline_alpha = 0.04;
uniform float corner_len = 22.0;

// Signed distance to a rectangle with 45-degree chamfered corners:
// top-right & bottom-left get `cut_px`, top-left & bottom-right get `micro_cut_px`.
float sd_asym_chamfer(vec2 p, vec2 half_sz, float c_big, float c_small) {
	vec2 d = abs(p) - half_sz;
	float box = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);

	float inv_sq2 = 0.70710678;
	float cut_tr = (p.x - p.y - (half_sz.x + half_sz.y - c_big)) * inv_sq2;
	float cut_bl = (-p.x + p.y - (half_sz.x + half_sz.y - c_big)) * inv_sq2;
	float cut_tl = (-p.x - p.y - (half_sz.x + half_sz.y - c_small)) * inv_sq2;
	float cut_br = (p.x + p.y - (half_sz.x + half_sz.y - c_small)) * inv_sq2;

	return max(box, max(max(cut_tr, cut_bl), max(cut_tl, cut_br)));
}

void fragment() {
	// Derive exact pixel dimensions of the control straight from screen-space derivatives (immune to resize timing).
	vec2 sz = 1.0 / max(fwidth(UV), vec2(0.00001));
	vec2 p = (UV - vec2(0.5)) * sz;
	vec2 half_sz = max(sz * 0.5 - vec2(1.0), vec2(4.0));

	float c_big = min(cut_px, min(half_sz.x, half_sz.y) * 0.45);
	float c_small = min(micro_cut_px, min(half_sz.x, half_sz.y) * 0.25);

	float dist = sd_asym_chamfer(p, half_sz, c_big, c_small);

	float fill_mask = 1.0 - smoothstep(-0.6, 0.7, dist);
	if (fill_mask <= 0.002) {
		discard;
	}

	float grad_t = clamp(UV.y, 0.0, 1.0);
	vec3 bg_rgb = mix(bg_top.rgb, bg_bottom.rgb, grad_t);
	float bg_a = mix(bg_top.a, bg_bottom.a, grad_t);

	float scan = sin(UV.y * sz.y * 1.570796) * 0.5 + 0.5;
	bg_rgb += vec3(0.06, 0.14, 0.18) * (scan * scanline_alpha);

	float top_sheen = exp(-max(UV.y, 0.0) * 9.0) * 0.11;
	bg_rgb += accent_color.rgb * top_sheen;

	float inner_edge = dist + border_px;
	float border_mask = clamp(1.0 - smoothstep(-0.5, 0.6, dist), 0.0, 1.0) * smoothstep(-0.7, 0.45, inner_edge);

	float hairline_dist = abs(dist + border_px + 3.2) - 0.45;
	float hairline_mask = (1.0 - smoothstep(-0.3, 0.6, hairline_dist)) * 0.18;

	vec2 tl_local = p - vec2(-half_sz.x, -half_sz.y);
	vec2 br_local = vec2(half_sz.x, half_sz.y) - p;
	float is_tl_corner = step(tl_local.x, corner_len) * step(tl_local.y, corner_len) * step(-1.0, tl_local.x) * step(-1.0, tl_local.y);
	float is_br_corner = step(br_local.x, corner_len) * step(br_local.y, corner_len) * step(-1.0, br_local.x) * step(-1.0, br_local.y);
	float bracket_zone = clamp(is_tl_corner + is_br_corner, 0.0, 1.0);
	float bracket_band = clamp(1.0 - smoothstep(-0.5, 0.6, dist), 0.0, 1.0) * smoothstep(-0.8, 0.4, dist + border_px * 1.45);
	float bracket_mask = bracket_zone * bracket_band;

	vec3 col = bg_rgb;
	float alpha = bg_a;

	col = mix(col, border_color.rgb, hairline_mask * border_color.a);
	col = mix(col, border_color.rgb, border_mask * border_color.a);
	alpha = max(alpha, border_mask * border_color.a);

	col = mix(col, accent_color.rgb, bracket_mask * accent_color.a);
	alpha = max(alpha, bracket_mask * accent_color.a);

	COLOR = vec4(col, alpha * fill_mask);
}
