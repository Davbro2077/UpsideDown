class_name ToonMaterialHelper
extends RefCounted

const TOON_SHADER_PATH: String = "res://shaders/toon/stylized.gdshader"
const TOON_DOUBLE_SIDED_SHADER_PATH: String = "res://shaders/toon/stylized_double_sided.gdshader"
const HALFTONE_CACHE_KEY: String = "__halftone_pattern_tex__"

static var _double_sided_shader: Shader = null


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
	normal_strength: float = 0.38,
	use_pattern: bool = false,
	pattern_blend: float = 0.08,
	max_specular: float = -1.0,
	force_double_sided: bool = false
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

	var want_double_sided: bool = force_double_sided or (base.cull_mode == BaseMaterial3D.CULL_DISABLED)
	var eff_key: String = cache_key + ("|2s" if want_double_sided else "")
	if cache.has(eff_key):
		return cache[eff_key] as Material

	var smat: ShaderMaterial = ShaderMaterial.new()
	if want_double_sided:
		if _double_sided_shader == null and ResourceLoader.exists(TOON_DOUBLE_SIDED_SHADER_PATH):
			_double_sided_shader = load(TOON_DOUBLE_SIDED_SHADER_PATH) as Shader
		smat.shader = _double_sided_shader if _double_sided_shader != null else shader
	else:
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
	smat.set_shader_parameter("shadow_tint_amount", 0.38)
	var spec_val: float = 0.08 if base.metallic < 0.2 else 0.24
	if max_specular >= 0.0:
		spec_val = minf(spec_val, max_specular)
	smat.set_shader_parameter("specular", spec_val)
	var eff_normal: Texture2D = fallback_normal
	if eff_normal == null and base.normal_enabled and base.normal_texture != null:
		eff_normal = base.normal_texture
	if eff_normal != null and normal_strength > 0.001:
		smat.set_shader_parameter("normal_texture", eff_normal)
		smat.set_shader_parameter("normal_strength", normal_strength)
	else:
		smat.set_shader_parameter("normal_strength", 0.0)
	smat.set_shader_parameter("use_rim", rim_blend > 0.01)
	smat.set_shader_parameter("rim_color", rim_color)
	smat.set_shader_parameter("rim_amount", 2.4)
	smat.set_shader_parameter("rim_smoothness", 0.25)
	smat.set_shader_parameter("rim_mask_shadow", 0.65)
	smat.set_shader_parameter("rim_blend", rim_blend)
	# Keep screen-space halftone pattern disabled to avoid swimming dot shimmer on low-poly props.
	smat.set_shader_parameter("use_pattern", false)
	smat.set_shader_parameter("pattern_blend", 0.0)

	cache[eff_key] = smat
	return smat


static func clamp_viewmodel_accent_material(
	src_mat: Material,
	cache: Dictionary,
	cache_key: String,
	max_emission_energy: float = 0.18
) -> Material:
	if not (src_mat is BaseMaterial3D):
		return src_mat
	var base: BaseMaterial3D = src_mat as BaseMaterial3D
	if not base.emission_enabled and base.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
		return src_mat

	var clamped_key: String = "vm_clamp|" + cache_key
	if cache.has(clamped_key):
		return cache[clamped_key] as Material

	var dup: BaseMaterial3D = base.duplicate() as BaseMaterial3D
	if dup.emission_enabled:
		dup.emission_energy_multiplier = minf(dup.emission_energy_multiplier, max_emission_energy)
		var em: Color = dup.emission
		dup.emission = Color(minf(em.r, 0.72), minf(em.g, 0.78), minf(em.b, 0.84), em.a)
		var ac: Color = dup.albedo_color
		dup.albedo_color = Color(minf(ac.r, 0.74), minf(ac.g, 0.80), minf(ac.b, 0.84), ac.a)
		dup.metallic = minf(dup.metallic, 0.08)
		dup.roughness = maxf(dup.roughness, 0.52)
	elif dup.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		var uac: Color = dup.albedo_color
		dup.albedo_color = Color(minf(uac.r, 0.88), minf(uac.g, 0.88), minf(uac.b, 0.88), uac.a)

	cache[clamped_key] = dup
	return dup


static func get_or_create_halftone_pattern(cache: Dictionary) -> Texture2D:
	if cache.has(HALFTONE_CACHE_KEY):
		return cache[HALFTONE_CACHE_KEY] as Texture2D

	var size: int = 64
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var cell: float = 8.0
	for y: int in range(size):
		for x: int in range(size):
			# Subtle diagonal halftone dot grid for stylized comic/cel shading.
			var row: float = floorf(float(y) / cell)
			var u: float = fposmod(float(x) + row * (cell * 0.5), cell) / cell - 0.5
			var v: float = fposmod(float(y), cell) / cell - 0.5
			var d: float = sqrt(u * u + v * v)
			var diag: float = 0.5 + 0.5 * sin((float(x) + float(y)) * 0.785398)
			var val: float = clampf(0.28 + (1.0 - smoothstep(0.14, 0.42, d)) * 0.48 + diag * 0.14, 0.0, 1.0)
			img.set_pixel(x, y, Color(val, val, val, 1.0))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	cache[HALFTONE_CACHE_KEY] = tex
	return tex
