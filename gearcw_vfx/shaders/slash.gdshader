// Weapon swipe on an arc mesh. UV.x runs along the swing, UV.y from inner to outer edge.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(0.4, 0.75, 1.0, 1.0);
uniform vec4 core : source_color = vec4(1.0);
uniform float energy = 1.8;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float head = progress * 1.7;
	float tail = head - 0.7;
	float t = clamp((UV.x - tail) / 0.7, 0.0, 1.0);
	float on = step(tail, UV.x) * step(UV.x, head);
	float thick = step(1.0 - t * sin(UV.x * PI) , UV.y);
	float band = step(0.72, UV.y) * step(0.45, t);
	ALBEDO = mix(color.rgb, core.rgb, band) * energy;
	ALPHA = on * thick * mix(0.45, 1.0, step(0.35, t)) * color.a;
}
