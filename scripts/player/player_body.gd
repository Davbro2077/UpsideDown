class_name PlayerBody
extends Node3D

const HERO_GLB_PATH: String = "res://assets/models/characters/player/scifi_hero.glb"

@export var player_path: NodePath

var _player: PlayerController = null
var _hero_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _using_hero_glb: bool = false
var _toon_mat_cache: Dictionary = {}

# Procedural fallback rig references
var _hip_root: Node3D = null
var _torso_pivot: Node3D = null
var _shadow_upper: Node3D = null
var _left_hip: Node3D = null
var _left_knee: Node3D = null
var _right_hip: Node3D = null
var _right_knee: Node3D = null

var _crouch_blend: float = 0.0
var _move_blend: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	if not _build_hero_glb():
		_build_body()


func _process(delta: float) -> void:
	if _player == null:
		return

	var target_crouch: float = 1.0 if _player.is_crouching else 0.0
	_crouch_blend = lerpf(_crouch_blend, target_crouch, clampf(delta * 10.0, 0.0, 1.0))

	var target_move: float = clampf(_player.horizontal_speed_ratio, 0.0, 1.65) if _player.is_grounded else 0.0
	_move_blend = lerpf(_move_blend, target_move, clampf(delta * 10.0, 0.0, 1.0))

	if _using_hero_glb:
		_update_hero_glb(delta)
		return

	var phase: float = _player.walk_cycle_phase

	if _hip_root != null:
		var bob_y: float = absf(sin(phase)) * 0.035 * _move_blend
		_hip_root.position.y = lerpf(1.08, 0.72, _crouch_blend) + bob_y
		_hip_root.position.z = lerpf(0.06, 0.14, _crouch_blend)

	if _torso_pivot != null:
		_torso_pivot.rotation.x = lerpf(0.0, -0.22, _crouch_blend)
		_torso_pivot.rotation.z = sin(phase) * 0.025 * _move_blend

	if _shadow_upper != null:
		_shadow_upper.position.y = lerpf(1.66, 1.18, _crouch_blend)
		_shadow_upper.position.z = lerpf(0.08, 0.18, _crouch_blend)

	if not _player.is_grounded:
		var tuck: float = clampf(-_player.vertical_velocity_local * 0.025 + 0.35, 0.15, 0.65)
		_left_hip.rotation.x = lerpf(_left_hip.rotation.x, tuck, clampf(delta * 9.0, 0.0, 1.0))
		_left_knee.rotation.x = lerpf(_left_knee.rotation.x, -tuck * 1.15, clampf(delta * 9.0, 0.0, 1.0))
		_right_hip.rotation.x = lerpf(_right_hip.rotation.x, tuck * 0.55, clampf(delta * 9.0, 0.0, 1.0))
		_right_knee.rotation.x = lerpf(_right_knee.rotation.x, -tuck * 0.75, clampf(delta * 9.0, 0.0, 1.0))
		return

	var swing_amp: float = 0.56 * _move_blend
	var crouch_hip: float = 0.68 * _crouch_blend
	var crouch_knee: float = -1.18 * _crouch_blend

	var left_swing: float = sin(phase) * swing_amp
	var right_swing: float = -sin(phase) * swing_amp
	var left_lift: float = -maxf(0.0, cos(phase)) * 0.65 * _move_blend
	var right_lift: float = -maxf(0.0, -cos(phase)) * 0.65 * _move_blend

	var slide_k: float = _player.slide_blend
	if slide_k > 0.05:
		_left_hip.rotation.x = lerpf(_left_hip.rotation.x, -0.55, slide_k)
		_left_knee.rotation.x = lerpf(_left_knee.rotation.x, -0.18, slide_k)
		_right_hip.rotation.x = lerpf(_right_hip.rotation.x, 0.95, slide_k)
		_right_knee.rotation.x = lerpf(_right_knee.rotation.x, -1.45, slide_k)
		return

	_left_hip.rotation.x = crouch_hip + left_swing
	_left_knee.rotation.x = crouch_knee + left_lift
	_right_hip.rotation.x = crouch_hip + right_swing
	_right_knee.rotation.x = crouch_knee + right_lift


func _update_hero_glb(_delta: float) -> void:
	if _hero_root != null:
		var slide_k: float = _player.slide_blend
		_hero_root.position.z = lerpf(0.25, 0.38, maxf(_crouch_blend, slide_k))
		_hero_root.position.y = lerpf(0.0, -0.34, slide_k)
		_hero_root.rotation.x = lerpf(0.0, -0.45, slide_k)

	if _anim_player == null:
		return

	var desired_anim: String = "Idle"
	var spd_scale: float = 1.0
	if not _player.is_grounded:
		desired_anim = "Jump"
		spd_scale = 1.0
	elif _player.slide_blend > 0.15:
		desired_anim = "Crouch_Fwd"
		spd_scale = 0.35
	elif _player.is_crouching:
		if _move_blend > 0.12:
			desired_anim = "Crouch_Fwd"
			spd_scale = clampf(_move_blend * 1.1, 0.65, 1.55)
		else:
			desired_anim = "Crouch_Idle"
	elif _move_blend > 1.12:
		desired_anim = "Sprint"
		spd_scale = clampf(_move_blend * 0.78, 0.85, 1.45)
	elif _move_blend > 0.58:
		desired_anim = "Jog_Fwd"
		spd_scale = clampf(_move_blend * 0.95, 0.75, 1.40)
	elif _move_blend > 0.10:
		desired_anim = "Walk"
		spd_scale = clampf(_move_blend * 1.35, 0.65, 1.35)
	else:
		desired_anim = "Idle"

	if not _anim_player.has_animation(desired_anim):
		if _anim_player.has_animation("Idle"):
			desired_anim = "Idle"
		else:
			return

	_anim_player.speed_scale = spd_scale
	if _current_anim != desired_anim:
		_current_anim = desired_anim
		_anim_player.play(desired_anim, 0.16)


func _build_hero_glb() -> bool:
	if not ResourceLoader.exists(HERO_GLB_PATH):
		return false
	var packed: PackedScene = load(HERO_GLB_PATH) as PackedScene
	if packed == null:
		return false
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		return false

	_hero_root = Node3D.new()
	_hero_root.name = "HeroRigRoot"
	_hero_root.position = Vector3(0.0, 0.0, 0.25)
	add_child(_hero_root)
	_hero_root.add_child(model)

	# Measure full height across all mesh instances to match standing_height (2.35m).
	var raw_aabb: AABB = _compute_aabb(model)
	var raw_h: float = maxf(raw_aabb.size.y, 0.5)
	var target_h: float = _player.standing_height if _player != null else 2.35
	var s: float = target_h / raw_h
	model.scale = Vector3.ONE * s
	model.position = Vector3(0.0, -raw_aabb.position.y * s, 0.0)
	# Model faces +Z in Godot; rotate PI around Y so feet & body point forward (-Z).
	model.rotation.y = PI

	var toon_sh: Shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH) else null
	_configure_hero_meshes(model, toon_sh)

	_anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player != null:
		for anim_name: String in _anim_player.get_animation_list():
			if anim_name in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump", "Pistol_Idle"]:
				var anim: Animation = _anim_player.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation("Idle"):
			_anim_player.play("Idle")
			_current_anim = "Idle"

	_using_hero_glb = true
	return true


func _configure_hero_meshes(node: Node, toon_sh: Shader) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		var is_upper: bool = nm.contains("upper") or nm.contains("shadow")
		if is_upper:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if toon_sh != null and mi.mesh != null:
				for s: int in range(mi.mesh.get_surface_count()):
					var src_mat: Material = mi.get_active_material(s)
					if src_mat == null:
						continue
					var key: String = "hero|%s" % src_mat.resource_name
					var tm: Material = ToonMaterialHelper.create_toon_material(
						toon_sh,
						src_mat,
						_toon_mat_cache,
						key,
						Color.WHITE,
						Color(0.20, 0.28, 0.42, 1.0),
						Color(0.32, 0.72, 0.88, 1.0),
						0.12,
						3.0,
						null,
						0.32,
						false,
						0.0,
						0.06
					)
					if tm == src_mat:
						tm = ToonMaterialHelper.clamp_viewmodel_accent_material(src_mat, _toon_mat_cache, key, 0.20)
					if tm != src_mat:
						mi.set_surface_override_material(s, tm)
	for c: Node in node.get_children():
		_configure_hero_meshes(c, toon_sh)


func _compute_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_meshes(root, list)
	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var box: AABB = xf * mi.get_aabb()
		if not has_bounds:
			combined = box
			has_bounds = true
		else:
			combined = combined.merge(box)
	if not has_bounds:
		return AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.82, 0.6))
	return combined


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_meshes(c, out)


func _build_body() -> void:
	var cloth_mat: StandardMaterial3D = StandardMaterial3D.new()
	cloth_mat.albedo_color = Color(0.16, 0.24, 0.34)
	cloth_mat.roughness = 0.88

	var armor_mat: StandardMaterial3D = StandardMaterial3D.new()
	armor_mat.albedo_color = Color(0.18, 0.19, 0.22)
	armor_mat.roughness = 0.65

	var belt_mat: StandardMaterial3D = StandardMaterial3D.new()
	belt_mat.albedo_color = Color(0.32, 0.23, 0.15)
	belt_mat.roughness = 0.82

	var accent_mat: StandardMaterial3D = StandardMaterial3D.new()
	accent_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	accent_mat.albedo_color = Color(0.20, 0.85, 0.92)

	var shadow_mode_on: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var shadow_mode_only: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	_hip_root = Node3D.new()
	_hip_root.name = "HipRoot"
	_hip_root.position = Vector3(0.0, 1.08, 0.06)
	add_child(_hip_root)

	_torso_pivot = Node3D.new()
	_torso_pivot.name = "TorsoPivot"
	_torso_pivot.position = Vector3(0.0, 0.04, 0.10)
	_hip_root.add_child(_torso_pivot)

	_add_box(_torso_pivot, Vector3(0.46, 0.18, 0.28), Vector3(0.0, 0.0, 0.0), cloth_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.50, 0.08, 0.32), Vector3(0.0, 0.08, 0.0), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.11, 0.11, 0.07), Vector3(-0.18, 0.08, -0.17), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.11, 0.11, 0.07), Vector3(0.18, 0.08, -0.17), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.09, 0.06, 0.04), Vector3(0.0, 0.08, -0.17), accent_mat, shadow_mode_on)

	_add_box(_torso_pivot, Vector3(0.46, 0.44, 0.29), Vector3(0.0, 0.34, 0.0), cloth_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.50, 0.32, 0.33), Vector3(0.0, 0.36, 0.0), armor_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.18, 0.04, 0.03), Vector3(0.0, 0.44, -0.17), accent_mat, shadow_mode_on)

	var left_leg: Dictionary = _build_leg(_hip_root, Vector3(-0.17, 0.0, 0.0), cloth_mat, armor_mat, accent_mat, shadow_mode_on)
	_left_hip = left_leg["hip"] as Node3D
	_left_knee = left_leg["knee"] as Node3D

	var right_leg: Dictionary = _build_leg(_hip_root, Vector3(0.17, 0.0, 0.0), cloth_mat, armor_mat, accent_mat, shadow_mode_on)
	_right_hip = right_leg["hip"] as Node3D
	_right_knee = right_leg["knee"] as Node3D

	_shadow_upper = Node3D.new()
	_shadow_upper.name = "ShadowUpperBody"
	_shadow_upper.position = Vector3(0.0, 1.66, 0.08)
	add_child(_shadow_upper)

	_add_box(_shadow_upper, Vector3(0.58, 0.36, 0.34), Vector3(0.0, 0.14, 0.0), armor_mat, shadow_mode_only)
	_add_box(_shadow_upper, Vector3(0.16, 0.16, 0.16), Vector3(0.0, 0.36, 0.0), cloth_mat, shadow_mode_only)
	var head_mesh: SphereMesh = SphereMesh.new()
	head_mesh.radius = 0.19
	head_mesh.height = 0.38
	head_mesh.radial_segments = 10
	head_mesh.rings = 6
	var head: MeshInstance3D = MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = armor_mat
	head.position = Vector3(0.0, 0.56, 0.0)
	head.cast_shadow = shadow_mode_only
	_shadow_upper.add_child(head)
	_add_box(_shadow_upper, Vector3(0.18, 0.52, 0.18), Vector3(-0.37, 0.02, -0.05), cloth_mat, shadow_mode_only)
	_add_box(_shadow_upper, Vector3(0.18, 0.52, 0.18), Vector3(0.37, 0.02, -0.05), cloth_mat, shadow_mode_only)


func _build_leg(
	parent: Node3D,
	hip_pos: Vector3,
	cloth_mat: Material,
	armor_mat: Material,
	accent_mat: Material,
	shadow_mode: GeometryInstance3D.ShadowCastingSetting
) -> Dictionary:
	var hip_pivot: Node3D = Node3D.new()
	hip_pivot.position = hip_pos
	parent.add_child(hip_pivot)

	var thigh_mesh: CylinderMesh = CylinderMesh.new()
	thigh_mesh.top_radius = 0.115
	thigh_mesh.bottom_radius = 0.095
	thigh_mesh.height = 0.52
	thigh_mesh.radial_segments = 8
	var thigh: MeshInstance3D = MeshInstance3D.new()
	thigh.mesh = thigh_mesh
	thigh.material_override = cloth_mat
	thigh.position = Vector3(0.0, -0.26, 0.0)
	thigh.cast_shadow = shadow_mode
	hip_pivot.add_child(thigh)

	var knee_pivot: Node3D = Node3D.new()
	knee_pivot.position = Vector3(0.0, -0.52, 0.0)
	hip_pivot.add_child(knee_pivot)

	_add_box(knee_pivot, Vector3(0.16, 0.14, 0.10), Vector3(0.0, 0.0, -0.08), armor_mat, shadow_mode)

	var shin_mesh: CylinderMesh = CylinderMesh.new()
	shin_mesh.top_radius = 0.095
	shin_mesh.bottom_radius = 0.082
	shin_mesh.height = 0.46
	shin_mesh.radial_segments = 8
	var shin: MeshInstance3D = MeshInstance3D.new()
	shin.mesh = shin_mesh
	shin.material_override = cloth_mat
	shin.position = Vector3(0.0, -0.23, 0.0)
	shin.cast_shadow = shadow_mode
	knee_pivot.add_child(shin)

	_add_box(knee_pivot, Vector3(0.16, 0.13, 0.31), Vector3(0.0, -0.495, -0.07), armor_mat, shadow_mode)
	_add_box(knee_pivot, Vector3(0.175, 0.04, 0.33), Vector3(0.0, -0.545, -0.07), armor_mat, shadow_mode)
	_add_box(knee_pivot, Vector3(0.12, 0.03, 0.06), Vector3(0.0, -0.46, -0.20), accent_mat, shadow_mode)

	return {
		"hip": hip_pivot,
		"knee": knee_pivot,
	}


func _add_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	shadow_mode: GeometryInstance3D.ShadowCastingSetting
) -> MeshInstance3D:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = shadow_mode
	parent.add_child(mi)
	return mi
