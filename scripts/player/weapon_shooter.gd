class_name WeaponShooter
extends Node3D

signal fired
signal weapon_fired(weapon_idx: int)
signal hit_target
signal water_hit
signal headshot_scored(killed: bool, is_heavy: bool)
signal reload_started(weapon_idx: int, duration: float)
signal reload_finished(weapon_idx: int)
signal dry_fire_triggered
signal heavy_kill_hitstop
signal shot_visual_emitted(weapon_idx: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, is_rail: bool)
signal grenade_fired_net(start_pos: Vector3, launch_vel: Vector3)
signal slam_triggered_net(origin: Vector3, up_dir: Vector3)
signal remote_player_hit(victim_peer_id: int, damage: float, is_headshot: bool, weapon_idx: int, knockback_vec: Vector3, attacker_pos: Vector3)

const WEAPON_SPECS: Array[Dictionary] = [
	{
		"name": "Карабин",
		"mode": "hitscan",
		"damage": 19.0,
		"interval": 0.145,
		"pellets": 1,
		"range": 185.0,
		"hs_mult": 1.75,
		"knockback": 3.4,
		"hip_base": 1.25,
		"hip_move": 1.35,
		"ads_spread": 0.06,
		"bloom": 0.38,
		"max_bloom": 2.4,
		"mag_size": 24,
		"reload_time": 1.65,
		"recoil": 1.0,
		"shake": 0.05,
		"color": Color(1.0, 0.90, 0.42, 0.94),
		"radius": 0.013,
	},
	{
		"name": "Плазменный ПП",
		"mode": "hitscan",
		"damage": 11.5,
		"interval": 0.082,
		"pellets": 1,
		"range": 125.0,
		"falloff_start": 38.0,
		"falloff_min": 0.65,
		"hs_mult": 1.55,
		"knockback": 2.0,
		"hip_base": 1.40,
		"hip_move": 0.42,
		"ads_spread": 0.22,
		"bloom": 0.20,
		"max_bloom": 2.7,
		"mag_size": 36,
		"reload_time": 1.45,
		"recoil": 0.56,
		"shake": 0.03,
		"color": Color(0.24, 0.96, 0.88, 0.94),
		"radius": 0.011,
	},
	{
		"name": "Дробовик-импульс",
		"mode": "shotgun",
		"damage": 11.5,
		"interval": 0.58,
		"pellets": 8,
		"range": 50.0,
		"falloff_start": 16.0,
		"falloff_min": 0.45,
		"hs_mult": 1.35,
		"knockback": 3.0,
		"hip_base": 4.5,
		"hip_move": 0.72,
		"ads_spread": 2.75,
		"bloom": 0.85,
		"max_bloom": 2.0,
		"mag_size": 6,
		"reload_time": 2.05,
		"recoil": 1.85,
		"shake": 0.18,
		"color": Color(1.0, 0.60, 0.18, 0.92),
		"radius": 0.010,
	},
	{
		"name": "Гранатомёт сферы",
		"mode": "grenade",
		"damage": 78.0,
		"interval": 0.78,
		"pellets": 1,
		"range": 160.0,
		"hs_mult": 1.0,
		"knockback": 10.5,
		"hip_base": 0.9,
		"hip_move": 0.8,
		"ads_spread": 0.15,
		"bloom": 0.6,
		"max_bloom": 1.8,
		"mag_size": 4,
		"reload_time": 2.35,
		"recoil": 1.65,
		"shake": 0.16,
		"color": Color(0.32, 1.0, 0.72, 0.95),
		"radius": 0.020,
	},
	{
		"name": "Винтовка DMR",
		"mode": "hitscan",
		"damage": 36.0,
		"interval": 0.35,
		"pellets": 1,
		"range": 210.0,
		"hs_mult": 1.85,
		"knockback": 5.8,
		"hip_base": 2.1,
		"hip_move": 1.9,
		"ads_spread": 0.015,
		"bloom": 0.52,
		"max_bloom": 2.1,
		"mag_size": 8,
		"reload_time": 1.95,
		"recoil": 1.35,
		"shake": 0.11,
		"color": Color(0.52, 1.0, 0.44, 0.95),
		"radius": 0.015,
	},
	{
		"name": "Рельсотрон",
		"mode": "railgun",
		"damage": 86.0,
		"interval": 0.55,
		"pellets": 1,
		"range": 220.0,
		"hs_mult": 1.45,
		"knockback": 10.5,
		"hip_base": 0.75,
		"hip_move": 0.85,
		"ads_spread": 0.0,
		"bloom": 0.4,
		"max_bloom": 1.2,
		"mag_size": 3,
		"reload_time": 2.45,
		"recoil": 2.15,
		"shake": 0.26,
		"color": Color(0.86, 0.42, 1.0, 0.98),
		"radius": 0.034,
	},
]

const MAX_DMG_LABELS: int = 18
const GRENADE_SPEED: float = 36.0
const GRENADE_GRAVITY: float = 18.5
const GRENADE_BLAST_RADIUS: float = 5.0

@export var player_path: NodePath
@export var camera_path: NodePath
@export var viewmodel_path: NodePath
@export var crosshair_hud_path: NodePath
@export var hollow_sphere_path: NodePath
@export var water_sphere_path: NodePath

var _player: PlayerController = null
var _camera: Camera3D = null
var _viewmodel: FPSViewmodel = null
var _crosshair_hud: CrosshairHUD = null
var _hollow_sphere: HollowSphere = null
var _water_sphere: WaterSphere = null

var _weapon_index: int = 0
var _cooldown: float = 0.0
var _bloom_deg: float = 0.0
var _ammo_in_mag: Array[int] = []
var _reloading: bool = false
var _reload_timer: float = 0.0
var _reload_duration: float = 1.0
var _dry_fire_cooldown: float = 0.0
var _rail_charge: float = 0.0
var _rail_charging: bool = false

var _active_grenades: Array[Dictionary] = []
var _active_dmg_labels: Array[Label3D] = []
var _dmg_font: Font = null

var _tracer_unit_mesh: CylinderMesh = null
var _spark_mesh: SphereMesh = null
var _grenade_core_mesh: SphereMesh = null
var _grenade_halo_mesh: SphereMesh = null
var _grenade_core_mat: StandardMaterial3D = null
var _grenade_halo_mat: StandardMaterial3D = null
var _grenade_packed: PackedScene = null
var _blast_sphere_mesh: SphereMesh = null
var _blast_ring_mesh: CylinderMesh = null
var _impact_concrete: Node = null
var _impact_metal: Node = null
var _impact_wood: Node = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func get_weapon_name(index: int) -> String:
	var idx: int = clampi(index, 0, WEAPON_SPECS.size() - 1)
	return WEAPON_SPECS[idx]["name"] as String


func _ready() -> void:
	_rng.randomize()
	_refill_all_magazines()
	_tracer_unit_mesh = CylinderMesh.new()
	_tracer_unit_mesh.top_radius = 1.0
	_tracer_unit_mesh.bottom_radius = 1.0
	_tracer_unit_mesh.height = 1.0
	_tracer_unit_mesh.radial_segments = 6

	_spark_mesh = SphereMesh.new()
	_spark_mesh.radius = 0.12
	_spark_mesh.height = 0.24
	_spark_mesh.radial_segments = 8
	_spark_mesh.rings = 4

	_grenade_core_mesh = SphereMesh.new()
	_grenade_core_mesh.radius = 0.14
	_grenade_core_mesh.height = 0.28
	_grenade_core_mesh.radial_segments = 10
	_grenade_core_mesh.rings = 6

	_grenade_halo_mesh = SphereMesh.new()
	_grenade_halo_mesh.radius = 0.24
	_grenade_halo_mesh.height = 0.48
	_grenade_halo_mesh.radial_segments = 10
	_grenade_halo_mesh.rings = 6

	_grenade_core_mat = StandardMaterial3D.new()
	_grenade_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grenade_core_mat.albedo_color = Color(0.55, 1.0, 0.85, 1.0)

	_grenade_halo_mat = StandardMaterial3D.new()
	_grenade_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grenade_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_grenade_halo_mat.albedo_color = Color(0.22, 0.95, 0.68, 0.36)

	_blast_sphere_mesh = SphereMesh.new()
	_blast_sphere_mesh.radius = 0.65
	_blast_sphere_mesh.height = 1.30
	_blast_sphere_mesh.radial_segments = 12
	_blast_sphere_mesh.rings = 8

	_blast_ring_mesh = CylinderMesh.new()
	_blast_ring_mesh.top_radius = 1.0
	_blast_ring_mesh.bottom_radius = 1.0
	_blast_ring_mesh.height = 0.10
	_blast_ring_mesh.radial_segments = 20

	_impact_concrete = _spawn_impact_pool("res://addons/muzzlux_fx/presets/3d/impact_concrete.tscn", "ImpactConcrete")
	_impact_metal = _spawn_impact_pool("res://addons/muzzlux_fx/presets/3d/impact_metal.tscn", "ImpactMetal")
	_impact_wood = _spawn_impact_pool("res://addons/muzzlux_fx/presets/3d/impact_wood.tscn", "ImpactWood")

	const GRENADE_GLB: String = "res://assets/models/blender/plasma_grenade.glb"
	if ResourceLoader.exists(GRENADE_GLB):
		_grenade_packed = load(GRENADE_GLB) as PackedScene

	_player = get_node_or_null(player_path) as PlayerController
	_camera = get_node_or_null(camera_path) as Camera3D
	_viewmodel = get_node_or_null(viewmodel_path) as FPSViewmodel
	_crosshair_hud = get_node_or_null(crosshair_hud_path) as CrosshairHUD
	if not hollow_sphere_path.is_empty():
		_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if not water_sphere_path.is_empty():
		_water_sphere = get_node_or_null(water_sphere_path) as WaterSphere
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		if _hollow_sphere == null:
			_hollow_sphere = scene_root.get_node_or_null("HollowSphere") as HollowSphere
		if _water_sphere == null:
			_water_sphere = scene_root.get_node_or_null("WaterSphere") as WaterSphere

	if _viewmodel != null:
		_weapon_index = clampi(_viewmodel.get_current_blaster_index(), 0, WEAPON_SPECS.size() - 1)
		_viewmodel.blaster_changed.connect(_on_blaster_changed)
		_viewmodel.weapon_unlock_changed.connect(_on_weapon_unlock_changed)
		_viewmodel.locked_weapon_requested.connect(_on_locked_weapon_requested)
		if _crosshair_hud != null:
			_crosshair_hud.set_unlocked_weapons(_viewmodel.get_unlocked_weapons())
			_crosshair_hud.set_weapon_index(_weapon_index, WEAPON_SPECS.size(), get_weapon_name(_weapon_index))
	_sync_hud_ammo()


func _on_weapon_unlock_changed(unlocked: Array[bool]) -> void:
	if _crosshair_hud != null:
		_crosshair_hud.set_unlocked_weapons(unlocked)


func _on_locked_weapon_requested(idx: int) -> void:
	dry_fire_triggered.emit()
	if _crosshair_hud != null:
		var safe_idx: int = clampi(idx, 0, WEAPON_SPECS.size() - 1)
		_crosshair_hud.show_pickup_toast(
			"НАЙДИТЕ НА КАРТЕ: %s [%d]" % [get_weapon_name(safe_idx).to_upper(), safe_idx + 1],
			Color(0.75, 0.84, 0.94, 0.95)
		)


func can_claim_ground_weapon(weapon_idx: int) -> bool:
	var w: int = clampi(weapon_idx, 0, WEAPON_SPECS.size() - 1)
	if _viewmodel == null or not _viewmodel.is_weapon_unlocked(w):
		return true
	return get_ammo_in_mag(w) < get_mag_size(w)


func grant_ground_weapon(weapon_idx: int, auto_equip: bool = true) -> void:
	var w: int = clampi(weapon_idx, 0, WEAPON_SPECS.size() - 1)
	if w < _ammo_in_mag.size():
		_ammo_in_mag[w] = get_mag_size(w)
	if _weapon_index == w and _reloading:
		cancel_reload()
	if _viewmodel != null:
		_viewmodel.unlock_weapon(w, auto_equip)
	_sync_hud_ammo()
	if _crosshair_hud != null:
		_crosshair_hud.show_pickup_toast(
			"ПОДОБРАНО: %s [%d]" % [get_weapon_name(w).to_upper(), w + 1],
			WEAPON_SPECS[w]["color"] as Color
		)


func _refill_all_magazines() -> void:
	_ammo_in_mag.resize(WEAPON_SPECS.size())
	for i: int in range(WEAPON_SPECS.size()):
		_ammo_in_mag[i] = int(WEAPON_SPECS[i]["mag_size"])


func _sync_hud_ammo() -> void:
	if _crosshair_hud == null:
		return
	var cur_ammo: int = _ammo_in_mag[_weapon_index] if _weapon_index < _ammo_in_mag.size() else 0
	var max_ammo: int = get_mag_size(_weapon_index)
	_crosshair_hud.set_ammo_and_reload(
		cur_ammo,
		max_ammo,
		_reloading,
		get_reload_progress(),
		get_reload_remaining(),
		_rail_charge,
		_ammo_in_mag
	)


func _on_blaster_changed(index: int, total: int) -> void:
	cancel_reload()
	_weapon_index = clampi(index, 0, WEAPON_SPECS.size() - 1)
	_rail_charge = 0.0
	_rail_charging = false
	_bloom_deg = 0.0
	if _viewmodel != null:
		_viewmodel.set_charge_ratio(0.0)
	if _crosshair_hud != null:
		_crosshair_hud.set_weapon_index(_weapon_index, total, get_weapon_name(_weapon_index))
	_sync_hud_ammo()


func get_ammo_in_mag(slot: int = -1) -> int:
	var idx: int = _weapon_index if slot < 0 else clampi(slot, 0, WEAPON_SPECS.size() - 1)
	return _ammo_in_mag[idx] if idx < _ammo_in_mag.size() else 0


func get_mag_size(slot: int = -1) -> int:
	var idx: int = _weapon_index if slot < 0 else clampi(slot, 0, WEAPON_SPECS.size() - 1)
	return int(WEAPON_SPECS[idx]["mag_size"])


func get_all_ammo_counts() -> Array[int]:
	return _ammo_in_mag.duplicate()


func is_reloading() -> bool:
	return _reloading


func get_reload_progress() -> float:
	if not _reloading or _reload_duration <= 0.001:
		return 0.0
	return clampf(1.0 - _reload_timer / _reload_duration, 0.0, 1.0)


func get_reload_remaining() -> float:
	return _reload_timer if _reloading else 0.0


func get_rail_charge() -> float:
	return _rail_charge


func _is_grapple_blocking_weapon() -> bool:
	if _player != null and _player.is_grappling():
		return true
	if _viewmodel != null and _viewmodel.is_weapon_raised_for_grapple():
		return true
	return false


func cancel_reload() -> void:
	if _reloading:
		_reloading = false
		_reload_timer = 0.0
		if _player != null:
			_player.is_weapon_reloading = false
		if _viewmodel != null:
			_viewmodel.cancel_reload()


func try_reload() -> bool:
	if _player != null and _player.is_dead:
		return false
	if _is_grapple_blocking_weapon():
		return false
	if _reloading:
		return false
	var max_mag: int = get_mag_size(_weapon_index)
	if _ammo_in_mag[_weapon_index] >= max_mag:
		return false
	_cancel_rail_charge()
	var dur: float = float(WEAPON_SPECS[_weapon_index]["reload_time"])
	if _player != null and _player.overcharge_timer > 0.0:
		dur *= 0.70
	_reloading = true
	_reload_duration = dur
	_reload_timer = dur
	if _player != null:
		_player.is_weapon_reloading = true
	if _viewmodel != null:
		_viewmodel.start_reload(dur)
	reload_started.emit(_weapon_index, dur)
	_sync_hud_ammo()
	return true


func reset_state() -> void:
	cancel_reload()
	_cooldown = 0.0
	_bloom_deg = 0.0
	_dry_fire_cooldown = 0.0
	_rail_charge = 0.0
	_rail_charging = false
	_refill_all_magazines()
	if _viewmodel != null:
		_viewmodel.set_charge_ratio(0.0)
		_viewmodel.reset_to_starter_weapons(true)
	for g: Dictionary in _active_grenades:
		var node: Node = g.get("node") as Node
		if is_instance_valid(node):
			node.queue_free()
	_active_grenades.clear()
	for lbl: Label3D in _active_dmg_labels:
		if is_instance_valid(lbl):
			lbl.queue_free()
	_active_dmg_labels.clear()
	_sync_hud_ammo()


func _physics_process(delta: float) -> void:
	_update_grenades(delta)

	_cooldown = maxf(_cooldown - delta, 0.0)
	_bloom_deg = maxf(_bloom_deg - delta * 6.5, 0.0)
	_dry_fire_cooldown = maxf(_dry_fire_cooldown - delta, 0.0)

	var spec: Dictionary = WEAPON_SPECS[_weapon_index]
	var ads_blend: float = _player.ads_blend if _player != null else 0.0
	var current_spread_deg: float = _compute_spread_deg(spec, ads_blend)

	if _player != null and _player.is_dead:
		cancel_reload()
		_cancel_rail_charge()
		if _crosshair_hud != null:
			_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)
		_sync_hud_ammo()
		return
	if _is_grapple_blocking_weapon():
		cancel_reload()
		_cancel_rail_charge()
		if _crosshair_hud != null:
			_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)
		_sync_hud_ammo()
		return

	if _reloading:
		_reload_timer = maxf(_reload_timer - delta, 0.0)
		if _reload_timer <= 0.0:
			_reloading = false
			_ammo_in_mag[_weapon_index] = get_mag_size(_weapon_index)
			if _player != null:
				_player.is_weapon_reloading = false
			reload_finished.emit(_weapon_index)

	if _crosshair_hud != null:
		_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)
	_sync_hud_ammo()

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_cancel_rail_charge()
		return

	var cur_ammo: int = _ammo_in_mag[_weapon_index] if _weapon_index < _ammo_in_mag.size() else 0
	var overcharged: bool = _player != null and _player.overcharge_timer > 0.0
	var shoot_held: bool = Input.is_action_pressed("shoot")

	if not _reloading and cur_ammo <= 0:
		_cancel_rail_charge()
		if shoot_held and _cooldown <= 0.0:
			if _dry_fire_cooldown <= 0.0:
				_dry_fire_cooldown = 0.28
				dry_fire_triggered.emit()
			try_reload()
		return

	var can_shoot: bool = (not _reloading) and cur_ammo > 0 and _cooldown <= 0.0
	var mode: String = spec["mode"] as String

	if mode == "railgun":
		if shoot_held and can_shoot:
			_rail_charging = true
			var charge_time: float = 0.26 if overcharged else 0.42
			_rail_charge = minf(_rail_charge + delta / charge_time, 1.0)
			if _viewmodel != null:
				_viewmodel.set_charge_ratio(_rail_charge)
			if _rail_charge >= 0.99:
				_execute_shot(spec, current_spread_deg, ads_blend, overcharged, _rail_charge)
				_rail_charge = 0.0
				_rail_charging = false
				if _viewmodel != null:
					_viewmodel.set_charge_ratio(0.0)
		elif _rail_charging:
			if _rail_charge >= 0.35 and can_shoot:
				_execute_shot(spec, current_spread_deg, ads_blend, overcharged, _rail_charge)
			_rail_charge = 0.0
			_rail_charging = false
			if _viewmodel != null:
				_viewmodel.set_charge_ratio(0.0)
		else:
			_rail_charge = maxf(_rail_charge - delta * 4.0, 0.0)
			if _viewmodel != null:
				_viewmodel.set_charge_ratio(_rail_charge)
		return

	if shoot_held and can_shoot:
		_execute_shot(spec, current_spread_deg, ads_blend, overcharged, 1.0)


func _cancel_rail_charge() -> void:
	if _rail_charging or _rail_charge > 0.0:
		_rail_charging = false
		_rail_charge = 0.0
		if _viewmodel != null:
			_viewmodel.set_charge_ratio(0.0)


func _compute_spread_deg(spec: Dictionary, ads_blend: float) -> float:
	var move_ratio: float = clampf(_player.horizontal_speed_ratio, 0.0, 1.5) if _player != null else 0.0
	var hip_spread: float = float(spec["hip_base"]) + move_ratio * float(spec["hip_move"]) + _bloom_deg
	var ads_spread: float = float(spec["ads_spread"]) + _bloom_deg * 0.22
	return lerpf(hip_spread, ads_spread, ads_blend)


func _execute_shot(spec: Dictionary, spread_deg: float, ads_blend: float, overcharged: bool, charge_factor: float) -> void:
	if _camera == null:
		return

	var base_interval: float = float(spec["interval"])
	var rate_mult: float = 0.80 if overcharged else 1.0
	_cooldown = base_interval * rate_mult

	if _weapon_index < _ammo_in_mag.size():
		_ammo_in_mag[_weapon_index] = maxi(_ammo_in_mag[_weapon_index] - 1, 0)
	_sync_hud_ammo()

	if not overcharged:
		_bloom_deg = minf(
			_bloom_deg + float(spec["bloom"]) * lerpf(1.0, 0.35, ads_blend),
			float(spec["max_bloom"])
		)

	var muzzle_col: Color = spec["color"] as Color
	if overcharged:
		muzzle_col = Color(0.28, 0.96, 1.0, 0.96)
	var rec_charge: float = lerpf(0.55, 1.0, charge_factor) if (spec["mode"] as String) == "railgun" else 1.0
	var recoil_mult: float = float(spec["recoil"]) * rec_charge
	if _viewmodel != null:
		_viewmodel.trigger_fire(recoil_mult, muzzle_col)
	if _crosshair_hud != null:
		_crosshair_hud.pulse_recoil(recoil_mult)
	if _player != null:
		var is_sniper: bool = (_weapon_index == 4 or _weapon_index == 5)
		var shake_ads_scale: float = lerpf(1.0, 0.85, ads_blend) if is_sniper else lerpf(1.0, 0.55, ads_blend)
		_player.add_camera_shake(float(spec["shake"]) * shake_ads_scale * rec_charge)
		var pitch_climb: float = 0.0
		var pitch_snap: float = 0.0
		var yaw_kick: float = 0.0
		var fov_punch: float = 0.0
		var roll_kick: float = 0.0
		if _weapon_index == 4:
			# DMR: crisp medium-heavy upward kick inside 4.0x scope.
			pitch_climb = lerpf(0.65, 0.72, ads_blend)
			pitch_snap = lerpf(0.75, 1.05, ads_blend)
			yaw_kick = _rng.randf_range(-0.32, 0.32)
			fov_punch = lerpf(0.60, 1.45, ads_blend)
			roll_kick = _rng.randf_range(-0.85, 0.85)
		elif _weapon_index == 5:
			# Railgun: heavy cannon kick inside 4.8x scope scaled by charge.
			pitch_climb = lerpf(1.05, 1.25, ads_blend) * rec_charge
			pitch_snap = lerpf(1.30, 1.85, ads_blend) * rec_charge
			yaw_kick = _rng.randf_range(-0.48, 0.48) * rec_charge
			fov_punch = lerpf(1.10, 2.55, ads_blend) * rec_charge
			roll_kick = _rng.randf_range(-1.35, 1.35) * rec_charge
		else:
			pitch_climb = 0.20 * recoil_mult * lerpf(1.0, 0.78, ads_blend)
			pitch_snap = 0.26 * recoil_mult * lerpf(1.0, 0.80, ads_blend)
			yaw_kick = _rng.randf_range(-0.22, 0.22) * recoil_mult
			fov_punch = 0.35 * recoil_mult
			roll_kick = _rng.randf_range(-0.45, 0.45) * recoil_mult
		_player.apply_weapon_recoil(pitch_climb, pitch_snap, yaw_kick, fov_punch, roll_kick)

	fired.emit()
	weapon_fired.emit(_weapon_index)

	var dmg_mul: float = (1.20 if overcharged else 1.0) * (lerpf(0.38, 1.0, charge_factor) if (spec["mode"] as String) == "railgun" else 1.0)
	var mode: String = spec["mode"] as String

	if mode == "grenade":
		_fire_grenade(float(spec["damage"]) * (1.20 if overcharged else 1.0), spread_deg)
	elif mode == "railgun":
		_fire_railgun(spec, spread_deg, dmg_mul, muzzle_col)
	else:
		var pellets: int = int(spec["pellets"])
		_fire_hitscan_pellets(spec, pellets, spread_deg, dmg_mul, muzzle_col)


func _sample_spread_direction(cam_basis: Basis, spread_deg: float) -> Vector3:
	var forward: Vector3 = -cam_basis.z.normalized()
	if spread_deg > 0.001:
		var spread_rad: float = deg_to_rad(spread_deg)
		var angle: float = _rng.randf_range(0.0, TAU)
		var radius: float = sqrt(_rng.randf()) * tan(spread_rad)
		var right: Vector3 = cam_basis.x.normalized()
		var up: Vector3 = cam_basis.y.normalized()
		forward = (forward + right * (cos(angle) * radius) + up * (sin(angle) * radius)).normalized()
	return forward


func _check_water_ray(origin: Vector3, forward: Vector3, max_dist: float) -> void:
	if _hollow_sphere == null or _water_sphere == null:
		return
	var rel_origin: Vector3 = origin - _hollow_sphere.global_position
	var water_r: float = _hollow_sphere.get_water_radius()
	var b: float = rel_origin.dot(forward)
	var c: float = rel_origin.dot(rel_origin) - water_r * water_r
	var disc: float = b * b - c
	if disc >= 0.0:
		var t_water: float = -b + sqrt(disc)
		if t_water > 0.05 and t_water < max_dist:
			var w_hit: Vector3 = origin + forward * t_water
			var w_dir: Vector3 = (w_hit - _hollow_sphere.global_position).normalized()
			if _hollow_sphere.is_underwater_at(w_dir, 0.02):
				_water_sphere.spawn_splash(w_hit, -w_dir, 0.55)
				water_hit.emit()


func _fire_hitscan_pellets(spec: Dictionary, pellets: int, spread_deg: float, dmg_mul: float, tracer_col: Color) -> void:
	var origin: Vector3 = _camera.global_position
	var cam_basis: Basis = _camera.global_transform.basis
	var muzzle_pos: Vector3 = _viewmodel.get_muzzle_global_position() if _viewmodel != null else origin - cam_basis.z * 0.5
	var max_r: float = float(spec["range"])
	var base_dmg: float = float(spec["damage"]) * dmg_mul
	var hs_mult: float = float(spec["hs_mult"])
	var knockback: float = float(spec["knockback"])
	var radius: float = float(spec["radius"])
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_arr: Array[RID] = []
	if _player != null:
		exclude_arr.append(_player.get_rid())

	var any_hit: bool = false
	var any_hs: bool = false
	var any_kill: bool = false
	var heavy_killed: bool = false
	var target_dmg_sum: Dictionary = {}
	var falloff_start: float = float(spec.get("falloff_start", 999.0))
	var falloff_min: float = float(spec.get("falloff_min", 1.0))

	for _p: int in range(pellets):
		var forward: Vector3 = _sample_spread_direction(cam_basis, spread_deg)
		var end_pos: Vector3 = origin + forward * max_r
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, end_pos)
		query.collision_mask = 1 | 2 | 8 | 16
		query.exclude = exclude_arr
		var result: Dictionary = space_state.intersect_ray(query)

		var hit_pos: Vector3 = end_pos
		var hit_normal: Vector3 = -forward
		var has_hit: bool = not result.is_empty()
		if has_hit:
			hit_pos = result["position"] as Vector3
			hit_normal = result["normal"] as Vector3

		var hit_dist: float = origin.distance_to(hit_pos)
		_check_water_ray(origin, forward, hit_dist)
		_spawn_tracer(muzzle_pos, hit_pos, tracer_col, radius, 0.075)
		shot_visual_emitted.emit(_weapon_index, muzzle_pos, hit_pos, hit_normal, false)

		if has_hit:
			var col_obj: Object = result["collider"] as Object
			_spawn_surface_impact_fx(hit_pos, hit_normal, tracer_col, col_obj, 1.0)
			var falloff_mul: float = 1.0
			if hit_dist > falloff_start:
				falloff_mul = lerpf(1.0, falloff_min, clampf((hit_dist - falloff_start) / maxf(max_r - falloff_start, 1.0), 0.0, 1.0))
			var info: Dictionary = _apply_hit_to_collider(col_obj, base_dmg * falloff_mul, hit_pos, hit_normal, hs_mult, knockback)
			if bool(info["hit"]):
				any_hit = true
				var is_hs: bool = bool(info["headshot"])
				var killed: bool = bool(info["killed"])
				if is_hs:
					any_hs = true
				if killed:
					any_kill = true
					if bool(info["is_heavy"]):
						heavy_killed = true
				var target_id: int = int(info["id"])
				if target_id != 0 and float(info["damage"]) > 0.0:
					if not target_dmg_sum.has(target_id):
						target_dmg_sum[target_id] = {"dmg": 0.0, "pos": hit_pos, "crit": false}
					var rec: Dictionary = target_dmg_sum[target_id] as Dictionary
					rec["dmg"] = float(rec["dmg"]) + float(info["damage"])
					rec["pos"] = hit_pos
					rec["crit"] = bool(rec["crit"]) or is_hs

	for rec_var: Variant in target_dmg_sum.values():
		var rec: Dictionary = rec_var as Dictionary
		_spawn_damage_number(rec["pos"] as Vector3, float(rec["dmg"]), bool(rec["crit"]))

	if any_hit:
		hit_target.emit()
		if _crosshair_hud != null:
			_crosshair_hud.flash_hitmarker(any_hs, any_kill)
		if any_hs:
			headshot_scored.emit(any_kill, heavy_killed)
		elif heavy_killed:
			heavy_kill_hitstop.emit()


func _fire_railgun(spec: Dictionary, spread_deg: float, dmg_mul: float, tracer_col: Color) -> void:
	var origin: Vector3 = _camera.global_position
	var cam_basis: Basis = _camera.global_transform.basis
	var muzzle_pos: Vector3 = _viewmodel.get_muzzle_global_position() if _viewmodel != null else origin - cam_basis.z * 0.5
	var forward: Vector3 = _sample_spread_direction(cam_basis, spread_deg)
	var max_r: float = float(spec["range"])
	var base_dmg: float = float(spec["damage"]) * dmg_mul
	var hs_mult: float = float(spec["hs_mult"])
	var knockback: float = float(spec["knockback"])
	var radius: float = float(spec["radius"])

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_list: Array[RID] = []
	if _player != null:
		exclude_list.append(_player.get_rid())

	var cur_origin: Vector3 = origin
	var end_pos: Vector3 = origin + forward * max_r
	var final_hit_pos: Vector3 = end_pos
	var any_hit: bool = false
	var any_hs: bool = false
	var kills: int = 0
	var heavy_killed: bool = false

	for _step: int in range(8):
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cur_origin, end_pos)
		query.collision_mask = 1 | 2 | 8 | 16
		query.exclude = exclude_list
		var result: Dictionary = space_state.intersect_ray(query)
		if result.is_empty():
			break

		var hit_pos: Vector3 = result["position"] as Vector3
		var hit_normal: Vector3 = result["normal"] as Vector3
		var collider: Object = result["collider"] as Object
		if _is_ally_collider(collider):
			if collider is CollisionObject3D:
				exclude_list.append((collider as CollisionObject3D).get_rid())
			cur_origin = hit_pos + forward * 0.25
			continue
		_spawn_surface_impact_fx(hit_pos, hit_normal, tracer_col, collider, 1.35)
		final_hit_pos = hit_pos

		var info: Dictionary = _apply_hit_to_collider(collider, base_dmg, hit_pos, hit_normal, hs_mult, knockback)
		if bool(info["hit"]):
			any_hit = true
			if bool(info["headshot"]):
				any_hs = true
			if bool(info["killed"]):
				kills += 1
				if bool(info["is_heavy"]):
					heavy_killed = true
			if float(info["damage"]) > 0.0:
				_spawn_damage_number(hit_pos, float(info["damage"]), bool(info["headshot"]) or float(info["damage"]) >= 85.0)
			if collider is CollisionObject3D:
				exclude_list.append((collider as CollisionObject3D).get_rid())
			cur_origin = hit_pos + forward * 0.25
			continue
		break

	_check_water_ray(origin, forward, origin.distance_to(final_hit_pos))
	_spawn_tracer(muzzle_pos, final_hit_pos, tracer_col, radius, 0.22)
	_spawn_tracer(muzzle_pos, final_hit_pos, Color(1.0, 0.96, 1.0, 0.95), radius * 0.42, 0.14)
	shot_visual_emitted.emit(_weapon_index, muzzle_pos, final_hit_pos, -forward, true)

	if any_hit:
		hit_target.emit()
		if _crosshair_hud != null:
			_crosshair_hud.flash_hitmarker(any_hs, kills > 0)
		if any_hs:
			headshot_scored.emit(kills > 0, heavy_killed)
		if kills >= 2 or heavy_killed:
			heavy_kill_hitstop.emit()


func _fire_grenade(blast_damage: float, spread_deg: float) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null or _camera == null:
		return

	var cam_basis: Basis = _camera.global_transform.basis
	var forward: Vector3 = _sample_spread_direction(cam_basis, spread_deg)
	var start_pos: Vector3 = _camera.global_position + forward * 0.85
	var center: Vector3 = _hollow_sphere.global_position if _hollow_sphere != null else Vector3.ZERO
	var local_up: Vector3 = (center - start_pos).normalized()
	var launch_vel: Vector3 = forward * GRENADE_SPEED + local_up * 4.2

	var g_root: Node3D = Node3D.new()
	g_root.name = "PlasmaGrenade"
	var built_model: bool = false
	if _grenade_packed != null:
		var gm: Node3D = _grenade_packed.instantiate() as Node3D
		if gm != null:
			_disable_shadows_recursive(gm)
			g_root.add_child(gm)
			built_model = true
	if not built_model:
		var core: MeshInstance3D = MeshInstance3D.new()
		core.mesh = _grenade_core_mesh
		core.material_override = _grenade_core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_root.add_child(core)

	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.mesh = _grenade_halo_mesh
	halo.material_override = _grenade_halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_root.add_child(halo)

	scene_root.add_child(g_root)
	g_root.global_position = start_pos

	_active_grenades.append({
		"node": g_root,
		"pos": start_pos,
		"vel": launch_vel,
		"life": 3.2,
		"damage": blast_damage,
		"spin": 0.0,
		"visual_only": false,
	})
	grenade_fired_net.emit(start_pos, launch_vel)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


func _update_grenades(delta: float) -> void:
	if _active_grenades.is_empty():
		return
	var center: Vector3 = _hollow_sphere.global_position if _hollow_sphere != null else Vector3.ZERO
	var water_r: float = _hollow_sphere.get_water_radius() if _hollow_sphere != null else -1.0
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude_arr: Array[RID] = []
	if _player != null:
		exclude_arr.append(_player.get_rid())

	for i: int in range(_active_grenades.size() - 1, -1, -1):
		var g: Dictionary = _active_grenades[i]
		var node: Node3D = g["node"] as Node3D
		if not is_instance_valid(node):
			_active_grenades.remove_at(i)
			continue

		var pos: Vector3 = g["pos"] as Vector3
		var vel: Vector3 = g["vel"] as Vector3
		var life: float = float(g["life"]) - delta
		var dmg: float = float(g["damage"])

		# Inverted hollow-sphere gravity bends grenade arcs outward toward the terrain wall.
		var offset: Vector3 = pos - center
		var radial_out: Vector3 = offset.normalized() if offset.length_squared() > 0.01 else Vector3.DOWN
		vel += radial_out * (GRENADE_GRAVITY * delta)
		var next_pos: Vector3 = pos + vel * delta

		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pos, next_pos)
		query.collision_mask = 1 | 2 | 8 | 16
		query.exclude = exclude_arr
		var hit: Dictionary = space_state.intersect_ray(query)

		var hit_water: bool = false
		if water_r > 0.0 and _hollow_sphere != null and offset.length() < water_r and (next_pos - center).length() >= water_r:
			var w_dir: Vector3 = (next_pos - center).normalized()
			if _hollow_sphere.is_underwater_at(w_dir, 0.02):
				hit_water = true
				next_pos = center + w_dir * water_r

		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"] as Vector3
			var hit_up: Vector3 = (center - hit_pos).normalized()
			var vis_only: bool = bool(g.get("visual_only", false))
			node.queue_free()
			_active_grenades.remove_at(i)
			if vis_only:
				_spawn_grenade_blast_fx(hit_pos, hit_up)
			else:
				_detonate_plasma_grenade(hit_pos, hit_up, dmg)
		elif hit_water:
			var w_up: Vector3 = (center - next_pos).normalized()
			var vis_only_w: bool = bool(g.get("visual_only", false))
			if _water_sphere != null:
				_water_sphere.spawn_splash(next_pos, w_up, 1.35)
				water_hit.emit()
			node.queue_free()
			_active_grenades.remove_at(i)
			if vis_only_w:
				_spawn_grenade_blast_fx(next_pos, w_up)
			else:
				_detonate_plasma_grenade(next_pos, w_up, dmg)
		elif life <= 0.0:
			var exp_up: Vector3 = (center - pos).normalized()
			var vis_only_t: bool = bool(g.get("visual_only", false))
			node.queue_free()
			_active_grenades.remove_at(i)
			if vis_only_t:
				_spawn_grenade_blast_fx(pos, exp_up)
			else:
				_detonate_plasma_grenade(pos, exp_up, dmg)
		else:
			g["pos"] = next_pos
			g["vel"] = vel
			g["life"] = life
			var spin_val: float = float(g.get("spin", 0.0)) + delta * 11.0
			g["spin"] = spin_val
			if vel.length_squared() > 0.25:
				var fwd_g: Vector3 = -vel.normalized()
				var ref_a: Vector3 = radial_out if absf(fwd_g.dot(radial_out)) < 0.92 else Vector3.RIGHT
				var right_g: Vector3 = ref_a.cross(fwd_g).normalized()
				var up_g: Vector3 = fwd_g.cross(right_g).normalized()
				var g_basis: Basis = Basis(right_g, up_g, fwd_g).rotated(fwd_g, spin_val)
				node.global_transform = Transform3D(g_basis, next_pos)
			else:
				node.global_position = next_pos


func _detonate_plasma_grenade(origin: Vector3, up_dir: Vector3, max_dmg: float) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = GRENADE_BLAST_RADIUS
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, origin + up_dir * 0.45)
	params.collision_mask = 2 | 4 | 8 | 16

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 32)
	var seen_ids: Dictionary = {}
	var any_hit: bool = false
	var any_kill: bool = false
	var heavy_killed: bool = false

	for h: Dictionary in hits:
		var col: Object = h.get("collider") as Object
		if col == null:
			continue
		var cid: int = col.get_instance_id()
		if seen_ids.has(cid):
			continue
		seen_ids[cid] = true

		if col is PlayerController:
			# Safe rocket-jump impulse with zero self-damage.
			var pc: PlayerController = col as PlayerController
			var to_p: Vector3 = pc.global_position - origin
			var dist: float = to_p.length()
			var push_dir: Vector3 = to_p.normalized() if dist > 0.05 else up_dir
			var force: float = lerpf(10.5, 2.8, clampf(dist / GRENADE_BLAST_RADIUS, 0.0, 1.0))
			pc.apply_impulse((push_dir + up_dir * 0.78).normalized() * force)
			continue

		var target_pos: Vector3 = (col as Node3D).global_position if col is Node3D else origin
		var dist_t: float = target_pos.distance_to(origin)
		var falloff: float = lerpf(1.0, 0.32, clampf(dist_t / GRENADE_BLAST_RADIUS, 0.0, 1.0))
		var blast_dmg: float = max_dmg * falloff
		var push_n: Vector3 = (origin - target_pos).normalized() if dist_t > 0.05 else -up_dir
		var info: Dictionary = _apply_hit_to_collider(col, blast_dmg, target_pos + up_dir * 0.8, push_n, 1.0, 10.5 * falloff)
		if bool(info["hit"]):
			any_hit = true
			if bool(info["killed"]):
				any_kill = true
				if bool(info["is_heavy"]):
					heavy_killed = true
			if float(info["damage"]) > 0.0:
				_spawn_damage_number(target_pos + up_dir * 1.4, float(info["damage"]), float(info["damage"]) >= 68.0)

	if any_hit:
		hit_target.emit()
		if _crosshair_hud != null:
			_crosshair_hud.flash_hitmarker(any_kill, any_kill)
		if heavy_killed:
			heavy_kill_hitstop.emit()

	if _player != null:
		var pd: float = _player.global_position.distance_to(origin)
		var shake_w: float = clampf(1.0 - pd / 28.0, 0.05, 0.34)
		_player.add_camera_shake(shake_w)

	_spawn_grenade_blast_fx(origin, up_dir)


func _spawn_grenade_blast_fx(origin: Vector3, up_dir: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var fb_mat: StandardMaterial3D = StandardMaterial3D.new()
	fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fb_mat.albedo_color = Color(0.28, 1.0, 0.72, 0.90)
	var fb: MeshInstance3D = MeshInstance3D.new()
	fb.mesh = _blast_sphere_mesh
	fb.material_override = fb_mat
	fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(fb)
	fb.global_position = origin + up_dir * 0.4

	var fb_tw: Tween = fb.create_tween()
	fb_tw.set_parallel(true)
	fb_tw.tween_property(fb, "scale", Vector3.ONE * 5.2, 0.28)
	fb_tw.tween_property(fb_mat, "albedo_color:a", 0.0, 0.28)
	fb_tw.set_parallel(false)
	fb_tw.tween_callback(fb.queue_free)

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.62, 1.0, 0.90, 0.78)
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = _blast_ring_mesh
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up_dir).normalized()
	var forward: Vector3 = up_dir.cross(right).normalized()
	scene_root.add_child(ring)
	ring.global_transform = Transform3D(Basis(right, up_dir, forward), origin + up_dir * 0.2)

	var r_tw: Tween = ring.create_tween()
	r_tw.set_parallel(true)
	r_tw.tween_property(ring, "scale", Vector3(GRENADE_BLAST_RADIUS, 1.0, GRENADE_BLAST_RADIUS), 0.30)
	r_tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.30)
	r_tw.set_parallel(false)
	r_tw.tween_callback(ring.queue_free)

	var sfx: Node = scene_root.get_node_or_null("SFXManager")
	if sfx != null and sfx.has_method("play_explosion"):
		sfx.call("play_explosion")


func trigger_gravity_slam(origin: Vector3, up_dir: Vector3) -> void:
	const SLAM_RADIUS: float = 6.8
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = SLAM_RADIUS
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, origin + up_dir * 0.6)
	params.collision_mask = 2 | 8 | 16

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 32)
	var seen_ids: Dictionary = {}
	var any_hit: bool = false
	var any_kill: bool = false
	for h: Dictionary in hits:
		var col: Object = h.get("collider") as Object
		if col == null:
			continue
		var cid: int = col.get_instance_id()
		if seen_ids.has(cid):
			continue
		seen_ids[cid] = true
		var t_pos: Vector3 = (col as Node3D).global_position if col is Node3D else origin
		var dist_t: float = t_pos.distance_to(origin)
		var falloff_s: float = lerpf(1.0, 0.41, clampf(dist_t / SLAM_RADIUS, 0.0, 1.0))
		var push_n: Vector3 = (origin - t_pos).normalized() if dist_t > 0.05 else -up_dir
		var info: Dictionary = _apply_hit_to_collider(col, 68.0 * falloff_s, t_pos + up_dir * 0.8, push_n, 1.0, 14.5 * falloff_s)
		if bool(info["hit"]):
			any_hit = true
			if bool(info["killed"]):
				any_kill = true
			if float(info["damage"]) > 0.0:
				_spawn_damage_number(t_pos + up_dir * 1.4, float(info["damage"]), true)

	if any_hit and _crosshair_hud != null:
		_crosshair_hud.flash_hitmarker(true, any_kill)

	slam_triggered_net.emit(origin, up_dir)
	spawn_remote_slam_fx(origin, up_dir)


func spawn_remote_slam_fx(origin: Vector3, up_dir: Vector3) -> void:
	const SLAM_RADIUS: float = 6.8
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.88)
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = _blast_ring_mesh
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up_dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up_dir).normalized()
	var forward: Vector3 = up_dir.cross(right).normalized()
	scene_root.add_child(ring)
	ring.global_transform = Transform3D(Basis(right, up_dir, forward), origin + up_dir * 0.18)

	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(SLAM_RADIUS, 1.2, SLAM_RADIUS), 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.36)
	tw.set_parallel(false)
	tw.tween_callback(ring.queue_free)


func _spawn_impact_pool(preset_path: String, node_name: String) -> Node:
	if not ResourceLoader.exists(preset_path):
		return null
	var packed: PackedScene = load(preset_path) as PackedScene
	if packed == null:
		return null
	var node: Node = packed.instantiate()
	node.name = node_name
	if "autoplay" in node:
		node.set("autoplay", false)
	if "free_when_done" in node:
		node.set("free_when_done", false)
	add_child(node)
	return node


func spawn_remote_tracer_fx(weapon_idx: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, is_rail: bool) -> void:
	var idx: int = clampi(weapon_idx, 0, WEAPON_SPECS.size() - 1)
	var spec: Dictionary = WEAPON_SPECS[idx]
	var col: Color = spec["color"] as Color
	var rad: float = float(spec["radius"])
	_spawn_tracer(muzzle_pos, hit_pos, col, rad, 0.22 if is_rail else 0.075)
	if is_rail:
		_spawn_tracer(muzzle_pos, hit_pos, Color(1.0, 0.96, 1.0, 0.95), rad * 0.42, 0.14)
	_spawn_impact_spark(hit_pos, hit_normal, col)


func spawn_remote_grenade_fx(start_pos: Vector3, launch_vel: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var g_root: Node3D = Node3D.new()
	g_root.name = "RemotePlasmaGrenade"
	if _grenade_packed != null:
		var gm: Node3D = _grenade_packed.instantiate() as Node3D
		if gm != null:
			_disable_shadows_recursive(gm)
			g_root.add_child(gm)
	var halo: MeshInstance3D = MeshInstance3D.new()
	halo.mesh = _grenade_halo_mesh
	halo.material_override = _grenade_halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g_root.add_child(halo)
	scene_root.add_child(g_root)
	g_root.global_position = start_pos
	_active_grenades.append({
		"node": g_root,
		"pos": start_pos,
		"vel": launch_vel,
		"life": 3.2,
		"damage": 0.0,
		"spin": 0.0,
		"visual_only": true,
	})


func _resolve_surface_type(collider: Object) -> StringName:
	if collider is SphereTarget:
		return &"metal"
	if collider is RemotePlayer or collider is RemotePlayer.RemoteHeadHitbox:
		return &"metal"
	if collider is DestructibleProp:
		return &"metal" if (collider as DestructibleProp).kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else &"wood"
	if collider is Node:
		var cur: Node = collider as Node
		for _depth: int in range(3):
			if cur == null:
				break
			var nm: String = cur.name.to_lower()
			if nm.contains("tree") or nm.contains("pallet") or nm.contains("table") or nm.contains("fence") or nm.contains("box") or nm.contains("crate") or nm.contains("chest") or nm.contains("stick") or nm.contains("sofa"):
				return &"wood"
			if nm.contains("barrier") or nm.contains("shelf") or nm.contains("bathtub") or nm.contains("jerry") or nm.contains("barrel") or nm.contains("metal") or nm.contains("geyser"):
				return &"metal"
			cur = cur.get_parent()
	return &"concrete"


func _spawn_surface_impact_fx(hit_pos: Vector3, hit_normal: Vector3, color_val: Color, collider: Object, strength: float) -> void:
	_spawn_impact_spark(hit_pos, hit_normal, color_val)
	var surf: StringName = _resolve_surface_type(collider)
	if surf == &"":
		return
	var pool_node: Node = _impact_concrete
	if surf == &"metal":
		pool_node = _impact_metal
	elif surf == &"wood":
		pool_node = _impact_wood
	if pool_node != null and pool_node.has_method(&"burst"):
		pool_node.call(&"burst", hit_pos, hit_normal, surf, strength)


func _is_ally_collider(collider: Object) -> bool:
	if collider == null:
		return false
	if collider is RemotePlayer:
		return (collider as RemotePlayer).is_ally
	if collider is RemotePlayer.RemoteHeadHitbox:
		var hb: RemotePlayer.RemoteHeadHitbox = collider as RemotePlayer.RemoteHeadHitbox
		return hb.owner_player != null and hb.owner_player.is_ally
	if collider is Node:
		var parent: Node = (collider as Node).get_parent()
		if parent is RemotePlayer:
			return (parent as RemotePlayer).is_ally
	return false


func _apply_hit_to_collider(
	collider: Object,
	dmg: float,
	hit_pos: Vector3,
	hit_normal: Vector3,
	hs_mult: float,
	knockback: float
) -> Dictionary:
	var target: Object = null
	if collider != null:
		if collider.has_method("on_hit"):
			target = collider
		elif collider is Node:
			var parent: Node = (collider as Node).get_parent()
			if parent != null and parent.has_method("on_hit"):
				target = parent

	if target == null:
		return {"hit": false, "damage": 0.0, "headshot": false, "killed": false, "is_heavy": false, "id": 0}

	if _is_ally_collider(target):
		return {"hit": false, "damage": 0.0, "headshot": false, "killed": false, "is_heavy": false, "id": 0}

	if target is RemotePlayer or target is RemotePlayer.RemoteHeadHitbox:
		var res: Dictionary = target.call("on_hit", dmg, hit_pos, hit_normal, hs_mult, knockback) as Dictionary
		var final_d: float = float(res.get("damage", dmg))
		var is_hs: bool = bool(res.get("headshot", false))
		var victim_id: int = int(res.get("peer_id", 0))
		if victim_id > 0:
			var push_dir: Vector3 = (hit_pos - (_player.global_position if _player != null else hit_pos)).normalized()
			var kb_vec: Vector3 = push_dir * knockback
			remote_player_hit.emit(victim_id, final_d, is_hs, _weapon_index, kb_vec, _player.global_position if _player != null else hit_pos)
		return {
			"hit": bool(res.get("hit", true)),
			"damage": final_d,
			"headshot": is_hs,
			"killed": bool(res.get("killed", false)),
			"is_heavy": false,
			"id": target.get_instance_id(),
		}

	target.call("on_hit", dmg, hit_pos, hit_normal)
	return {"hit": true, "damage": dmg, "headshot": false, "killed": false, "is_heavy": false, "id": target.get_instance_id()}


func _spawn_damage_number(world_pos: Vector3, amount: float, is_crit: bool) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null or amount < 1.0:
		return

	while _active_dmg_labels.size() >= MAX_DMG_LABELS:
		var oldest: Label3D = _active_dmg_labels.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

	var center: Vector3 = _hollow_sphere.global_position if _hollow_sphere != null else Vector3.ZERO
	var up_dir: Vector3 = (center - world_pos).normalized()
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up_dir.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var right: Vector3 = ref_axis.cross(up_dir).normalized()
	var start_pos: Vector3 = world_pos + up_dir * 0.28 + right * _rng.randf_range(-0.18, 0.18)

	var lbl: Label3D = Label3D.new()
	if _dmg_font == null:
		_dmg_font = UIThemeHelper.get_display_font()
	if _dmg_font != null:
		lbl.font = _dmg_font
	lbl.text = ("%d!" % int(roundf(amount))) if (is_crit or amount >= 95.0) else ("%d" % int(roundf(amount)))
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 15
	lbl.pixel_size = 0.0105 if is_crit else 0.0082
	lbl.font_size = 42
	lbl.outline_size = 10
	lbl.modulate = Color(1.0, 0.84, 0.20, 1.0) if is_crit else Color(0.96, 0.98, 1.0, 0.96)
	lbl.outline_modulate = Color(0.06, 0.08, 0.12, 0.92)
	scene_root.add_child(lbl)
	lbl.global_position = start_pos
	_active_dmg_labels.append(lbl)

	var end_pos: Vector3 = start_pos + up_dir * 0.95 + right * _rng.randf_range(-0.22, 0.22)
	var tw: Tween = lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position", end_pos, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_active_dmg_labels.erase(lbl)
		if is_instance_valid(lbl):
			lbl.queue_free()
	)


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3, color_val: Color, radius: float, duration: float) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var vec: Vector3 = end_pos - start_pos
	var length: float = vec.length()
	if length < 0.05:
		return

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color_val

	var tracer: MeshInstance3D = MeshInstance3D.new()
	tracer.mesh = _tracer_unit_mesh
	tracer.material_override = mat
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var up: Vector3 = vec / length
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var forward: Vector3 = ref_axis.cross(up).normalized()
	var right: Vector3 = up.cross(forward).normalized()
	tracer.transform = Transform3D(Basis(right * radius, up * length, forward * radius), (start_pos + end_pos) * 0.5)

	scene_root.add_child(tracer)

	var tween: Tween = tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.tween_callback(tracer.queue_free)


func _spawn_impact_spark(hit_pos: Vector3, hit_normal: Vector3, color_val: Color) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color_val.r, color_val.g, color_val.b, 0.95)

	var spark: MeshInstance3D = MeshInstance3D.new()
	spark.mesh = _spark_mesh
	spark.material_override = mat
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.position = hit_pos + hit_normal * 0.05

	scene_root.add_child(spark)

	var tween: Tween = spark.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spark, "scale", Vector3.ONE * 2.1, 0.16)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	tween.set_parallel(false)
	tween.tween_callback(spark.queue_free)
