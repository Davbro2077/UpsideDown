// Spell circle: rings, a star and tick marks, drawn in code.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float energy = 1.3;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float points = 6.0;
uniform float spin = 1.2;

float ringline(float r, float at, float w) { return step(abs(r - at), w); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + TIME * spin;
	float m = ringline(r, 0.93, 0.035) + ringline(r, 0.76, 0.015);
	float sa = TAU / points;
	float l = mod(a, sa) - sa * 0.5;
	float poly = r * cos(l);
	float l2 = mod(a + sa * 0.5, sa) - sa * 0.5;
	float poly2 = r * cos(l2);
	m += ringline(poly, 0.76 * cos(sa), 0.014) + ringline(poly2, 0.76 * cos(sa), 0.014);
	float ticks = step(0.55, fract((atan(p.y, p.x) - TIME * spin * 0.6) / TAU * 24.0));
	m += ringline(r, 0.845, 0.04) * ticks;
	ALBEDO = color.rgb * energy;
	ALPHA = clamp(m, 0.0, 1.0) * strength * color.a;
}
