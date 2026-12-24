// Flat two-tone shading for low-poly particles and solid shapes.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.3;

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 light = normalize(vec3(0.45, 0.75, 0.5));
	float face = 0.62 + 0.55 * abs(dot(n, light));
	ALBEDO = tint.rgb * COLOR.rgb * face * energy;
	ALPHA = tint.a * COLOR.a;
}
