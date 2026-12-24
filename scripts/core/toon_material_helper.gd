class_name ToonMaterialHelper
extends RefCounted

const TOON_SHADER_PATH: String = "res://shaders/toon/stylized.gdshader"


static func create_toon_material(
	shader: Shader,
	src_mat: Material,
	cache: Dictionary,
	cache_key: String,
	tint: Color = Color.WHITE,
	shadow_tint: Color = Color(0.28, 0.42, 0.62, 1.0),
	rim_color: Color = Color(0.95, 0.90, 0.72, 1.0),
	rim_blend: float = 0.28,
	steps: float = 3.0,
	fallback_normal: Texture2D = null,
	normal_strength: float = 0.38
) -> Material:
	if shader == null or src_mat == null:
		return src_mat
	if not (src_mat is BaseMaterial3D):
		return src_mat
	var base: BaseMaterial3D = src_mat as BaseMaterial3D
	if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return src_mat
	if base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return src_mat
	if base.emission_enabled and base.emission_energy_multiplier > 0.5:
		return src_mat

	if cache.has(cache_key):
		return cache[cache_key] as Material

	var smat: ShaderMaterial = ShaderMaterial.new()
	smat.shader = shader
	var final_col: Color = base.albedo_color * tint
	smat.set_shader_parameter("albedo_color", final_col)
	if base.albedo_texture != null:
		smat.set_shader_parameter("albedo_texture", base.albedo_texture)
	smat.set_shader_parameter("albedo_affect", 0.85)
	smat.set_shader_parameter("use_stepped", true)
	smat.set_shader_parameter("steps", steps)
	smat.set_shader_parameter("step_smoothness", 0.24)
	smat.set_shader_parameter("shadow_tint", shadow_tint)
	smat.set_shader_parameter("shadow_tint_amount", 0.42)
	smat.set_shader_parameter("specular", 0.08 if base.metallic < 0.2 else 0.28)
	var n_tex: Texture2D = base.normal_texture if (base.normal_enabled and base.normal_texture != null) else fallback_normal
	if n_tex != null:
		smat.set_shader_parameter("normal_texture", n_tex)
		smat.set_shader_parameter("normal_strength", normal_strength)
	else:
		smat.set_shader_parameter("normal_strength", 0.0)
	smat.set_shader_parameter("use_rim", rim_blend > 0.01)
	smat.set_shader_parameter("rim_color", rim_color)
	smat.set_shader_parameter("rim_amount", 2.4)
	smat.set_shader_parameter("rim_smoothness", 0.25)
	smat.set_shader_parameter("rim_mask_shadow", 0.65)
	smat.set_shader_parameter("rim_blend", rim_blend)
	smat.set_shader_parameter("use_pattern", false)
	smat.set_shader_parameter("pattern_blend", 0.0)

	cache[cache_key] = smat
	return smat
