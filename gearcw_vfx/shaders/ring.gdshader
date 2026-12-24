// Flat ground ring or shockwave. Animate "progress" from 0 to 1.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform vec4 core : source_color = vec4(1.0);
uniform float energy = 1.3;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float width : hint_range(0.01, 1.0) = 0.3;
uniform float segments = 20.0;
uniform float ragged = 0.12;

float hash(float n) { return fract(sin(n * 91.73 + 4.1) * 4375.85); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// A polygon distance, so the ring has straight low-poly edges.
	float a = atan(p.y, p.x);
	float step_a = TAU / segments;
	float local = mod(a, step_a) - step_a * 0.5;
	float d = length(p) * cos(local) / cos(step_a * 0.5);
	float grow = 1.0 - pow(1.0 - progress, 3.0);
	float outer = mix(0.12, 0.96, grow);
	float idx = floor((a + PI) / step_a);
	float w = width * (1.0 - progress) * (1.0 - ragged * 4.0 * hash(idx));
	float inside = step(outer - w, d) * step(d, outer);
	float lead = step(outer - w * 0.35, d);
	ALBEDO = mix(color.rgb, core.rgb, lead) * energy;
	ALPHA = inside * color.a * (1.0 - smoothstep(0.7, 1.0, progress));
}
