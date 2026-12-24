@tool
class_name GearTargetMark
extends Node3D
## A fading mark on whatever was hit. It draws over the target's meshes with
## material_overlay and puts the old overlay back when it is gone, so your model
## files and materials are never changed.

## The look of the mark. See shaders/target_mark.gdshader.
@export var overlay: ShaderMaterial
## Tints the falling "Bits" with the blood colour.
@export var bleeds := false
## Seconds the mark takes to fade, at the end.
@export var fade_time := 1.4

const GROUP := "gear_target_mark"

var _materials: Array[ShaderMaterial] = []
var _meshes := {}
var _ours := {}
var _released := false

## Puts the mark on "target" (and every mesh under it). With hold on, it stays
## until release() is called. A new mark replaces the one already there.
static func put(scene: PackedScene, target: Node3D, seconds: float, hold := false, blood := Color("46e614")) -> GearTargetMark:
	for child in target.get_children():
		if child is GearTargetMark:
			child.remove()
	var mark := scene.instantiate() as GearTargetMark
	target.add_child(mark)
	mark._apply(target, blood)
	if not hold:
		mark.release(seconds)
	return mark

func _apply(target: Node3D, blood: Color) -> void:
	var body: GearBody = null
	for child in target.get_children():
		if child is GearBody:
			body = child
	if body:
		blood = body.blood_color
	var random_seed := randf() * 40.0
	var tween: Tween
	for mesh: MeshInstance3D in target.find_children("*", "MeshInstance3D", true, false):
		if _is_effect_part(mesh, target):
			continue
		if tween == null:
			tween = create_tween().set_parallel()
		# One material per mesh, so each can be read against its own texture.
		var material := overlay.duplicate() as ShaderMaterial
		material.set_shader_parameter("seed", random_seed)
		material.set_shader_parameter("strength", 0.0)
		material.set_shader_parameter("drip", 0.0)
		material.set_shader_parameter("blood_color", blood)
		if body:
			_describe_body(material, mesh, body)
		_meshes[mesh] = mesh.material_overlay
		# An overlay the mesh already has (an outline, say) keeps drawing.
		material.next_pass = mesh.material_overlay
		mesh.material_overlay = material
		_materials.append(material)
		_ours[mesh] = material
		tween.tween_property(material, "shader_parameter/strength", 1.0, 0.15)
		tween.tween_property(material, "shader_parameter/drip", 1.0, 1.4)
	if bleeds:
		for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
			(p.material_override as ShaderMaterial).set_shader_parameter("tint", blood)
	_follow()

func _describe_body(material: ShaderMaterial, mesh: MeshInstance3D, body: GearBody) -> void:
	var flesh := body.body_meshes.is_empty() or mesh in body.body_meshes
	material.set_shader_parameter("is_body", 1.0 if flesh else 0.0)
	if body.skin_colors.is_empty() or mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
		return
	var base := mesh.get_active_material(0) as BaseMaterial3D
	if base == null:
		return
	var colors := PackedColorArray(body.skin_colors.slice(0, 8))
	material.set_shader_parameter("body_count", colors.size())
	colors.resize(8)
	material.set_shader_parameter("body_colors", colors)
	material.set_shader_parameter("body_tolerance", body.tolerance)
	material.set_shader_parameter("body_tint", base.albedo_color)
	if base.albedo_texture:
		material.set_shader_parameter("body_texture", base.albedo_texture)
	else:
		var white := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		white.fill(Color.WHITE)
		material.set_shader_parameter("body_texture", ImageTexture.create_from_image(white))

func _is_effect_part(node: Node, target: Node) -> bool:
	while node and node != target:
		if node is GearVFX or node is GearResidue or node is GearTargetMark:
			return true
		node = node.get_parent()
	return false

func _follow() -> void:
	var parent := get_parent() as Node3D
	if parent and not _materials.is_empty():
		var space := Transform3D(parent.global_basis.orthonormalized(), parent.global_position)
		var inverse := Projection(space.affine_inverse())
		for material in _materials:
			material.set_shader_parameter("to_target", inverse)
	# Bubbles and glints stay upright and unscaled around the target.
	if parent:
		global_basis = Basis.IDENTITY

func _process(_delta: float) -> void:
	_follow()

## Fades the mark out over the next "seconds" and then removes it.
func release(seconds: float) -> void:
	if _released or _materials.is_empty():
		return
	_released = true
	var fade := minf(fade_time, seconds * 0.6)
	var tween := create_tween().set_parallel()
	for material in _materials:
		tween.tween_property(material, "shader_parameter/strength", 0.0, fade).set_delay(maxf(seconds - fade, 0.16))
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		tween.tween_callback(p.set.bind("emitting", false)).set_delay(maxf(seconds - p.lifetime, 0.1))
	tween.chain().tween_callback(remove)

func _ready() -> void:
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.restart()

## Takes the mark off at once.
func remove() -> void:
	_restore()
	queue_free()

func _restore() -> void:
	for mesh in _meshes:
		if is_instance_valid(mesh) and mesh.material_overlay == _ours[mesh]:
			mesh.material_overlay = _meshes[mesh]
	_meshes.clear()

func _exit_tree() -> void:
	_restore()
