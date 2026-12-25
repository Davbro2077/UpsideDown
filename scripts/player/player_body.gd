class_name PlayerBody
extends Node3D

@export var player_path: NodePath

var _player: PlayerController = null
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
	_build_body()


func _process(delta: float) -> void:
	if _player == null:
		return

	var target_crouch: float = 1.0 if _player.is_crouching else 0.0
	_crouch_blend = lerpf(_crouch_blend, target_crouch, clampf(delta * 10.0, 0.0, 1.0))

	var target_move: float = clampf(_player.horizontal_speed_ratio, 0.0, 1.45) if _player.is_grounded else 0.0
	_move_blend = lerpf(_move_blend, target_move, clampf(delta * 10.0, 0.0, 1.0))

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
		# Airborne leg tuck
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

	# Hip root holds visible legs and lower torso shifted slightly back to avoid clipping the camera.
	_hip_root = Node3D.new()
	_hip_root.name = "HipRoot"
	_hip_root.position = Vector3(0.0, 1.08, 0.06)
	add_child(_hip_root)

	# Visible lower torso & tactical vest (kept below eye_y - 0.38 so pitch -85 never clips).
	_torso_pivot = Node3D.new()
	_torso_pivot.name = "TorsoPivot"
	_torso_pivot.position = Vector3(0.0, 0.04, 0.10)
	_hip_root.add_child(_torso_pivot)

	# Pelvis & leather belt with pouches
	_add_box(_torso_pivot, Vector3(0.46, 0.18, 0.28), Vector3(0.0, 0.0, 0.0), cloth_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.50, 0.08, 0.32), Vector3(0.0, 0.08, 0.0), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.11, 0.11, 0.07), Vector3(-0.18, 0.08, -0.17), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.11, 0.11, 0.07), Vector3(0.18, 0.08, -0.17), belt_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.09, 0.06, 0.04), Vector3(0.0, 0.08, -0.17), accent_mat, shadow_mode_on)

	# Tactical vest & abdomen (top reaches ~1.66 m local)
	_add_box(_torso_pivot, Vector3(0.46, 0.44, 0.29), Vector3(0.0, 0.34, 0.0), cloth_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.50, 0.32, 0.33), Vector3(0.0, 0.36, 0.0), armor_mat, shadow_mode_on)
	_add_box(_torso_pivot, Vector3(0.18, 0.04, 0.03), Vector3(0.0, 0.44, -0.17), accent_mat, shadow_mode_on)

	# Legs
	var left_leg: Dictionary = _build_leg(_hip_root, Vector3(-0.17, 0.0, 0.0), cloth_mat, armor_mat, accent_mat, shadow_mode_on)
	_left_hip = left_leg["hip"] as Node3D
	_left_knee = left_leg["knee"] as Node3D

	var right_leg: Dictionary = _build_leg(_hip_root, Vector3(0.17, 0.0, 0.0), cloth_mat, armor_mat, accent_mat, shadow_mode_on)
	_right_hip = right_leg["hip"] as Node3D
	_right_knee = right_leg["knee"] as Node3D

	# Upper chest, shoulders, helmet, and arm silhouettes (cast full shadow on ground without blocking camera).
	_shadow_upper = Node3D.new()
	_shadow_upper.name = "ShadowUpperBody"
	_shadow_upper.position = Vector3(0.0, 1.66, 0.08)
	add_child(_shadow_upper)

	_add_box(_shadow_upper, Vector3(0.58, 0.36, 0.34), Vector3(0.0, 0.14, 0.0), armor_mat, shadow_mode_only)
	_add_box(_shadow_upper, Vector3(0.16, 0.16, 0.16), Vector3(0.0, 0.36, 0.0), cloth_mat, shadow_mode_only)
	# Tactical helmet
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
	# Shadow shoulders/arms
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

	# Upper thigh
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

	# Knee pad
	_add_box(knee_pivot, Vector3(0.16, 0.14, 0.10), Vector3(0.0, 0.0, -0.08), armor_mat, shadow_mode)

	# Lower shin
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

	# Tactical boot (angled forward along -Z so feet are clearly readable when looking down)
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
