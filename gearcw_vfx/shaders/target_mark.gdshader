// Drawn over a target's own materials (material_overlay), so nothing in the
// model changes: charring, frost, boils, glowing veins or cuts.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 color : source_color = vec4(0.05, 0.03, 0.04, 0.9);
uniform vec4 inner : source_color = vec4(0.0, 0.0, 0.0, 0.95);
uniform vec4 glow : source_color = vec4(1.0, 0.4, 0.05, 1.0);
uniform float glow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 1.5;
/** 0 patches with seams, 1 boils, 2 glowing veins, 3 cuts, 4 punctures only */
uniform int style = 0;
/** Pattern cells per metre. */
uniform float cells = 5.0;
uniform float coverage : hint_range(0.0, 1.0) = 0.55;
uniform float seed = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
/** World to target space, set every frame by vfx_mark.gd. */
uniform mat4 to_target = mat4(1.0);

/** Adds bleeding holes on top of any style. */
uniform bool punctures = false;
uniform float hole_cells = 4.5;
uniform float hole_coverage : hint_range(0.0, 1.0) = 0.3;
uniform vec4 blood_color : source_color = vec4(0.27, 0.9, 0.08, 1.0);
/** 0 to 1: how far the blood has run. */
uniform float drip : hint_range(0.0, 1.0) = 0.0;
// Which parts are body. Filled in by vfx_mark.gd from the GearBody node.
uniform float is_body = 1.0;
uniform sampler2D body_texture : source_color, filter_nearest;
uniform vec4 body_tint : source_color = vec4(1.0);
uniform vec3 body_colors[8] : source_color;
uniform int body_count = 0;
uniform float body_tolerance = 0.08;

varying vec3 local_pos;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void vertex() {
	local_pos = (to_target * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

bool on_body(vec2 at) {
	if (is_body < 0.5) {
		return false;
	}
	if (body_count == 0) {
		return true;
	}
	vec3 skin = pow(texture(body_texture, at).rgb * body_tint.rgb, vec3(0.4545));
	for (int i = 0; i < body_count; i++) {
		if (distance(skin, pow(body_colors[i], vec3(0.4545))) < body_tolerance) {
			return true;
		}
	}
	return false;
}

// A run of blood going down from "from", with a round drop at its end.
// "grow" widens it, for the dark outline.
float run(vec2 p, vec2 from, float len, float grow) {
	float end = from.y - len * drip;
	float body = step(abs(p.x - from.x), 0.065 + grow) * step(end, p.y) * step(p.y, from.y);
	return max(body, step(distance(p, vec2(from.x, end)), 0.095 + grow) * step(0.05, drip));
}

// Wounds are built cell by cell so that nothing is clipped at a cell border.
// Returns x = dark hole or gash, y = blood, z = pale lip of a cut, w = outline.
vec4 wounds(vec3 g, float share, bool slashes) {
	vec3 base = floor(g);
	vec4 hit = vec4(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 2; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 c = base + vec3(float(x), float(y), float(z));
				vec3 id = hash3(c + 11.0);
				vec3 off = g - (c + hash3(c));
				if (id.x > share || abs(off.z) > 0.55) {
					continue;
				}
				if (slashes) {
					vec2 q = vec2(off.x * 0.8 + off.y * 0.6, off.y * 0.8 - off.x * 0.6);
					float len = 0.35 + 0.35 * id.y;
					float wide = 0.11 * (1.0 - abs(q.x) / len);
					hit.x = max(hit.x, step(abs(q.x), len) * step(abs(q.y), wide));
					hit.z = max(hit.z, step(abs(q.x), len) * step(abs(q.y), wide + 0.07));
					hit.y = max(hit.y, step(abs(q.x), len * 0.85) * step(abs(q.y), wide + 0.11) * step(0.001, drip) * 0.5);
					vec2 a = vec2(0.8, 0.6) * len * (id.z - 0.5);
					vec2 b = -a * 0.6;
					float la = 0.35 + 0.5 * id.y;
					float lb = 0.2 + 0.35 * id.z;
					hit.y = max(hit.y, max(run(off.xy, a, la, 0.0), run(off.xy, b, lb, 0.0)));
					hit.w = max(hit.w, max(run(off.xy, a, la, 0.04), run(off.xy, b, lb, 0.04)));
				} else {
					// An uneven hole, the blood welling round it and running down.
					float d = length(off.xy * vec2(1.0, 0.8 + 0.4 * id.z));
					float a = atan(off.y, off.x);
					float r = 0.19 + 0.025 * sin(a * 3.0 + id.y * 9.0) + 0.012 * sin(a * 7.0 + id.z * 7.0);
					float len = 0.3 + 0.45 * id.y;
					hit.x = max(hit.x, step(d, 0.075));
					hit.y = max(hit.y, max(step(d, r), run(off.xy, vec2(0.02, -0.06), len, 0.0)));
					hit.w = max(hit.w, max(step(d, r + 0.05), run(off.xy, vec2(0.02, -0.06), len, 0.04)));
				}
			}
		}
	}
	return hit;
}

void fragment() {
	vec3 g = local_pos * cells + seed;
	vec3 base = floor(g);
	float d1 = 9.0;
	float d2 = 9.0;
	vec3 id = vec3(0.0);
	vec3 offset = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 c = base + vec3(float(x), float(y), float(z));
				vec3 point = c + hash3(c);
				float d = distance(g, point);
				if (d < d1) {
					d2 = d1;
					d1 = d;
					id = hash3(c + 11.0);
					offset = g - point;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
	}
	float on = step(id.x, coverage);
	float pulse = 0.65 + 0.35 * sin(TIME * 4.0 + id.y * 20.0);
	vec3 c = mix(color.rgb, inner.rgb, step(0.5, id.z));
	float alpha = 0.0;
	if (style == 0) {
		float seam = step(d2 - d1, 0.11) * glow_amount * on;
		alpha = on * mix(color.a, inner.a, step(0.5, id.z));
		c = mix(c, glow.rgb * energy, seam * pulse);
		alpha = max(alpha, seam);
	} else if (style == 1) {
		// Round blisters that swell and sink, lit from above.
		float size = (0.28 + 0.3 * id.y) * (0.8 + 0.2 * sin(TIME * 5.0 + id.z * 30.0));
		float boil = step(d1, size) * on;
		vec3 up = normalize((to_target * vec4(0.35, 0.85, 0.4, 0.0)).xyz);
		float shine = step(length(offset - up * size * 0.45), size * 0.38);
		float rim = step(size * 0.72, d1);
		c = mix(mix(inner.rgb, color.rgb * 0.45, rim), glow.rgb * energy, shine);
		alpha = boil * inner.a;
		float stain = step(id.x, coverage) * step(d1, size + 0.22) * (1.0 - boil);
		c = mix(c, color.rgb * 0.7, stain);
		alpha = max(alpha, stain * color.a * 0.65);
	} else if (style == 2) {
		float vein = step(d2 - d1, 0.13);
		float near = step(id.x, coverage);
		alpha = near * mix(color.a * 0.45, 1.0, vein);
		c = mix(color.rgb, glow.rgb * energy * pulse, vein * glow_amount);
	} else if (style == 3) {
		vec4 w = wounds(g, coverage, true);
		float cut = w.x;
		float lip = w.z * (1.0 - cut);
		c = mix(glow.rgb * energy, inner.rgb, cut);
		alpha = max(cut * inner.a, lip * glow_amount);
		if (on_body(UV)) {
			// Flesh: a dark gash, blood round it and running down.
			float blood = step(0.25, max(w.z, w.y)) * (1.0 - cut);
			// Blood pools a little wider than the gash itself.
			float edge = w.w * (1.0 - blood) * (1.0 - cut);
			c = mix(blood_color.rgb, blood_color.rgb * 0.12, max(cut, edge));
			alpha = max(max(cut, blood), edge);
		}
	} else {
		alpha = 0.0;
	}
	if (punctures) {
		vec4 w = wounds(local_pos * hole_cells + seed * 1.7, hole_coverage, false);
		if (w.w > 0.0) {
			c = mix(blood_color.rgb * 0.12, blood_color.rgb, w.y * (1.0 - w.x));
			alpha = 1.0;
		}
	}
	ALBEDO = c;
	ALPHA = alpha * strength;
}
