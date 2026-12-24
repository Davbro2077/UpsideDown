// Ground stain left behind by an effect: scorch, frost, puddle, cracks.
// A ragged low-poly blob made of flat cells, with optional glowing seams.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(0.08, 0.05, 0.07, 0.85);
uniform vec4 inner : source_color = vec4(0.02, 0.01, 0.02, 0.95);
uniform vec4 glow : source_color = vec4(1.0, 0.4, 0.05, 1.0);
uniform float glow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 1.4;
uniform float cells = 5.0;
uniform float points = 13.0;
uniform float ragged = 0.35;
uniform float seed = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = (atan(p.y, p.x) + PI) / TAU * points;
	float i = floor(a);
	float r0 = 1.0 - ragged * hash2(vec2(mod(i, points), seed)).x;
	float r1 = 1.0 - ragged * hash2(vec2(mod(i + 1.0, points), seed)).x;
	float edge = mix(r0, r1, fract(a)) * 0.97;
	float r = length(p);
	// Voronoi cells give the stain its facets.
	vec2 g = p * cells + seed;
	float d1 = 9.0;
	float d2 = 9.0;
	float shade = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 c = floor(g) + vec2(float(x), float(y));
			float d = distance(g, c + hash2(c));
			if (d < d1) {
				d2 = d1;
				d1 = d;
				shade = hash2(c + 7.0).y;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float core = step(r, edge * 0.6 + 0.18 * (shade - 0.5));
	vec4 base = mix(color, inner, core);
	float seam = step(d2 - d1, 0.09) * step(r, edge * 0.82) * step(0.001, glow_amount);
	float pulse = 0.65 + 0.35 * sin(TIME * 5.0 + shade * 20.0);
	vec3 c = base.rgb * (0.85 + 0.3 * shade);
	ALBEDO = mix(c, glow.rgb * energy, seam * glow_amount * pulse);
	ALPHA = step(r, edge) * mix(base.a, 1.0, seam * glow_amount) * strength;
}
