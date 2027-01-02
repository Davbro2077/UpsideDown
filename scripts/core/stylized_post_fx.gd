class_name StylizedPostFX
extends RefCounted

const OUTLINE_SHADER_PATH: String = "res://shaders/godot_shaders_outline.gdshader"
const OUTLINE_NODE_NAME: String = "CelOutlineQuad"


static func attach_outline(camera: Camera3D) -> MeshInstance3D:
	if camera == null:
		return null
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var existing: MeshInstance3D = camera.get_node_or_null(OUTLINE_NODE_NAME) as MeshInstance3D
	if existing != null:
		return existing
	if not ResourceLoader.exists(OUTLINE_SHADER_PATH):
		return null

	var shader: Shader = load(OUTLINE_SHADER_PATH) as Shader
	if shader == null:
		return null

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 50

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = OUTLINE_NODE_NAME
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	mi.ignore_occlusion_culling = true
	camera.add_child(mi)
	return mi
