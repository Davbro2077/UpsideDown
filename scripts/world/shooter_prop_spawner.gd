class_name ShooterPropSpawner
extends Node3D

signal crate_broken_sfx
signal barrel_exploded_sfx
signal pickup_collected(bonus_points: int)

@export var hollow_sphere_path: NodePath
@export var scatter_seed: int = 707
@export var spawn_clear_radius: float = 9.0
@export var static_cover_count: int = 22
@export var supply_crate_count: int = 26
@export var explosive_barrel_count: int = 16
@export var crate_respawn_delay: float = 15.0
@export var barrel_respawn_delay: float = 18.0
@export var min_elevation: float = -1.45

const COVER_MODELS: Array[String] = [
	"res://assets/models/props/kenney_survival/box-large.glb",
	"res://assets/models/props/kenney_survival/box.glb",
	"res://assets/models/props/kenney_survival/fence-fortified.glb",
	"res://assets/models/props/kenney_survival/metal-panel-screws-half.glb",
	"res://assets/models/props/kenney_space/barrels_rail.glb",
	"res://assets/models/props/kenney_space/barrels.glb",
	"res://assets/models/weapons/kenney_blaster/crate-wide.glb",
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
var _cover_anchors: Array[Vector3] = []
var _round_token: int = 0
var _packed_cache: Dictionary = {}
var _aabb_cache: Dictionary = {}
var _mat_cache: Dictionary = {}
var _prop_pool: Dictionary = {}


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("ShooterPropSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return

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

	_spawn_point = _hollow_sphere.get_surface_point_at(Vector3.DOWN)
	_rng.seed = scatter_seed
	_spawn_static_cover()
	reset_props()


func _build_prop_pool() -> void:
	var hazard_mat: StandardMaterial3D = StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.90, 0.22, 0.14)
	hazard_mat.metallic = 0.15
	hazard_mat.roughness = 0.62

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

	_prop_pool = {
		"packed": _packed_cache,
		"aabb": _aabb_cache,
		"mat_cache": _mat_cache,
		"hazard_mat": hazard_mat,
		"band_mat": band_mat,
		"band_mesh": band_mesh,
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

	_rng.seed = scatter_seed + 19
	for _i: int in range(supply_crate_count):
		_spawn_destructible(DestructibleProp.PropKind.SUPPLY_CRATE, false)

	for _i: int in range(explosive_barrel_count):
		var near_cover: bool = _rng.randf() < 0.60
		_spawn_destructible(DestructibleProp.PropKind.EXPLOSIVE_BARREL, near_cover)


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

		var surface_pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
		if surface_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue

		var chosen_path: String = valid_covers[_rng.randi_range(0, valid_covers.size() - 1)]
		var target_h: float = _rng.randf_range(1.28, 1.50)
		var up: Vector3 = -dir
		var basis: Basis = _basis_from_up(up, _rng.randf_range(0.0, TAU))

		var cover_node: StaticBody3D = _build_static_cover_body(chosen_path, target_h)
		if cover_node == null:
			continue
		cover_node.transform = Transform3D(basis, surface_pos - dir * 0.06)
		_static_root.add_child(cover_node)
		_cover_anchors.append(dir)

		# Occasionally stack a second smaller crate beside/atop cover for 2-tier silhouette.
		if chosen_path.contains("box") and _rng.randf() < 0.42:
			var side_dir: Vector3 = (dir + basis.x * 0.022).normalized()
			if _is_valid_land_dir(side_dir):
				var side_pos: Vector3 = _hollow_sphere.get_surface_point_at(side_dir)
				var extra_h: float = _rng.randf_range(1.05, 1.32)
				var extra_node: StaticBody3D = _build_static_cover_body(chosen_path, extra_h)
				if extra_node != null:
					extra_node.transform = Transform3D(_basis_from_up(-side_dir, _rng.randf_range(0.0, TAU)), side_pos - side_dir * 0.05)
					_static_root.add_child(extra_node)

		placed += 1


func _build_static_cover_body(asset_path: String, target_h: float) -> StaticBody3D:
	var packed: PackedScene = _get_cached_packed(asset_path)
	if packed == null:
		return null
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		return null

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.add_child(model)
	_fix_static_materials(model)

	var raw_aabb: AABB = _get_cached_aabb(asset_path, model)
	var raw_h: float = maxf(raw_aabb.size.y, 0.05)
	var s: float = target_h / raw_h
	model.scale = Vector3.ONE * s
	var center: Vector3 = (raw_aabb.position + raw_aabb.size * 0.5) * s
	model.position = Vector3(-center.x, -raw_aabb.position.y * s, -center.z)

	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(
		maxf(raw_aabb.size.x * s, 0.5),
		maxf(raw_aabb.size.y * s, 0.5),
		maxf(raw_aabb.size.z * s, 0.5)
	)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	body.add_child(col)
	return body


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
		var surface_pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
		if surface_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue
		chosen_dir = dir
		found = true
		break

	if not found:
		return

	var prop_pos: Vector3 = _hollow_sphere.get_surface_point_at(chosen_dir)
	var up: Vector3 = -chosen_dir
	var basis: Basis = _basis_from_up(up, _rng.randf_range(0.0, TAU))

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
	prop.transform = Transform3D(basis, prop_pos - chosen_dir * 0.04)
	prop.destroyed.connect(_on_prop_destroyed)
	_dynamic_root.add_child(prop)

	# Occasionally spawn a partner explosive barrel nearby for satisfying domino chain reactions.
	if kind == DestructibleProp.PropKind.EXPLOSIVE_BARREL and _rng.randf() < 0.35:
		var mate_dir: Vector3 = (chosen_dir + basis.x * 0.032).normalized()
		if _is_valid_land_dir(mate_dir):
			var mate_pos: Vector3 = _hollow_sphere.get_surface_point_at(mate_dir)
			var mate: DestructibleProp = DestructibleProp.new()
			mate.kind = DestructibleProp.PropKind.EXPLOSIVE_BARREL
			mate.asset_path = prop.asset_path
			mate.resource_pool = _prop_pool
			mate.target_height = 1.25
			mate.max_hp = 25.0
			mate.transform = Transform3D(_basis_from_up(-mate_dir, _rng.randf_range(0.0, TAU)), mate_pos - mate_dir * 0.04)
			mate.destroyed.connect(_on_prop_destroyed)
			_dynamic_root.add_child(mate)


func _on_prop_destroyed(_prop: DestructibleProp, kind: int, world_pos: Vector3, up_dir: Vector3) -> void:
	var token: int = _round_token
	if kind == DestructibleProp.PropKind.SUPPLY_CRATE:
		crate_broken_sfx.emit()
		if _rng.randf() < 0.70 and _pickups_root != null:
			var pickup: EnergyPickup = EnergyPickup.new()
			pickup.global_transform = Transform3D(_basis_from_up(up_dir, 0.0), world_pos + up_dir * 0.75)
			pickup.collected.connect(_on_pickup_collected)
			_pickups_root.add_child(pickup)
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
					var key: String = src_mat.resource_name if src_mat.resource_name != "" else str(src_mat.get_rid())
					var cached: BaseMaterial3D
					if _mat_cache.has(key):
						cached = _mat_cache[key] as BaseMaterial3D
					else:
						cached = src_mat.duplicate() as BaseMaterial3D
						cached.metallic = 0.0
						cached.roughness = 0.84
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
