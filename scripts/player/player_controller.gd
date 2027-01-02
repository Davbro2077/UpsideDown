class_name PlayerController
extends CharacterBody3D

signal landed(impact_speed: float)
signal jumped
signal stepped
signal aim_toggled(is_aiming: bool)
signal overcharge_changed(remaining: float)
signal water_stepped
signal water_splashed(world_pos: Vector3, up_dir: Vector3, intensity: float)
signal health_changed(current: float, maximum: float)
signal shield_changed(current: float, maximum: float)
signal shield_broken
signal shield_recharged
signal player_damaged(amount: float)
signal player_died
signal slide_started
signal gravity_slam_landed(world_pos: Vector3, up_dir: Vector3, intensity: float)
signal grapple_fired(anchor_pos: Vector3)
signal mantle_started
signal mantle_finished

const SLIDE_DURATION: float = 1.30
const SLIDE_COOLDOWN: float = 1.45
const SLIDE_EYE_Y: float = 1.02
const SLIDE_BURST_TIME: float = 0.36
const GRAPPLE_MAX_DIST: float = 64.0
const GRAPPLE_COOLDOWN: float = 2.4
const GRAPPLE_PULL_SPEED: float = 30.0
const GRAPPLE_ARRIVAL_DIST: float = 0.55
const GRAPPLE_SAFETY_MAX_TIME: float = 6.0
const CAPSULE_RADIUS: float = 0.44
const MANTLE_DURATION: float = 0.46
const MANTLE_COOLDOWN: float = 0.24
const MANTLE_MIN_HEIGHT: float = 0.72
const MANTLE_MAX_HEIGHT: float = 2.75
const MANTLE_REACH_DIST: float = 1.08
const SHIELD_REGEN_DELAY: float = 3.0
const SHIELD_BROKEN_DELAY: float = 5.2
const SHIELD_REGEN_RATE: float = 28.0
const MANTLE_FAN_ANGLES: PackedFloat32Array = [0.0, -0.4712389, 0.4712389]
const MANTLE_PROBE_HEIGHTS: PackedFloat32Array = [1.85, 2.30, 1.35, 0.85]
const MANTLE_CREST_DEPTHS: PackedFloat32Array = [0.16, 0.30, 0.48]
const MANTLE_LAND_DEPTHS: PackedFloat32Array = [0.85, 0.60, 1.25]

@export var hollow_sphere_path: NodePath
@export var max_hp: float = 100.0
@export var max_shield: float = 50.0
@export var walk_speed: float = 9.5
@export var sprint_speed: float = 15.8
@export var crouch_speed: float = 5.6
@export var standing_height: float = 2.35
@export var crouch_height: float = 1.50
@export var standing_eye_y: float = 2.12
@export var crouch_eye_y: float = 1.32
@export var ground_accel: float = 14.0
@export var air_accel: float = 4.5
@export var gravity: float = 22.0
@export var jump_velocity: float = 13.72
@export var mouse_sensitivity: float = 0.0028
@export var ads_fov: float = 54.0
@export var ads_sensitivity_scale: float = 0.55
@export var ads_walk_speed_scale: float = 0.72
@export var align_speed: float = 18.0
@export var coyote_time: float = 0.14
@export var jump_buffer_time: float = 0.14
@export var min_radius_from_center: float = 6.0
@export var max_vertical_speed: float = 55.0
@export var spawn_height_offset: float = 0.25
@export var max_step_up_height: float = 0.30

@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D
@onready var _collision_shape: CollisionShape3D = $CollisionShape3D
@onready var _player_body: Node3D = get_node_or_null("PlayerBody") as Node3D

var horizontal_speed_ratio: float = 0.0
var vertical_velocity_local: float = 0.0
var is_grounded: bool = false
var is_sprinting: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var slide_blend: float = 0.0
var is_in_water: bool = false
var water_submerged_depth: float = 0.0
var is_aiming: bool = false
var ads_allowed: bool = true
var is_weapon_reloading: bool = false
var ads_blend: float = 0.0
var custom_ads_fov: float = 54.0
var overcharge_timer: float = 0.0
var current_hp: float = 100.0
var current_shield: float = 50.0
var is_shield_broken: bool = false
var is_dead: bool = false
var spawn_shield_timer: float = 0.0
var walk_cycle_phase: float = 0.0
var last_mouse_delta: Vector2 = Vector2.ZERO

var _sphere_center: Vector3 = Vector3.ZERO
var _hollow_sphere: HollowSphere = null
var _pitch: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _step_timer: float = 0.25
var _current_height: float = 2.35
var _current_eye_y: float = 2.12
var _step_cam_offset: Vector3 = Vector3.ZERO
var _step_up_cooldown: float = 0.0
var _death_cam_blend: float = 0.0
var _hurt_cooldown: float = 0.0
var _regen_delay: float = 0.0
var _shield_regen_delay: float = 0.0
var _slide_timer: float = 0.0
var _slide_cooldown_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _slide_speed: float = 0.0
var _was_crouch_pressed: bool = false
var _sprint_toggled: bool = false
var _was_sprint_key_down: bool = false
var _awaiting_grapple_landing: bool = false
var _held_crouch_in_grapple: bool = false
var _post_grapple_ground_window: float = 0.0
var _grapple_slide_buffer: float = 0.0
var _last_grapple_tangent_dir: Vector3 = Vector3.ZERO
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0
var _recoil_pitch_kick: float = 0.0
var _recoil_pitch_target: float = 0.0
var _recoil_yaw_kick: float = 0.0
var _recoil_yaw_target: float = 0.0
var _recoil_fov_kick: float = 0.0
var _recoil_roll_kick: float = 0.0
var _recoil_climb_recoverable: float = 0.0
var _recoil_recover_delay: float = 0.0
var _is_slamming: bool = false
var _is_grappling: bool = false
var _grapple_point: Vector3 = Vector3.ZERO
var _grapple_pull_target: Vector3 = Vector3.ZERO
var _grapple_hit_normal: Vector3 = Vector3.UP
var _grapple_slide_normal: Vector3 = Vector3.ZERO
var _grapple_window_timer: float = 0.0
var _grapple_window_origin: Vector3 = Vector3.ZERO
var _grapple_axis_to_pt: Vector3 = Vector3.ZERO
var _grapple_axis_dist: float = 0.0
var _grapple_timer: float = 0.0
var _grapple_cooldown_timer: float = 0.0
var _grapple_beam: MeshInstance3D = null
var _grapple_core_beam: MeshInstance3D = null
var _grapple_claw: Node3D = null
var _grapple_flight_age: float = 0.0
var _grapple_stall_timer: float = 0.0
var _grapple_contact_timer: float = 0.0
var _grapple_prev_pos: Vector3 = Vector3.ZERO
var _is_mantling: bool = false
var _mantle_elapsed: float = 0.0
var _mantle_cooldown_timer: float = 0.0
var _mantle_start_pos: Vector3 = Vector3.ZERO
var _mantle_apex_pos: Vector3 = Vector3.ZERO
var _mantle_end_pos: Vector3 = Vector3.ZERO
var _mantle_ledge_point: Vector3 = Vector3.ZERO
var _mantle_inward_dir: Vector3 = Vector3.ZERO
var _mantle_end_crouched: bool = false
var _viewmodel_ref: Node3D = null
var _phys_prev_pos: Vector3 = Vector3.ZERO
var _phys_curr_pos: Vector3 = Vector3.ZERO
var _phys_prev_eye_local: Vector3 = Vector3.ZERO
var _phys_curr_eye_local: Vector3 = Vector3.ZERO
var _gs_ref: Node = null
var _nm_ref: Node = null
var _self_exclude_rids: Array[RID] = []
var _stand_ray_query: PhysicsRayQueryParameters3D = null
var _step_ray_query: PhysicsRayQueryParameters3D = null
var _step_motion_params: PhysicsTestMotionParameters3D = null
var _step_motion_result: PhysicsTestMotionResult3D = null
var _grapple_ray_query: PhysicsRayQueryParameters3D = null
var _mantle_ray_query: PhysicsRayQueryParameters3D = null
var _mantle_shape_query: PhysicsShapeQueryParameters3D = null
var _mantle_vault_cap: CapsuleShape3D = null
var _mantle_stand_cap: CapsuleShape3D = null


static func _exp_smooth(rate: float, dt: float) -> float:
	return clampf(1.0 - exp(-rate * dt), 0.0, 1.0)


func _commit_physics_render_target() -> void:
	_phys_curr_pos = global_position
	_phys_curr_eye_local = Vector3(0.0, _current_eye_y, 0.0) + _step_cam_offset


func _snap_render_interpolation() -> void:
	_phys_curr_pos = global_position
	_phys_prev_pos = _phys_curr_pos
	_phys_curr_eye_local = Vector3(0.0, _current_eye_y, 0.0) + _step_cam_offset
	_phys_prev_eye_local = _phys_curr_eye_local
	if _camera_pivot != null:
		_camera_pivot.global_position = _phys_curr_pos + global_transform.basis * _phys_curr_eye_local
		_camera_pivot.rotation.x = _pitch
	if _player_body != null:
		_player_body.global_position = _phys_curr_pos


func _ready() -> void:
	# Run camera/body interpolation before WeaponShooter (-8) and FPSViewmodel (-5).
	process_priority = -10
	Input.set_use_accumulated_input(false)
	_gs_ref = get_node_or_null("/root/GameSettings")
	_nm_ref = get_node_or_null("/root/NetworkManager")
	_self_exclude_rids = [get_rid()]
	_stand_ray_query = PhysicsRayQueryParameters3D.new()
	_stand_ray_query.collision_mask = 1 | 2
	_stand_ray_query.exclude = _self_exclude_rids
	_step_ray_query = PhysicsRayQueryParameters3D.new()
	_step_ray_query.collision_mask = 1 | 2
	_step_ray_query.exclude = _self_exclude_rids
	_step_motion_params = PhysicsTestMotionParameters3D.new()
	_step_motion_result = PhysicsTestMotionResult3D.new()
	_grapple_ray_query = PhysicsRayQueryParameters3D.new()
	_grapple_ray_query.collision_mask = 1 | 2 | 8
	_grapple_ray_query.exclude = _self_exclude_rids
	_mantle_ray_query = PhysicsRayQueryParameters3D.new()
	_mantle_ray_query.collision_mask = 1 | 2
	_mantle_ray_query.exclude = _self_exclude_rids
	_mantle_vault_cap = CapsuleShape3D.new()
	_mantle_vault_cap.radius = 0.36
	_mantle_vault_cap.height = 1.32
	_mantle_stand_cap = CapsuleShape3D.new()
	_mantle_stand_cap.radius = 0.40
	_mantle_stand_cap.height = standing_height
	_mantle_shape_query = PhysicsShapeQueryParameters3D.new()
	_mantle_shape_query.collision_mask = 1 | 2
	_mantle_shape_query.exclude = _self_exclude_rids
	collision_layer = 4
	collision_mask = 27
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	_current_height = standing_height
	_current_eye_y = standing_eye_y
	_step_cam_offset = Vector3.ZERO
	_step_up_cooldown = 0.0
	current_hp = max_hp
	current_shield = max_shield
	is_shield_broken = false
	_shield_regen_delay = 0.0
	is_dead = false
	_apply_height(standing_height, standing_eye_y)

	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	_hollow_sphere = hollow_sphere
	if hollow_sphere != null:
		_sphere_center = hollow_sphere.global_position
		var spawn_dir: Vector3 = Vector3.DOWN
		var surface_pos: Vector3 = hollow_sphere.get_surface_point_at(spawn_dir)
		global_position = surface_pos - spawn_dir * spawn_height_offset
	else:
		global_position = Vector3(0.0, -58.0, 0.0)

	var initial_up: Vector3 = (_sphere_center - global_position).normalized()
	up_direction = initial_up
	_align_basis_immediate(initial_up)

	if _camera != null:
		_camera.current = true
	_viewmodel_ref = get_node_or_null("CameraPivot/Camera3D/ViewmodelMount/FPSViewmodel") as Node3D
	_build_grapple_beam()
	_snap_render_interpolation()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health_changed.emit(current_hp, max_hp)
	shield_changed.emit(current_shield, max_shield)


func _build_grapple_beam() -> void:
	var bm: CylinderMesh = CylinderMesh.new()
	bm.top_radius = 0.030
	bm.bottom_radius = 0.030
	bm.height = 1.0
	bm.radial_segments = 6
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.20, 0.92, 1.0, 0.44)
	_grapple_beam = MeshInstance3D.new()
	_grapple_beam.name = "GrappleBeam"
	_grapple_beam.mesh = bm
	_grapple_beam.material_override = mat
	_grapple_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grapple_beam.top_level = true
	_grapple_beam.visible = false
	add_child(_grapple_beam)

	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.011
	cm.bottom_radius = 0.011
	cm.height = 1.0
	cm.radial_segments = 6
	var cmat: StandardMaterial3D = StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.84, 0.98, 1.0, 1.0)
	_grapple_core_beam = MeshInstance3D.new()
	_grapple_core_beam.name = "GrappleBeamCore"
	_grapple_core_beam.mesh = cm
	_grapple_core_beam.material_override = cmat
	_grapple_core_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grapple_core_beam.top_level = true
	_grapple_core_beam.visible = false
	add_child(_grapple_core_beam)

	const CLAW_GLB: String = "res://assets/models/blender/grapple_claw.glb"
	if ResourceLoader.exists(CLAW_GLB):
		var c_packed: PackedScene = load(CLAW_GLB) as PackedScene
		if c_packed != null:
			var claw_node: Node3D = c_packed.instantiate() as Node3D
			if claw_node != null:
				claw_node.name = "GrappleClaw"
				claw_node.top_level = true
				claw_node.visible = false
				_disable_shadows_recursive(claw_node)
				add_child(claw_node)
				_grapple_claw = claw_node


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


func _process(delta: float) -> void:
	if not is_dead:
		var f: float = clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		var render_pos: Vector3 = _phys_prev_pos.lerp(_phys_curr_pos, f)
		var render_eye: Vector3 = _phys_prev_eye_local.lerp(_phys_curr_eye_local, f)
		if _camera_pivot != null:
			_camera_pivot.global_position = render_pos + global_transform.basis * render_eye
			_camera_pivot.rotation.x = _pitch
		if _player_body != null:
			_player_body.global_position = render_pos
		_update_aim_state(delta)
		if not _is_mantling:
			_update_camera_recoil_and_fov(delta)
	else:
		_death_cam_blend = minf(_death_cam_blend + delta / 0.55, 1.0)
		var ease_d: float = 1.0 - pow(1.0 - _death_cam_blend, 2.4)
		if _camera_pivot != null:
			var dead_eye_y: float = lerpf(_phys_curr_eye_local.y, maxf(0.42, _phys_curr_eye_local.y - 0.52), ease_d)
			_camera_pivot.global_position = _phys_curr_pos + global_transform.basis * Vector3(_phys_curr_eye_local.x, dead_eye_y, _phys_curr_eye_local.z)
			_camera_pivot.rotation.x = clampf(_pitch - 0.11 * ease_d, deg_to_rad(-88.0), deg_to_rad(88.0))
		if _camera != null:
			var gs_fov: Variant = _gs_ref.get("fov") if _gs_ref != null else null
			var d_base_fov: float = float(gs_fov) if (gs_fov is float or gs_fov is int) else 80.0
			_camera.rotation.z = lerpf(_camera.rotation.z, deg_to_rad(13.5) * ease_d, clampf(delta * 10.0, 0.0, 1.0))
			_camera.fov = lerpf(_camera.fov, d_base_fov + 6.5 * ease_d, clampf(delta * 8.0, 0.0, 1.0))

	if _grapple_beam == null:
		return
	if not _is_grappling:
		if _grapple_beam.visible:
			_grapple_beam.visible = false
		if _grapple_core_beam != null and _grapple_core_beam.visible:
			_grapple_core_beam.visible = false
		if _grapple_claw != null and _grapple_claw.visible:
			_grapple_claw.visible = false
		return
	_grapple_flight_age += delta
	var start_pos: Vector3
	if _viewmodel_ref != null and _viewmodel_ref.has_method("get_grapple_origin_global_position"):
		start_pos = _viewmodel_ref.call("get_grapple_origin_global_position") as Vector3
	else:
		start_pos = global_position + up_direction * 1.55 - global_transform.basis.x * 0.28
	var vec: Vector3 = _grapple_point - start_pos
	var len_v: float = vec.length()
	if len_v < 0.1:
		_grapple_beam.visible = false
		if _grapple_core_beam != null:
			_grapple_core_beam.visible = false
		if _grapple_claw != null:
			_grapple_claw.visible = false
		return
	var up_v: Vector3 = vec / len_v
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up_v.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var fwd_v: Vector3 = ref_axis.cross(up_v).normalized()
	var right_v: Vector3 = up_v.cross(fwd_v).normalized()
	var beam_xf: Transform3D = Transform3D(Basis(right_v, up_v * len_v, fwd_v), (start_pos + _grapple_point) * 0.5)
	_grapple_beam.visible = true
	_grapple_beam.global_transform = beam_xf
	if _grapple_core_beam != null:
		_grapple_core_beam.visible = true
		_grapple_core_beam.global_transform = beam_xf
	if _grapple_claw != null:
		_grapple_claw.visible = true
		var fly_t: float = clampf(_grapple_flight_age / 0.12, 0.0, 1.0)
		var claw_pos: Vector3 = start_pos.lerp(_grapple_point, fly_t)
		var spin: float = (1.0 - fly_t) * TAU * 1.5
		var claw_basis: Basis = Basis(right_v, up_v, fwd_v).rotated(up_v, spin)
		_grapple_claw.global_transform = Transform3D(claw_basis, claw_pos - up_v * 0.18)


func is_grappling() -> bool:
	return _is_grappling


func is_mantling() -> bool:
	return _is_mantling


func get_mantle_progress() -> float:
	if not _is_mantling:
		return 0.0
	return clampf(_mantle_elapsed / MANTLE_DURATION, 0.0, 1.0)


func get_mantle_ledge_point() -> Vector3:
	return _mantle_ledge_point


func _reset_mantle_state() -> void:
	_is_mantling = false
	_mantle_elapsed = 0.0
	_mantle_cooldown_timer = 0.0
	_mantle_end_crouched = false


func get_grapple_point() -> Vector3:
	return _grapple_point


func get_grapple_cooldown_ratio() -> float:
	return clampf(1.0 - _grapple_cooldown_timer / GRAPPLE_COOLDOWN, 0.0, 1.0)


func get_grapple_cooldown_remaining() -> float:
	return _grapple_cooldown_timer


func try_grapple() -> bool:
	if is_dead or _camera == null:
		return false
	if _is_grappling:
		return false
	if _grapple_cooldown_timer > 0.0:
		return false

	var origin: Vector3 = _camera.global_position
	var fwd: Vector3 = -_camera.global_transform.basis.z.normalized()
	_grapple_ray_query.collision_mask = 1 | 2 | 8
	_grapple_ray_query.exclude = _self_exclude_rids
	_grapple_ray_query.from = origin
	_grapple_ray_query.to = origin + fwd * GRAPPLE_MAX_DIST
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_grapple_ray_query)
	if hit.is_empty():
		return false
	var target_pt: Vector3 = hit["position"] as Vector3
	if origin.distance_to(target_pt) < 4.5:
		return false

	# Safe anchor standoff so the capsule stops cleanly outside walls instead of wedging inside.
	var hit_n: Vector3 = (hit["normal"] as Vector3).normalized()
	var up_at_pt: Vector3 = (_sphere_center - target_pt).normalized()
	var standoff: Vector3 = hit_n * (CAPSULE_RADIUS + 0.18)
	if absf(hit_n.dot(up_at_pt)) < 0.55:
		standoff += up_at_pt * 0.26
	var pull_target: Vector3 = target_pt + standoff
	_grapple_ray_query.collision_mask = 1 | 2
	_grapple_ray_query.from = target_pt + hit_n * 0.05
	_grapple_ray_query.to = pull_target
	var hit_back: Dictionary = get_world_3d().direct_space_state.intersect_ray(_grapple_ray_query)
	if not hit_back.is_empty():
		var back_dir: Vector3 = standoff.normalized() if standoff.length_squared() > 0.0001 else hit_n
		pull_target = (hit_back["position"] as Vector3) - back_dir * 0.15

	_is_grappling = true
	_is_slamming = false
	is_sliding = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	_grapple_point = target_pt
	_grapple_pull_target = pull_target
	_grapple_hit_normal = hit_n
	_grapple_slide_normal = Vector3.ZERO
	_grapple_window_timer = 0.0
	_grapple_window_origin = global_position
	_grapple_timer = GRAPPLE_SAFETY_MAX_TIME
	_grapple_flight_age = 0.0
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
	_grapple_prev_pos = global_position
	_grapple_cooldown_timer = GRAPPLE_COOLDOWN
	_awaiting_grapple_landing = true
	_held_crouch_in_grapple = false
	_post_grapple_ground_window = 0.0
	_grapple_slide_buffer = 0.0
	grapple_fired.emit(_grapple_point)
	return true


func launch_from_geyser(geyser_up: Vector3, launch_speed_val: float = 47.25) -> void:
	if is_dead:
		return
	if _is_grappling and global_position.distance_to(_grapple_point) > 3.2:
		return
	_reset_mantle_state()
	is_sliding = false
	_is_grappling = false
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
	_is_slamming = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	_coyote_timer = 0.0
	var up_n: Vector3 = geyser_up.normalized()
	var h_vel: Vector3 = velocity - up_n * velocity.dot(up_n)
	if h_vel.length() < 8.5 and _camera != null:
		var look_h: Vector3 = -_camera.global_transform.basis.z
		look_h -= up_n * look_h.dot(up_n)
		if look_h.length_squared() > 0.001:
			h_vel = look_h.normalized() * 8.5
	else:
		h_vel *= 1.28
	velocity = h_vel + up_n * maxf(launch_speed_val, velocity.dot(up_n))
	add_camera_shake(0.24)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
			return

	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_Q and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			try_grapple()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		last_mouse_delta += mm.relative
		var gs_scale: float = 1.0
		if _gs_ref != null:
			gs_scale = float(_gs_ref.get("mouse_sensitivity_scale"))
		var sens: float = mouse_sensitivity * gs_scale * lerpf(1.0, get_effective_ads_sensitivity_scale(), ads_blend)
		rotate_object_local(Vector3.UP, -mm.relative.x * sens)
		if mm.relative.y > 0.0 and _recoil_climb_recoverable > 0.0:
			_recoil_climb_recoverable = maxf(_recoil_climb_recoverable - mm.relative.y * sens, 0.0)
		_pitch = clampf(
			_pitch - mm.relative.y * sens,
			deg_to_rad(-85.0),
			deg_to_rad(85.0)
		)
		if _camera_pivot != null:
			_camera_pivot.rotation.x = _pitch


func _update_aim_state(delta: float) -> void:
	var want_aim: bool = ads_allowed and (not _is_grappling) and (not is_weapon_reloading) and Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if want_aim != is_aiming:
		is_aiming = want_aim
		aim_toggled.emit(is_aiming)
	ads_blend = lerpf(ads_blend, 1.0 if is_aiming else 0.0, _exp_smooth(14.0, delta))


func _update_camera_recoil_and_fov(delta: float) -> void:
	if _recoil_recover_delay > 0.0:
		_recoil_recover_delay = maxf(_recoil_recover_delay - delta, 0.0)
	elif _recoil_climb_recoverable > 0.0001:
		var rec_step: float = minf(_recoil_climb_recoverable, _recoil_climb_recoverable * _exp_smooth(7.5, delta) + deg_to_rad(0.4) * delta)
		_recoil_climb_recoverable -= rec_step
		_pitch = clampf(_pitch - rec_step, deg_to_rad(-85.0), deg_to_rad(85.0))
		if _camera_pivot != null:
			_camera_pivot.rotation.x = _pitch
	_recoil_pitch_target = lerpf(_recoil_pitch_target, 0.0, _exp_smooth(11.5, delta))
	_recoil_pitch_kick = lerpf(_recoil_pitch_kick, _recoil_pitch_target, _exp_smooth(38.0, delta))
	_recoil_yaw_target = lerpf(_recoil_yaw_target, 0.0, _exp_smooth(12.0, delta))
	_recoil_yaw_kick = lerpf(_recoil_yaw_kick, _recoil_yaw_target, _exp_smooth(36.0, delta))
	_recoil_fov_kick = lerpf(_recoil_fov_kick, 0.0, _exp_smooth(10.5, delta))
	_recoil_roll_kick = lerpf(_recoil_roll_kick, 0.0, _exp_smooth(13.0, delta))

	if _camera != null:
		var hip_fov: float = 92.0 if _is_grappling else (87.0 if (is_sprinting and horizontal_speed_ratio > 0.8) else 80.0)
		if not _is_grappling:
			hip_fov = lerpf(hip_fov, 93.0, slide_blend)
		var target_fov: float = lerpf(hip_fov, custom_ads_fov, ads_blend) + _recoil_fov_kick
		var fov_rate: float = 18.0 if _recoil_fov_kick > 0.05 else (10.0 if _is_grappling else 12.0)
		_camera.fov = lerpf(_camera.fov, target_fov, _exp_smooth(fov_rate, delta))
		if _is_grappling:
			_camera.h_offset = 0.0
			_camera.v_offset = 0.0
			_camera.rotation.x = _recoil_pitch_kick
			_camera.rotation.y = _recoil_yaw_kick
			_camera.rotation.z = _recoil_roll_kick
		else:
			_shake_time += delta * 34.0
			_shake_trauma = maxf(_shake_trauma - delta * 2.8, 0.0)
			var shake_mag: float = _shake_trauma * _shake_trauma
			_camera.h_offset = sin(_shake_time * 1.7) * 0.055 * shake_mag
			_camera.v_offset = cos(_shake_time * 2.3) * 0.045 * shake_mag
			_camera.rotation.x = _recoil_pitch_kick
			_camera.rotation.y = _recoil_yaw_kick
			_camera.rotation.z = deg_to_rad(-4.2) * slide_blend * (1.0 - ads_blend * 0.6) + sin(_shake_time * 1.9) * 0.025 * shake_mag + _recoil_roll_kick


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_phys_prev_pos = _phys_curr_pos
	_phys_prev_eye_local = _phys_curr_eye_local

	if _hurt_cooldown > 0.0:
		_hurt_cooldown = maxf(_hurt_cooldown - delta, 0.0)
	if spawn_shield_timer > 0.0:
		spawn_shield_timer = maxf(spawn_shield_timer - delta, 0.0)
	if not _is_online_session():
		if _shield_regen_delay > 0.0:
			_shield_regen_delay = maxf(_shield_regen_delay - delta, 0.0)
		elif current_shield < max_shield:
			if is_shield_broken:
				is_shield_broken = false
				shield_recharged.emit()
			current_shield = minf(max_shield, current_shield + SHIELD_REGEN_RATE * delta)
			shield_changed.emit(current_shield, max_shield)
		if _regen_delay > 0.0:
			_regen_delay = maxf(_regen_delay - delta, 0.0)
		elif current_hp < max_hp:
			current_hp = minf(max_hp, current_hp + 12.0 * delta)
			health_changed.emit(current_hp, max_hp)

	var offset: Vector3 = global_position - _sphere_center

	# Guard against reaching or passing through the sphere center singularity.
	if offset.length() < min_radius_from_center:
		var safe_dir: Vector3 = offset.normalized() if offset.length_squared() > 0.0001 else -global_transform.basis.y.normalized()
		global_position = _sphere_center + safe_dir * min_radius_from_center
		offset = global_position - _sphere_center
		var inward_speed: float = velocity.dot(-safe_dir)
		if inward_speed > 0.0:
			velocity += safe_dir * inward_speed

	var target_up: Vector3 = -offset.normalized()
	up_direction = target_up

	_align_basis_smooth(target_up, delta)

	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)

	var vertical_speed: float = velocity.dot(target_up)
	var horizontal_vel: Vector3 = velocity - target_up * vertical_speed

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var raw_move: Vector3 = global_transform.basis.x * input_vec.x + global_transform.basis.z * input_vec.y
	var wish_dir: Vector3 = raw_move - target_up * raw_move.dot(target_up)
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var want_crouch: bool = Input.is_action_pressed("crouch") or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)
	var crouch_just_pressed: bool = want_crouch and not _was_crouch_pressed
	_was_crouch_pressed = want_crouch
	_slide_cooldown_timer = maxf(_slide_cooldown_timer - delta, 0.0)
	_grapple_cooldown_timer = maxf(_grapple_cooldown_timer - delta, 0.0)
	_grapple_slide_buffer = maxf(_grapple_slide_buffer - delta, 0.0)
	_mantle_cooldown_timer = maxf(_mantle_cooldown_timer - delta, 0.0)
	_step_up_cooldown = maxf(_step_up_cooldown - delta, 0.0)

	if _is_mantling:
		_update_mantle(delta, target_up)
		_commit_physics_render_target()
		return

	# Sprint evaluation: hold vs toggle mode from GameSettings.
	var toggle_mode: bool = false
	if _gs_ref != null:
		toggle_mode = bool(_gs_ref.get("sprint_toggle_mode"))
	var sprint_raw_down: bool = Input.is_action_pressed("sprint")
	var sprint_just_pressed: bool = sprint_raw_down and not _was_sprint_key_down
	_was_sprint_key_down = sprint_raw_down
	if toggle_mode:
		if sprint_just_pressed:
			_sprint_toggled = not _sprint_toggled
		if (input_vec.length_squared() < 0.04 and not sprint_raw_down) or input_vec.y > 0.25:
			_sprint_toggled = false
	else:
		_sprint_toggled = false
	var want_sprint: bool = _sprint_toggled if toggle_mode else sprint_raw_down

	# Gravity Slam activation when high above the sphere interior wall.
	var radial_dir_cur: Vector3 = offset.normalized()
	var cur_alt: float = 0.0
	if _hollow_sphere != null:
		cur_alt = maxf(0.0, _hollow_sphere.get_surface_radius_at(radial_dir_cur) - offset.length())

	# Track grapple landing window and pre-held crouch buffer for instant post-grapple slide.
	if _is_grappling:
		if want_crouch:
			_held_crouch_in_grapple = true
			_grapple_slide_buffer = 0.45
	else:
		if _awaiting_grapple_landing:
			if is_on_floor():
				_awaiting_grapple_landing = false
				_post_grapple_ground_window = 0.45
			elif crouch_just_pressed and cur_alt < 5.5:
				_grapple_slide_buffer = 0.45
			elif want_crouch and _held_crouch_in_grapple:
				_grapple_slide_buffer = 0.45
		elif _post_grapple_ground_window > 0.0:
			_post_grapple_ground_window = maxf(_post_grapple_ground_window - delta, 0.0)
			if not is_on_floor() and _post_grapple_ground_window <= 0.0:
				_held_crouch_in_grapple = false

	var slam_alt_min: float = 5.8 if _awaiting_grapple_landing else 4.85
	if not _is_slamming and not _is_grappling and not _held_crouch_in_grapple and not is_on_floor() and crouch_just_pressed and cur_alt >= slam_alt_min:
		_is_slamming = true
		_is_grappling = false
		_awaiting_grapple_landing = false
		_post_grapple_ground_window = 0.0
		_grapple_slide_buffer = 0.0
		is_sliding = false
		vertical_speed = -33.0
		_slide_timer = 0.0
		_slide_speed = 0.0

	if not is_sliding and not _is_grappling and is_on_floor():
		var in_grapple_land_window: bool = (_post_grapple_ground_window > 0.0)
		var want_grapple_slide: bool = in_grapple_land_window and (want_crouch or crouch_just_pressed or _grapple_slide_buffer > 0.0)
		if want_grapple_slide:
			var s_dir: Vector3 = Vector3.ZERO
			if horizontal_vel.length() >= 4.0:
				s_dir = horizontal_vel.normalized()
			elif wish_dir.length_squared() > 0.01:
				s_dir = wish_dir
			elif _last_grapple_tangent_dir.length_squared() > 0.01:
				s_dir = _last_grapple_tangent_dir
			else:
				var fwd_proj: Vector3 = -global_transform.basis.z - target_up * (-global_transform.basis.z).dot(target_up)
				s_dir = fwd_proj.normalized() if fwd_proj.length_squared() > 0.0001 else global_transform.basis.z
			_start_slide(s_dir, maxf(horizontal_vel.length(), sprint_speed))
		elif crouch_just_pressed and _slide_cooldown_timer <= 0.0 and (want_sprint or horizontal_speed_ratio > 1.05) and horizontal_vel.length() > 4.5:
			_start_slide(horizontal_vel.normalized(), horizontal_vel.length())
	elif is_sliding:
		_slide_timer -= delta
		var elapsed_check: float = SLIDE_DURATION - _slide_timer
		var stalled_out: bool = elapsed_check > SLIDE_BURST_TIME and _slide_speed < crouch_speed * 0.95
		var manual_brake: bool = elapsed_check > 0.30 and input_vec.y > 0.60
		if _slide_timer <= 0.0 or stalled_out or manual_brake:
			is_sliding = false
			_slide_speed = 0.0

	if want_crouch and not is_sliding and is_on_floor():
		_sprint_toggled = false

	if want_crouch or is_sliding:
		is_crouching = true
	elif is_crouching and _can_stand_up(target_up):
		is_crouching = false

	var blend_rate: float = 10.5 if is_sliding else 6.2
	slide_blend = lerpf(slide_blend, 1.0 if is_sliding else 0.0, clampf(delta * blend_rate, 0.0, 1.0))

	var target_h: float = crouch_height if is_crouching else standing_height
	var target_eye: float = SLIDE_EYE_Y if is_sliding else (crouch_eye_y if is_crouching else standing_eye_y)
	_current_height = lerpf(_current_height, target_h, clampf(delta * 11.0, 0.0, 1.0))
	var eye_rate: float = 11.5 if is_sliding else 8.2
	_current_eye_y = lerpf(_current_eye_y, target_eye, clampf(delta * eye_rate, 0.0, 1.0))
	_step_cam_offset = _step_cam_offset.lerp(Vector3.ZERO, clampf(delta * 12.0, 0.0, 1.0))
	if _step_cam_offset.length_squared() < 0.000001:
		_step_cam_offset = Vector3.ZERO
	_apply_height(_current_height, _current_eye_y)

	var sprinting: bool = (not is_crouching) and (not is_sliding) and (not is_aiming) and want_sprint and wish_dir.length_squared() > 0.0001
	is_sprinting = sprinting
	var speed: float = crouch_speed if is_crouching else (sprint_speed if sprinting else walk_speed)
	if is_aiming:
		speed *= ads_walk_speed_scale
	if overcharge_timer > 0.0:
		overcharge_timer = maxf(overcharge_timer - delta, 0.0)
		speed *= 1.20
		overcharge_changed.emit(overcharge_timer)

	var was_in_water: bool = is_in_water
	var radial_dir: Vector3 = offset.normalized()
	if _hollow_sphere != null:
		var water_r: float = _hollow_sphere.get_water_radius()
		if _hollow_sphere.is_underwater_at(radial_dir, 0.05):
			water_submerged_depth = maxf(0.0, offset.length() - water_r)
			is_in_water = water_submerged_depth > 0.06
		else:
			water_submerged_depth = 0.0
			is_in_water = false
		if is_in_water:
			speed *= lerpf(1.0, 0.74, clampf(water_submerged_depth / 0.85, 0.0, 1.0))
			if not was_in_water:
				water_splashed.emit(_sphere_center + radial_dir * water_r, target_up, 0.85)
	if is_sliding:
		var proj_slide: Vector3 = _slide_dir - target_up * _slide_dir.dot(target_up)
		if proj_slide.length_squared() > 0.0001:
			_slide_dir = proj_slide.normalized()
		if wish_dir.length_squared() > 0.0001:
			var lateral_wish: Vector3 = wish_dir - _slide_dir * wish_dir.dot(_slide_dir)
			var steered: Vector3 = _slide_dir + lateral_wish * (0.78 * delta)
			steered -= target_up * steered.dot(target_up)
			if steered.length_squared() > 0.0001:
				_slide_dir = steered.normalized()
		var elapsed_slide: float = SLIDE_DURATION - _slide_timer
		var slope_accel: float = 0.0
		if is_on_floor():
			var floor_n: Vector3 = get_floor_normal()
			var grav_vec: Vector3 = -target_up * gravity
			var downhill_vec: Vector3 = grav_vec - floor_n * grav_vec.dot(floor_n)
			slope_accel = downhill_vec.dot(_slide_dir) * 0.85
		var glide_t: float = clampf((elapsed_slide - SLIDE_BURST_TIME) / maxf(SLIDE_DURATION - SLIDE_BURST_TIME, 0.01), 0.0, 1.0)
		var friction: float = 2.0 if elapsed_slide < SLIDE_BURST_TIME else lerpf(4.2, 12.8, glide_t * glide_t)
		if is_in_water:
			friction += 7.5
		_slide_speed = clampf(_slide_speed + (slope_accel - friction) * delta, 0.0, 34.0)
		if is_on_floor() and get_real_velocity().length() < 2.2 and elapsed_slide > 0.22:
			_slide_speed = minf(_slide_speed, 3.0)
		horizontal_vel = horizontal_vel.lerp(_slide_dir * _slide_speed, clampf(delta * 9.5, 0.0, 1.0))
	else:
		var cur_h_spd: float = horizontal_vel.length()
		var moving_with_momentum: bool = (
			cur_h_spd > speed + 0.4
			and wish_dir.length_squared() > 0.01
			and wish_dir.dot(horizontal_vel / cur_h_spd) > 0.25
		)
		if moving_with_momentum:
			var coast_accel: float = 5.0 if is_on_floor() else 1.35
			var steer_rate: float = 5.5 if is_on_floor() else 2.2
			var steered_dir: Vector3 = (horizontal_vel / cur_h_spd).lerp(wish_dir, clampf(delta * steer_rate, 0.0, 1.0)).normalized()
			var next_spd: float = move_toward(cur_h_spd, speed, coast_accel * delta)
			horizontal_vel = steered_dir * next_spd
		else:
			var accel: float = ground_accel if is_on_floor() else air_accel
			horizontal_vel = horizontal_vel.lerp(wish_dir * speed, clampf(accel * delta, 0.0, 1.0))

	if not _is_grappling and _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		vertical_speed = jump_velocity
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		if is_sliding:
			horizontal_vel = _slide_dir * maxf(_slide_speed * 0.96, horizontal_vel.length())
		is_sliding = false
		_slide_timer = 0.0
		_slide_speed = 0.0
		jumped.emit()
	else:
		if is_on_floor() and vertical_speed < 0.0:
			vertical_speed = -0.8
		else:
			vertical_speed -= gravity * delta

	if _is_grappling:
		_grapple_timer -= delta
		var surf_dist: float = _update_grapple_capsule_dist(_grapple_pull_target, target_up)
		if surf_dist <= GRAPPLE_ARRIVAL_DIST or _grapple_axis_dist < 0.001:
			_finish_grapple()
		else:
			var pull_dir: Vector3 = _grapple_axis_to_pt / _grapple_axis_dist
			# Deflect tangentially along blocking obstacles so the player slides around edges/corners.
			if _grapple_slide_normal.length_squared() > 0.25 and surf_dist > 1.65 and pull_dir.dot(_grapple_slide_normal) < -0.08:
				var deflected: Vector3 = pull_dir - _grapple_slide_normal * pull_dir.dot(_grapple_slide_normal) + target_up * 0.28
				if deflected.length_squared() > 0.01:
					pull_dir = deflected.normalized()
			var steer_scale: float = clampf((surf_dist - 1.5) / 5.0, 0.0, 1.0)
			var pull_vel: Vector3 = pull_dir * GRAPPLE_PULL_SPEED + wish_dir * (3.5 * steer_scale)
			velocity = velocity.lerp(pull_vel, clampf(delta * 14.0, 0.0, 1.0))
			move_and_slide()
			is_grounded = is_on_floor()
			vertical_velocity_local = velocity.dot(target_up)
			horizontal_speed_ratio = (velocity - target_up * vertical_velocity_local).length() / maxf(walk_speed, 0.01)

			var surf_dist_after: float = _update_grapple_capsule_dist(_grapple_pull_target, target_up)
			var moved: float = global_position.distance_to(_grapple_prev_pos)
			_grapple_prev_pos = global_position

			if surf_dist_after <= GRAPPLE_ARRIVAL_DIST:
				_finish_grapple()
				_commit_physics_render_target()
				return

			var hitting_target_side: bool = false
			var new_slide_n: Vector3 = Vector3.ZERO
			var col_cnt: int = get_slide_collision_count()
			for ci: int in range(col_cnt):
				var col: KinematicCollision3D = get_slide_collision(ci)
				if col == null:
					continue
				var cn: Vector3 = col.get_normal()
				if surf_dist_after <= 1.55 and cn.dot(-pull_dir) > 0.35:
					hitting_target_side = true
				elif surf_dist_after > 1.45 and cn.dot(-pull_dir) > 0.22:
					new_slide_n = cn
			_grapple_slide_normal = new_slide_n

			# Seamless Grapple -> Mantle vault handoff near roof parapets & ledges.
			if (surf_dist_after <= 2.60 or hitting_target_side) and _mantle_cooldown_timer <= 0.0:
				var to_anc_h: Vector3 = _grapple_point - global_position
				to_anc_h -= target_up * to_anc_h.dot(target_up)
				if to_anc_h.length_squared() > 0.001:
					to_anc_h = to_anc_h.normalized()
					if _try_detect_and_start_mantle(target_up, to_anc_h):
						_is_grappling = false
						_grapple_stall_timer = 0.0
						_grapple_contact_timer = 0.0
						_grapple_slide_normal = Vector3.ZERO
						_grapple_window_timer = 0.0
						_slide_cooldown_timer = 0.0
						_commit_physics_render_target()
						return

			if hitting_target_side:
				_grapple_contact_timer += delta
				if _grapple_contact_timer >= 0.08:
					_finish_grapple()
					_commit_physics_render_target()
					return
			else:
				_grapple_contact_timer = 0.0

			# Rolling 0.18s progress window catches V-corner oscillation stalls immediately.
			_grapple_window_timer += delta
			if _grapple_window_timer >= 0.18:
				if global_position.distance_to(_grapple_window_origin) < 0.36:
					_finish_grapple()
					_commit_physics_render_target()
					return
				_grapple_window_timer = 0.0
				_grapple_window_origin = global_position

			if moved < delta * 2.2:
				_grapple_stall_timer += delta
			else:
				_grapple_stall_timer = maxf(_grapple_stall_timer - delta * 2.5, 0.0)
			if _grapple_stall_timer >= 0.22 or _grapple_timer <= 0.0:
				_finish_grapple()
				_commit_physics_render_target()
				return
			_commit_physics_render_target()
			return

	if not _is_grappling and not _is_slamming and not is_on_floor() and _mantle_cooldown_timer <= 0.0 and input_vec.y <= 0.30:
		var allow_catch: bool = (vertical_speed > -26.0) or Input.is_action_pressed("jump") or (input_vec.y < -0.15)
		if allow_catch and _try_detect_and_start_mantle(target_up, wish_dir):
			_commit_physics_render_target()
			return

	if _is_slamming:
		vertical_speed = minf(vertical_speed, -31.0)

	vertical_speed = clampf(vertical_speed, -max_vertical_speed, max_vertical_speed)
	var was_grounded: bool = is_grounded
	var prev_vertical_speed: float = vertical_speed

	var pre_slide_pos: Vector3 = global_position
	velocity = horizontal_vel + target_up * vertical_speed
	move_and_slide()
	if (was_grounded or is_on_floor()) and not _is_slamming and vertical_speed <= 1.5 and _step_up_cooldown <= 0.0:
		_try_auto_step_up(pre_slide_pos, target_up, horizontal_vel, wish_dir, delta)

	is_grounded = is_on_floor()
	vertical_velocity_local = velocity.dot(target_up)
	horizontal_speed_ratio = (velocity - target_up * vertical_velocity_local).length() / maxf(walk_speed, 0.01)
	if is_grounded and not was_grounded and _is_slamming:
		_is_slamming = false
		add_camera_shake(0.38)
		gravity_slam_landed.emit(global_position, target_up, 1.0)
	if is_grounded and not was_grounded and prev_vertical_speed < -2.5:
		landed.emit(absf(prev_vertical_speed))
		if is_in_water and _hollow_sphere != null:
			var l_dir: Vector3 = (global_position - _sphere_center).normalized()
			var water_pos: Vector3 = _sphere_center + l_dir * _hollow_sphere.get_water_radius()
			water_splashed.emit(water_pos, target_up, clampf(absf(prev_vertical_speed) * 0.22, 0.55, 1.6))

	if is_grounded and horizontal_speed_ratio > 0.1:
		walk_cycle_phase += delta * (6.5 + horizontal_speed_ratio * 5.0)

	if is_grounded and horizontal_speed_ratio > 0.25:
		_step_timer -= delta
		if _step_timer <= 0.0:
			if is_in_water and _hollow_sphere != null:
				water_stepped.emit()
				var s_dir: Vector3 = (global_position - _sphere_center).normalized()
				var s_pos: Vector3 = _sphere_center + s_dir * _hollow_sphere.get_water_radius()
				water_splashed.emit(s_pos, target_up, 0.35)
			else:
				stepped.emit()
			if is_crouching:
				_step_timer = 0.56
			elif sprinting:
				_step_timer = 0.28
			else:
				_step_timer = 0.42
	else:
		_step_timer = minf(_step_timer, 0.14)

	_commit_physics_render_target()


func _try_auto_step_up(pre_pos: Vector3, target_up: Vector3, horiz_vel: Vector3, wish_dir: Vector3, delta: float) -> void:
	if max_step_up_height <= 0.005:
		return
	var horiz_speed: float = horiz_vel.length()
	if horiz_speed <= 0.5 or (wish_dir.length_squared() <= 0.005 and not is_sliding):
		return
	var horiz_dir: Vector3 = horiz_vel / horiz_speed
	var expected_h: float = horiz_speed * delta
	if expected_h <= 0.0005:
		return
	var moved_vec: Vector3 = global_position - pre_pos
	var actual_h_vec: Vector3 = moved_vec - target_up * moved_vec.dot(target_up)
	var actual_h: float = actual_h_vec.length()
	if actual_h >= expected_h * 0.85:
		return

	var col_count: int = get_slide_collision_count()
	if col_count <= 0:
		return
	var found_low_contact: bool = false
	var d_contact: float = CAPSULE_RADIUS + 0.06
	for ci: int in range(col_count):
		var col: KinematicCollision3D = get_slide_collision(ci)
		if col == null:
			continue
		var n: Vector3 = col.get_normal()
		if n.dot(horiz_dir) >= -0.12 or n.dot(target_up) >= 0.988:
			continue
		var collider_obj: Object = col.get_collider()
		if collider_obj is CharacterBody3D or collider_obj is AnimatableBody3D:
			continue
		if collider_obj is CollisionObject3D and (((collider_obj as CollisionObject3D).collision_layer) & (1 | 2)) == 0:
			continue
		var c_pos: Vector3 = col.get_position()
		var c_h: float = (c_pos - pre_pos).dot(target_up)
		if c_h > max_step_up_height + 0.14:
			continue
		var cd: float = clampf((c_pos - pre_pos).dot(horiz_dir), 0.04, CAPSULE_RADIUS + 0.06)
		if not found_low_contact or cd < d_contact:
			found_low_contact = true
			d_contact = cd
	if not found_low_contact:
		return

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var self_rid: RID = get_rid()

	# Reject tall obstacles (>= 0.35 m) and thin wall base-moldings with forward clearance rays.
	var fwd_reach: float = d_contact + 0.20
	_step_ray_query.collision_mask = 1 | 2
	_step_ray_query.exclude = _self_exclude_rids
	_step_ray_query.hit_from_inside = false
	for h_idx: int in range(2):
		var h_check: float = (max_step_up_height + 0.05) if h_idx == 0 else minf(_current_height - 0.15, 1.05)
		var rf: Vector3 = pre_pos + target_up * h_check
		_step_ray_query.from = rf
		_step_ray_query.to = rf + horiz_dir * fwd_reach
		if not space.intersect_ray(_step_ray_query).is_empty():
			return

	# Verify step-top height and real walkable tread depth ahead of the contact edge.
	var probe_d1: float = d_contact + 0.08
	var ray_from_1: Vector3 = pre_pos + horiz_dir * probe_d1 + target_up * (max_step_up_height + 0.12)
	var ray_to_1: Vector3 = pre_pos + horiz_dir * probe_d1 - target_up * 0.04
	_step_ray_query.from = ray_from_1
	_step_ray_query.to = ray_to_1
	_step_ray_query.hit_from_inside = true
	var down_hit1: Dictionary = space.intersect_ray(_step_ray_query)
	if down_hit1.is_empty() or (down_hit1.get("rid") == RID()):
		return
	var hit_pos1: Vector3 = down_hit1["position"] as Vector3
	if hit_pos1.distance_squared_to(ray_from_1) < 0.0001:
		return
	var ledge_h: float = (hit_pos1 - pre_pos).dot(target_up)
	if ledge_h < 0.004 or ledge_h > max_step_up_height:
		return
	if (down_hit1["normal"] as Vector3).dot(target_up) < 0.78:
		return

	var probe_d2: float = d_contact + 0.20
	var ray_from_2: Vector3 = pre_pos + horiz_dir * probe_d2 + target_up * (max_step_up_height + 0.12)
	var ray_to_2: Vector3 = pre_pos + horiz_dir * probe_d2 - target_up * 0.04
	_step_ray_query.from = ray_from_2
	_step_ray_query.to = ray_to_2
	var down_hit2: Dictionary = space.intersect_ray(_step_ray_query)
	if down_hit2.is_empty() or (down_hit2.get("rid") == RID()):
		return
	var hit_pos2: Vector3 = down_hit2["position"] as Vector3
	if (hit_pos2 - pre_pos).dot(target_up) > max_step_up_height + 0.03:
		return
	if (down_hit2["normal"] as Vector3).dot(target_up) < 0.75:
		return

	# 3-phase capsule sweep: up -> forward -> down.
	var lift_h: float = minf(ledge_h + 0.02, max_step_up_height + 0.02)
	var rem_overhang: float = minf(0.16, d_contact * 0.45)
	var step_fwd: float = clampf(maxf(expected_h, d_contact - rem_overhang), 0.04, 0.28)
	var params: PhysicsTestMotionParameters3D = _step_motion_params
	var result: PhysicsTestMotionResult3D = _step_motion_result
	params.margin = safe_margin

	var xf_start: Transform3D = Transform3D(global_transform.basis, pre_pos)
	params.from = xf_start
	params.motion = target_up * lift_h
	var hit_up: bool = PhysicsServer3D.body_test_motion(self_rid, params, result)
	var up_travel: Vector3 = result.get_travel() if hit_up else (target_up * lift_h)
	if up_travel.dot(target_up) < ledge_h + 0.004:
		return

	var xf_up: Transform3D = Transform3D(global_transform.basis, pre_pos + up_travel)
	params.from = xf_up
	params.motion = horiz_dir * step_fwd
	var hit_fwd: bool = PhysicsServer3D.body_test_motion(self_rid, params, result)
	var fwd_travel: Vector3 = result.get_travel() if hit_fwd else (horiz_dir * step_fwd)
	var fwd_h_dist: float = (fwd_travel - target_up * fwd_travel.dot(target_up)).length()
	if fwd_h_dist <= maxf(actual_h + 0.015, step_fwd * 0.65):
		return

	var xf_fwd: Transform3D = Transform3D(global_transform.basis, pre_pos + up_travel + fwd_travel)
	var drop_dist: float = up_travel.dot(target_up) + 0.03
	params.from = xf_fwd
	params.motion = -target_up * drop_dist
	var hit_down: bool = PhysicsServer3D.body_test_motion(self_rid, params, result)
	if not hit_down:
		return
	if result.get_collision_normal().dot(target_up) < 0.78:
		return
	var final_pos: Vector3 = pre_pos + up_travel + fwd_travel + result.get_travel() + target_up * 0.002
	var gained_h: float = (final_pos - pre_pos).dot(target_up)
	if gained_h < 0.003 or gained_h > max_step_up_height + 0.015:
		return
	if test_move(Transform3D(global_transform.basis, final_pos), Vector3.ZERO):
		return

	var prev_cam_world: Vector3 = _camera_pivot.global_position if _camera_pivot != null else global_position
	global_position = final_pos
	velocity = horiz_vel + target_up * -0.8
	is_grounded = true
	_coyote_timer = coyote_time
	_step_up_cooldown = 0.065

	if _camera_pivot != null:
		var unoffset_cam_world: Vector3 = global_transform * Vector3(0.0, _current_eye_y, 0.0)
		var world_diff: Vector3 = prev_cam_world - unoffset_cam_world
		var local_diff: Vector3 = global_transform.basis.inverse() * world_diff
		_step_cam_offset = local_diff.limit_length(max_step_up_height)
		_camera_pivot.position = Vector3(0.0, _current_eye_y, 0.0) + _step_cam_offset


func _try_detect_and_start_mantle(target_up: Vector3, wish_dir: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return false

	var cam_fwd: Vector3 = -global_transform.basis.z
	cam_fwd -= target_up * cam_fwd.dot(target_up)
	if cam_fwd.length_squared() < 0.0001:
		return false
	cam_fwd = cam_fwd.normalized()
	var base_dir: Vector3 = cam_fwd
	if wish_dir.length_squared() > 0.04 and wish_dir.dot(cam_fwd) > 0.25:
		base_dir = wish_dir.normalized()

	_mantle_ray_query.collision_mask = 1 | 2
	_mantle_ray_query.exclude = _self_exclude_rids
	_mantle_ray_query.hit_from_inside = false
	_mantle_ray_query.from = global_position + target_up * 1.4
	_mantle_ray_query.to = global_position + target_up * 2.95
	if not space.intersect_ray(_mantle_ray_query).is_empty():
		return false

	# 3-ray horizontal fan (0, -27, +27 deg) catches both flat roof edges AND 90-degree roof corners (zero-alloc).
	for ang_idx: int in range(MANTLE_FAN_ANGLES.size()):
		var ang: float = MANTLE_FAN_ANGLES[ang_idx]
		var ray_dir: Vector3 = base_dir.rotated(target_up, ang).normalized()
		var wall_hit: Dictionary = {}
		for h_idx: int in range(MANTLE_PROBE_HEIGHTS.size()):
			var h_off: float = MANTLE_PROBE_HEIGHTS[h_idx]
			var r_from: Vector3 = global_position + target_up * h_off
			_mantle_ray_query.from = r_from
			_mantle_ray_query.to = r_from + ray_dir * MANTLE_REACH_DIST
			var wh: Dictionary = space.intersect_ray(_mantle_ray_query)
			if wh.is_empty():
				continue
			var wn: Vector3 = wh["normal"] as Vector3
			if absf(wn.dot(target_up)) < 0.48:
				wall_hit = wh
				break
		if wall_hit.is_empty():
			continue

		var wall_pos: Vector3 = wall_hit["position"] as Vector3
		var wall_n: Vector3 = wall_hit["normal"] as Vector3
		var inward: Vector3 = -(wall_n - target_up * wall_n.dot(target_up))
		if inward.length_squared() < 0.001:
			continue
		inward = inward.normalized()
		if inward.dot(base_dir) < 0.20:
			continue

		# Try wall normal inward first; fall back to forward direction for diagonal 90° roof corners.
		var try_count: int = 2 if base_dir.dot(inward) < 0.92 else 1
		var matched_climb: bool = false
		for dir_i: int in range(try_count):
			var c_dir: Vector3 = inward if dir_i == 0 else base_dir
			var over_from: Vector3 = global_position + target_up * 2.88
			_mantle_ray_query.from = over_from
			_mantle_ray_query.to = over_from + c_dir * (MANTLE_REACH_DIST + 0.45)
			if not space.intersect_ray(_mantle_ray_query).is_empty():
				continue

			var base_plane_dist: float = (wall_pos - global_position).dot(c_dir)
			var crest_hit: Dictionary = {}
			var crest_depth: float = 0.16
			for cd_idx: int in range(MANTLE_CREST_DEPTHS.size()):
				var cd: float = MANTLE_CREST_DEPTHS[cd_idx]
				var crest_xy: Vector3 = global_position + c_dir * (base_plane_dist + cd)
				_mantle_ray_query.from = crest_xy + target_up * 2.90
				_mantle_ray_query.to = crest_xy + target_up * MANTLE_MIN_HEIGHT
				var ch: Dictionary = space.intersect_ray(_mantle_ray_query)
				if ch.is_empty():
					continue
				if (ch["normal"] as Vector3).dot(target_up) < 0.68:
					continue
				var ch_h: float = ((ch["position"] as Vector3) - global_position).dot(target_up)
				if ch_h >= MANTLE_MIN_HEIGHT and ch_h <= MANTLE_MAX_HEIGHT:
					crest_hit = ch
					crest_depth = cd
					break
			if crest_hit.is_empty():
				continue
			var crest_pos: Vector3 = crest_hit["position"] as Vector3
			var crest_h: float = (crest_pos - global_position).dot(target_up)

			var land_pos: Vector3 = crest_pos
			var land_found: bool = false
			for ld_idx: int in range(MANTLE_LAND_DEPTHS.size()):
				var ld: float = crest_depth + MANTLE_LAND_DEPTHS[ld_idx]
				var l_xy: Vector3 = global_position + c_dir * (base_plane_dist + ld)
				_mantle_ray_query.from = l_xy + target_up * (crest_h + 0.45)
				_mantle_ray_query.to = l_xy + target_up * (crest_h - 1.28)
				var lh: Dictionary = space.intersect_ray(_mantle_ray_query)
				if not lh.is_empty() and (lh["normal"] as Vector3).dot(target_up) >= 0.68:
					land_pos = lh["position"] as Vector3
					land_found = true
					break
			if not land_found:
				continue

			var apex_pos: Vector3 = crest_pos + target_up * 0.16
			_mantle_shape_query.shape = _mantle_vault_cap
			_mantle_shape_query.transform = Transform3D(global_transform.basis, apex_pos + target_up * (_mantle_vault_cap.height * 0.5))
			if not space.intersect_shape(_mantle_shape_query, 1).is_empty():
				continue

			var end_pos: Vector3 = land_pos + target_up * 0.06
			var end_crouch: bool = false
			_mantle_stand_cap.height = standing_height
			_mantle_shape_query.shape = _mantle_stand_cap
			_mantle_shape_query.transform = Transform3D(global_transform.basis, end_pos + target_up * (standing_height * 0.5 + 0.04))
			if not space.intersect_shape(_mantle_shape_query, 1).is_empty():
				_mantle_stand_cap.height = crouch_height
				_mantle_shape_query.transform = Transform3D(global_transform.basis, end_pos + target_up * (crouch_height * 0.5 + 0.04))
				if not space.intersect_shape(_mantle_shape_query, 1).is_empty():
					continue
				end_crouch = true

			_start_mantle(crest_pos, apex_pos, end_pos, c_dir, end_crouch)
			matched_climb = true
			break

		if matched_climb:
			return true

	return false


func _start_mantle(ledge_pt: Vector3, apex_pos: Vector3, end_pos: Vector3, inward_dir: Vector3, end_crouch: bool) -> void:
	_is_mantling = true
	_mantle_elapsed = 0.0
	_mantle_start_pos = global_position
	_mantle_ledge_point = ledge_pt
	_mantle_apex_pos = apex_pos
	_mantle_end_pos = end_pos
	_mantle_inward_dir = inward_dir
	_mantle_end_crouched = end_crouch
	_step_cam_offset = Vector3.ZERO
	_step_up_cooldown = 0.0
	is_sliding = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	is_aiming = false
	ads_blend = 0.0
	_is_slamming = false
	_awaiting_grapple_landing = false
	_post_grapple_ground_window = 0.0
	_grapple_slide_buffer = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	velocity = Vector3.ZERO
	horizontal_speed_ratio = 0.0
	vertical_velocity_local = 0.0
	mantle_started.emit()


func _update_mantle(delta: float, target_up: Vector3) -> void:
	_mantle_elapsed += delta
	var p: float = clampf(_mantle_elapsed / MANTLE_DURATION, 0.0, 1.0)
	var next_pos: Vector3
	if p < 0.54:
		var t1: float = p / 0.54
		var e1: float = t1 * t1 * (3.0 - 2.0 * t1)
		next_pos = _mantle_start_pos.lerp(_mantle_apex_pos, e1)
	else:
		var t2: float = (p - 0.54) / 0.46
		var e2: float = t2 * t2 * (3.0 - 2.0 * t2)
		next_pos = _mantle_apex_pos.lerp(_mantle_end_pos, e2)
	global_position = next_pos
	velocity = Vector3.ZERO
	is_grounded = (p >= 0.92)
	vertical_velocity_local = 0.0
	horizontal_speed_ratio = 0.45

	var target_h: float = crouch_height if (_mantle_end_crouched or p < 0.72) else standing_height
	var target_eye: float = crouch_eye_y if _mantle_end_crouched else lerpf(standing_eye_y - 0.24, standing_eye_y, smoothstep(0.60, 1.0, p))
	_current_height = lerpf(_current_height, target_h, clampf(delta * 14.0, 0.0, 1.0))
	_current_eye_y = target_eye
	_step_cam_offset = Vector3.ZERO
	_apply_height(_current_height, _current_eye_y)

	if _camera != null:
		var grab_env: float = sin(clampf(p / 0.30, 0.0, 1.0) * PI)
		var heave_env: float = sin(clampf((p - 0.16) / 0.76, 0.0, 1.0) * PI)
		_camera.v_offset = -0.055 * grab_env + 0.025 * heave_env
		_camera.h_offset = 0.018 * heave_env
		_camera.rotation.x = -0.055 * grab_env - 0.095 * heave_env
		_camera.rotation.z = 0.042 * grab_env - 0.036 * heave_env
		_camera.fov = lerpf(_camera.fov, 80.0 + 2.8 * heave_env, clampf(delta * 14.0, 0.0, 1.0))

	if p >= 1.0:
		_is_mantling = false
		_mantle_cooldown_timer = MANTLE_COOLDOWN
		is_crouching = _mantle_end_crouched
		is_grounded = true
		var fwd_push: float = 4.4 if Input.is_action_pressed("move_forward") else 1.4
		velocity = _mantle_inward_dir * fwd_push - target_up * 0.6
		if _camera != null:
			_camera.v_offset = 0.0
			_camera.h_offset = 0.0
			_camera.rotation.x = 0.0
			_camera.rotation.z = 0.0
		mantle_finished.emit()


func _update_grapple_capsule_dist(point: Vector3, up_dir: Vector3) -> float:
	var seg_a: Vector3 = global_position + up_dir * CAPSULE_RADIUS
	var seg_b: Vector3 = global_position + up_dir * maxf(_current_height - CAPSULE_RADIUS, CAPSULE_RADIUS)
	var closest_axis: Vector3 = Geometry3D.get_closest_point_to_segment(point, seg_a, seg_b)
	_grapple_axis_to_pt = point - closest_axis
	_grapple_axis_dist = _grapple_axis_to_pt.length()
	return maxf(0.0, _grapple_axis_dist - CAPSULE_RADIUS)


func _start_slide(dir_vec: Vector3, current_h_speed: float) -> void:
	is_sliding = true
	is_crouching = true
	_slide_timer = SLIDE_DURATION
	_slide_cooldown_timer = SLIDE_COOLDOWN
	_slide_dir = dir_vec.normalized()
	var base_boost: float = sprint_speed * (1.70 if overcharge_timer > 0.0 else 1.52)
	_slide_speed = clampf(maxf(current_h_speed * 1.18, base_boost), base_boost, 34.0)
	_awaiting_grapple_landing = false
	_held_crouch_in_grapple = false
	_post_grapple_ground_window = 0.0
	_grapple_slide_buffer = 0.0
	slide_started.emit()


func _finish_grapple() -> void:
	_is_grappling = false
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
	_grapple_slide_normal = Vector3.ZERO
	_grapple_window_timer = 0.0
	_slide_cooldown_timer = 0.0
	_awaiting_grapple_landing = true
	_post_grapple_ground_window = 0.45
	var up_n: Vector3 = (_sphere_center - global_position).normalized()
	var v_up: float = velocity.dot(up_n)
	var v_tan: Vector3 = velocity - up_n * v_up
	if v_tan.length_squared() > 0.25:
		_last_grapple_tangent_dir = v_tan.normalized()
	elif _camera != null:
		var cam_f: Vector3 = -_camera.global_transform.basis.z
		cam_f -= up_n * cam_f.dot(up_n)
		if cam_f.length_squared() > 0.001:
			_last_grapple_tangent_dir = cam_f.normalized()
	var kept_tan: Vector3 = v_tan * 0.72
	if kept_tan.length() > 24.0:
		kept_tan = kept_tan.normalized() * 24.0
	var kept_up: float = clampf(v_up * 0.30, -14.0, 7.5)
	velocity = kept_tan + up_n * kept_up


func consume_mouse_delta() -> Vector2:
	var delta: Vector2 = last_mouse_delta
	last_mouse_delta = Vector2.ZERO
	return delta


func get_effective_ads_sensitivity_scale() -> float:
	var ref_tan: float = tan(deg_to_rad(55.0 * 0.5))
	var cur_ads_tan: float = tan(deg_to_rad(clampf(custom_ads_fov, 12.0, 80.0) * 0.5))
	var focal_scale: float = clampf(cur_ads_tan / maxf(ref_tan, 0.001), 0.22, 1.25)
	return ads_sensitivity_scale * focal_scale


func get_pitch() -> float:
	return _pitch


func has_spawn_shield() -> bool:
	return spawn_shield_timer > 0.0


func _is_online_session() -> bool:
	return _nm_ref != null and bool(_nm_ref.call("is_online"))


func set_authoritative_hp(new_hp: float) -> void:
	set_authoritative_vitals(new_hp, current_shield)


func set_authoritative_vitals(new_hp: float, new_shield: float) -> void:
	if is_dead:
		return
	var clamped_hp: float = clampf(new_hp, 0.0, max_hp)
	var clamped_sh: float = clampf(new_shield, 0.0, max_shield)
	var prev_sh: float = current_shield
	if absf(clamped_sh - current_shield) > 0.001:
		current_shield = clamped_sh
		if prev_sh > 0.0 and current_shield <= 0.0:
			is_shield_broken = true
			shield_broken.emit()
		elif is_shield_broken and current_shield > 1.0:
			is_shield_broken = false
			shield_recharged.emit()
		shield_changed.emit(current_shield, max_shield)
	if absf(clamped_hp - current_hp) > 0.001:
		current_hp = clamped_hp
		health_changed.emit(current_hp, max_hp)


func restore_shield(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var prev_sh: float = current_shield
	current_shield = minf(max_shield, current_shield + amount)
	_shield_regen_delay = 0.0
	if is_shield_broken and current_shield > 0.0:
		is_shield_broken = false
		shield_recharged.emit()
	if absf(current_shield - prev_sh) > 0.001:
		shield_changed.emit(current_shield, max_shield)


func activate_overcharge(duration: float = 8.0) -> void:
	overcharge_timer = maxf(overcharge_timer, duration)
	overcharge_changed.emit(overcharge_timer)
	if not _is_online_session():
		restore_shield(50.0)
		heal(25.0)


func teleport_to_spawn(xf: Transform3D, with_shield_sec: float = 2.0) -> void:
	current_hp = max_hp
	current_shield = max_shield
	is_shield_broken = false
	_shield_regen_delay = 0.0
	is_dead = false
	is_sprinting = false
	is_weapon_reloading = false
	_sprint_toggled = false
	_was_sprint_key_down = false
	_awaiting_grapple_landing = false
	_held_crouch_in_grapple = false
	_post_grapple_ground_window = 0.0
	_grapple_slide_buffer = 0.0
	_last_grapple_tangent_dir = Vector3.ZERO
	is_sliding = false
	slide_blend = 0.0
	_slide_timer = 0.0
	_slide_cooldown_timer = 0.0
	_slide_speed = 0.0
	_was_crouch_pressed = false
	is_crouching = false
	_current_height = standing_height
	_current_eye_y = standing_eye_y
	_step_cam_offset = Vector3.ZERO
	_step_up_cooldown = 0.0
	_death_cam_blend = 0.0
	if _player_body != null:
		_player_body.visible = true
	_apply_height(standing_height, standing_eye_y)
	_shake_trauma = 0.0
	_recoil_pitch_kick = 0.0
	_recoil_pitch_target = 0.0
	_recoil_yaw_kick = 0.0
	_recoil_yaw_target = 0.0
	_recoil_fov_kick = 0.0
	_recoil_roll_kick = 0.0
	_recoil_climb_recoverable = 0.0
	_recoil_recover_delay = 0.0
	if _camera != null:
		_camera.rotation = Vector3.ZERO
	_is_slamming = false
	_is_grappling = false
	_reset_mantle_state()
	_grapple_timer = 0.0
	_grapple_cooldown_timer = 0.0
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
	_grapple_slide_normal = Vector3.ZERO
	_grapple_window_timer = 0.0
	_grapple_prev_pos = Vector3.ZERO
	spawn_shield_timer = maxf(with_shield_sec, 0.0)
	if _grapple_beam != null:
		_grapple_beam.visible = false
	if _grapple_core_beam != null:
		_grapple_core_beam.visible = false
	if _grapple_claw != null:
		_grapple_claw.visible = false
	overcharge_timer = 0.0
	_hurt_cooldown = 0.0
	_regen_delay = 0.0
	velocity = Vector3.ZERO
	_pitch = 0.0
	if _camera_pivot != null:
		_camera_pivot.rotation.x = 0.0
	if _camera != null:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		_camera.rotation.z = 0.0
	global_position = xf.origin
	var target_up: Vector3 = (_sphere_center - global_position).normalized()
	up_direction = target_up
	global_transform.basis = xf.basis.orthonormalized()
	_align_basis_immediate(target_up)
	_snap_render_interpolation()
	overcharge_changed.emit(0.0)
	health_changed.emit(current_hp, max_hp)
	shield_changed.emit(current_shield, max_shield)


func apply_network_damage(new_hp: float, dmg_amount: float, attacker_pos: Vector3, knockback_vec: Vector3, new_shield: float = -1.0) -> void:
	if is_dead:
		return
	var prev_hp: float = current_hp
	var prev_sh: float = current_shield
	current_hp = clampf(new_hp, 0.0, max_hp)
	if new_shield >= 0.0:
		current_shield = clampf(new_shield, 0.0, max_shield)
		if prev_sh > 0.0 and current_shield <= 0.0:
			is_shield_broken = true
			_shield_regen_delay = SHIELD_BROKEN_DELAY
			shield_broken.emit()
		elif current_shield < prev_sh:
			_shield_regen_delay = maxf(_shield_regen_delay, SHIELD_REGEN_DELAY)
		shield_changed.emit(current_shield, max_shield)
	var hp_dropped: bool = current_hp < prev_hp - 0.001
	if hp_dropped:
		_regen_delay = 5.0
	if dmg_amount > 0.0:
		player_damaged.emit(dmg_amount)
		add_camera_shake(clampf(dmg_amount / (90.0 if hp_dropped else 140.0), 0.06, 0.34))
		if knockback_vec.length_squared() > 0.01:
			velocity += knockback_vec
		else:
			var away: Vector3 = global_position - attacker_pos
			var tangent: Vector3 = away - up_direction * away.dot(up_direction)
			if tangent.length_squared() > 0.01:
				velocity += tangent.normalized() * 3.8
		_pitch = clampf(_pitch + (0.028 if hp_dropped else 0.014), deg_to_rad(-85.0), deg_to_rad(85.0))
		if _camera_pivot != null:
			_camera_pivot.rotation.x = _pitch
	health_changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		_on_enter_death_state()
		_snap_render_interpolation()
		player_died.emit()


func _on_enter_death_state() -> void:
	is_dead = true
	_death_cam_blend = 0.0
	is_aiming = false
	ads_blend = 0.0
	_is_grappling = false
	_reset_mantle_state()
	if _grapple_beam != null:
		_grapple_beam.visible = false
	if _grapple_core_beam != null:
		_grapple_core_beam.visible = false
	if _grapple_claw != null:
		_grapple_claw.visible = false
	if _player_body != null:
		_player_body.visible = false


func apply_impulse(impulse: Vector3) -> void:
	velocity += impulse


func apply_weapon_recoil(pitch_climb_deg: float, pitch_snap_deg: float, yaw_deg: float, fov_punch_deg: float, roll_deg: float) -> void:
	var climb_rad: float = deg_to_rad(pitch_climb_deg)
	_pitch = clampf(_pitch + climb_rad, deg_to_rad(-85.0), deg_to_rad(85.0))
	if _camera_pivot != null:
		_camera_pivot.rotation.x = _pitch
	_recoil_climb_recoverable = minf(_recoil_climb_recoverable + climb_rad * 0.65, deg_to_rad(6.0))
	_recoil_recover_delay = 0.11
	if absf(yaw_deg) > 0.001:
		rotate_object_local(Vector3.UP, deg_to_rad(yaw_deg * 0.45))
	_recoil_pitch_target = minf(_recoil_pitch_target + deg_to_rad(pitch_snap_deg), deg_to_rad(5.5))
	_recoil_yaw_target = clampf(_recoil_yaw_target + deg_to_rad(yaw_deg * 0.55), deg_to_rad(-2.5), deg_to_rad(2.5))
	_recoil_fov_kick = minf(_recoil_fov_kick + fov_punch_deg, 4.5)
	_recoil_roll_kick = clampf(_recoil_roll_kick + deg_to_rad(roll_deg), deg_to_rad(-3.5), deg_to_rad(3.5))


func add_camera_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func take_damage(amount: float, attacker_pos: Vector3) -> void:
	if is_dead or _hurt_cooldown > 0.0:
		return
	_hurt_cooldown = 0.35
	var absorbed: float = minf(current_shield, amount)
	var prev_sh: float = current_shield
	current_shield = maxf(0.0, current_shield - absorbed)
	var hp_dmg: float = maxf(0.0, amount - absorbed)
	if prev_sh > 0.0 and current_shield <= 0.0:
		is_shield_broken = true
		_shield_regen_delay = SHIELD_BROKEN_DELAY
		shield_broken.emit()
	elif absorbed > 0.0:
		_shield_regen_delay = maxf(_shield_regen_delay, SHIELD_REGEN_DELAY)
	if absorbed > 0.0:
		shield_changed.emit(current_shield, max_shield)
	if hp_dmg > 0.0:
		_regen_delay = 5.0
		current_hp = maxf(0.0, current_hp - hp_dmg)
		health_changed.emit(current_hp, max_hp)
	player_damaged.emit(amount)

	# Knockback radially away from attacker + slight upward pop.
	var away: Vector3 = global_position - attacker_pos
	var tangent: Vector3 = away - up_direction * away.dot(up_direction)
	if tangent.length_squared() < 0.01:
		tangent = global_transform.basis.z
	velocity += (tangent.normalized() * 6.8) + (up_direction * 3.2)

	# Subtle camera flinch (lighter while shield absorbs the hit).
	_pitch = clampf(_pitch + (0.065 if hp_dmg > 0.0 else 0.028), deg_to_rad(-85.0), deg_to_rad(85.0))
	if _camera_pivot != null:
		_camera_pivot.rotation.x = _pitch

	if current_hp <= 0.0:
		_on_enter_death_state()
		_snap_render_interpolation()
		player_died.emit()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	health_changed.emit(current_hp, max_hp)


func reset_vitality() -> void:
	current_hp = max_hp
	current_shield = max_shield
	is_shield_broken = false
	_shield_regen_delay = 0.0
	is_dead = false
	is_sprinting = false
	is_weapon_reloading = false
	_sprint_toggled = false
	_was_sprint_key_down = false
	_awaiting_grapple_landing = false
	_held_crouch_in_grapple = false
	_post_grapple_ground_window = 0.0
	_grapple_slide_buffer = 0.0
	_last_grapple_tangent_dir = Vector3.ZERO
	is_sliding = false
	slide_blend = 0.0
	_slide_timer = 0.0
	_slide_cooldown_timer = 0.0
	_slide_speed = 0.0
	_was_crouch_pressed = false
	is_crouching = false
	_current_height = standing_height
	_current_eye_y = standing_eye_y
	_step_cam_offset = Vector3.ZERO
	_step_up_cooldown = 0.0
	_death_cam_blend = 0.0
	if _player_body != null:
		_player_body.visible = true
	_apply_height(standing_height, standing_eye_y)
	_shake_trauma = 0.0
	_recoil_pitch_kick = 0.0
	_recoil_pitch_target = 0.0
	_recoil_yaw_kick = 0.0
	_recoil_yaw_target = 0.0
	_recoil_fov_kick = 0.0
	_recoil_roll_kick = 0.0
	_recoil_climb_recoverable = 0.0
	_recoil_recover_delay = 0.0
	if _camera != null:
		_camera.rotation = Vector3.ZERO
	_is_slamming = false
	_is_grappling = false
	_reset_mantle_state()
	_grapple_timer = 0.0
	_grapple_cooldown_timer = 0.0
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
	_grapple_slide_normal = Vector3.ZERO
	_grapple_window_timer = 0.0
	_grapple_prev_pos = Vector3.ZERO
	if _grapple_beam != null:
		_grapple_beam.visible = false
	if _grapple_core_beam != null:
		_grapple_core_beam.visible = false
	if _grapple_claw != null:
		_grapple_claw.visible = false
	overcharge_timer = 0.0
	_hurt_cooldown = 0.0
	_regen_delay = 0.0
	velocity = Vector3.ZERO
	_pitch = 0.0
	if _camera_pivot != null:
		_camera_pivot.rotation.x = 0.0
	if _camera != null:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		_camera.rotation.z = 0.0
	if _hollow_sphere != null:
		var spawn_dir: Vector3 = Vector3.DOWN
		var surface_pos: Vector3 = _hollow_sphere.get_surface_point_at(spawn_dir)
		global_position = surface_pos - spawn_dir * spawn_height_offset
		var initial_up: Vector3 = (_sphere_center - global_position).normalized()
		up_direction = initial_up
		_align_basis_immediate(initial_up)
	_snap_render_interpolation()
	overcharge_changed.emit(0.0)
	health_changed.emit(current_hp, max_hp)


func _apply_height(height: float, eye_y: float) -> void:
	if _collision_shape != null:
		var cap: CapsuleShape3D = _collision_shape.shape as CapsuleShape3D
		if cap != null:
			cap.height = height
		_collision_shape.position.y = height * 0.5
	if _camera_pivot != null:
		_camera_pivot.position = Vector3(0.0, eye_y, 0.0) + _step_cam_offset


func _can_stand_up(target_up: Vector3) -> bool:
	var from_pos: Vector3 = global_position + target_up * crouch_height
	_stand_ray_query.from = from_pos
	_stand_ray_query.to = from_pos + target_up * 0.90
	_stand_ray_query.exclude = _self_exclude_rids
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_stand_ray_query)
	return hit.is_empty()


func _align_basis_immediate(target_up: Vector3) -> void:
	var cur_up_raw: Vector3 = global_transform.basis.y
	if cur_up_raw.length_squared() < 0.000001 or target_up.length_squared() < 0.000001:
		return
	var current_up: Vector3 = cur_up_raw.normalized()
	var tgt_up: Vector3 = target_up.normalized()
	var align_quat: Quaternion
	if current_up.dot(tgt_up) < -0.999:
		var flip_axis: Vector3 = Vector3.RIGHT if absf(current_up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		align_quat = Quaternion(current_up.cross(flip_axis).normalized(), PI)
	else:
		align_quat = Quaternion(current_up, tgt_up)
	var new_basis: Basis = (Basis(align_quat) * global_transform.basis).orthonormalized()
	if new_basis.is_finite():
		global_transform.basis = new_basis


func _align_basis_smooth(target_up: Vector3, delta: float) -> void:
	var cur_up_raw: Vector3 = global_transform.basis.y
	if cur_up_raw.length_squared() < 0.000001 or target_up.length_squared() < 0.000001:
		return
	var current_up: Vector3 = cur_up_raw.normalized()
	var tgt_up: Vector3 = target_up.normalized()
	var align_quat: Quaternion
	if current_up.dot(tgt_up) < -0.999:
		var flip_axis: Vector3 = Vector3.RIGHT if absf(current_up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		align_quat = Quaternion(current_up.cross(flip_axis).normalized(), PI)
	else:
		align_quat = Quaternion(current_up, tgt_up)
	var target_basis: Basis = (Basis(align_quat) * global_transform.basis).orthonormalized()
	var current_quat: Quaternion = global_transform.basis.get_rotation_quaternion()
	var target_quat: Quaternion = target_basis.get_rotation_quaternion()
	var t: float = clampf(align_speed * delta, 0.0, 1.0)
	var new_basis: Basis = Basis(current_quat.slerp(target_quat, t)).orthonormalized()
	if new_basis.is_finite():
		global_transform.basis = new_basis
