// Light column, beam or aura wall on an open cylinder. Fades upward in flat steps.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform float energy = 1.2;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float speed = 0.6;
uniform float stripes = 8.0;

float hash(float n) { return fract(sin(n * 57.31 + 1.7) * 9731.13); }

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0); // 0 at the foot
	float s = floor(UV.x * stripes);
	float h = 0.35 + 0.65 * (0.5 + 0.5 * sin(TIME * speed * 6.0 * (0.5 + hash(s)) + hash(s + 3.0) * 6.28));
	float ray = step(up, h) * 0.55 + 0.45;
	float fade = floor(pow(clamp(1.0 - up * 1.02, 0.0, 1.0), 1.35) * 8.0 + 0.5) / 8.0;
	ALBEDO = color.rgb * energy;
	ALPHA = fade * ray * strength * color.a * 0.6;
}
