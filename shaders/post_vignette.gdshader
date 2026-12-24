shader_type canvas_item;

uniform float vignette_intensity = 0.17;
uniform float vignette_softness = 0.56;
uniform float overcharge_glow = 0.0;
uniform float damage_flash = 0.0;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float dist = length(centered * vec2(0.95, 1.08));
	float edge = smoothstep(0.62 - vignette_softness * 0.35, 1.48, dist);

	vec3 vig_col = mix(vec3(0.03, 0.06, 0.09), vec3(0.08, 0.72, 0.92), clamp(overcharge_glow * 0.65, 0.0, 0.75));
	vig_col = mix(vig_col, vec3(0.88, 0.08, 0.06), clamp(damage_flash, 0.0, 1.0));
	float alpha = edge * (vignette_intensity + overcharge_glow * 0.14 + damage_flash * 0.38);
	COLOR = vec4(vig_col, clamp(alpha, 0.0, 0.72));
}
