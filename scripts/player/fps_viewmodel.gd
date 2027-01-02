class_name FPSViewmodel
extends Node3D

signal blaster_changed(index: int, total: int)
signal weapon_unlock_changed(unlocked: Array[bool])
signal locked_weapon_requested(index: int)

const STARTER_UNLOCKED: Array[bool] = [true, true, true, false, false, false]

const BLASTER_PATHS: Array[String] = [
	"res://assets/models/weapons/kenney_blaster/blaster-d.glb",
	"res://assets/models/weapons/kenney_blaster/blaster-a.glb",
	"res://assets/models/weapons/kenney_blaster/blaster-b.glb",
	"res://assets/models/weapons/kenney_blaster/blaster-c.glb",
	"res://assets/models/weapons/kenney_blaster/blaster-e.glb",
	"res://assets/models/weapons/kenney_blaster/blaster-f.glb",
]
const SCOPE_SMALL_PATH: String = "res://assets/models/weapons/kenney_blaster/scope-small.glb"
const SCOPE_LARGE_PATH: String = "res://assets/models/weapons/kenney_blaster/scope-large-a.glb"
const GRAPPLE_LAUNCHER_PATH: String = "res://assets/models/blender/grapple_wrist_launcher.glb"
const HOLO_SIGHT_SMALL_PATH: String = "res://assets/models/blender/holo_sight_small.glb"
const HOLO_SIGHT_LARGE_PATH: String = "res://assets/models/blender/holo_sight_large.glb"
const DISSOLVE_SHADER_PATH: String = "res://shaders/player_dissolve.gdshader"
const DEATH_DISSOLVE_DURATION: float = 0.62
const RAIL_YS: Array[float] = [0.184, 0.153, 0.1134, 0.171, 0.100, 0.133]
const SCOPE_ZS: Array[float] = [0.04, 0.02, 0.02, 0.02, 0.04, 0.04]
const ADS_FOVS: Array[float] = [37.0, 41.0, 80.0, 40.0, 23.0, 20.0]

@export var player_path: NodePath
@export var arms_assets_dir: String = "res://assets/models/arms"
@export var base_position: Vector3 = Vector3(0.24, -0.24, -0.52)
@export var sway_amount: float = 0.0018
@export var sway_rot_amount: float = 0.0025
@export var bob_freq: float = 9.5
@export var bob_amp_x: float = 0.018
@export var bob_amp_y: float = 0.016

@onready var _weapon_rig: Node3D = $WeaponRig
@onready var _weapon_anchor: Node3D = $WeaponRig/WeaponAnchor
@onready var _arms_anchor: Node3D = $WeaponRig/ArmsAnchor
@onready var _muzzle_point: Marker3D = $WeaponRig/MuzzlePoint
@onready var _muzzle_flash: MeshInstance3D = $WeaponRig/MuzzlePoint/MuzzleFlashMesh
@onready var _muzzle_light: OmniLight3D = $WeaponRig/MuzzlePoint/MuzzleLight

var _player: PlayerController = null
var _current_blaster_index: int = 0
var _unlocked_weapons: Array[bool] = [true, true, true, false, false, false]
var _time: float = 0.0
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _sway_pos: Vector3 = Vector3.ZERO
var _sway_rot: Vector3 = Vector3.ZERO
var _recoil_pos: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _equip_offset: float = 0.0
var _land_dip: float = 0.0
var _land_vel: float = 0.0
var _flash_timer: float = 0.0
var _muzzle_light_enabled: bool = true
var _trigger_pull: float = 0.0
var _trigger_finger: Node3D = null
var _trigger_base_z: float = -0.025
var _left_arm_root: Node3D = null
var _left_foregrip_z: float = 0.0
var _grapple_blend: float = 0.0
var _grapple_kick: float = 0.0
var _mantle_blend: float = 0.0
var _grapple_launcher: Node3D = null
var _docked_grapple_claw: Node3D = null
var _grapple_muzzle: Marker3D = null
var _sprint_blend: float = 0.0
var _crouch_blend: float = 0.0
var _fire_sprint_lock: float = 0.0
var _reload_active: bool = false
var _reload_elapsed: float = 0.0
var _reload_duration: float = 1.0
var _charge_ratio: float = 0.0
var _optic_offset: Vector3 = Vector3(0.0, 0.24, 0.04)
var _toon_shader: Shader = null
var _toon_mat_cache: Dictionary = {}
var _dissolve_mat: ShaderMaterial = null
var _was_player_dead: bool = false
var _vm_dissolve_active: bool = false
var _death_dissolve_t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_priority = -5
	_rng.randomize()
	_player = get_node_or_null(player_path) as PlayerController
	if _player != null:
		_player.landed.connect(_on_player_landed)
		_player.grapple_fired.connect(_on_player_grapple_fired)
		_player.mantle_started.connect(cancel_reload)

	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		_toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader
	if ResourceLoader.exists(DISSOLVE_SHADER_PATH):
		var d_sh: Shader = load(DISSOLVE_SHADER_PATH) as Shader
		if d_sh != null:
			_dissolve_mat = ShaderMaterial.new()
			_dissolve_mat.shader = d_sh
			_dissolve_mat.set_shader_parameter("voxel_density", 26.0)
			_dissolve_mat.set_shader_parameter("vertical_span", 0.75)
			_dissolve_mat.set_shader_parameter("float_drift", 0.10)
			_dissolve_mat.set_shader_parameter("base_color", Color(0.10, 0.16, 0.24, 1.0))
			_dissolve_mat.set_shader_parameter("edge_color", Color(0.18, 0.92, 1.0, 1.0))
			_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)

	if _weapon_rig != null:
		_weapon_rig.position = base_position

	_setup_arms()
	equip_blaster(0, false)
	_build_muzzle_star()
	_disable_shadows_recursive(self)


func _build_muzzle_star() -> void:
	if _muzzle_flash == null:
		return
	var star_mat: Material = _muzzle_flash.material_override
	var sizes: Array[Vector3] = [
		Vector3(0.26, 0.032, 0.032),
		Vector3(0.032, 0.26, 0.032),
		Vector3(0.030, 0.030, 0.28),
	]
	for sz: Vector3 in sizes:
		var bm: BoxMesh = BoxMesh.new()
		bm.size = sz
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = star_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_muzzle_flash.add_child(mi)


func _unhandled_input(event: InputEvent) -> void:
	if _player != null and _player.is_dead:
		return
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			var idx: int = int(ke.keycode) - int(KEY_1)
			if idx >= 0 and idx < BLASTER_PATHS.size():
				if is_weapon_unlocked(idx):
					equip_blaster(idx, true)
				else:
					locked_weapon_requested.emit(idx)
	elif event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _player != null and _player.is_dead:
			return
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cycle_unlocked_blaster(-1)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cycle_unlocked_blaster(1)


func _cycle_unlocked_blaster(step: int) -> void:
	var total: int = BLASTER_PATHS.size()
	for offset: int in range(1, total + 1):
		var cand: int = (_current_blaster_index + step * offset + total * 2) % total
		if is_weapon_unlocked(cand):
			equip_blaster(cand, true)
			return


func is_weapon_unlocked(index: int) -> bool:
	var idx: int = clampi(index, 0, BLASTER_PATHS.size() - 1)
	return idx < _unlocked_weapons.size() and _unlocked_weapons[idx]


func get_unlocked_weapons() -> Array[bool]:
	return _unlocked_weapons.duplicate()


func reset_to_starter_weapons(equip_default: bool = true) -> void:
	_unlocked_weapons = STARTER_UNLOCKED.duplicate()
	weapon_unlock_changed.emit(_unlocked_weapons.duplicate())
	if equip_default or not is_weapon_unlocked(_current_blaster_index):
		equip_blaster(0, false)


func unlock_weapon(index: int, auto_equip: bool = true) -> bool:
	var idx: int = clampi(index, 0, BLASTER_PATHS.size() - 1)
	var was_locked: bool = not is_weapon_unlocked(idx)
	_unlocked_weapons[idx] = true
	if was_locked:
		weapon_unlock_changed.emit(_unlocked_weapons.duplicate())
	if auto_equip:
		equip_blaster(idx, true)
	return was_locked


func is_weapon_busy_for_mantle() -> bool:
	return _mantle_blend > 0.08


static func _exp_smooth(rate: float, dt: float) -> float:
	return clampf(1.0 - exp(-rate * dt), 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta

	var player_dead: bool = _player != null and _player.is_dead
	if player_dead and not _was_player_dead:
		_was_player_dead = true
		_vm_dissolve_active = true
		_death_dissolve_t = 0.0
		cancel_reload()
		_charge_ratio = 0.0
		_flash_timer = 0.0
		if _muzzle_flash != null:
			_muzzle_flash.visible = false
		if _muzzle_light != null:
			_muzzle_light.light_energy = 0.0
		if _dissolve_mat != null:
			_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)
			_set_vm_dissolve_recursive(self, true)
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		var scene_root: Node = get_tree().current_scene if get_tree().current_scene != null else (_player.get_parent() if _player != null else null)
		if cam != null and scene_root != null:
			var pool: CombatFXPool = CombatFXPool.get_or_create(scene_root)
			if pool != null:
				pool.spawn_first_person_death_fx(cam.global_transform, Color(0.20, 0.92, 1.0, 1.0))
	elif not player_dead and _was_player_dead:
		_restore_from_death_dissolve()

	if player_dead:
		_death_dissolve_t = minf(_death_dissolve_t + delta / DEATH_DISSOLVE_DURATION, 1.0)
		var ease_p: float = _death_dissolve_t * _death_dissolve_t * (3.0 - 2.0 * _death_dissolve_t)
		if _dissolve_mat != null:
			_dissolve_mat.set_shader_parameter("dissolve_amount", _death_dissolve_t)
		if _death_dissolve_t >= 1.0:
			_vm_dissolve_active = false
			if _weapon_rig != null:
				_weapon_rig.visible = false
			if _left_arm_root != null:
				_left_arm_root.visible = false
		else:
			if _weapon_rig != null:
				_weapon_rig.visible = true
				_weapon_rig.position = base_position + Vector3(-0.06, -0.22, 0.08) * ease_p
				_weapon_rig.rotation = Vector3(0.38, 0.18, -0.48) * ease_p
			if _left_arm_root != null:
				_left_arm_root.visible = true
		return

	var speed_ratio: float = 0.0
	var vertical_vel: float = 0.0
	var grounded: bool = true
	var mouse_delta: Vector2 = Vector2.ZERO

	if _player != null:
		speed_ratio = _player.horizontal_speed_ratio
		vertical_vel = _player.vertical_velocity_local
		grounded = _player.is_grounded
		mouse_delta = _player.consume_mouse_delta()

	# Idle breathing
	var idle_pos: Vector3 = Vector3(
		sin(_time * 1.15) * 0.004,
		sin(_time * 2.1) * 0.006,
		0.0
	)
	var idle_rot: Vector3 = Vector3(
		sin(_time * 2.1 + 0.5) * 0.008,
		cos(_time * 1.15) * 0.006,
		0.0
	)

	# Walk/sprint bobbing (figure-eight)
	var target_bob_weight: float = clampf(speed_ratio, 0.0, 1.65) if grounded else 0.0
	_bob_weight = lerpf(_bob_weight, target_bob_weight, clampf(delta * 10.0, 0.0, 1.0))
	if _bob_weight > 0.01:
		_bob_phase += delta * bob_freq * (0.75 + 0.45 * minf(speed_ratio, 1.65))
	var bob_pos: Vector3 = Vector3(
		cos(_bob_phase * 0.5) * bob_amp_x * _bob_weight,
		absf(sin(_bob_phase * 0.5)) * -bob_amp_y * _bob_weight,
		0.0
	)
	var bob_rot: Vector3 = Vector3(
		sin(_bob_phase) * 0.012 * _bob_weight,
		cos(_bob_phase * 0.5) * 0.014 * _bob_weight,
		-cos(_bob_phase * 0.5) * 0.02 * _bob_weight
	)

	# Mouse sway
	var target_sway_pos: Vector3 = Vector3(
		clampf(-mouse_delta.x * sway_amount, -0.06, 0.06),
		clampf(mouse_delta.y * sway_amount, -0.05, 0.05),
		0.0
	)
	var target_sway_rot: Vector3 = Vector3(
		clampf(-mouse_delta.y * sway_rot_amount, -0.10, 0.10),
		clampf(-mouse_delta.x * sway_rot_amount, -0.12, 0.12),
		clampf(mouse_delta.x * sway_rot_amount * 1.2, -0.12, 0.12)
	)
	_sway_pos = _sway_pos.lerp(target_sway_pos, _exp_smooth(12.0, delta))
	_sway_rot = _sway_rot.lerp(target_sway_rot, _exp_smooth(12.0, delta))

	# Jump / air tilt and spring-damped landing dip
	var air_offset_y: float = clampf(-vertical_vel * 0.0045, -0.05, 0.045) if not grounded else 0.0
	var sim_dt: float = minf(delta, 0.033)
	var spring_force: float = (-_land_dip * 95.0) - (_land_vel * 14.0)
	_land_vel += spring_force * sim_dt
	_land_dip += _land_vel * sim_dt

	# Recoil & equip recovery
	_recoil_pos = _recoil_pos.lerp(Vector3.ZERO, _exp_smooth(14.0, delta))
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, _exp_smooth(13.0, delta))
	_equip_offset = lerpf(_equip_offset, 0.0, _exp_smooth(9.0, delta))
	_trigger_pull = lerpf(_trigger_pull, 0.0, _exp_smooth(18.0, delta))
	if _trigger_finger != null:
		_trigger_finger.rotation.x = _trigger_pull * 0.45
		_trigger_finger.position.z = _trigger_base_z + _trigger_pull * 0.018

	if _docked_grapple_claw != null:
		var grappling: bool = _player != null and _player.is_grappling()
		if _docked_grapple_claw.visible == grappling:
			_docked_grapple_claw.visible = not grappling

	var ads_blend: float = _player.ads_blend if _player != null else 0.0
	var motion_scale: float = lerpf(1.0, 0.12, ads_blend)
	var ads_z: float = -0.24 if is_sniper_optic() else -0.31
	var ads_pos: Vector3 = Vector3(-_optic_offset.x, -_optic_offset.y, ads_z)
	var target_base: Vector3 = base_position.lerp(ads_pos, ads_blend)

	if _fire_sprint_lock > 0.0:
		_fire_sprint_lock = maxf(_fire_sprint_lock - delta, 0.0)
	var grappling_now: bool = _player != null and _player.is_grappling()
	if _player != null and _player.is_dead:
		_grapple_blend = 0.0
		_grapple_kick = 0.0
	else:
		var grapple_target: float = 1.0 if grappling_now else 0.0
		var grapple_speed: float = 15.0 if grappling_now else 11.5
		_grapple_blend = lerpf(_grapple_blend, grapple_target, _exp_smooth(grapple_speed, delta))
		_grapple_kick = lerpf(_grapple_kick, 0.0, _exp_smooth(14.0, delta))
	var g_smooth: float = _grapple_blend * _grapple_blend * (3.0 - 2.0 * _grapple_blend)

	var want_sprint_pose: bool = (
		_player != null
		and not grappling_now
		and grounded
		and not _player.is_crouching
		and not _player.is_aiming
		and _fire_sprint_lock <= 0.0
		and _player.is_sprinting
		and speed_ratio > 0.9
	)
	_sprint_blend = lerpf(_sprint_blend, 1.0 if want_sprint_pose else 0.0, _exp_smooth(9.5, delta))
	var want_crouch: bool = _player != null and _player.is_crouching
	_crouch_blend = lerpf(_crouch_blend, 1.0 if want_crouch else 0.0, _exp_smooth(10.0, delta))

	var reload_pos: Vector3 = Vector3.ZERO
	var reload_rot: Vector3 = Vector3.ZERO
	var reload_env: float = 0.0
	var reload_p: float = 0.0
	if _reload_active:
		_reload_elapsed += delta
		reload_p = clampf(_reload_elapsed / maxf(_reload_duration, 0.01), 0.0, 1.0)
		reload_env = sin(reload_p * PI)
		var bump: float = exp(-pow((reload_p - 0.68) * 11.0, 2.0))
		reload_pos = Vector3(-0.045 * reload_env, -0.075 * reload_env + 0.032 * bump, 0.03 * reload_env)
		reload_rot = Vector3(0.28 * reload_env - 0.14 * bump, 0.26 * reload_env, -0.44 * reload_env)
		if _reload_elapsed >= _reload_duration:
			_reload_active = false
			_reload_elapsed = 0.0
	var slide_b: float = _player.slide_blend if _player != null else 0.0
	var slide_pos: Vector3 = Vector3(-0.025, -0.022, 0.02) * slide_b * (1.0 - ads_blend)
	var slide_rot: Vector3 = Vector3(0.06, 0.12, -0.27) * slide_b * (1.0 - ads_blend)
	var charge_vib: Vector3 = Vector3.ZERO
	if _charge_ratio > 0.02:
		var amp: float = 0.0024 * _charge_ratio
		charge_vib = Vector3(sin(_time * 83.0) * amp, cos(_time * 97.0) * amp, 0.012 * _charge_ratio)

	var sprint_pos: Vector3 = Vector3(-0.065, -0.045, 0.035) * _sprint_blend * (1.0 - ads_blend)
	var sprint_rot: Vector3 = Vector3(-0.12, 0.32, -0.18) * _sprint_blend * (1.0 - ads_blend)
	var crouch_pos: Vector3 = Vector3(0.0, -0.015, 0.0) * _crouch_blend * (1.0 - ads_blend)
	var crouch_rot: Vector3 = Vector3(0.0, 0.0, -0.075) * _crouch_blend * (1.0 - ads_blend)
	var air_pitch: float = clampf(-vertical_vel * 0.006, -0.08, 0.08) * (0.0 if grounded else motion_scale)

	var mantling_now: bool = _player != null and _player.is_mantling()
	var mantle_p: float = _player.get_mantle_progress() if mantling_now else 0.0
	var mantle_target: float = 1.0 if mantling_now else 0.0
	_mantle_blend = lerpf(_mantle_blend, mantle_target, _exp_smooth(18.0 if mantling_now else 12.0, delta))
	var m_smooth: float = _mantle_blend * _mantle_blend * (3.0 - 2.0 * _mantle_blend)

	var normal_rig_pos: Vector3 = target_base + sprint_pos + crouch_pos + slide_pos + reload_pos + charge_vib + (idle_pos + bob_pos + _sway_pos) * motion_scale + _recoil_pos + Vector3(0.0, (air_offset_y + _land_dip) * motion_scale - _equip_offset, 0.0)
	var normal_rig_rot: Vector3 = sprint_rot + crouch_rot + slide_rot + reload_rot + (idle_rot + bob_rot + _sway_rot) * motion_scale + _recoil_rot + Vector3(-_equip_offset * 1.4 + air_pitch, 0.0, 0.0)

	# One-handed raised right-hand carry while left arm fires the grapple hook.
	var raised_rig_pos: Vector3 = Vector3(0.40, -0.19, -0.52) + (idle_pos + bob_pos * 0.45 + _sway_pos * 0.65) + Vector3(0.0, air_offset_y * 0.6, 0.0)
	var raised_rig_rot: Vector3 = Vector3(0.88, 0.30, -0.30) + (idle_rot + _sway_rot * 0.5) + Vector3(air_pitch * 0.6, 0.0, 0.0)

	# Tucked low right-hand weapon carry while climbing a ledge / roof corner.
	var heave_dip: float = sin(clampf((mantle_p - 0.14) / 0.72, 0.0, 1.0) * PI)
	var mantle_rig_pos: Vector3 = Vector3(0.32, -0.39 - 0.10 * heave_dip, -0.44)
	var mantle_rig_rot: Vector3 = Vector3(0.52 + 0.16 * heave_dip, 0.44, -0.48)

	if _weapon_rig != null:
		var in_sniper_scope: bool = is_sniper_optic() and ads_blend >= 0.76 and g_smooth <= 0.02 and m_smooth <= 0.02 and not _reload_active
		_weapon_rig.visible = not in_sniper_scope
		if m_smooth > 0.001:
			var m_base_pos: Vector3 = normal_rig_pos.lerp(raised_rig_pos, g_smooth)
			var m_base_rot: Basis = Basis.from_euler(normal_rig_rot).slerp(Basis.from_euler(raised_rig_rot), g_smooth)
			_weapon_rig.position = m_base_pos.lerp(mantle_rig_pos, m_smooth)
			_weapon_rig.basis = m_base_rot.slerp(Basis.from_euler(mantle_rig_rot), m_smooth)
		elif g_smooth <= 0.001:
			_weapon_rig.position = normal_rig_pos
			_weapon_rig.rotation = normal_rig_rot
		else:
			var normal_basis: Basis = Basis.from_euler(normal_rig_rot)
			var raised_basis: Basis = Basis.from_euler(raised_rig_rot)
			_weapon_rig.position = normal_rig_pos.lerp(raised_rig_pos, g_smooth)
			_weapon_rig.basis = normal_basis.slerp(raised_basis, g_smooth)

	if _left_arm_root != null:
		if m_smooth > 0.001:
			var base_fore_xf: Transform3D = Transform3D(Basis.from_euler(normal_rig_rot), normal_rig_pos) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, _left_foregrip_z))
			var s_l: Vector3 = Vector3(-0.46, -0.38, 0.46)
			var w_l: Vector3 = Vector3(-0.04, -0.06, -0.18)
			var u_l: Vector3 = (w_l - s_l).normalized()
			var s_c: Vector3 = Vector3(-0.42, -0.38, -0.02)
			# Left hand reaches UP to grab the roof corner, then pushes DOWN past the chest as player climbs over!
			var pull_t: float = smoothstep(0.18, 0.78, mantle_p)
			var w_cam_m: Vector3 = Vector3(-0.14, 0.09, -0.60).lerp(Vector3(-0.20, -0.33, -0.45), pull_t)
			var m_aim: Vector3 = (w_cam_m - s_c).normalized()
			var m_rot: Basis = Basis(Quaternion(m_aim, 0.45) * Quaternion(u_l, m_aim))
			var m_orig: Vector3 = s_c - (m_rot * s_l)
			var mantle_cam_xf: Transform3D = Transform3D(m_rot, m_orig)
			_left_arm_root.global_transform = global_transform * base_fore_xf.interpolate_with(mantle_cam_xf, m_smooth)
		elif g_smooth <= 0.001:
			if _reload_active:
				var hand_dip: float = sin(clampf(reload_p * 1.15, 0.0, 1.0) * PI)
				_left_arm_root.transform = Transform3D(Basis.IDENTITY, Vector3(0.03 * reload_env, -0.14 * hand_dip, _left_foregrip_z + 0.08 * reload_env))
			else:
				_left_arm_root.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, _left_foregrip_z))
		else:
			var normal_rig_xf: Transform3D = Transform3D(Basis.from_euler(normal_rig_rot), normal_rig_pos)
			var foregrip_cam_xf: Transform3D = normal_rig_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, _left_foregrip_z))

			# Natural left arm forearm vector in LeftArmRoot local space (shoulder -> wrist).
			var s_local: Vector3 = Vector3(-0.46, -0.38, 0.46)
			var w_local: Vector3 = Vector3(-0.04, -0.06, -0.18)
			var u_local: Vector3 = (w_local - s_local).normalized()

			# Pivot around an off-screen left shoulder so the forearm, bracer & wrist launcher clearly show.
			var s_cam: Vector3 = Vector3(-0.42, -0.38, -0.02)
			var w_cam_base: Vector3 = Vector3(-0.18, -0.14, -0.68)
			var aim_dir: Vector3 = (w_cam_base - s_cam).normalized()
			if grappling_now:
				var anchor_local: Vector3 = to_local(_player.get_grapple_point())
				var to_anchor: Vector3 = anchor_local - s_cam
				if to_anchor.length_squared() > 0.001:
					var target_dir: Vector3 = to_anchor.normalized()
					aim_dir = aim_dir.lerp(target_dir, 0.25)
					aim_dir.x = clampf(aim_dir.x, -0.10, 0.48)
					aim_dir.y = clampf(aim_dir.y, -0.04, 0.50)
					aim_dir.z = minf(aim_dir.z, -0.68)
					aim_dir = aim_dir.normalized()

			var rot_q: Quaternion = Quaternion(u_local, aim_dir)
			var roll_q: Quaternion = Quaternion(aim_dir, 0.72)
			var ext_basis: Basis = Basis(roll_q * rot_q)
			var kick_off: Vector3 = -aim_dir * (_grapple_kick * 0.065) + Vector3(sin(_time * 26.0), cos(_time * 31.0), 0.0) * 0.0025
			var ext_origin: Vector3 = (s_cam + kick_off) - (ext_basis * s_local)
			var extended_cam_xf: Transform3D = Transform3D(ext_basis, ext_origin)

			var blended_cam_xf: Transform3D = foregrip_cam_xf.interpolate_with(extended_cam_xf, g_smooth)
			_left_arm_root.global_transform = global_transform * blended_cam_xf

	# Muzzle flash timer / railgun charge glow
	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		var active: bool = _flash_timer > 0.0
		if _muzzle_flash != null:
			_muzzle_flash.visible = active
		if _muzzle_light != null:
			_muzzle_light.light_energy = (3.2 if active else 0.0) if _muzzle_light_enabled else 0.0
	elif _charge_ratio > 0.05:
		if _muzzle_flash != null:
			_muzzle_flash.visible = true
			var cs: float = lerpf(0.28, 1.15, _charge_ratio)
			_muzzle_flash.scale = Vector3(cs, cs, cs)
			var fm: StandardMaterial3D = _muzzle_flash.material_override as StandardMaterial3D
			if fm != null:
				fm.albedo_color = Color(0.86, 0.42, 1.0, 0.92)
		if _muzzle_light != null:
			_muzzle_light.light_color = Color(0.86, 0.42, 1.0)
			_muzzle_light.light_energy = (_charge_ratio * 2.1) if _muzzle_light_enabled else 0.0
	else:
		if _muzzle_flash != null and _muzzle_flash.visible:
			_muzzle_flash.visible = false
		if _muzzle_light != null and _muzzle_light.light_energy > 0.0:
			_muzzle_light.light_energy = 0.0


func _restore_from_death_dissolve() -> void:
	_was_player_dead = false
	_vm_dissolve_active = false
	_death_dissolve_t = 0.0
	_set_vm_dissolve_recursive(self, false)
	if _dissolve_mat != null:
		_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)
	if _weapon_rig != null:
		_weapon_rig.visible = true
	if _left_arm_root != null:
		_left_arm_root.visible = true


func _set_vm_dissolve_recursive(node: Node, enable: bool) -> void:
	if node == null or node == _muzzle_point:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if enable:
			if not mi.has_meta("orig_mat_ov"):
				mi.set_meta("orig_mat_ov", mi.material_override)
			mi.material_override = _dissolve_mat
		else:
			if mi.has_meta("orig_mat_ov"):
				mi.material_override = mi.get_meta("orig_mat_ov") as Material
	for c: Node in node.get_children():
		_set_vm_dissolve_recursive(c, enable)


func equip_blaster(index: int, animate: bool = true) -> void:
	if _was_player_dead and (_player == null or not _player.is_dead):
		_restore_from_death_dissolve()
	if _weapon_anchor == null:
		return
	var clamped_idx: int = clampi(index, 0, BLASTER_PATHS.size() - 1)
	if not is_weapon_unlocked(clamped_idx):
		locked_weapon_requested.emit(clamped_idx)
		return
	if animate and clamped_idx == _current_blaster_index and _weapon_anchor.get_child_count() > 0:
		return

	_current_blaster_index = clamped_idx
	cancel_reload()

	for child: Node in _weapon_anchor.get_children():
		child.queue_free()

	var path: String = BLASTER_PATHS[clamped_idx]
	var packed: PackedScene = load(path) as PackedScene
	if packed != null:
		var blaster_node: Node = packed.instantiate()
		if clamped_idx == 4 and blaster_node is Node3D:
			(blaster_node as Node3D).position = Vector3(0.045, 0.0, -0.55)
		if clamped_idx >= 4:
			var builtin_scope: Node = blaster_node.find_child("scope", true, false)
			if builtin_scope is Node3D:
				(builtin_scope as Node3D).visible = false
		_weapon_anchor.add_child(blaster_node)

	if clamped_idx == 2:
		_optic_offset = Vector3.ZERO
	else:
		var is_large_optic: bool = clamped_idx >= 4
		_optic_offset = _build_holo_sight(_weapon_anchor, RAIL_YS[clamped_idx], SCOPE_ZS[clamped_idx], is_large_optic)
	_apply_toon_recursive(_weapon_anchor)
	_disable_shadows_recursive(_weapon_anchor)

	if _weapon_rig != null:
		_weapon_rig.visible = true
	if _player != null:
		_player.custom_ads_fov = ADS_FOVS[clamped_idx]
		_player.ads_allowed = (clamped_idx != 2)

	if _muzzle_point != null:
		var muzzle_offsets: Array[Vector3] = [
			Vector3(0.0, 0.055, -0.47), # blaster-d
			Vector3(0.0, 0.055, -0.39), # blaster-a
			Vector3(0.0, 0.045, -0.28), # blaster-b
			Vector3(0.0, 0.055, -0.27), # blaster-c
			Vector3(0.0, 0.050, -0.56), # blaster-e
			Vector3(0.0, 0.055, -0.66), # blaster-f
		]
		_muzzle_point.position = muzzle_offsets[clamped_idx]

	var foregrip_zs: Array[float] = [0.0, 0.02, 0.07, 0.06, -0.04, -0.05]
	_left_foregrip_z = foregrip_zs[clamped_idx]
	if _left_arm_root != null and _grapple_blend <= 0.001:
		_left_arm_root.position = Vector3(0.0, 0.0, _left_foregrip_z)
		_left_arm_root.rotation = Vector3.ZERO

	if animate:
		_equip_offset = 0.24

	blaster_changed.emit(_current_blaster_index, BLASTER_PATHS.size())


func get_current_blaster_index() -> int:
	return _current_blaster_index


func is_sniper_optic() -> bool:
	return _current_blaster_index >= 4


func weapon_has_optic() -> bool:
	return _current_blaster_index != 2


func trigger_fire(recoil_mult: float = 1.0, muzzle_color: Color = Color(1.0, 0.85, 0.35, 1.0)) -> void:
	var ads_blend: float = _player.ads_blend if _player != null else 0.0
	var recoil_scale: float = lerpf(1.0, 0.42, ads_blend) * recoil_mult
	var flash_scale: float = lerpf(1.0, 0.65, ads_blend) * clampf(0.75 + recoil_mult * 0.25, 0.75, 1.45)
	_recoil_pos += Vector3(0.0, 0.024, 0.095) * recoil_scale
	_recoil_rot += Vector3(0.13, 0.0, _rng.randf_range(-0.03, 0.03)) * recoil_scale
	_trigger_pull = 1.0
	_fire_sprint_lock = 0.28
	_flash_timer = 0.055
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		var s: float = _rng.randf_range(0.85, 1.35) * flash_scale
		_muzzle_flash.scale = Vector3(s, s, s)
		_muzzle_flash.rotation.z = _rng.randf_range(0.0, TAU)
		var fm: StandardMaterial3D = _muzzle_flash.material_override as StandardMaterial3D
		if fm != null:
			fm.albedo_color = muzzle_color
	if _muzzle_light != null:
		if _muzzle_light_enabled:
			_muzzle_light.light_color = Color(muzzle_color.r, muzzle_color.g, muzzle_color.b)
			_muzzle_light.light_energy = 3.2 * flash_scale
		else:
			_muzzle_light.light_energy = 0.0


func start_reload(duration: float) -> void:
	_reload_active = true
	_reload_elapsed = 0.0
	_reload_duration = maxf(duration, 0.2)


func cancel_reload() -> void:
	_reload_active = false
	_reload_elapsed = 0.0


func set_charge_ratio(ratio: float) -> void:
	_charge_ratio = clampf(ratio, 0.0, 1.0)


func get_muzzle_global_position() -> Vector3:
	if _muzzle_point != null:
		return _muzzle_point.global_position
	return global_position


func get_grapple_origin_global_position() -> Vector3:
	if _grapple_muzzle != null and is_instance_valid(_grapple_muzzle):
		return _grapple_muzzle.global_position
	if _grapple_launcher != null and is_instance_valid(_grapple_launcher):
		return _grapple_launcher.global_position
	return global_position


func is_weapon_raised_for_grapple() -> bool:
	return (_player != null and _player.is_grappling()) or _grapple_blend > 0.28


func _on_player_grapple_fired(_anchor_pos: Vector3) -> void:
	_grapple_kick = 1.0


func _on_player_landed(impact_speed: float) -> void:
	var strength: float = clampf(impact_speed * 0.045, 0.1, 0.65)
	_land_vel -= strength * 2.2


func _setup_arms() -> void:
	if _arms_anchor == null:
		return

	var external_arm_path: String = _find_first_glb(arms_assets_dir)
	if external_arm_path != "":
		var packed: PackedScene = load(external_arm_path) as PackedScene
		if packed != null:
			var arms_node: Node = packed.instantiate()
			_arms_anchor.add_child(arms_node)
			_left_arm_root = arms_node.find_child("LeftArmRoot", true, false) as Node3D
			_trigger_finger = arms_node.find_child("TriggerFinger", true, false) as Node3D
			if _trigger_finger != null:
				_trigger_base_z = _trigger_finger.position.z
			_attach_grapple_launcher()
			_apply_toon_recursive(arms_node)
			_disable_shadows_recursive(arms_node)
			return

	_build_stylized_arms(_arms_anchor)
	_attach_grapple_launcher()


func _attach_grapple_launcher() -> void:
	if _left_arm_root == null or not ResourceLoader.exists(GRAPPLE_LAUNCHER_PATH):
		return
	var packed: PackedScene = load(GRAPPLE_LAUNCHER_PATH) as PackedScene
	if packed == null:
		return
	var launcher: Node3D = packed.instantiate() as Node3D
	if launcher == null:
		return
	launcher.name = "GrappleWristLauncher"
	# Mounted flush on the outer upper face of Bracer_Left, pointing forward toward wrist (-Z).
	launcher.position = Vector3(-0.168, -0.096, -0.048)
	launcher.rotation = Vector3(0.40, -0.56, -0.26)
	launcher.scale = Vector3.ONE * 0.90
	_left_arm_root.add_child(launcher)
	_grapple_launcher = launcher
	_docked_grapple_claw = launcher.find_child("DockedClaw", true, false) as Node3D
	_grapple_muzzle = Marker3D.new()
	_grapple_muzzle.name = "GrappleMuzzle"
	_grapple_muzzle.position = Vector3(0.0, 0.008, -0.115)
	launcher.add_child(_grapple_muzzle)
	_apply_toon_recursive(launcher)
	_disable_shadows_recursive(launcher)


func _find_first_glb(dir_path: String) -> String:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return ""
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var lower: String = file_name.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				dir.list_dir_end()
				return dir_path.path_join(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	return ""


func _build_stylized_arms(parent: Node3D) -> void:
	var sleeve_mat: StandardMaterial3D = StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.16, 0.24, 0.34)
	sleeve_mat.roughness = 0.88

	var cuff_mat: StandardMaterial3D = StandardMaterial3D.new()
	cuff_mat.albedo_color = Color(0.26, 0.36, 0.46)
	cuff_mat.roughness = 0.82

	var glove_mat: StandardMaterial3D = StandardMaterial3D.new()
	glove_mat.albedo_color = Color(0.18, 0.19, 0.21)
	glove_mat.roughness = 0.72

	var skin_mat: StandardMaterial3D = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.84, 0.67, 0.54)
	skin_mat.roughness = 0.8

	var bracer_mat: StandardMaterial3D = StandardMaterial3D.new()
	bracer_mat.albedo_color = Color(0.22, 0.24, 0.28)
	bracer_mat.roughness = 0.58

	var holo_mat: StandardMaterial3D = StandardMaterial3D.new()
	holo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	holo_mat.albedo_color = Color(0.16, 0.76, 0.84)

	# Right arm gripping the blaster handle
	var right_wrist: Vector3 = Vector3(0.01, -0.10, 0.14)
	var right_shoulder: Vector3 = Vector3(0.32, -0.34, 0.64)
	_add_arm_limb(parent, right_shoulder, right_wrist, 0.068, 0.052, sleeve_mat, cuff_mat, bracer_mat, null)
	_add_hand(parent, right_wrist + Vector3(-0.005, 0.01, -0.025), Vector3(0.075, 0.085, 0.095), glove_mat, skin_mat, bracer_mat, true)

	# Left arm supporting the blaster forend (shifted per blaster length)
	_left_arm_root = Node3D.new()
	_left_arm_root.name = "LeftArmRoot"
	parent.add_child(_left_arm_root)
	var left_wrist: Vector3 = Vector3(-0.04, -0.06, -0.18)
	var left_shoulder: Vector3 = Vector3(-0.46, -0.38, 0.46)
	_add_arm_limb(_left_arm_root, left_shoulder, left_wrist, 0.068, 0.050, sleeve_mat, cuff_mat, bracer_mat, holo_mat)
	_add_hand(_left_arm_root, left_wrist + Vector3(0.02, 0.018, -0.01), Vector3(0.085, 0.065, 0.10), glove_mat, skin_mat, bracer_mat, false)


func _add_arm_limb(
	parent: Node3D,
	start_pos: Vector3,
	end_pos: Vector3,
	radius_start: float,
	radius_end: float,
	sleeve_mat: Material,
	cuff_mat: Material,
	bracer_mat: Material,
	holo_mat: Material
) -> void:
	var vec: Vector3 = end_pos - start_pos
	var length: float = vec.length()
	if length < 0.001:
		return

	var arm_mesh: CylinderMesh = CylinderMesh.new()
	arm_mesh.top_radius = radius_end
	arm_mesh.bottom_radius = radius_start
	arm_mesh.height = length
	arm_mesh.radial_segments = 8

	var arm: MeshInstance3D = MeshInstance3D.new()
	arm.mesh = arm_mesh
	arm.material_override = sleeve_mat
	_orient_mesh_between(arm, start_pos, end_pos)
	parent.add_child(arm)

	var cuff_start: Vector3 = end_pos - vec.normalized() * 0.08
	var cuff_mesh: CylinderMesh = CylinderMesh.new()
	cuff_mesh.top_radius = radius_end * 1.12
	cuff_mesh.bottom_radius = radius_end * 1.15
	cuff_mesh.height = 0.075
	cuff_mesh.radial_segments = 8

	var cuff: MeshInstance3D = MeshInstance3D.new()
	cuff.mesh = cuff_mesh
	cuff.material_override = cuff_mat
	_orient_mesh_between(cuff, cuff_start, end_pos)
	parent.add_child(cuff)

	# Armored sci-fi forearm bracer plate
	var bracer_start: Vector3 = end_pos - vec.normalized() * 0.28
	var bracer_end: Vector3 = end_pos - vec.normalized() * 0.07
	var bracer_mesh: BoxMesh = BoxMesh.new()
	bracer_mesh.size = Vector3(radius_end * 1.7, 0.21, radius_end * 1.15)
	var bracer: MeshInstance3D = MeshInstance3D.new()
	bracer.mesh = bracer_mesh
	bracer.material_override = bracer_mat
	_orient_mesh_between(bracer, bracer_start, bracer_end)
	parent.add_child(bracer)

	if holo_mat != null:
		var band_mesh: BoxMesh = BoxMesh.new()
		band_mesh.size = Vector3(radius_end * 1.35, 0.055, radius_end * 1.45)
		var band: MeshInstance3D = MeshInstance3D.new()
		band.mesh = band_mesh
		band.material_override = holo_mat
		band.position = Vector3(0.0, 0.045, 0.015)
		bracer.add_child(band)


func _add_hand(
	parent: Node3D,
	pos: Vector3,
	palm_size: Vector3,
	glove_mat: Material,
	skin_mat: Material,
	bracer_mat: Material,
	is_right: bool
) -> void:
	var palm_mesh: BoxMesh = BoxMesh.new()
	palm_mesh.size = palm_size

	var palm: MeshInstance3D = MeshInstance3D.new()
	palm.mesh = palm_mesh
	palm.material_override = glove_mat
	palm.position = pos
	palm.rotation = Vector3(0.15, -0.1 if is_right else 0.25, 0.08 if is_right else -0.2)
	parent.add_child(palm)

	# Knuckle guard armor plate
	var knuckle_mesh: BoxMesh = BoxMesh.new()
	knuckle_mesh.size = Vector3(palm_size.x * 1.06, 0.022, palm_size.z * 0.55)
	var knuckle: MeshInstance3D = MeshInstance3D.new()
	knuckle.mesh = knuckle_mesh
	knuckle.material_override = bracer_mat
	knuckle.position = Vector3(0.0, palm_size.y * 0.45, -palm_size.z * 0.14)
	palm.add_child(knuckle)

	# Thumb angled naturally around the grip
	var thumb_dir: float = -1.0 if is_right else 1.0
	var thumb_mesh: BoxMesh = BoxMesh.new()
	thumb_mesh.size = Vector3(0.024, 0.024, 0.055)
	var thumb: MeshInstance3D = MeshInstance3D.new()
	thumb.mesh = thumb_mesh
	thumb.material_override = skin_mat
	thumb.position = Vector3(thumb_dir * (palm_size.x * 0.52), palm_size.y * 0.22, -palm_size.z * 0.05)
	thumb.rotation = Vector3(-0.25, thumb_dir * 0.55, 0.0)
	palm.add_child(thumb)

	var finger_dir: float = -1.0 if is_right else 1.0
	for i: int in range(3):
		var finger_mesh: BoxMesh = BoxMesh.new()
		finger_mesh.size = Vector3(0.022, 0.022, 0.048)
		var finger: MeshInstance3D = MeshInstance3D.new()
		finger.mesh = finger_mesh
		finger.material_override = skin_mat
		finger.position = Vector3(
			finger_dir * (palm_size.x * 0.45),
			(float(i) - 1.0) * 0.024,
			-palm_size.z * 0.25
		)
		palm.add_child(finger)

	if is_right:
		var trig_mesh: BoxMesh = BoxMesh.new()
		trig_mesh.size = Vector3(0.020, 0.020, 0.056)
		var trig: MeshInstance3D = MeshInstance3D.new()
		trig.mesh = trig_mesh
		trig.material_override = skin_mat
		trig.position = Vector3(-palm_size.x * 0.36, 0.022, -0.025)
		palm.add_child(trig)
		_trigger_finger = trig


func _orient_mesh_between(node: Node3D, start_pos: Vector3, end_pos: Vector3) -> void:
	var up: Vector3 = (end_pos - start_pos).normalized()
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var forward: Vector3 = ref_axis.cross(up).normalized()
	var right: Vector3 = up.cross(forward).normalized()
	node.transform = Transform3D(Basis(right, up, forward), (start_pos + end_pos) * 0.5)


func _build_holo_sight(parent: Node3D, rail_y: float, scope_z: float, is_large: bool) -> Vector3:
	var sight_root: Node3D = Node3D.new()
	sight_root.name = "HoloSight"
	sight_root.position = Vector3(0.0, rail_y, scope_z)
	parent.add_child(sight_root)

	var frame_w: float = 0.070 if is_large else 0.058
	var frame_h: float = 0.068 if is_large else 0.058
	var frame_d: float = 0.018
	var t: float = 0.007
	var base_y: float = 0.035
	var center_y: float = base_y + frame_h * 0.5

	# Custom Blender 3D holographic sight housing (open sightline), with fallback to primitives.
	var custom_sight_path: String = HOLO_SIGHT_LARGE_PATH if is_large else HOLO_SIGHT_SMALL_PATH
	var built_custom_sight: bool = false
	if ResourceLoader.exists(custom_sight_path):
		var s_packed: PackedScene = load(custom_sight_path) as PackedScene
		if s_packed != null:
			var s_node: Node = s_packed.instantiate()
			if s_node != null:
				sight_root.add_child(s_node)
				built_custom_sight = true

	if not built_custom_sight:
		# Fallback: flattened Kenney scope base + procedural U-shaped housing.
		var scope_path: String = SCOPE_LARGE_PATH if is_large else SCOPE_SMALL_PATH
		var scope_packed: PackedScene = load(scope_path) as PackedScene
		if scope_packed != null:
			var scope_base: Node = scope_packed.instantiate()
			if scope_base is Node3D:
				var sb: Node3D = scope_base as Node3D
				sb.scale = Vector3(0.75, 0.35, 0.75)
				sb.position = Vector3(-0.004, -0.004, 0.0)
			sight_root.add_child(scope_base)

		var frame_mat: StandardMaterial3D = StandardMaterial3D.new()
		frame_mat.albedo_color = Color(0.14, 0.16, 0.19)
		frame_mat.roughness = 0.45
		frame_mat.metallic = 0.35

		var bars: Array[Dictionary] = [
			{"pos": Vector3(0.0, base_y, 0.0), "size": Vector3(frame_w, t, frame_d)},
			{"pos": Vector3(-frame_w * 0.5 + t * 0.5, center_y, 0.0), "size": Vector3(t, frame_h, frame_d)},
			{"pos": Vector3(frame_w * 0.5 - t * 0.5, center_y, 0.0), "size": Vector3(t, frame_h, frame_d)},
			{"pos": Vector3(0.0, base_y + frame_h - t * 0.35, 0.0), "size": Vector3(frame_w, t * 0.65, frame_d * 0.85)},
		]
		for bar_def: Dictionary in bars:
			var box: BoxMesh = BoxMesh.new()
			box.size = bar_def["size"] as Vector3
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = frame_mat
			mi.position = bar_def["pos"] as Vector3
			sight_root.add_child(mi)

	# Semi-transparent tinted holographic glass lens.
	var lens_mesh: QuadMesh = QuadMesh.new()
	lens_mesh.size = Vector2(frame_w - t * 1.4, frame_h - t * 1.3)
	var lens_mat: StandardMaterial3D = StandardMaterial3D.new()
	lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lens_mat.albedo_color = Color(0.28, 0.94, 0.82, 0.14) if is_large else Color(0.28, 0.82, 0.98, 0.12)
	var lens: MeshInstance3D = MeshInstance3D.new()
	lens.mesh = lens_mesh
	lens.material_override = lens_mat
	lens.position = Vector3(0.0, center_y, 0.0)
	sight_root.add_child(lens)

	# Glowing central reticle dot (2x smaller on non-sniper weapons 0..3).
	var dot_mesh: SphereMesh = SphereMesh.new()
	dot_mesh.radius = 0.0022 if is_large else 0.0013
	dot_mesh.height = dot_mesh.radius * 2.0
	dot_mesh.radial_segments = 8
	dot_mesh.rings = 4
	var dot_mat: StandardMaterial3D = StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(0.22, 1.0, 0.86) if is_large else Color(1.0, 0.30, 0.22)
	var dot: MeshInstance3D = MeshInstance3D.new()
	dot.name = "ReticleDot"
	dot.mesh = dot_mesh
	dot.material_override = dot_mat
	dot.position = Vector3(0.0, center_y, 0.001)
	sight_root.add_child(dot)

	if is_large:
		# Subtle tactical side wings and bottom tick for precision blasters.
		var tick_defs: Array[Dictionary] = [
			{"pos": Vector3(-0.011, center_y, 0.001), "size": Vector3(0.008, 0.0016, 0.001)},
			{"pos": Vector3(0.011, center_y, 0.001), "size": Vector3(0.008, 0.0016, 0.001)},
			{"pos": Vector3(0.0, center_y - 0.010, 0.001), "size": Vector3(0.0016, 0.007, 0.001)},
		]
		for td: Dictionary in tick_defs:
			var tmesh: BoxMesh = BoxMesh.new()
			tmesh.size = td["size"] as Vector3
			var tmi: MeshInstance3D = MeshInstance3D.new()
			tmi.mesh = tmesh
			tmi.material_override = dot_mat
			tmi.position = td["pos"] as Vector3
			sight_root.add_child(tmi)

	return Vector3(0.0, rail_y + center_y, scope_z)


func _apply_toon_recursive(node: Node) -> void:
	if _toon_shader == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat == null:
					continue
				var key: String = "vm|%s|%s" % [src_mat.resource_name, str(src_mat.get_rid())]
				var toon_mat: Material = ToonMaterialHelper.create_toon_material(
					_toon_shader,
					src_mat,
					_toon_mat_cache,
					key,
					Color.WHITE,
					Color(0.22, 0.30, 0.44, 1.0),
					Color(0.42, 0.62, 0.75, 1.0),
					0.08,
					3.0,
					null,
					0.32,
					false,
					0.0,
					0.04
				)
				if toon_mat == src_mat:
					toon_mat = ToonMaterialHelper.clamp_viewmodel_accent_material(src_mat, _toon_mat_cache, key, 0.18)
				if toon_mat != src_mat:
					mi.set_surface_override_material(s, toon_mat)
	for child: Node in node.get_children():
		_apply_toon_recursive(child)


func set_low_power_mode(enabled: bool) -> void:
	_muzzle_light_enabled = not enabled
	if _muzzle_light != null and not _muzzle_light_enabled:
		_muzzle_light.light_energy = 0.0


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		var gi: GeometryInstance3D = node as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	for child: Node in node.get_children():
		_disable_shadows_recursive(child)
