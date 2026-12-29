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
signal player_damaged(amount: float)
signal player_died
signal slide_started
signal gravity_slam_landed(world_pos: Vector3, up_dir: Vector3, intensity: float)
signal grapple_fired(anchor_pos: Vector3)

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

@export var hollow_sphere_path: NodePath
@export var max_hp: float = 100.0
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
@export var jump_velocity: float = 11.2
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

@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D
@onready var _collision_shape: CollisionShape3D = $CollisionShape3D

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
var is_weapon_reloading: bool = false
var ads_blend: float = 0.0
var custom_ads_fov: float = 54.0
var overcharge_timer: float = 0.0
var current_hp: float = 100.0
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
var _hurt_cooldown: float = 0.0
var _regen_delay: float = 0.0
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
var _grapple_timer: float = 0.0
var _grapple_cooldown_timer: float = 0.0
var _grapple_beam: MeshInstance3D = null
var _grapple_core_beam: MeshInstance3D = null
var _grapple_claw: Node3D = null
var _grapple_flight_age: float = 0.0
var _grapple_stall_timer: float = 0.0
var _grapple_contact_timer: float = 0.0
var _grapple_prev_pos: Vector3 = Vector3.ZERO
var _viewmodel_ref: Node3D = null


func _ready() -> void:
	collision_layer = 4
	collision_mask = 27
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	_current_height = standing_height
	current_hp = max_hp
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
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health_changed.emit(current_hp, max_hp)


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
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + fwd * GRAPPLE_MAX_DIST)
	query.collision_mask = 1 | 2 | 8
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var target_pt: Vector3 = hit["position"] as Vector3
	if origin.distance_to(target_pt) < 4.5:
		return false

	_is_grappling = true
	_is_slamming = false
	is_sliding = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	_grapple_point = target_pt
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
		var gs: Node = get_node_or_null("/root/GameSettings")
		if gs != null:
			gs_scale = float(gs.get("mouse_sensitivity_scale"))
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


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if _hurt_cooldown > 0.0:
		_hurt_cooldown = maxf(_hurt_cooldown - delta, 0.0)
	if spawn_shield_timer > 0.0:
		spawn_shield_timer = maxf(spawn_shield_timer - delta, 0.0)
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

	# Sprint evaluation: hold vs toggle mode from GameSettings.
	var toggle_mode: bool = false
	var gs_node: Node = get_node_or_null("/root/GameSettings")
	if gs_node != null:
		toggle_mode = bool(gs_node.get("sprint_toggle_mode"))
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

	var slam_alt_min: float = 5.5 if _awaiting_grapple_landing else 3.6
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
	var eye_y: float = lerpf(_camera_pivot.position.y if _camera_pivot != null else target_eye, target_eye, clampf(delta * eye_rate, 0.0, 1.0))
	_apply_height(_current_height, eye_y)

	var want_aim: bool = (not _is_grappling) and (not is_weapon_reloading) and Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if want_aim != is_aiming:
		is_aiming = want_aim
		aim_toggled.emit(is_aiming)
	ads_blend = lerpf(ads_blend, 1.0 if is_aiming else 0.0, clampf(delta * 13.0, 0.0, 1.0))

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
		var pre_info: Dictionary = _compute_capsule_surface_dist(_grapple_point, target_up)
		var axis_to_pt: Vector3 = pre_info["axis_to_pt"] as Vector3
		var axis_dist: float = float(pre_info["axis_dist"])
		var surf_dist: float = float(pre_info["surf_dist"])
		if surf_dist <= GRAPPLE_ARRIVAL_DIST or axis_dist < 0.001:
			_finish_grapple()
		else:
			var pull_dir: Vector3 = axis_to_pt / axis_dist
			var steer_scale: float = clampf((surf_dist - 1.5) / 5.0, 0.0, 1.0)
			var pull_vel: Vector3 = pull_dir * GRAPPLE_PULL_SPEED + wish_dir * (3.5 * steer_scale)
			velocity = velocity.lerp(pull_vel, clampf(delta * 14.0, 0.0, 1.0))
			move_and_slide()
			is_grounded = is_on_floor()
			vertical_velocity_local = velocity.dot(target_up)
			horizontal_speed_ratio = (velocity - target_up * vertical_velocity_local).length() / maxf(walk_speed, 0.01)
			if _camera != null:
				_camera.fov = lerpf(_camera.fov, lerpf(92.0, custom_ads_fov, ads_blend) + _recoil_fov_kick, clampf(delta * 10.0, 0.0, 1.0))
				_camera.rotation.x = _recoil_pitch_kick
				_camera.rotation.y = _recoil_yaw_kick

			var post_info: Dictionary = _compute_capsule_surface_dist(_grapple_point, target_up)
			var surf_dist_after: float = float(post_info["surf_dist"])
			var moved: float = global_position.distance_to(_grapple_prev_pos)
			_grapple_prev_pos = global_position

			if surf_dist_after <= GRAPPLE_ARRIVAL_DIST:
				_finish_grapple()
				return

			var hitting_target_side: bool = false
			if surf_dist_after <= 1.55:
				for ci: int in range(get_slide_collision_count()):
					var col: KinematicCollision3D = get_slide_collision(ci)
					if col != null and col.get_normal().dot(-pull_dir) > 0.35:
						hitting_target_side = true
						break
			if hitting_target_side:
				_grapple_contact_timer += delta
				if _grapple_contact_timer >= 0.08:
					_finish_grapple()
					return
			else:
				_grapple_contact_timer = 0.0

			if moved < delta * 1.8:
				_grapple_stall_timer += delta
			else:
				_grapple_stall_timer = maxf(_grapple_stall_timer - delta * 2.0, 0.0)
			if _grapple_stall_timer >= 0.45 or _grapple_timer <= 0.0:
				_finish_grapple()
				return
			return

	if _is_slamming:
		vertical_speed = minf(vertical_speed, -31.0)

	vertical_speed = clampf(vertical_speed, -max_vertical_speed, max_vertical_speed)
	var was_grounded: bool = is_grounded
	var prev_vertical_speed: float = vertical_speed

	velocity = horizontal_vel + target_up * vertical_speed
	move_and_slide()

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

	# Smooth camera recoil kick & aim-climb recovery.
	if _recoil_recover_delay > 0.0:
		_recoil_recover_delay = maxf(_recoil_recover_delay - delta, 0.0)
	elif _recoil_climb_recoverable > 0.0001:
		var rec_step: float = minf(_recoil_climb_recoverable, _recoil_climb_recoverable * clampf(delta * 7.5, 0.0, 1.0) + deg_to_rad(0.4) * delta)
		_recoil_climb_recoverable -= rec_step
		_pitch = clampf(_pitch - rec_step, deg_to_rad(-85.0), deg_to_rad(85.0))
		if _camera_pivot != null:
			_camera_pivot.rotation.x = _pitch
	_recoil_pitch_target = lerpf(_recoil_pitch_target, 0.0, clampf(delta * 11.5, 0.0, 1.0))
	_recoil_pitch_kick = lerpf(_recoil_pitch_kick, _recoil_pitch_target, clampf(delta * 38.0, 0.0, 1.0))
	_recoil_yaw_target = lerpf(_recoil_yaw_target, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	_recoil_yaw_kick = lerpf(_recoil_yaw_kick, _recoil_yaw_target, clampf(delta * 36.0, 0.0, 1.0))
	_recoil_fov_kick = lerpf(_recoil_fov_kick, 0.0, clampf(delta * 10.5, 0.0, 1.0))
	_recoil_roll_kick = lerpf(_recoil_roll_kick, 0.0, clampf(delta * 13.0, 0.0, 1.0))

	if _camera != null:
		var hip_fov: float = 87.0 if (sprinting and horizontal_speed_ratio > 0.8) else 80.0
		hip_fov = lerpf(hip_fov, 93.0, slide_blend)
		var target_fov: float = lerpf(hip_fov, custom_ads_fov, ads_blend) + _recoil_fov_kick
		var fov_rate: float = 18.0 if _recoil_fov_kick > 0.05 else 12.0
		_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * fov_rate, 0.0, 1.0))
		_shake_time += delta * 34.0
		_shake_trauma = maxf(_shake_trauma - delta * 2.8, 0.0)
		var shake_mag: float = _shake_trauma * _shake_trauma
		_camera.h_offset = sin(_shake_time * 1.7) * 0.055 * shake_mag
		_camera.v_offset = cos(_shake_time * 2.3) * 0.045 * shake_mag
		_camera.rotation.x = _recoil_pitch_kick
		_camera.rotation.y = _recoil_yaw_kick
		_camera.rotation.z = deg_to_rad(-4.2) * slide_blend * (1.0 - ads_blend * 0.6) + sin(_shake_time * 1.9) * 0.025 * shake_mag + _recoil_roll_kick


func _compute_capsule_surface_dist(point: Vector3, up_dir: Vector3) -> Dictionary:
	var seg_a: Vector3 = global_position + up_dir * CAPSULE_RADIUS
	var seg_b: Vector3 = global_position + up_dir * maxf(_current_height - CAPSULE_RADIUS, CAPSULE_RADIUS)
	var closest_axis: Vector3 = Geometry3D.get_closest_point_to_segment(point, seg_a, seg_b)
	var axis_to_pt: Vector3 = point - closest_axis
	var axis_dist: float = axis_to_pt.length()
	var surf_dist: float = maxf(0.0, axis_dist - CAPSULE_RADIUS)
	return {"axis_to_pt": axis_to_pt, "axis_dist": axis_dist, "surf_dist": surf_dist}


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


func activate_overcharge(duration: float = 8.0) -> void:
	overcharge_timer = maxf(overcharge_timer, duration)
	overcharge_changed.emit(overcharge_timer)
	heal(35.0)


func teleport_to_spawn(xf: Transform3D, with_shield_sec: float = 2.0) -> void:
	current_hp = max_hp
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
	_grapple_timer = 0.0
	_grapple_cooldown_timer = 0.0
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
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
	overcharge_changed.emit(0.0)
	health_changed.emit(current_hp, max_hp)


func apply_network_damage(new_hp: float, dmg_amount: float, attacker_pos: Vector3, knockback_vec: Vector3) -> void:
	if is_dead:
		return
	current_hp = clampf(new_hp, 0.0, max_hp)
	_regen_delay = 5.0
	if dmg_amount > 0.0:
		player_damaged.emit(dmg_amount)
		add_camera_shake(clampf(dmg_amount / 90.0, 0.08, 0.34))
		if knockback_vec.length_squared() > 0.01:
			velocity += knockback_vec
		else:
			var away: Vector3 = global_position - attacker_pos
			var tangent: Vector3 = away - up_direction * away.dot(up_direction)
			if tangent.length_squared() > 0.01:
				velocity += tangent.normalized() * 3.8
		_pitch = clampf(_pitch + 0.028, deg_to_rad(-85.0), deg_to_rad(85.0))
		if _camera_pivot != null:
			_camera_pivot.rotation.x = _pitch
	health_changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		is_dead = true
		_is_grappling = false
		player_died.emit()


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
	_regen_delay = 5.0
	current_hp = maxf(0.0, current_hp - amount)
	player_damaged.emit(amount)
	health_changed.emit(current_hp, max_hp)

	# Knockback radially away from attacker + slight upward pop.
	var away: Vector3 = global_position - attacker_pos
	var tangent: Vector3 = away - up_direction * away.dot(up_direction)
	if tangent.length_squared() < 0.01:
		tangent = global_transform.basis.z
	velocity += (tangent.normalized() * 6.8) + (up_direction * 3.2)

	# Subtle camera flinch upwards.
	_pitch = clampf(_pitch + 0.065, deg_to_rad(-85.0), deg_to_rad(85.0))
	if _camera_pivot != null:
		_camera_pivot.rotation.x = _pitch

	if current_hp <= 0.0:
		is_dead = true
		player_died.emit()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	health_changed.emit(current_hp, max_hp)


func reset_vitality() -> void:
	current_hp = max_hp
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
	_grapple_timer = 0.0
	_grapple_cooldown_timer = 0.0
	_grapple_stall_timer = 0.0
	_grapple_contact_timer = 0.0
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
	overcharge_changed.emit(0.0)
	health_changed.emit(current_hp, max_hp)


func _apply_height(height: float, eye_y: float) -> void:
	if _collision_shape != null:
		var cap: CapsuleShape3D = _collision_shape.shape as CapsuleShape3D
		if cap != null:
			cap.height = height
		_collision_shape.position.y = height * 0.5
	if _camera_pivot != null:
		_camera_pivot.position.y = eye_y


func _can_stand_up(target_up: Vector3) -> bool:
	var from_pos: Vector3 = global_position + target_up * crouch_height
	var to_pos: Vector3 = from_pos + target_up * 0.90
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collision_mask = 1 | 2
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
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
