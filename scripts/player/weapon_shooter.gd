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
		"damage": 50.0,
		"interval": 0.145,
		"pellets": 1,
		"range": 185.0,
		"hs_mult": 1.75,
		"knockback": 3.4,
		"hip_base": 1.25,
		"hip_move": 1.35,
		"ads_spread": 0.0,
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
		"damage": 15.0,
		"interval": 0.082,
		"pellets": 1,
		"range": 125.0,
		"falloff_start": 38.0,
		"falloff_min": 0.65,
		"hs_mult": 1.55,
		"knockback": 2.0,
		"hip_base": 1.40,
		"hip_move": 0.42,
		"ads_spread": 0.0,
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
		"damage": 20.00,
		"interval": 0.40,
		"pellets": 8,
		"range": 50.0,
		"falloff_start": 16.0,
		"falloff_min": 0.45,
		"hs_mult": 1.35,
		"knockback": 3.0,
		"hip_base": 3.15,
		"hip_move": 0.50,
		"ads_spread": 3.15,
		"bloom": 0.60,
		"max_bloom": 1.40,
		"mag_size": 8,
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
		"ads_spread": 0.0,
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
		"damage": 75.0,
		"interval": 0.35,
		"pellets": 1,
		"range": 210.0,
		"hs_mult": 1.85,
		"knockback": 5.8,
		"hip_base": 2.1,
		"hip_move": 1.9,
		"ads_spread": 0.0,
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
		"damage": 250.0,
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
var _fx_pool: CombatFXPool = null
var _sfx_ref: SFXManager = null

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
var _shoot_tap_buffered: bool = false
var _last_hud_weapon_idx: int = -1
var _last_hud_ammo: int = -1
var _last_hud_max_ammo: int = -1
var _last_hud_reloading: bool = false
var _last_hud_reload_q: int = -1
var _last_hud_charge_q: int = -1
var _ray_query: PhysicsRayQueryParameters3D = null
var _grenade_shape_query: PhysicsShapeQueryParameters3D = null
var _slam_shape_query: PhysicsShapeQueryParameters3D = null
var _self_exclude_rids: Array[RID] = []
var _rail_exclude_rids: Array[RID] = []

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
var _grenade_blast_shape: SphereShape3D = null
var _slam_blast_shape: SphereShape3D = null
var _fx_pool_root: Node3D = null
var _tracer_pool: Array[Dictionary] = []
var _tracer_pool_idx: int = 0
var _spark_pool: Array[Dictionary] = []
var _spark_pool_idx: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func get_weapon_name(index: int) -> String:
	var idx: int = clampi(index, 0, WEAPON_SPECS.size() - 1)
	return WEAPON_SPECS[idx]["name"] as String


func _ready() -> void:
	# Run weapon firing right after PlayerController._process (-10) and before FPSViewmodel._process (-5).
	process_priority = -8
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

	_grenade_blast_shape = SphereShape3D.new()
	_grenade_blast_shape.radius = GRENADE_BLAST_RADIUS
	_slam_blast_shape = SphereShape3D.new()
	_slam_blast_shape.radius = 6.8
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = 1 | 2 | 8 | 16
	_grenade_shape_query = PhysicsShapeQueryParameters3D.new()
	_grenade_shape_query.shape = _grenade_blast_shape
	_grenade_shape_query.collision_mask = 2 | 4 | 8 | 16
	_slam_shape_query = PhysicsShapeQueryParameters3D.new()
	_slam_shape_query.shape = _slam_blast_shape
	_slam_shape_query.collision_mask = 2 | 8 | 16
	_init_combat_fx_pools()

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
		_fx_pool = scene_root.get_node_or_null("CombatFXPool") as CombatFXPool
		_sfx_ref = scene_root.get_node_or_null("SFXManager") as SFXManager

	if _viewmodel != null:
		_weapon_index = clampi(_viewmodel.get_current_blaster_index(), 0, WEAPON_SPECS.size() - 1)
		_viewmodel.blaster_changed.connect(_on_blaster_changed)
		_viewmodel.weapon_unlock_changed.connect(_on_weapon_unlock_changed)
		_viewmodel.locked_weapon_requested.connect(_on_locked_weapon_requested)
		if _crosshair_hud != null:
			_crosshair_hud.set_unlocked_weapons(_viewmodel.get_unlocked_weapons())
			_crosshair_hud.set_weapon_index(_weapon_index, WEAPON_SPECS.size(), get_weapon_name(_weapon_index))
	if _player != null:
		_self_exclude_rids = [_player.get_rid()]
		_player.mantle_started.connect(func() -> void:
			cancel_reload()
			_cancel_rail_charge()
		)
	_sync_hud_ammo(true)


func _on_weapon_unlock_changed(unlocked: Array[bool]) -> void:
	if _crosshair_hud != null:
		_crosshair_hud.set_unlocked_weapons(unlocked)


func _on_locked_weapon_requested(idx: int) -> void:
	dry_fire_triggered.emit()
	if _crosshair_hud != null:
		var safe_idx: int = clampi(idx, 0, WEAPON_SPECS.size() - 1)
		_crosshair_hud.show_pickup_toast(
			"НАЙДИТЕ НА КАРТЕ: %s [%d]" % [get_weapon_name(safe_idx).to_upper(), safe_idx + 1],
			Color(0.75, 0.84, 0.94, 0.95),
			safe_idx
		)


func can_claim_ground_weapon(weapon_idx: int) -> bool:
	var w: int = clampi(weapon_idx, 0, WEAPON_SPECS.size() - 1)
	if _viewmodel == null:
		return false
	return not _viewmodel.is_weapon_unlocked(w)


func grant_ground_weapon(weapon_idx: int, auto_equip: bool = true) -> void:
	var w: int = clampi(weapon_idx, 0, WEAPON_SPECS.size() - 1)
	if _viewmodel != null and _viewmodel.is_weapon_unlocked(w):
		return
	if w < _ammo_in_mag.size():
		_ammo_in_mag[w] = get_mag_size(w)
	if _weapon_index == w and _reloading:
		cancel_reload()
	if _viewmodel != null:
		_viewmodel.unlock_weapon(w, auto_equip)
	_sync_hud_ammo(true)
	if _crosshair_hud != null:
		_crosshair_hud.show_pickup_toast(
			"ПОДОБРАНО: %s [%d]" % [get_weapon_name(w).to_upper(), w + 1],
			WEAPON_SPECS[w]["color"] as Color,
			w
		)


func _refill_all_magazines() -> void:
	_ammo_in_mag.resize(WEAPON_SPECS.size())
	for i: int in range(WEAPON_SPECS.size()):
		_ammo_in_mag[i] = int(WEAPON_SPECS[i]["mag_size"])


func _sync_hud_ammo(force: bool = false) -> void:
	if _crosshair_hud == null:
		return
	var cur_ammo: int = _ammo_in_mag[_weapon_index] if _weapon_index < _ammo_in_mag.size() else 0
	var max_ammo: int = get_mag_size(_weapon_index)
	var reload_q: int = int(roundf(get_reload_progress() * 200.0)) if _reloading else 0
	var charge_q: int = int(roundf(_rail_charge * 200.0))
	if (
		not force
		and _last_hud_weapon_idx == _weapon_index
		and _last_hud_ammo == cur_ammo
		and _last_hud_max_ammo == max_ammo
		and _last_hud_reloading == _reloading
		and _last_hud_reload_q == reload_q
		and _last_hud_charge_q == charge_q
	):
		return
	_last_hud_weapon_idx = _weapon_index
	_last_hud_ammo = cur_ammo
	_last_hud_max_ammo = max_ammo
	_last_hud_reloading = _reloading
	_last_hud_reload_q = reload_q
	_last_hud_charge_q = charge_q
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
	_sync_hud_ammo(true)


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
	if _player != null and (_player.is_grappling() or _player.is_mantling()):
		return true
	if _viewmodel != null and (_viewmodel.is_weapon_raised_for_grapple() or _viewmodel.is_weapon_busy_for_mantle()):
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
	_sync_hud_ammo(true)
	return true


func reset_state() -> void:
	cancel_reload()
	_cooldown = 0.0
	_bloom_deg = 0.0
	_dry_fire_cooldown = 0.0
	_rail_charge = 0.0
	_rail_charging = false
	_shoot_tap_buffered = false
	_refill_all_magazines()
	if _viewmodel != null:
		_viewmodel.set_charge_ratio(0.0)
		_viewmodel.reset_to_starter_weapons(true)
	for g: Dictionary in _active_grenades:
		var node: Node3D = g.get("node") as Node3D
		if is_instance_valid(node):
			if _fx_pool != null:
				_fx_pool.release_grenade_node(node)
			else:
				node.queue_free()
	_active_grenades.clear()
	_active_dmg_labels.clear()
	if _fx_pool != null:
		_fx_pool.reset_all_active_fx()
	_sync_hud_ammo(true)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.is_action_pressed("shoot"):
		_shoot_tap_buffered = true


func _process(delta: float) -> void:
	_update_combat_fx_pools(delta)
	_update_weapon_firing(delta)


func _physics_process(delta: float) -> void:
	_update_grenades(delta)


func _update_weapon_firing(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_bloom_deg = maxf(_bloom_deg - delta * 6.5, 0.0)
	_dry_fire_cooldown = maxf(_dry_fire_cooldown - delta, 0.0)

	var spec: Dictionary = WEAPON_SPECS[_weapon_index]
	var ads_blend: float = _player.ads_blend if _player != null else 0.0
	var current_spread_deg: float = _compute_spread_deg(spec, ads_blend)

	if _player != null and _player.is_dead:
		_shoot_tap_buffered = false
		cancel_reload()
		_cancel_rail_charge()
		if _crosshair_hud != null:
			_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)
		_sync_hud_ammo()
		return
	if _is_grapple_blocking_weapon():
		_shoot_tap_buffered = false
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
			_sync_hud_ammo(true)

	if _crosshair_hud != null:
		_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)
	_sync_hud_ammo()

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_shoot_tap_buffered = false
		_cancel_rail_charge()
		return

	var cur_ammo: int = _ammo_in_mag[_weapon_index] if _weapon_index < _ammo_in_mag.size() else 0
	var overcharged: bool = _player != null and _player.overcharge_timer > 0.0
	var shoot_held: bool = Input.is_action_pressed("shoot") or _shoot_tap_buffered
	_shoot_tap_buffered = false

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
	var is_shotgun: bool = (spec["mode"] as String) == "shotgun"
	var ads_spread: float = float(spec["ads_spread"]) if is_shotgun else 0.0
	if not is_shotgun and ads_blend >= 0.95:
		return 0.0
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

	var muzzle_col: Color = spec["color"] as Color
	if overcharged:
		muzzle_col = Color(0.28, 0.96, 1.0, 0.96)
	var dmg_mul: float = (1.20 if overcharged else 1.0) * (lerpf(0.38, 1.0, charge_factor) if (spec["mode"] as String) == "railgun" else 1.0)
	var mode: String = spec["mode"] as String

	# Fire BEFORE applying camera recoil so shots always hit the exact reticle aim point!
	if mode == "grenade":
		_fire_grenade(float(spec["damage"]) * (1.20 if overcharged else 1.0), spread_deg)
	elif mode == "railgun":
		_fire_railgun(spec, spread_deg, dmg_mul, muzzle_col)
	else:
		var pellets: int = int(spec["pellets"])
		_fire_hitscan_pellets(spec, pellets, spread_deg, dmg_mul, muzzle_col)

	if not overcharged:
		_bloom_deg = minf(
			_bloom_deg + float(spec["bloom"]) * lerpf(1.0, 0.35, ads_blend),
			float(spec["max_bloom"])
		)

	var rec_charge: float = lerpf(0.55, 1.0, charge_factor) if mode == "railgun" else 1.0
	var recoil_mult: float = float(spec["recoil"]) * rec_charge
	if _viewmodel != null:
		_viewmodel.trigger_fire(recoil_mult, muzzle_col)
	if _crosshair_hud != null:
		_crosshair_hud.pulse_recoil(recoil_mult)
	if _player != null:
		var is_sniper: bool = (_weapon_index == 4 or _weapon_index == 5)
		var shake_ads_scale: float = lerpf(1.0, 0.32, ads_blend) if is_sniper else lerpf(1.0, 0.55, ads_blend)
		_player.add_camera_shake(float(spec["shake"]) * shake_ads_scale * rec_charge)
		var pitch_climb: float = 0.0
		var pitch_snap: float = 0.0
		var yaw_kick: float = 0.0
		var fov_punch: float = 0.0
		var roll_kick: float = 0.0
		if _weapon_index == 4:
			# DMR: controlled soft kick inside 4.0x scope.
			pitch_climb = lerpf(0.55, 0.22, ads_blend)
			pitch_snap = lerpf(0.65, 0.30, ads_blend)
			yaw_kick = _rng.randf_range(-0.24, 0.24) * lerpf(1.0, 0.28, ads_blend)
			fov_punch = lerpf(0.55, 0.48, ads_blend)
			roll_kick = _rng.randf_range(-0.65, 0.65) * lerpf(1.0, 0.30, ads_blend)
		elif _weapon_index == 5:
			# Railgun: firm yet controlled kick inside 4.8x scope scaled by charge.
			pitch_climb = lerpf(0.90, 0.38, ads_blend) * rec_charge
			pitch_snap = lerpf(1.10, 0.52, ads_blend) * rec_charge
			yaw_kick = _rng.randf_range(-0.36, 0.36) * lerpf(1.0, 0.25, ads_blend) * rec_charge
			fov_punch = lerpf(0.95, 0.82, ads_blend) * rec_charge
			roll_kick = _rng.randf_range(-1.00, 1.00) * lerpf(1.0, 0.30, ads_blend) * rec_charge
		else:
			pitch_climb = 0.20 * recoil_mult * lerpf(1.0, 0.78, ads_blend)
			pitch_snap = 0.26 * recoil_mult * lerpf(1.0, 0.80, ads_blend)
			yaw_kick = _rng.randf_range(-0.22, 0.22) * recoil_mult
			fov_punch = 0.35 * recoil_mult
			roll_kick = _rng.randf_range(-0.45, 0.45) * recoil_mult
		_player.apply_weapon_recoil(pitch_climb, pitch_snap, yaw_kick, fov_punch, roll_kick)

	fired.emit()
	weapon_fired.emit(_weapon_index)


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
	if _self_exclude_rids.is_empty() and _player != null:
		_self_exclude_rids.append(_player.get_rid())

	var any_hit: bool = false
	var any_hs: bool = false
	var any_kill: bool = false
	var heavy_killed: bool = false
	var target_dmg_sum: Dictionary = {}
	var falloff_start: float = float(spec.get("falloff_start", 999.0))
	var falloff_min: float = float(spec.get("falloff_min", 1.0))

	_ray_query.collision_mask = 1 | 2 | 8 | 16
	_ray_query.exclude = _self_exclude_rids
	for _p: int in range(pellets):
		var forward: Vector3 = _sample_spread_direction(cam_basis, spread_deg)
		var end_pos: Vector3 = origin + forward * max_r
		_ray_query.from = origin
		_ray_query.to = end_pos
		var result: Dictionary = space_state.intersect_ray(_ray_query)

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
	if _rail_exclude_rids.is_read_only():
		_rail_exclude_rids = []
	else:
		_rail_exclude_rids.clear()
	if _player != null:
		_rail_exclude_rids.append(_player.get_rid())

	var cur_origin: Vector3 = origin
	var end_pos: Vector3 = origin + forward * max_r
	var final_hit_pos: Vector3 = end_pos
	var any_hit: bool = false
	var any_hs: bool = false
	var kills: int = 0
	var heavy_killed: bool = false

	_ray_query.collision_mask = 1 | 2 | 8 | 16
	for _step: int in range(8):
		_ray_query.from = cur_origin
		_ray_query.to = end_pos
		_ray_query.exclude = _rail_exclude_rids
		var result: Dictionary = space_state.intersect_ray(_ray_query)
		if result.is_empty():
			break

		var hit_pos: Vector3 = result["position"] as Vector3
		var hit_normal: Vector3 = result["normal"] as Vector3
		var collider: Object = result["collider"] as Object
		if _is_ally_collider(collider):
			if collider is CollisionObject3D:
				_rail_exclude_rids.append((collider as CollisionObject3D).get_rid())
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
				_rail_exclude_rids.append((collider as CollisionObject3D).get_rid())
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


func _get_fx_pool() -> CombatFXPool:
	if _fx_pool == null or not is_instance_valid(_fx_pool) or not _fx_pool.is_inside_tree():
		var sr: Node = get_tree().current_scene
		if sr == null and _player != null:
			sr = _player.get_parent()
		if sr != null:
			_fx_pool = CombatFXPool.get_or_create(sr)
	return _fx_pool


func _fire_grenade(blast_damage: float, spread_deg: float) -> void:
	var pool: CombatFXPool = _get_fx_pool()
	if pool == null or _camera == null:
		return

	var cam_basis: Basis = _camera.global_transform.basis
	var forward: Vector3 = _sample_spread_direction(cam_basis, spread_deg)
	var start_pos: Vector3 = _camera.global_position + forward * 0.85
	var center: Vector3 = _hollow_sphere.global_position if _hollow_sphere != null else Vector3.ZERO
	var local_up: Vector3 = (center - start_pos).normalized()
	var launch_vel: Vector3 = forward * GRENADE_SPEED + local_up * 4.2

	var g_root: Node3D = pool.acquire_grenade_node(start_pos)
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
	if _self_exclude_rids.is_empty() and _player != null:
		_self_exclude_rids.append(_player.get_rid())
	_ray_query.collision_mask = 1 | 2 | 8 | 16
	_ray_query.exclude = _self_exclude_rids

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

		_ray_query.from = pos
		_ray_query.to = next_pos
		var hit: Dictionary = space_state.intersect_ray(_ray_query)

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
			if _fx_pool != null:
				_fx_pool.release_grenade_node(node)
			else:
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
			if _fx_pool != null:
				_fx_pool.release_grenade_node(node)
			else:
				node.queue_free()
			_active_grenades.remove_at(i)
			if vis_only_w:
				_spawn_grenade_blast_fx(next_pos, w_up)
			else:
				_detonate_plasma_grenade(next_pos, w_up, dmg)
		elif life <= 0.0:
			var exp_up: Vector3 = (center - pos).normalized()
			var vis_only_t: bool = bool(g.get("visual_only", false))
			if _fx_pool != null:
				_fx_pool.release_grenade_node(node)
			else:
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
	_grenade_shape_query.transform = Transform3D(Basis.IDENTITY, origin + up_dir * 0.45)

	var hits: Array[Dictionary] = space_state.intersect_shape(_grenade_shape_query, 32)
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
	var pool: CombatFXPool = _get_fx_pool()
	if pool != null:
		pool.spawn_grenade_blast_fx(origin, up_dir, GRENADE_BLAST_RADIUS)
	if _sfx_ref == null:
		var sr: Node = get_tree().current_scene
		if sr != null:
			_sfx_ref = sr.get_node_or_null("SFXManager") as SFXManager
	if _sfx_ref != null:
		_sfx_ref.play_explosion()


func trigger_gravity_slam(origin: Vector3, up_dir: Vector3) -> void:
	const SLAM_RADIUS: float = 6.8
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	_slam_shape_query.transform = Transform3D(Basis.IDENTITY, origin + up_dir * 0.6)

	var hits: Array[Dictionary] = space_state.intersect_shape(_slam_shape_query, 32)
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
	var pool: CombatFXPool = _get_fx_pool()
	if pool != null:
		pool.spawn_slam_ring_fx(origin, up_dir, 6.8)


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
	var pool: CombatFXPool = _get_fx_pool()
	if pool == null:
		return
	var g_root: Node3D = pool.acquire_grenade_node(start_pos)
	_active_grenades.append({
		"node": g_root,
		"pos": start_pos,
		"vel": launch_vel,
		"life": 3.2,
		"damage": 0.0,
		"spin": 0.0,
		"visual_only": true,
	})


func prewarm_weapon_fx(pos: Vector3, normal: Vector3) -> void:
	_spawn_tracer(pos, pos + normal * 0.08, Color(1.0, 0.90, 0.42, 0.02), 0.004, 0.08)
	_spawn_impact_spark(pos, normal, Color(1.0, 0.90, 0.42, 0.02))
	if _impact_concrete != null and _impact_concrete.has_method(&"burst"):
		_impact_concrete.call(&"burst", pos, normal, &"concrete", 0.05)
	if _impact_metal != null and _impact_metal.has_method(&"burst"):
		_impact_metal.call(&"burst", pos, normal, &"metal", 0.05)
	if _impact_wood != null and _impact_wood.has_method(&"burst"):
		_impact_wood.call(&"burst", pos, normal, &"wood", 0.05)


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
	var pool: CombatFXPool = _get_fx_pool()
	if pool == null or amount < 1.0:
		return
	var center: Vector3 = _hollow_sphere.global_position if _hollow_sphere != null else Vector3.ZERO
	var up_dir: Vector3 = (center - world_pos).normalized()
	pool.spawn_damage_number(world_pos, up_dir, amount, is_crit)


func _init_combat_fx_pools() -> void:
	const POOL_COUNT: int = 24
	_fx_pool_root = Node3D.new()
	_fx_pool_root.name = "CombatFXPool"
	_fx_pool_root.top_level = true
	add_child(_fx_pool_root)
	_tracer_pool.clear()
	_spark_pool.clear()
	for i: int in range(POOL_COUNT):
		var t_mat: StandardMaterial3D = StandardMaterial3D.new()
		t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		t_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var t_mi: MeshInstance3D = MeshInstance3D.new()
		t_mi.mesh = _tracer_unit_mesh
		t_mi.material_override = t_mat
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t_mi.visible = false
		_fx_pool_root.add_child(t_mi)
		_tracer_pool.append({"mi": t_mi, "mat": t_mat, "life": 0.0, "dur": 0.1, "base_a": 1.0})

		var s_mat: StandardMaterial3D = StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var s_mi: MeshInstance3D = MeshInstance3D.new()
		s_mi.mesh = _spark_mesh
		s_mi.material_override = s_mat
		s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s_mi.visible = false
		_fx_pool_root.add_child(s_mi)
		_spark_pool.append({"mi": s_mi, "mat": s_mat, "life": 0.0, "dur": 0.16})


func _update_combat_fx_pools(delta: float) -> void:
	for rec: Dictionary in _tracer_pool:
		var life: float = float(rec["life"])
		if life <= 0.0:
			continue
		life -= delta
		rec["life"] = life
		var mi: MeshInstance3D = rec["mi"] as MeshInstance3D
		if life <= 0.0:
			mi.visible = false
		else:
			var mat: StandardMaterial3D = rec["mat"] as StandardMaterial3D
			var frac: float = clampf(life / maxf(float(rec["dur"]), 0.01), 0.0, 1.0)
			mat.albedo_color.a = float(rec["base_a"]) * frac
	for rec_s: Dictionary in _spark_pool:
		var life_s: float = float(rec_s["life"])
		if life_s <= 0.0:
			continue
		life_s -= delta
		rec_s["life"] = life_s
		var mi_s: MeshInstance3D = rec_s["mi"] as MeshInstance3D
		if life_s <= 0.0:
			mi_s.visible = false
		else:
			var mat_s: StandardMaterial3D = rec_s["mat"] as StandardMaterial3D
			var frac_s: float = clampf(life_s / maxf(float(rec_s["dur"]), 0.01), 0.0, 1.0)
			mat_s.albedo_color.a = 0.95 * frac_s
			var sc: float = lerpf(2.1, 1.0, frac_s)
			mi_s.scale = Vector3(sc, sc, sc)


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3, color_val: Color, radius: float, duration: float) -> void:
	if _tracer_pool.is_empty():
		return
	var vec: Vector3 = end_pos - start_pos
	var length: float = vec.length()
	if length < 0.05:
		return

	var rec: Dictionary = _tracer_pool[_tracer_pool_idx]
	_tracer_pool_idx = (_tracer_pool_idx + 1) % _tracer_pool.size()
	var mat: StandardMaterial3D = rec["mat"] as StandardMaterial3D
	var tracer: MeshInstance3D = rec["mi"] as MeshInstance3D
	mat.albedo_color = color_val
	rec["life"] = duration
	rec["dur"] = duration
	rec["base_a"] = color_val.a

	var up: Vector3 = vec / length
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var forward: Vector3 = ref_axis.cross(up).normalized()
	var right: Vector3 = up.cross(forward).normalized()
	tracer.global_transform = Transform3D(Basis(right * radius, up * length, forward * radius), (start_pos + end_pos) * 0.5)
	tracer.visible = true


func _spawn_impact_spark(hit_pos: Vector3, hit_normal: Vector3, color_val: Color) -> void:
	if _spark_pool.is_empty():
		return
	var rec: Dictionary = _spark_pool[_spark_pool_idx]
	_spark_pool_idx = (_spark_pool_idx + 1) % _spark_pool.size()
	var mat: StandardMaterial3D = rec["mat"] as StandardMaterial3D
	var spark: MeshInstance3D = rec["mi"] as MeshInstance3D
	mat.albedo_color = Color(color_val.r, color_val.g, color_val.b, 0.95)
	rec["life"] = 0.16
	rec["dur"] = 0.16
	spark.scale = Vector3.ONE
	spark.global_position = hit_pos + hit_normal * 0.05
	spark.visible = true
