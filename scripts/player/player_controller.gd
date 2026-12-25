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

const SLIDE_DURATION: float = 0.68
const SLIDE_COOLDOWN: float = 0.95
const SLIDE_EYE_Y: float = 1.08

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
@export var max_vertical_speed: float = 35.0
@export var spawn_height_offset: float = 0.25

@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D
@onready var _collision_shape: CollisionShape3D = $CollisionShape3D

var horizontal_speed_ratio: float = 0.0
var vertical_velocity_local: float = 0.0
var is_grounded: bool = false
var is_crouching: bool = false
var is_sliding: bool = false
var slide_blend: float = 0.0
var is_in_water: bool = false
var water_submerged_depth: float = 0.0
var is_aiming: bool = false
var ads_blend: float = 0.0
var custom_ads_fov: float = 54.0
var overcharge_timer: float = 0.0
var current_hp: float = 100.0
var is_dead: bool = false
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
var _was_crouch_pressed: bool = false
var _shake_trauma: float = 0.0
var _shake_time: float = 0.0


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
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health_changed.emit(current_hp, max_hp)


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

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		last_mouse_delta += mm.relative
		var gs_scale: float = 1.0
		var gs: Node = get_node_or_null("/root/GameSettings")
		if gs != null:
			gs_scale = float(gs.get("mouse_sensitivity_scale"))
		var sens: float = mouse_sensitivity * gs_scale * lerpf(1.0, ads_sensitivity_scale, ads_blend)
		rotate_object_local(Vector3.UP, -mm.relative.x * sens)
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
	if _regen_delay > 0.0:
		_regen_delay = maxf(_regen_delay - delta, 0.0)
	elif current_hp < max_hp:
		current_hp = minf(max_hp, current_hp + 4.0 * delta)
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

	if not is_sliding and is_on_floor() and crouch_just_pressed and _slide_cooldown_timer <= 0.0 and (Input.is_action_pressed("sprint") or horizontal_speed_ratio > 1.08) and horizontal_vel.length() > 4.5:
		is_sliding = true
		is_crouching = true
		_slide_timer = SLIDE_DURATION
		_slide_cooldown_timer = SLIDE_COOLDOWN
		_slide_dir = horizontal_vel.normalized()
		slide_started.emit()
	elif is_sliding:
		_slide_timer -= delta
		if _slide_timer <= 0.0 or (not want_crouch and _slide_timer < SLIDE_DURATION - 0.25):
			is_sliding = false

	if want_crouch or is_sliding:
		is_crouching = true
	elif is_crouching and _can_stand_up(target_up):
		is_crouching = false

	slide_blend = lerpf(slide_blend, 1.0 if is_sliding else 0.0, clampf(delta * 14.0, 0.0, 1.0))

	var target_h: float = crouch_height if is_crouching else standing_height
	var target_eye: float = SLIDE_EYE_Y if is_sliding else (crouch_eye_y if is_crouching else standing_eye_y)
	_current_height = lerpf(_current_height, target_h, clampf(delta * 11.0, 0.0, 1.0))
	var eye_y: float = lerpf(_camera_pivot.position.y if _camera_pivot != null else target_eye, target_eye, clampf(delta * 12.0, 0.0, 1.0))
	_apply_height(_current_height, eye_y)

	var want_aim: bool = Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if want_aim != is_aiming:
		is_aiming = want_aim
		aim_toggled.emit(is_aiming)
	ads_blend = lerpf(ads_blend, 1.0 if is_aiming else 0.0, clampf(delta * 13.0, 0.0, 1.0))

	var sprinting: bool = (not is_crouching) and (not is_sliding) and (not is_aiming) and Input.is_action_pressed("sprint")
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
			var steered: Vector3 = _slide_dir + wish_dir * (0.22 * delta * 6.0)
			steered -= target_up * steered.dot(target_up)
			if steered.length_squared() > 0.0001:
				_slide_dir = steered.normalized()
		var slide_t: float = 1.0 - clampf(_slide_timer / SLIDE_DURATION, 0.0, 1.0)
		var slide_spd: float = lerpf(sprint_speed * 1.42, crouch_speed * 1.05, slide_t * slide_t)
		if is_in_water:
			slide_spd *= 0.78
		if overcharge_timer > 0.0:
			slide_spd *= 1.15
		horizontal_vel = horizontal_vel.lerp(_slide_dir * slide_spd, clampf(delta * 18.0, 0.0, 1.0))
	else:
		var accel: float = ground_accel if is_on_floor() else air_accel
		horizontal_vel = horizontal_vel.lerp(wish_dir * speed, clampf(accel * delta, 0.0, 1.0))

	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		vertical_speed = jump_velocity
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		is_sliding = false
		_slide_timer = 0.0
		jumped.emit()
	else:
		if is_on_floor() and vertical_speed < 0.0:
			vertical_speed = -0.8
		else:
			vertical_speed -= gravity * delta

	vertical_speed = clampf(vertical_speed, -max_vertical_speed, max_vertical_speed)
	var was_grounded: bool = is_grounded
	var prev_vertical_speed: float = vertical_speed

	velocity = horizontal_vel + target_up * vertical_speed
	move_and_slide()

	is_grounded = is_on_floor()
	vertical_velocity_local = velocity.dot(target_up)
	horizontal_speed_ratio = (velocity - target_up * vertical_velocity_local).length() / maxf(walk_speed, 0.01)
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

	if _camera != null:
		var hip_fov: float = 87.0 if (sprinting and horizontal_speed_ratio > 0.8) else 80.0
		hip_fov = lerpf(hip_fov, 91.0, slide_blend)
		var target_fov: float = lerpf(hip_fov, custom_ads_fov, ads_blend)
		_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))
		_shake_time += delta * 34.0
		_shake_trauma = maxf(_shake_trauma - delta * 2.8, 0.0)
		var shake_mag: float = _shake_trauma * _shake_trauma
		_camera.h_offset = sin(_shake_time * 1.7) * 0.055 * shake_mag
		_camera.v_offset = cos(_shake_time * 2.3) * 0.045 * shake_mag
		_camera.rotation.z = deg_to_rad(-3.4) * slide_blend * (1.0 - ads_blend * 0.6) + sin(_shake_time * 1.9) * 0.025 * shake_mag


func consume_mouse_delta() -> Vector2:
	var delta: Vector2 = last_mouse_delta
	last_mouse_delta = Vector2.ZERO
	return delta


func activate_overcharge(duration: float = 8.0) -> void:
	overcharge_timer = maxf(overcharge_timer, duration)
	overcharge_changed.emit(overcharge_timer)
	heal(30.0)


func apply_impulse(impulse: Vector3) -> void:
	velocity += impulse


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
	is_sliding = false
	slide_blend = 0.0
	_slide_timer = 0.0
	_slide_cooldown_timer = 0.0
	_was_crouch_pressed = false
	_shake_trauma = 0.0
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
