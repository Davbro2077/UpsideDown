class_name ShooterPropSpawner
extends Node3D

signal crate_broken_sfx
signal barrel_exploded_sfx
signal pickup_collected(bonus_points: int)
signal weapon_picked_up(weapon_idx: int)
signal authoritative_barrel_exploded(origin: Vector3, up_dir: Vector3, blast_radius: float, attacker_peer_id: int)

@export var hollow_sphere_path: NodePath
@export var scatter_seed: int = 707
@export var spawn_clear_radius: float = 9.0
@export var static_cover_count: int = 22
@export var supply_crate_count: int = 26
@export var explosive_barrel_count: int = 16
@export var crate_respawn_delay: float = 15.0
@export var barrel_respawn_delay: float = 18.0
@export var weapon_pad_count: int = 9
@export var weapon_respawn_delay: float = 20.0
@export var min_elevation: float = -1.45

const COVER_MODELS: Array[String] = [
	"res://assets/models/props/kenney_survival/box-large.glb",
	"res://assets/models/props/kenney_survival/box.glb",
	"res://assets/models/props/kenney_survival/fence-fortified.glb",
	"res://assets/models/props/kenney_survival/metal-panel-screws-half.glb",
	"res://assets/models/props/kenney_space/barrels_rail.glb",
	"res://assets/models/props/kenney_space/barrels.glb",
	"res://assets/models/weapons/kenney_blaster/crate-wide.glb",
	"res://assets/models/props/post_apoc/road_barrier.glb",
	"res://assets/models/props/post_apoc/sofa_damaged.glb",
	"res://assets/models/props/post_apoc/bathtub_prop.glb",
]

const POST_APOC_CAMP_PROPS: Array[Dictionary] = [
	{"path": "res://assets/models/props/post_apoc/road_barrier.glb", "h": 1.32, "off": Vector2(0.0, 2.3), "yaw": 0.0},
	{"path": "res://assets/models/props/post_apoc/pallet_cluster.glb", "h": 0.55, "off": Vector2(-1.9, 0.9), "yaw": 0.4},
	{"path": "res://assets/models/props/post_apoc/sleeping_bag.glb", "h": 0.32, "off": Vector2(0.4, -0.7), "yaw": 0.9},
	{"path": "res://assets/models/props/post_apoc/table_wood.glb", "h": 0.92, "off": Vector2(2.0, -0.4), "yaw": -0.35},
	{"path": "res://assets/models/props/post_apoc/shelf_metal.glb", "h": 1.95, "off": Vector2(-2.2, -1.6), "yaw": 0.55},
	{"path": "res://assets/models/props/post_apoc/jerry_can.glb", "h": 0.62, "off": Vector2(1.1, 1.8), "yaw": 1.2},
	{"path": "res://assets/models/props/post_apoc/medpack.glb", "h": 0.42, "off": Vector2(1.75, -0.15), "yaw": 0.25},
	{"path": "res://assets/models/props/post_apoc/sharpened_stick.glb", "h": 1.55, "off": Vector2(-1.2, 2.4), "yaw": 0.2},
]

const CRATE_MODELS: Array[String] = [
	"res://assets/models/weapons/kenney_blaster/crate-small.glb",
	"res://assets/models/weapons/kenney_blaster/crate-medium.glb",
	"res://assets/models/weapons/kenney_blaster/crate-wide.glb",
	"res://assets/models/props/kenney_survival/box.glb",
	"res://assets/models/props/kenney_survival/chest.glb",
]

const BARREL_MODELS: Array[String] = [
	"res://assets/models/props/kenney_survival/barrel.glb",
	"res://assets/models/props/kenney_space/barrel.glb",
	"res://assets/models/props/kenney_space/machine_barrel.glb",
]

var _hollow_sphere: HollowSphere = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _spawn_point: Vector3 = Vector3.ZERO
var _static_root: Node3D = null
var _dynamic_root: Node3D = null
var _pickups_root: Node3D = null
var _weapons_root: Node3D = null
var _cover_anchors: Array[Vector3] = []
var _round_token: int = 0
var _eff_seed: int = 707
var _is_night_map: bool = false
var _destructible_slots: Dictionary = {}
var _weapon_pads: Dictionary = {}
var _energy_pickups: Dictionary = {}
var _next_energy_id: int = 1
var _world_sync_requested: bool = false
var _packed_cache: Dictionary = {}
var _aabb_cache: Dictionary = {}
var _mat_cache: Dictionary = {}
var _shape_cache: Dictionary = {}
var _convex_cache: Dictionary = {}
var _baked_colliders: Dictionary = {}
var _prop_normal_tex: Texture2D = null
var _toon_shader: Shader = null
var _prop_pool: Dictionary = {}


func get_cover_anchors() -> Array[Vector3]:
	return _cover_anchors


func get_weapon_pad_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for rec_var: Variant in _weapon_pads.values():
		var rec: Dictionary = rec_var as Dictionary
		var xf: Transform3D = rec["xf"] as Transform3D
		out.append(xf.origin)
	return out


func get_available_weapon_pickups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec_var: Variant in _weapon_pads.values():
		var rec: Dictionary = rec_var as Dictionary
		if bool(rec.get("available", false)):
			var xf: Transform3D = rec["xf"] as Transform3D
			out.append({"pos": xf.origin, "weapon_idx": int(rec["weapon_idx"])})
	return out


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


func _is_online() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return nm != null and bool(nm.call("is_online"))


func _is_authority_host() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return nm == null or (not bool(nm.call("is_online"))) or bool(nm.call("is_host"))


func _get_local_peer_id() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return int(nm.call("get_local_peer_id")) if nm != null else 1


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("ShooterPropSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return

	_is_night_map = (_get_map_index() == 1)
	_eff_seed = (scatter_seed + 5113) if _is_night_map else scatter_seed

	_load_baked_assets()
	_build_prop_pool()

	_static_root = Node3D.new()
	_static_root.name = "StaticCover"
	add_child(_static_root)

	_dynamic_root = Node3D.new()
	_dynamic_root.name = "Destructibles"
	add_child(_dynamic_root)

	_pickups_root = Node3D.new()
	_pickups_root.name = "EnergyPickups"
	add_child(_pickups_root)

	_weapons_root = Node3D.new()
	_weapons_root.name = "WeaponPickups"
	add_child(_weapons_root)

	_spawn_point = _hollow_sphere.get_pole_spawn_point()
	_rng.seed = _eff_seed
	_spawn_post_apoc_landmarks()
	_spawn_static_cover()
	_generate_destructible_slots()
	_build_weapon_pads()
	reset_props()


func _process(delta: float) -> void:
	if _is_online() and not _is_authority_host() and not _world_sync_requested:
		if multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_world_sync_requested = true
			_rpc_request_world_sync.rpc_id(1)

	if not _is_authority_host():
		return

	# Tick chain detonations and respawns for destructibles
	for pid_var: Variant in _destructible_slots.keys():
		var slot: Dictionary = _destructible_slots[pid_var] as Dictionary
		if bool(slot["alive"]):
			var chain_t: float = float(slot.get("chain_rem", -1.0))
			if chain_t >= 0.0:
				chain_t -= delta
				slot["chain_rem"] = chain_t
				if chain_t <= 0.0:
					slot["chain_rem"] = -1.0
					_host_destroy_prop(int(pid_var), int(slot.get("last_attacker", 0)))
		else:
			var r_rem: float = float(slot.get("respawn_rem", 0.0)) - delta
			slot["respawn_rem"] = r_rem
			if r_rem <= 0.0:
				_host_respawn_prop(int(pid_var))

	# Tick weapon pad respawns
	for wid_var: Variant in _weapon_pads.keys():
		var pad_rec: Dictionary = _weapon_pads[wid_var] as Dictionary
		if not bool(pad_rec["available"]):
			var wr: float = float(pad_rec.get("respawn_rem", 0.0)) - delta
			pad_rec["respawn_rem"] = wr
			if wr <= 0.0:
				_host_respawn_weapon_pad(int(wid_var))

	# Tick energy pickup TTL
	var expired_ids: Array[int] = []
	for eid_var: Variant in _energy_pickups.keys():
		var e_rec: Dictionary = _energy_pickups[eid_var] as Dictionary
		var ttl: float = float(e_rec.get("ttl", 0.0)) - delta
		e_rec["ttl"] = ttl
		if ttl <= 0.0:
			expired_ids.append(int(eid_var))
	for ex_id: int in expired_ids:
		_host_despawn_energy_pickup(ex_id)


func _load_baked_assets() -> void:
	const COLLIDERS_PATH: String = "res://assets/models/blender/baked_colliders.json"
	if FileAccess.file_exists(COLLIDERS_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(COLLIDERS_PATH))
		if parsed is Dictionary:
			_baked_colliders = parsed as Dictionary
	const PROP_NORMAL_PATH: String = "res://assets/textures/blender/prop_surface_normal.png"
	if ResourceLoader.exists(PROP_NORMAL_PATH):
		_prop_normal_tex = load(PROP_NORMAL_PATH) as Texture2D
	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		_toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader


func _build_prop_pool() -> void:
	var hazard_mat: StandardMaterial3D = StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.86, 0.20, 0.13)
	hazard_mat.metallic = 0.08
	hazard_mat.roughness = 0.72

	var band_mat: StandardMaterial3D = StandardMaterial3D.new()
	band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	band_mat.albedo_color = Color(1.0, 0.72, 0.14)

	var crate_shard_mat: StandardMaterial3D = StandardMaterial3D.new()
	crate_shard_mat.albedo_color = Color(0.72, 0.52, 0.30)
	crate_shard_mat.roughness = 0.85

	var crate_shard_mesh: BoxMesh = BoxMesh.new()
	crate_shard_mesh.size = Vector3(0.26, 0.14, 0.22)

	var fire_shard_mesh: BoxMesh = BoxMesh.new()
	fire_shard_mesh.size = Vector3.ONE * 0.24

	var fb_mesh: SphereMesh = SphereMesh.new()
	fb_mesh.radius = 0.85
	fb_mesh.height = 1.70
	fb_mesh.radial_segments = 12
	fb_mesh.rings = 8

	var ring_mesh: CylinderMesh = CylinderMesh.new()
	ring_mesh.top_radius = 1.0
	ring_mesh.bottom_radius = 1.0
	ring_mesh.height = 0.12
	ring_mesh.radial_segments = 20

	var band_mesh: CylinderMesh = CylinderMesh.new()
	band_mesh.top_radius = 1.0
	band_mesh.bottom_radius = 1.0
	band_mesh.height = 1.0
	band_mesh.radial_segments = 12

	var collar_packed: PackedScene = null
	const COLLAR_GLB: String = "res://assets/models/blender/explosive_collar.glb"
	if ResourceLoader.exists(COLLAR_GLB):
		collar_packed = load(COLLAR_GLB) as PackedScene

	_prop_pool = {
		"packed": _packed_cache,
		"aabb": _aabb_cache,
		"mat_cache": _mat_cache,
		"convex_cache": _convex_cache,
		"hazard_mat": hazard_mat,
		"prop_normal_tex": _prop_normal_tex,
		"toon_shader": _toon_shader,
		"band_mat": band_mat,
		"band_mesh": band_mesh,
		"collar_packed": collar_packed,
		"crate_shard_mat": crate_shard_mat,
		"crate_shard_mesh": crate_shard_mesh,
		"fire_shard_mesh": fire_shard_mesh,
		"fb_mesh": fb_mesh,
		"ring_mesh": ring_mesh,
	}


func reset_props() -> void:
	if _hollow_sphere == null or _dynamic_root == null or _pickups_root == null:
		return

	_round_token += 1
	for c: Node in _dynamic_root.get_children():
		c.queue_free()
	for p: Node in _pickups_root.get_children():
		p.queue_free()
	_energy_pickups.clear()

	for pid_var: Variant in _destructible_slots.keys():
		var slot: Dictionary = _destructible_slots[pid_var] as Dictionary
		slot["alive"] = true
		slot["hp"] = float(slot["max_hp"])
		slot["respawn_rem"] = 0.0
		slot["chain_rem"] = -1.0
		slot["last_attacker"] = 0
		slot["node"] = null
		_instantiate_destructible_slot(int(pid_var))

	for wid_var: Variant in _weapon_pads.keys():
		var pad_rec: Dictionary = _weapon_pads[wid_var] as Dictionary
		pad_rec["available"] = true
		pad_rec["respawn_rem"] = 0.0
		var wnode: WeaponPickup = pad_rec.get("node") as WeaponPickup
		if is_instance_valid(wnode):
			wnode.set_available(true, false)


func _generate_destructible_slots() -> void:
	_destructible_slots.clear()
	_rng.seed = _eff_seed + 19
	var next_id: int = 1
	for _i: int in range(supply_crate_count):
		next_id = _register_destructible_slot(next_id, DestructibleProp.PropKind.SUPPLY_CRATE, false)
	for _i: int in range(explosive_barrel_count):
		var near_cover: bool = _rng.randf() < 0.60
		next_id = _register_destructible_slot(next_id, DestructibleProp.PropKind.EXPLOSIVE_BARREL, near_cover)


func _register_destructible_slot(next_id: int, kind: int, prefer_cover_cluster: bool) -> int:
	var models: Array[String] = _filter_existing(
		BARREL_MODELS if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else CRATE_MODELS
	)
	var chosen_dir: Vector3 = Vector3.UP
	var found: bool = false
	for _attempt: int in range(32):
		var dir: Vector3
		if prefer_cover_cluster and not _cover_anchors.is_empty() and _rng.randf() < 0.72:
			var anchor: Vector3 = _cover_anchors[_rng.randi_range(0, _cover_anchors.size() - 1)]
			var off: Vector3 = Vector3(_rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07))
			off -= anchor * off.dot(anchor)
			dir = (anchor + off).normalized()
		else:
			dir = _random_dir()

		if not _is_valid_land_dir(dir):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 24.0:
			continue
		var surface_pos: Vector3 = hit["pos"] as Vector3
		if surface_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue
		if not _hollow_sphere.is_space_free(dir, 0.90):
			continue
		chosen_dir = dir
		found = true
		break

	if not found:
		return next_id

	var asset_p: String = models[_rng.randi_range(0, models.size() - 1)] if not models.is_empty() else ""
	var th: float = 1.25 if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else _rng.randf_range(0.95, 1.18)
	var mhp: float = 25.0 if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else 50.0
	var yaw: float = _rng.randf_range(0.0, TAU)
	var xf: Transform3D = _hollow_sphere.compute_grounded_transform(chosen_dir, yaw, Vector3.ONE, 0.94, 0.52, 0.03)
	_destructible_slots[next_id] = {
		"kind": kind,
		"asset_path": asset_p,
		"target_height": th,
		"max_hp": mhp,
		"hp": mhp,
		"xf": xf,
		"alive": true,
		"respawn_rem": 0.0,
		"chain_rem": -1.0,
		"last_attacker": 0,
		"node": null,
	}
	next_id += 1

	# Occasionally place a partner explosive barrel nearby for chain reactions.
	if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL and _rng.randf() < 0.35:
		var mate_dir: Vector3 = (chosen_dir + xf.basis.x * 0.022).normalized()
		if _is_valid_land_dir(mate_dir) and float(_hollow_sphere.get_exact_surface_hit(mate_dir)["slope_deg"]) <= 24.0:
			var mate_xf: Transform3D = _hollow_sphere.compute_grounded_transform(mate_dir, _rng.randf_range(0.0, TAU), Vector3.ONE, 0.94, 0.45, 0.03)
			_destructible_slots[next_id] = {
				"kind": DestructibleProp.PropKind.EXPLOSIVE_BARREL,
				"asset_path": asset_p,
				"target_height": 1.25,
				"max_hp": 25.0,
				"hp": 25.0,
				"xf": mate_xf,
				"alive": true,
				"respawn_rem": 0.0,
				"chain_rem": -1.0,
				"last_attacker": 0,
				"node": null,
			}
			next_id += 1
	return next_id


func _instantiate_destructible_slot(p_id: int) -> void:
	if not _destructible_slots.has(p_id) or _dynamic_root == null:
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	var old_n: Node = slot.get("node") as Node
	if is_instance_valid(old_n):
		old_n.queue_free()

	var prop: DestructibleProp = DestructibleProp.new()
	prop.name = "Destructible_%d" % p_id
	prop.prop_id = p_id
	prop.network_controlled = true
	prop.kind = int(slot["kind"])
	prop.asset_path = str(slot["asset_path"])
	prop.resource_pool = _prop_pool
	prop.target_height = float(slot["target_height"])
	prop.max_hp = float(slot["max_hp"])
	prop.transform = slot["xf"] as Transform3D
	prop.hit_reported.connect(_on_destructible_hit_reported)
	_dynamic_root.add_child(prop)
	slot["node"] = prop


func _build_weapon_pads() -> void:
	if _hollow_sphere == null or _weapons_root == null:
		return
	for c: Node in _weapons_root.get_children():
		c.queue_free()
	_weapon_pads.clear()

	var building_positions: Array[Vector3] = []
	var bs_n: Node = get_parent().get_node_or_null("BuildingSpawner") if get_parent() != null else null
	if bs_n != null and bs_n.has_method("get_building_positions"):
		var raw_b: Variant = bs_n.call("get_building_positions")
		if raw_b is Array:
			for bv: Variant in (raw_b as Array):
				if bv is Vector3:
					building_positions.append(bv as Vector3)

	var geyser_positions: Array[Vector3] = []
	var gs_n: Node = get_parent().get_node_or_null("GravityGeyserSpawner") if get_parent() != null else null
	if gs_n != null and gs_n.has_method("get_geyser_positions"):
		var raw_g: Variant = gs_n.call("get_geyser_positions")
		if raw_g is Array:
			for gv: Variant in (raw_g as Array):
				if gv is Vector3:
					geyser_positions.append(gv as Vector3)

	var rng_w: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_w.seed = _eff_seed + 311
	var weapon_cycle: Array[int] = [3, 4, 5]
	var pad_positions: Array[Vector3] = []
	var placed: int = 0
	var attempts: int = 0

	while placed < weapon_pad_count and attempts < 850:
		attempts += 1
		var dir: Vector3 = _random_dir()
		if _hollow_sphere.is_underwater_at(dir, 0.45):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		var max_slope: float = 15.5 if attempts < 450 else 22.0
		if float(hit["slope_deg"]) > max_slope:
			continue
		var surf_pos: Vector3 = hit["pos"] as Vector3
		# Prefer open arid plazas & trails on early attempts so pedestals stand in plain sight.
		if attempts < 360:
			var arid_v: float = _hollow_sphere.get_arid_mask_at(dir)
			var trail_v: float = _hollow_sphere.get_trail_mask_at(dir)
			if arid_v < 0.16 and trail_v < 0.20:
				continue

		var too_close: bool = false
		var min_pad_d: float = 24.0 if attempts < 450 else 16.0
		for pp: Vector3 in pad_positions:
			if surf_pos.distance_to(pp) < min_pad_d:
				too_close = true
				break
		if not too_close:
			for bp: Vector3 in building_positions:
				if surf_pos.distance_to(bp) < 5.5:
					too_close = true
					break
		if not too_close:
			for gp: Vector3 in geyser_positions:
				if surf_pos.distance_to(gp) < 5.0:
					too_close = true
					break
		if too_close:
			continue
		if attempts < 500 and not _hollow_sphere.is_space_free(dir, 1.85):
			continue

		var w_idx: int = weapon_cycle[placed % weapon_cycle.size()]
		var xf: Transform3D = _hollow_sphere.compute_grounded_transform(dir, rng_w.randf_range(0.0, TAU), Vector3.ONE, 0.92, 0.85, 0.04)
		var wp: WeaponPickup = WeaponPickup.new()
		wp.name = "WeaponPickup_%d" % placed
		wp.pad_id = placed
		wp.weapon_idx = w_idx
		wp.is_available = true
		wp.transform = xf
		wp.claim_requested.connect(_on_weapon_claim_requested)
		_weapons_root.add_child(wp)

		_weapon_pads[placed] = {
			"weapon_idx": w_idx,
			"xf": xf,
			"available": true,
			"respawn_rem": 0.0,
			"node": wp,
		}
		pad_positions.append(surf_pos)
		_hollow_sphere.register_obstacle(dir, 1.95)
		placed += 1


func _on_weapon_claim_requested(pad_id: int, _weapon_idx: int) -> void:
	if _is_authority_host():
		_host_try_claim_weapon(_get_local_peer_id(), pad_id)
	else:
		_rpc_request_claim_weapon.rpc_id(1, pad_id)


func _on_destructible_hit_reported(p_id: int, dmg: float) -> void:
	if _is_authority_host():
		_host_damage_prop(p_id, dmg, _get_local_peer_id())
	else:
		_rpc_request_damage_prop.rpc_id(1, p_id, clampf(dmg, 0.0, 250.0))


func _on_energy_collect_requested(pickup_id: int) -> void:
	if _is_authority_host():
		_host_try_collect_energy(_get_local_peer_id(), pickup_id)
	else:
		_rpc_request_collect_energy.rpc_id(1, pickup_id)


func _host_try_claim_weapon(collector_peer_id: int, pad_id: int) -> void:
	if not _weapon_pads.has(pad_id):
		return
	var pad_rec: Dictionary = _weapon_pads[pad_id] as Dictionary
	if not bool(pad_rec["available"]):
		return
	pad_rec["available"] = false
	pad_rec["respawn_rem"] = weapon_respawn_delay
	_apply_weapon_claimed(pad_id, collector_peer_id)
	if _is_online():
		_rpc_weapon_claimed.rpc(pad_id, collector_peer_id)


func _apply_weapon_claimed(pad_id: int, collector_peer_id: int) -> void:
	if not _weapon_pads.has(pad_id):
		return
	var pad_rec: Dictionary = _weapon_pads[pad_id] as Dictionary
	pad_rec["available"] = false
	var wnode: WeaponPickup = pad_rec.get("node") as WeaponPickup
	if is_instance_valid(wnode):
		wnode.set_available(false, true)
	if collector_peer_id == _get_local_peer_id():
		weapon_picked_up.emit(int(pad_rec["weapon_idx"]))


func _host_respawn_weapon_pad(pad_id: int) -> void:
	if not _weapon_pads.has(pad_id):
		return
	var pad_rec: Dictionary = _weapon_pads[pad_id] as Dictionary
	pad_rec["available"] = true
	pad_rec["respawn_rem"] = 0.0
	_apply_weapon_respawned(pad_id)
	if _is_online():
		_rpc_weapon_respawned.rpc(pad_id)


func _apply_weapon_respawned(pad_id: int) -> void:
	if not _weapon_pads.has(pad_id):
		return
	var pad_rec: Dictionary = _weapon_pads[pad_id] as Dictionary
	pad_rec["available"] = true
	var wnode: WeaponPickup = pad_rec.get("node") as WeaponPickup
	if is_instance_valid(wnode):
		wnode.set_available(true, true)


func _host_damage_prop(p_id: int, damage: float, attacker_peer_id: int) -> void:
	if not _destructible_slots.has(p_id):
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	if not bool(slot["alive"]):
		return
	slot["last_attacker"] = attacker_peer_id
	var new_hp: float = float(slot["hp"]) - damage
	slot["hp"] = new_hp
	if new_hp <= 0.0:
		_host_destroy_prop(p_id, attacker_peer_id)


func _host_destroy_prop(p_id: int, attacker_peer_id: int) -> void:
	if not _destructible_slots.has(p_id):
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	if not bool(slot["alive"]):
		return
	slot["alive"] = false
	slot["hp"] = 0.0
	slot["chain_rem"] = -1.0
	var kind: int = int(slot["kind"])
	slot["respawn_rem"] = barrel_respawn_delay if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else crate_respawn_delay
	var xf: Transform3D = slot["xf"] as Transform3D
	var origin: Vector3 = xf.origin
	var up_dir: Vector3 = xf.basis.y.normalized()

	var energy_id: int = 0
	var energy_pos: Vector3 = origin + up_dir * 0.75
	if kind == DestructibleProp.PropKind.SUPPLY_CRATE and _rng.randf() < 0.70:
		energy_id = _next_energy_id
		_next_energy_id += 1

	_apply_prop_destroyed(p_id, energy_id, energy_pos, up_dir)
	if _is_online():
		_rpc_prop_destroyed.rpc(p_id, energy_id, energy_pos, up_dir)

	if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL:
		# Queue chain detonation on nearby explosive barrels (host-authoritative).
		for other_var: Variant in _destructible_slots.keys():
			var oid: int = int(other_var)
			if oid == p_id:
				continue
			var o_slot: Dictionary = _destructible_slots[other_var] as Dictionary
			if not bool(o_slot["alive"]) or int(o_slot["kind"]) != DestructibleProp.PropKind.EXPLOSIVE_BARREL:
				continue
			if float(o_slot.get("chain_rem", -1.0)) >= 0.0:
				continue
			var o_xf: Transform3D = o_slot["xf"] as Transform3D
			if o_xf.origin.distance_to(origin) <= 7.5:
				o_slot["chain_rem"] = 0.14
				o_slot["last_attacker"] = attacker_peer_id
		if _is_online():
			authoritative_barrel_exploded.emit(origin, up_dir, 7.5, attacker_peer_id)


func _apply_prop_destroyed(p_id: int, energy_id: int, energy_pos: Vector3, energy_up: Vector3) -> void:
	if not _destructible_slots.has(p_id):
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	slot["alive"] = false
	var kind: int = int(slot["kind"])
	var node: DestructibleProp = slot.get("node") as DestructibleProp
	if is_instance_valid(node):
		node.force_detonate_visual(not _is_online() and kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL)
	slot["node"] = null

	if kind == DestructibleProp.PropKind.SUPPLY_CRATE:
		crate_broken_sfx.emit()
		if energy_id > 0:
			_spawn_energy_pickup_synced(energy_id, energy_pos, energy_up)
	else:
		barrel_exploded_sfx.emit()


func _host_respawn_prop(p_id: int) -> void:
	if not _destructible_slots.has(p_id):
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	slot["alive"] = true
	slot["hp"] = float(slot["max_hp"])
	slot["respawn_rem"] = 0.0
	slot["chain_rem"] = -1.0
	_instantiate_destructible_slot(p_id)
	if _is_online():
		_rpc_prop_respawned.rpc(p_id)


func spawn_test_energy_pickup(world_pos: Vector3, up_dir: Vector3) -> int:
	if not _is_authority_host():
		return 0
	var eid: int = _next_energy_id
	_next_energy_id += 1
	_spawn_energy_pickup_synced(eid, world_pos, up_dir)
	if _is_online():
		_rpc_spawn_energy_pickup.rpc(eid, world_pos, up_dir)
	return eid


func _spawn_energy_pickup_synced(eid: int, world_pos: Vector3, up_dir: Vector3) -> void:
	if _pickups_root == null or _energy_pickups.has(eid):
		return
	var pickup: EnergyPickup = EnergyPickup.new()
	pickup.name = "EnergyPickup_%d" % eid
	pickup.pickup_id = eid
	pickup.network_controlled = true
	pickup.collect_requested.connect(_on_energy_collect_requested)
	_pickups_root.add_child(pickup)
	pickup.global_transform = Transform3D(_basis_from_up(up_dir.normalized(), 0.0), world_pos)
	_energy_pickups[eid] = {
		"node": pickup,
		"pos": world_pos,
		"up": up_dir.normalized(),
		"ttl": 25.0,
	}


func _host_try_collect_energy(collector_peer_id: int, eid: int) -> void:
	if not _energy_pickups.has(eid):
		return
	_apply_energy_collected(eid, collector_peer_id)
	if _is_online():
		_rpc_energy_collected.rpc(eid, collector_peer_id)


func _apply_energy_collected(eid: int, collector_peer_id: int) -> void:
	if not _energy_pickups.has(eid):
		return
	var rec: Dictionary = _energy_pickups[eid] as Dictionary
	var pnode: EnergyPickup = rec.get("node") as EnergyPickup
	if is_instance_valid(pnode):
		pnode.consume_visual_and_free(true)
	_energy_pickups.erase(eid)
	if collector_peer_id == _get_local_peer_id():
		var scene_root: Node = get_tree().current_scene
		var local_p: PlayerController = scene_root.get_node_or_null("Player") as PlayerController if scene_root != null else null
		if local_p != null:
			local_p.activate_overcharge(8.0)
		pickup_collected.emit(75)


func _host_despawn_energy_pickup(eid: int) -> void:
	if not _energy_pickups.has(eid):
		return
	_apply_energy_despawned(eid)
	if _is_online():
		_rpc_energy_despawned.rpc(eid)


func _apply_energy_despawned(eid: int) -> void:
	if not _energy_pickups.has(eid):
		return
	var rec: Dictionary = _energy_pickups[eid] as Dictionary
	var pnode: EnergyPickup = rec.get("node") as EnergyPickup
	if is_instance_valid(pnode):
		pnode.queue_free()
	_energy_pickups.erase(eid)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_claim_weapon(pad_id: int) -> void:
	if not _is_authority_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_host_try_claim_weapon(sender_id, pad_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_weapon_claimed(pad_id: int, collector_peer_id: int) -> void:
	_apply_weapon_claimed(pad_id, collector_peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_weapon_respawned(pad_id: int) -> void:
	_apply_weapon_respawned(pad_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_damage_prop(p_id: int, damage: float) -> void:
	if not _is_authority_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_host_damage_prop(p_id, clampf(damage, 0.0, 250.0), sender_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_prop_destroyed(p_id: int, energy_id: int, energy_pos: Vector3, energy_up: Vector3) -> void:
	_apply_prop_destroyed(p_id, energy_id, energy_pos, energy_up)


@rpc("authority", "call_remote", "reliable")
func _rpc_prop_respawned(p_id: int) -> void:
	if not _destructible_slots.has(p_id):
		return
	var slot: Dictionary = _destructible_slots[p_id] as Dictionary
	slot["alive"] = true
	slot["hp"] = float(slot["max_hp"])
	_instantiate_destructible_slot(p_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_energy_pickup(eid: int, world_pos: Vector3, up_dir: Vector3) -> void:
	_spawn_energy_pickup_synced(eid, world_pos, up_dir)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_collect_energy(eid: int) -> void:
	if not _is_authority_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_host_try_collect_energy(sender_id, eid)


@rpc("authority", "call_remote", "reliable")
func _rpc_energy_collected(eid: int, collector_peer_id: int) -> void:
	_apply_energy_collected(eid, collector_peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_energy_despawned(eid: int) -> void:
	_apply_energy_despawned(eid)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_world_sync() -> void:
	if not _is_authority_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var dead_ids: Array[int] = []
	for pid_var: Variant in _destructible_slots.keys():
		var slot: Dictionary = _destructible_slots[pid_var] as Dictionary
		if not bool(slot["alive"]):
			dead_ids.append(int(pid_var))
	var taken_pads: Array[int] = []
	for wid_var: Variant in _weapon_pads.keys():
		var pad_rec: Dictionary = _weapon_pads[wid_var] as Dictionary
		if not bool(pad_rec["available"]):
			taken_pads.append(int(wid_var))
	var energy_arr: Array = []
	for eid_var: Variant in _energy_pickups.keys():
		var e_rec: Dictionary = _energy_pickups[eid_var] as Dictionary
		energy_arr.append({"id": int(eid_var), "pos": e_rec["pos"], "up": e_rec["up"]})
	_rpc_apply_world_sync.rpc_id(sender_id, dead_ids, taken_pads, energy_arr)


@rpc("authority", "call_remote", "reliable")
func _rpc_apply_world_sync(dead_ids: Array, taken_pads: Array, energy_arr: Array) -> void:
	for pid_var: Variant in dead_ids:
		var pid: int = int(pid_var)
		if _destructible_slots.has(pid):
			var slot: Dictionary = _destructible_slots[pid] as Dictionary
			slot["alive"] = false
			var node: Node = slot.get("node") as Node
			if is_instance_valid(node):
				node.queue_free()
			slot["node"] = null
	for wid_var: Variant in taken_pads:
		var wid: int = int(wid_var)
		if _weapon_pads.has(wid):
			var pad_rec: Dictionary = _weapon_pads[wid] as Dictionary
			pad_rec["available"] = false
			var wn: WeaponPickup = pad_rec.get("node") as WeaponPickup
			if is_instance_valid(wn):
				wn.set_available(false, false)
	for e_var: Variant in energy_arr:
		var er: Dictionary = e_var as Dictionary
		_spawn_energy_pickup_synced(int(er["id"]), er["pos"] as Vector3, er["up"] as Vector3)


func _spawn_post_apoc_landmarks() -> void:
	if _hollow_sphere == null or _static_root == null:
		return

	var placed_camps: int = 0
	var attempts: int = 0
	while placed_camps < 4 and attempts < 140:
		attempts += 1
		var dir: Vector3 = _random_dir()
		if not _is_valid_land_dir(dir):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 16.0:
			continue
		var surf_pos: Vector3 = hit["pos"] as Vector3
		if surf_pos.distance_to(_spawn_point) < 16.0:
			continue
		if not _hollow_sphere.is_space_free(dir, 4.8):
			continue

		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var fwd: Vector3 = up.cross(right).normalized()
		var camp_yaw: float = _rng.randf_range(0.0, TAU)
		var camp_basis: Basis = Basis(right, up, fwd).rotated(up, camp_yaw)

		for entry: Dictionary in POST_APOC_CAMP_PROPS:
			var p_path: String = entry["path"] as String
			if not ResourceLoader.exists(p_path):
				continue
			var off2: Vector2 = entry["off"] as Vector2
			var h_val: float = float(entry["h"])
			var local_off: Vector3 = camp_basis.x * off2.x + camp_basis.z * off2.y
			var prop_dir: Vector3 = (dir + local_off / maxf(_hollow_sphere.sphere_radius, 10.0)).normalized()
			if _hollow_sphere.is_underwater_at(prop_dir, 0.14):
				continue
			var built: Dictionary = _build_static_cover_body(p_path, h_val)
			if built.is_empty():
				continue
			var prop_body: StaticBody3D = built["body"] as StaticBody3D
			var fp_r: float = float(built["footprint_r"])
			prop_body.transform = _hollow_sphere.compute_grounded_transform(prop_dir, camp_yaw + float(entry["yaw"]), Vector3.ONE, 0.92, fp_r, 0.025)
			_static_root.add_child(prop_body)
			_hollow_sphere.register_obstacle(prop_dir, maxf(fp_r + 0.15, 0.45))

		_hollow_sphere.register_obstacle(dir, 3.6)
		_cover_anchors.append(dir)
		placed_camps += 1


func _spawn_static_cover() -> void:
	if _hollow_sphere == null or _static_root == null:
		return

	var valid_covers: Array[String] = _filter_existing(COVER_MODELS)
	if valid_covers.is_empty():
		return

	var placed: int = 0
	var attempts: int = 0
	while placed < static_cover_count and attempts < static_cover_count * 24:
		attempts += 1
		var dir: Vector3 = _random_dir()
		if not _is_valid_land_dir(dir):
			continue

		# Prefer trail borders and tactical meadow lanes.
		var trail: float = _hollow_sphere.get_trail_mask_at(dir)
		if trail > 0.52 and _rng.randf() < 0.85:
			continue

		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 23.0:
			continue
		var surface_pos: Vector3 = hit["pos"] as Vector3
		if surface_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue
		if not _hollow_sphere.is_space_free(dir, 1.65):
			continue

		var chosen_path: String = valid_covers[_rng.randi_range(0, valid_covers.size() - 1)]
		var target_h: float = _rng.randf_range(1.28, 1.50)
		var built: Dictionary = _build_static_cover_body(chosen_path, target_h)
		if built.is_empty():
			continue
		var cover_node: StaticBody3D = built["body"] as StaticBody3D
		var fp_r: float = float(built["footprint_r"])
		var yaw: float = _rng.randf_range(0.0, TAU)
		cover_node.transform = _hollow_sphere.compute_grounded_transform(dir, yaw, Vector3.ONE, 0.94, fp_r, 0.03)
		_static_root.add_child(cover_node)
		_hollow_sphere.register_obstacle(dir, maxf(fp_r + 0.55, 1.55))
		_cover_anchors.append(dir)

		# Harmonious micro-composition: place a companion crate beside cargo cover.
		if chosen_path.contains("box") and _rng.randf() < 0.45:
			var side_dir: Vector3 = (dir + cover_node.transform.basis.x * 0.028).normalized()
			if _is_valid_land_dir(side_dir) and float(_hollow_sphere.get_exact_surface_hit(side_dir)["slope_deg"]) <= 24.0:
				var extra_h: float = _rng.randf_range(1.05, 1.32)
				var extra_built: Dictionary = _build_static_cover_body(chosen_path, extra_h)
				if not extra_built.is_empty():
					var extra_node: StaticBody3D = extra_built["body"] as StaticBody3D
					var e_fp: float = float(extra_built["footprint_r"])
					extra_node.transform = _hollow_sphere.compute_grounded_transform(side_dir, yaw + _rng.randf_range(-0.35, 0.35), Vector3.ONE, 0.94, e_fp, 0.03)
					_static_root.add_child(extra_node)
					_hollow_sphere.register_obstacle(side_dir, maxf(e_fp + 0.35, 1.15))

		placed += 1


func _build_static_cover_body(asset_path: String, target_h: float) -> Dictionary:
	var packed: PackedScene = _get_cached_packed(asset_path)
	if packed == null:
		return {}
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		return {}

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.add_child(model)
	_fix_static_materials(model)

	var raw_aabb: AABB = _get_cached_aabb(asset_path, model)
	var raw_h: float = maxf(raw_aabb.size.y, 0.05)
	var s: float = target_h / raw_h
	var center: Vector3 = (raw_aabb.position + raw_aabb.size * 0.5) * s
	var model_offset: Vector3 = Vector3(-center.x, -raw_aabb.position.y * s, -center.z)
	model.scale = Vector3.ONE * s
	model.position = model_offset

	var convex_entries: Array = _get_cached_convex_entries(asset_path, model)
	for entry_var: Variant in convex_entries:
		var entry: Dictionary = entry_var as Dictionary
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = entry["shape"] as Shape3D
		var rel_xf: Transform3D = entry["xform"] as Transform3D
		col.transform = Transform3D(rel_xf.basis.scaled(Vector3.ONE * s), model_offset + rel_xf.origin * s)
		body.add_child(col)

	var fp_r: float = maxf(raw_aabb.size.x, raw_aabb.size.z) * s * 0.5
	return {"body": body, "footprint_r": fp_r}


func _get_cached_convex_entries(asset_path: String, model: Node3D) -> Array:
	if _shape_cache.has(asset_path):
		return _shape_cache[asset_path] as Array

	var out: Array = []
	if _baked_colliders.has(asset_path) and _baked_colliders[asset_path] is Array:
		for hull_var: Variant in (_baked_colliders[asset_path] as Array):
			if not (hull_var is Array):
				continue
			var hull_arr: Array = hull_var as Array
			if hull_arr.size() < 4:
				continue
			var pts: PackedVector3Array = PackedVector3Array()
			pts.resize(hull_arr.size())
			for i: int in range(hull_arr.size()):
				var p: Array = hull_arr[i] as Array
				pts[i] = Vector3(float(p[0]), float(p[1]), float(p[2]))
			var baked_shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
			baked_shape.points = pts
			out.append({
				"shape": baked_shape,
				"xform": Transform3D.IDENTITY,
			})
		if not out.is_empty():
			_shape_cache[asset_path] = out
			return out

	var list: Array[MeshInstance3D] = []
	_collect_meshes(model, list)
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var convex: ConvexPolygonShape3D = mi.mesh.create_convex_shape(true, true)
		if convex != null:
			out.append({
				"shape": convex,
				"xform": _rel_transform(model, mi),
			})

	if out.is_empty():
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3.ONE
		out.append({
			"shape": box,
			"xform": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, 0.0)),
		})
	_shape_cache[asset_path] = out
	return out


func _spawn_destructible(kind: int, prefer_cover_cluster: bool) -> void:
	if _hollow_sphere == null or _dynamic_root == null or not is_inside_tree():
		return

	var models: Array[String] = _filter_existing(
		BARREL_MODELS if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL else CRATE_MODELS
	)
	var chosen_dir: Vector3 = Vector3.UP
	var found: bool = false
	for _attempt: int in range(32):
		var dir: Vector3
		if prefer_cover_cluster and not _cover_anchors.is_empty() and _rng.randf() < 0.72:
			var anchor: Vector3 = _cover_anchors[_rng.randi_range(0, _cover_anchors.size() - 1)]
			var off: Vector3 = Vector3(_rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07), _rng.randf_range(-0.07, 0.07))
			off -= anchor * off.dot(anchor)
			dir = (anchor + off).normalized()
		else:
			dir = _random_dir()

		if not _is_valid_land_dir(dir):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 24.0:
			continue
		var surface_pos: Vector3 = hit["pos"] as Vector3
		if surface_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue
		if not _hollow_sphere.is_space_free(dir, 0.90):
			continue
		chosen_dir = dir
		found = true
		break

	if not found:
		return

	var prop: DestructibleProp = DestructibleProp.new()
	prop.kind = kind
	prop.asset_path = models[_rng.randi_range(0, models.size() - 1)] if not models.is_empty() else ""
	prop.resource_pool = _prop_pool
	if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL:
		prop.target_height = 1.25
		prop.max_hp = 25.0
	else:
		prop.target_height = _rng.randf_range(0.95, 1.18)
		prop.max_hp = 50.0
	var yaw: float = _rng.randf_range(0.0, TAU)
	prop.transform = _hollow_sphere.compute_grounded_transform(chosen_dir, yaw, Vector3.ONE, 0.94, 0.52, 0.03)
	prop.destroyed.connect(_on_prop_destroyed)
	_dynamic_root.add_child(prop)

	# Occasionally spawn a partner explosive barrel nearby for satisfying domino chain reactions.
	if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL and _rng.randf() < 0.35:
		var mate_dir: Vector3 = (chosen_dir + prop.transform.basis.x * 0.022).normalized()
		if _is_valid_land_dir(mate_dir) and float(_hollow_sphere.get_exact_surface_hit(mate_dir)["slope_deg"]) <= 24.0:
			var mate: DestructibleProp = DestructibleProp.new()
			mate.kind = DestructibleProp.PropKind.EXPLOSIVE_BARREL
			mate.asset_path = prop.asset_path
			mate.resource_pool = _prop_pool
			mate.target_height = 1.25
			mate.max_hp = 25.0
			mate.transform = _hollow_sphere.compute_grounded_transform(mate_dir, _rng.randf_range(0.0, TAU), Vector3.ONE, 0.94, 0.45, 0.03)
			mate.destroyed.connect(_on_prop_destroyed)
			_dynamic_root.add_child(mate)


func _on_prop_destroyed(_prop: DestructibleProp, kind: int, world_pos: Vector3, up_dir: Vector3) -> void:
	var token: int = _round_token
	if kind == DestructibleProp.PropKind.SUPPLY_CRATE:
		crate_broken_sfx.emit()
		if _rng.randf() < 0.70 and _pickups_root != null:
			var pickup: EnergyPickup = EnergyPickup.new()
			pickup.collected.connect(_on_pickup_collected)
			_pickups_root.add_child(pickup)
			pickup.global_transform = Transform3D(_basis_from_up(up_dir, 0.0), world_pos + up_dir * 0.75)
		get_tree().create_timer(crate_respawn_delay).timeout.connect(func() -> void:
			if token == _round_token:
				_spawn_destructible(DestructibleProp.PropKind.SUPPLY_CRATE, false)
		)
	else:
		barrel_exploded_sfx.emit()
		get_tree().create_timer(barrel_respawn_delay).timeout.connect(func() -> void:
			if token == _round_token:
				_spawn_destructible(DestructibleProp.PropKind.EXPLOSIVE_BARREL, true)
		)


func _on_pickup_collected(bonus_points: int) -> void:
	pickup_collected.emit(bonus_points)


func _is_valid_land_dir(dir: Vector3) -> bool:
	if _hollow_sphere == null:
		return false
	if _hollow_sphere.get_elevation_at(dir) < min_elevation:
		return false
	if _hollow_sphere.has_method("is_underwater_at") and bool(_hollow_sphere.call("is_underwater_at", dir, 0.22)):
		return false
	return true


func _filter_existing(paths: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for p: String in paths:
		if ResourceLoader.exists(p):
			out.append(p)
	return out


func _random_dir() -> Vector3:
	var u: float = _rng.randf_range(-1.0, 1.0)
	var phi: float = _rng.randf_range(0.0, TAU)
	var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
	return Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()


func _basis_from_up(up: Vector3, yaw: float) -> Basis:
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	return Basis(right, up, forward).rotated(up, yaw)


func _get_cached_packed(asset_path: String) -> PackedScene:
	if _packed_cache.has(asset_path):
		return _packed_cache[asset_path] as PackedScene
	var packed: PackedScene = load(asset_path) as PackedScene
	if packed != null:
		_packed_cache[asset_path] = packed
	return packed


func _get_cached_aabb(asset_path: String, model: Node3D) -> AABB:
	if _aabb_cache.has(asset_path):
		return _aabb_cache[asset_path] as AABB
	var box: AABB = _compute_model_aabb(model)
	_aabb_cache[asset_path] = box
	return box


func _fix_static_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat is BaseMaterial3D:
					var key: String = "toon|" + (src_mat.resource_name if src_mat.resource_name != "" else str(src_mat.get_rid()))
					var cached: Material
					if _mat_cache.has(key):
						cached = _mat_cache[key] as Material
					else:
						cached = ToonMaterialHelper.create_toon_material(
							_toon_shader,
							src_mat,
							_mat_cache,
							key,
							Color.WHITE,
							Color(0.24, 0.36, 0.54, 1.0),
							Color(0.96, 0.88, 0.68, 1.0),
							0.16,
							3.0,
							null,
							0.0,
							false,
							0.0
						)
						if cached == src_mat:
							var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
							dup.metallic = 0.0
							dup.roughness = 0.82
							cached = dup
							_mat_cache[key] = cached
					mi.set_surface_override_material(s, cached)
	for child: Node in node.get_children():
		_fix_static_materials(child)


func _compute_model_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_meshes(root, list)
	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var rel: Transform3D = _rel_transform(root, mi)
		var local_box: AABB = rel * mi.get_aabb()
		if not has_bounds:
			combined = local_box
			has_bounds = true
		else:
			combined = combined.merge(local_box)
	if not has_bounds:
		return AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.0, 0.8))
	return combined


func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_list)


func _rel_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
