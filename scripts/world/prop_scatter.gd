class_name PropScatter
extends Node3D

@export var hollow_sphere_path: NodePath
@export var nature_assets_dir: String = "res://assets/models/stylized_nature"
@export var scatter_seed: int = 202
@export var spawn_clear_radius: float = 10.0
@export var create_colliders: bool = true

# Strict metric hierarchy relative to player height (2.35 m standing, 2.12 m eyes, 1.32 m crouch eyes)
@export var cliff_count: int = 18
@export var rock_count: int = 48
@export var rockpath_count: int = 45
@export var twisted_tree_count: int = 18
@export var common_tree_count: int = 36
@export var pine_count: int = 30
@export var dead_tree_count: int = 6
@export var bush_count: int = 85
@export var grass_3d_count: int = 0
@export var fern_count: int = 75
@export var rosette_count: int = 36
@export var flower_count: int = 160
@export var clover_count: int = 130
@export var mushroom_count: int = 60
@export var pebble_count: int = 110

var _foliage_shader: Shader = null
var _toon_shader: Shader = null
var _material_cache: Dictionary = {}
var _hitbox_cache: Dictionary = {}
var _bounds_cache: Dictionary = {}
var _baked_colliders: Dictionary = {}
var _rock_normal_tex: Texture2D = null
var _bark_normal_fallbacks: Dictionary = {}
var _world_aabb: AABB = AABB(Vector3(-90.0, -90.0, -90.0), Vector3(180.0, 180.0, 180.0))
var _faded_mmis: Array[Dictionary] = []
var _view_dist_scale: float = 1.0
var _is_night_map: bool = false
var _tree_colliders_body: StaticBody3D = null
var _rock_colliders_body: StaticBody3D = null
var _solid_mesh_cache: Dictionary = {}
var _mm_pool: Dictionary = {}


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


func rebuild_props() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		return
	for c: Node in get_children():
		c.queue_free()
	_faded_mmis.clear()
	_populate(hollow_sphere)


func set_view_distance_scale(ratio: float) -> void:
	_view_dist_scale = clampf(ratio, 0.4, 1.2)
	for item: Dictionary in _faded_mmis:
		var mmi: MultiMeshInstance3D = item.get("node") as MultiMeshInstance3D
		if is_instance_valid(mmi):
			mmi.visibility_range_end = float(item.get("base_end", 96.0)) * _view_dist_scale
	for mat_v: Variant in _material_cache.values():
		if mat_v is ShaderMaterial:
			(mat_v as ShaderMaterial).set_shader_parameter("fade_dist_scale", _view_dist_scale)


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("PropScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	_foliage_shader = load("res://shaders/foliage_wind.gdshader") as Shader
	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		_toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader
	_load_baked_colliders()
	_load_normal_maps()
	_populate(hollow_sphere)


func _load_baked_colliders() -> void:
	const COLLIDERS_PATH: String = "res://assets/models/blender/baked_colliders.json"
	if not FileAccess.file_exists(COLLIDERS_PATH):
		return
	var text: String = FileAccess.get_file_as_string(COLLIDERS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_baked_colliders = parsed as Dictionary


func _load_normal_maps() -> void:
	const ROCK_NORMAL_PATH: String = "res://assets/textures/blender/rock_stylized_normal.png"
	if ResourceLoader.exists(ROCK_NORMAL_PATH):
		_rock_normal_tex = load(ROCK_NORMAL_PATH) as Texture2D
	for key: String in ["normaltree", "twistedtree", "deadtree"]:
		var fname: String = (
			"Bark_TwistedTree_Normal.png" if key == "twistedtree"
			else ("Bark_DeadTree_Normal.png" if key == "deadtree" else "Bark_NormalTree_Normal.png")
		)
		var fpath: String = nature_assets_dir.path_join(fname)
		if ResourceLoader.exists(fpath):
			_bark_normal_fallbacks[key] = load(fpath) as Texture2D


func _populate(hollow_sphere: HollowSphere) -> void:
	_mm_pool.clear()
	_is_night_map = (_get_map_index() == 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = (scatter_seed + 6103) if _is_night_map else scatter_seed

	var spawn_point: Vector3 = hollow_sphere.get_pole_spawn_point()
	var anchor_dirs: Array[Vector3] = []
	var trail_dirs: Array[Vector3] = []

	# Pre-sample trail directions for stone stepping paths and lush roadside grass.
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(2400):
		var y: float = 1.0 - (float(i) / 2399.0) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var d: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		if hollow_sphere.get_trail_mask_at(d) > 0.55:
			trail_dirs.append(d)

	var trees_root: Node3D = _make_group("Trees")
	var rocks_root: Node3D = _make_group("Rocks")
	var flora_root: Node3D = _make_group("FloraMultiMesh")

	# Two shared StaticBody3D collider roots replace ~211 individual physics bodies while keeping wood vs concrete hit sparks.
	_tree_colliders_body = StaticBody3D.new()
	_tree_colliders_body.name = "TreeColliders"
	_tree_colliders_body.collision_layer = 2
	_tree_colliders_body.collision_mask = 0
	trees_root.add_child(_tree_colliders_body)

	_rock_colliders_body = StaticBody3D.new()
	_rock_colliders_body.name = "RockColliders"
	_rock_colliders_body.collision_layer = 2
	_rock_colliders_body.collision_mask = 0
	rocks_root.add_child(_rock_colliders_body)

	var common_trees: Array[String] = _existing_paths(["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5"])
	var pines: Array[String] = _existing_paths(["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"])
	var twisted_trees: Array[String] = _existing_paths(["TwistedTree_1", "TwistedTree_2", "TwistedTree_3", "TwistedTree_4", "TwistedTree_5"])
	var dead_trees: Array[String] = _existing_paths(["DeadTree_1", "DeadTree_2"])
	var rocks: Array[String] = _existing_paths(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"])
	var rockpaths: Array[String] = _existing_paths(["RockPath_Round_Wide", "RockPath_Round_Small_1", "RockPath_Round_Thin"])
	var pebbles: Array[String] = _existing_paths(["Pebble_Round_1", "Pebble_Round_2", "Pebble_Square_1", "Pebble_Square_2"])
	var bushes: Array[String] = _existing_paths(["Bush_Common", "Bush_Common_Flowers"])
	var grasses_3d: Array[String] = _existing_paths(["Grass_Common_Tall", "Grass_Wispy_Tall", "Grass_Common_Short", "Grass_Wispy_Short"])
	var ferns: Array[String] = _existing_paths(["Fern_1", "Plant_1_Big"])
	var rosettes: Array[String] = _existing_paths(["Plant_7_Big"])
	var flowers: Array[String] = _existing_paths(["Flower_3_Group", "Flower_4_Group"])
	var clovers: Array[String] = _existing_paths(["Clover_1", "Clover_2"])
	var mushrooms: Array[String] = _existing_paths(["Mushroom_Common", "Mushroom_Laetiporus"])

	var cliff_anchors: Array[Vector3] = []
	var pine_anchors: Array[Vector3] = []
	var autumn_anchors: Array[Vector3] = []
	var meadow_anchors: Array[Vector3] = []

	var eff_cliff: int = int(roundf(float(cliff_count) * 1.25)) if _is_night_map else cliff_count
	var eff_rock: int = int(roundf(float(rock_count) * 1.05)) if _is_night_map else rock_count
	var eff_pine: int = int(roundf(float(pine_count) * 1.25)) if _is_night_map else pine_count
	var eff_dead: int = (dead_tree_count * 2) if _is_night_map else dead_tree_count
	var eff_mush: int = int(roundf(float(mushroom_count) * 1.5)) if _is_night_map else mushroom_count
	var eff_flower: int = int(roundf(float(flower_count) * 0.55)) if _is_night_map else flower_count
	var eff_rockpath: int = int(roundf(float(rockpath_count) * 0.35)) if _is_night_map else rockpath_count
	var eff_pebble: int = int(roundf(float(pebble_count) * 0.40)) if _is_night_map else pebble_count

	# Tier 4 — Cliff outcrops (3.40 .. 5.80 m height, exact 1:1 convex hull collider).
	_spawn_solid_group(rocks_root, hollow_sphere, eff_cliff, rocks, spawn_point, rng, Vector2(3.40, 5.80), false, 0.10, "convex", true, 0.0, 0.0, cliff_anchors, [], 0.0, true, true, 0.5, 99.0, 0.45, 48.0, 0.28, 0.42, -1)

	# Tier 3 — Tactical boulders / cover rocks (1.15 .. 1.85 m height, exact 1:1 convex hull collider, no omni-cubemap shadow spam).
	_spawn_solid_group(rocks_root, hollow_sphere, eff_rock, rocks, spawn_point, rng, Vector2(1.15, 1.85), false, 0.08, "convex", false, 0.0, 0.0, anchor_dirs, cliff_anchors, 0.25, true, true, -99.0, 99.0, 0.65, 38.0, 0.34, 0.45, -1)

	# Tier 0 — Stepping-stone path plates batched via MultiMesh flush along trail slope.
	if not trail_dirs.is_empty():
		_spawn_trail_stones(rocks_root, hollow_sphere, eff_rockpath, rockpaths, trail_dirs, spawn_point, rng)

	# Tier 6 — Giant fiery-orange autumn landmark trees in Biome 1 sanctuaries (13.50 .. 18.00 m tall).
	_spawn_solid_group(trees_root, hollow_sphere, twisted_tree_count, twisted_trees, spawn_point, rng, Vector2(18.00, 27.00), false, 0.03, "bark_model", true, 0.14, 0.92, autumn_anchors, [], 0.0, true, true, 0.4, 99.0, 0.18, 33.0, 0.052, 0.14, 1)

	# Tier 5 — Tall pine groves concentrated in Biome 0 conifer highlands (10.00 .. 15.00 m tall, compound bark convex).
	_spawn_solid_group(trees_root, hollow_sphere, eff_pine, pines, spawn_point, rng, Vector2(20.00, 30.00), false, 0.03, "bark_model", true, 0.11, 0.0, pine_anchors, pine_anchors, 0.52, true, true, -99.0, 99.0, 0.18, 33.0, 0.050, 0.14, 0)

	# Tier 5 — Forest canopy deciduous groves in Biome 2 emerald glades (8.50 .. 12.50 m tall, golden autumn on ridges).
	_spawn_solid_group(trees_root, hollow_sphere, common_tree_count, common_trees, spawn_point, rng, Vector2(12.50, 24.50), false, 0.03, "bark_model", true, 0.15, -1.0, meadow_anchors, meadow_anchors, 0.48, true, true, -99.0, 99.0, 0.18, 33.0, 0.052, 0.14, 2)

	# Tier 5 — Dead contrast trees near cliffs/ridges (8.50 .. 12.00 m tall, compound bark convex).
	_spawn_solid_group(trees_root, hollow_sphere, eff_dead, dead_trees, spawn_point, rng, Vector2(8.50, 12.00), false, 0.03, "bark_model", true, 0.0, 0.0, anchor_dirs, cliff_anchors, 0.55, true, true, 0.0, 99.0, 0.18, 35.0, 0.052, 0.15, -1)

	for ad: Vector3 in autumn_anchors:
		anchor_dirs.append(ad)
	for pd: Vector3 in pine_anchors:
		anchor_dirs.append(pd)
	for md: Vector3 in meadow_anchors:
		anchor_dirs.append(md)

	# Tier 3 — Fluffy bushes batched via MultiMesh around grove edges (0.95 .. 1.40 m tall).
	_spawn_multimesh_group(flora_root, hollow_sphere, bush_count, bushes, rng, Vector2(0.95, 1.40), false, 0.04, 0.09, 0.0, true, anchor_dirs, 0.78, true, true, [], false, 0.45)

	# Tier 2 — Knee/thigh-high 3D grass tufts and ferns (always well below player eyes, distance faded).
	_spawn_multimesh_group(flora_root, hollow_sphere, grass_3d_count, grasses_3d, rng, Vector2(0.44, 0.80), false, 0.03, 0.11, 0.0, false, anchor_dirs, 0.55, true, true, trail_dirs, true, 0.75)
	_spawn_multimesh_group(flora_root, hollow_sphere, fern_count, ferns, rng, Vector2(0.55, 0.90), false, 0.03, 0.09, 0.0, true, pine_anchors if not pine_anchors.is_empty() else anchor_dirs, 0.78, false, true, [], true, 0.55)

	# Tier 0 — Ground-hugging leaf rosettes (0.60 .. 1.05 m wide, ~0.12–0.20 m tall).
	_spawn_multimesh_group(flora_root, hollow_sphere, rosette_count, rosettes, rng, Vector2(0.60, 1.05), true, 0.02, 0.05, 0.0, true, anchor_dirs, 0.65, false, true, [], true, 0.85)

	# Tier 1 — Low flora (always below knee < 0.62 m).
	_spawn_multimesh_group(flora_root, hollow_sphere, eff_flower, flowers, rng, Vector2(0.35, 0.60), false, 0.02, 0.06, 0.0, true, autumn_anchors if not autumn_anchors.is_empty() else anchor_dirs, 0.58, false, true, [], true, 0.85)
	_spawn_multimesh_group(flora_root, hollow_sphere, clover_count, clovers, rng, Vector2(0.18, 0.32), false, 0.02, 0.05, 0.0, true, anchor_dirs, 0.55, false, true, [], true, 0.85)
	_spawn_multimesh_group(flora_root, hollow_sphere, eff_mush, mushrooms, rng, Vector2(0.20, 0.42), false, 0.02, 0.0, 0.0, true, pine_anchors if not pine_anchors.is_empty() else anchor_dirs, 0.88, false, false, [], true, 0.85)

	# Tier 0 — Small pebbles (0.22 .. 0.48 m wide, ~0.05–0.12 m tall).
	_spawn_multimesh_group(flora_root, hollow_sphere, eff_pebble, pebbles, rng, Vector2(0.22, 0.48), true, 0.02, 0.0, 0.0, true, anchor_dirs, 0.60, false, false, trail_dirs, true, 0.85)

	# Step 8.4 — Shoreline rocks, reeds, flowers and floating water lily pads/petals.
	_spawn_shoreline_decor(rocks_root, flora_root, hollow_sphere, spawn_point, rng)
	_flush_multimesh_pool()


func _spawn_shoreline_decor(
	rocks_root: Node3D,
	flora_root: Node3D,
	hollow_sphere: HollowSphere,
	spawn_point: Vector3,
	rng: RandomNumberGenerator
) -> void:
	var water_lvl: float = hollow_sphere.water_level_elevation
	var water_r: float = hollow_sphere.get_water_radius()
	var shore_dirs: Array[Vector3] = []
	var shallow_dirs: Array[Vector3] = []

	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(6000):
		var y: float = 1.0 - (float(i) / 5999.0) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var d: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		var elev: float = hollow_sphere.get_elevation_at(d)
		if elev >= water_lvl - 0.22 and elev <= water_lvl + 0.60:
			shore_dirs.append(d)
		if elev <= water_lvl - 0.10 and elev >= water_lvl - 0.42:
			shallow_dirs.append(d)

	if shore_dirs.is_empty():
		return

	# Half-submerged shoreline boulders & stepping stones batched via MultiMesh + shared RockColliders.
	var shore_rocks: Array[String] = _existing_paths(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3", "RockPath_Round_Small_1", "RockPath_Round_Wide"])
	if not shore_rocks.is_empty():
		var shore_buckets: Dictionary = {}
		var placed: int = 0
		var attempts: int = 0
		while placed < 40 and attempts < 240:
			attempts += 1
			var dir: Vector3 = shore_dirs[rng.randi_range(0, shore_dirs.size() - 1)]
			var pos: Vector3 = hollow_sphere.get_surface_point_at(dir)
			if pos.distance_to(spawn_point) < 6.0:
				continue
			var path: String = shore_rocks[rng.randi_range(0, shore_rocks.size() - 1)]
			var target_size: float = rng.randf_range(0.65, 1.35)
			var is_flat: bool = path.contains("RockPath")
			var s: float = _compute_scale_for_target(path, target_size, is_flat)
			var align_k: float = 0.92 if is_flat else 0.58
			var fp_r: float = target_size * (0.42 if is_flat else 0.32)
			var base_emb: float = target_size * (0.015 if is_flat else 0.08)
			var root_xf: Transform3D = hollow_sphere.compute_grounded_transform(dir, rng.randf_range(0.0, TAU), Vector3(s, s, s), align_k, fp_r, base_emb)
			if not shore_buckets.has(path):
				var arr_s: Array[Transform3D] = []
				shore_buckets[path] = arr_s
			(shore_buckets[path] as Array[Transform3D]).append(root_xf)
			if create_colliders:
				_append_shared_hitbox(_rock_colliders_body, path, "convex", root_xf)
			hollow_sphere.register_obstacle(dir, maxf(fp_r * 1.15, 0.55))
			placed += 1
		for sp_v: Variant in shore_buckets.keys():
			var sp: String = str(sp_v)
			var mm_mesh: ArrayMesh = _extract_batched_mesh(sp, 0.0, 0.0, true, false, false)
			if mm_mesh != null:
				_spawn_solid_chunked_mm(rocks_root, "MM_ShoreRock_" + sp.get_file().get_basename(), mm_mesh, shore_buckets[sp] as Array[Transform3D], false, 4.0, 0.0)

	# Tall shoreline reeds/sedges & shore flowers batched via MultiMesh.
	var reeds: Array[String] = _existing_paths(["Grass_Wispy_Tall", "Plant_1_Big", "Plant_1", "Fern_1"])
	var shore_flowers: Array[String] = _existing_paths(["Flower_3_Group", "Flower_4_Group"])
	var shore_pebbles: Array[String] = _existing_paths(["Pebble_Round_1", "Pebble_Round_2", "Pebble_Round_3", "Pebble_Round_4", "Pebble_Round_5"])
	var lily_pads: Array[String] = _existing_paths(["Plant_7_Big", "Plant_7", "Petal_1", "Petal_2", "Petal_3"])

	_spawn_shore_multimesh(flora_root, hollow_sphere, shore_dirs, reeds, 380, Vector2(0.85, 1.38), false, 0.05, 0.09, true, false, water_r, rng, false)
	_spawn_shore_multimesh(flora_root, hollow_sphere, shore_dirs, shore_flowers, 110, Vector2(0.38, 0.66), false, 0.04, 0.06, true, false, water_r, rng, true)
	_spawn_shore_multimesh(flora_root, hollow_sphere, shore_dirs, shore_pebbles, 120, Vector2(0.24, 0.52), true, 0.04, 0.0, false, false, water_r, rng, true)
	if not shallow_dirs.is_empty():
		_spawn_shore_multimesh(flora_root, hollow_sphere, shallow_dirs, lily_pads, 90, Vector2(0.45, 0.92), true, -0.02, 0.05, true, true, water_r, rng, true)


func _spawn_shore_multimesh(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	dirs: Array[Vector3],
	asset_paths: Array[String],
	total_count: int,
	size_range: Vector2,
	measure_by_width: bool,
	embed_ratio: float,
	wind_strength: float,
	is_foliage: bool,
	float_on_water: bool,
	water_r: float,
	rng: RandomNumberGenerator,
	enable_dist_fade: bool = true
) -> void:
	if asset_paths.is_empty() or dirs.is_empty() or total_count <= 0:
		return

	var buckets: Array = []
	buckets.resize(asset_paths.size())
	for i: int in range(asset_paths.size()):
		var arr: Array[Transform3D] = []
		buckets[i] = arr

	for _k: int in range(total_count):
		var dir: Vector3 = dirs[rng.randi_range(0, dirs.size() - 1)]
		var idx: int = rng.randi_range(0, asset_paths.size() - 1)
		var path: String = asset_paths[idx]
		var target_size: float = rng.randf_range(size_range.x, size_range.y)
		var s: float = _compute_scale_for_target(path, target_size, measure_by_width)
		var xform: Transform3D
		if float_on_water:
			# Seat lily pads and petals flush ON the water surface.
			var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
			xform = Transform3D(basis, dir * (water_r + 0.008))
		else:
			var sample: Dictionary = hollow_sphere.sample_surface_fast(dir)
			if is_foliage and hollow_sphere.get_arid_mask_at(dir) >= 0.24:
				continue
			var base_embed: float = maxf(target_size * embed_ratio, 0.05)
			var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
			xform = Transform3D(basis, (sample["pos"] as Vector3) + dir * base_embed)
		var bucket: Array[Transform3D] = buckets[idx] as Array[Transform3D]
		bucket.append(xform)

	for i: int in range(asset_paths.size()):
		var bucket: Array[Transform3D] = buckets[i] as Array[Transform3D]
		if bucket.is_empty():
			continue
		var path: String = asset_paths[i]
		var mesh: ArrayMesh = _extract_batched_mesh(path, wind_strength, 0.0, true, is_foliage, enable_dist_fade)
		if mesh == null:
			continue
		_spawn_chunked_multimesh(parent, "MM_Shore_" + path.get_file().get_basename(), mesh, bucket, 2.0)


func _make_group(group_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = group_name
	add_child(n)
	return n


func _existing_paths(base_names: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for base_name: String in base_names:
		var path: String = nature_assets_dir.path_join(base_name + ".gltf")
		if ResourceLoader.exists(path):
			result.append(path)
	return result


func _get_model_aabb(asset_path: String) -> AABB:
	if _bounds_cache.has(asset_path):
		return _bounds_cache[asset_path] as AABB

	var packed: PackedScene = load(asset_path) as PackedScene
	if packed == null:
		return AABB(Vector3.ZERO, Vector3.ONE)

	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return AABB(Vector3.ZERO, Vector3.ONE)

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(temp, mesh_instances)

	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in mesh_instances:
		if mi.mesh == null:
			continue
		var rel_xform: Transform3D = _relative_transform(temp, mi)
		var local_aabb: AABB = rel_xform * mi.get_aabb()
		if not has_bounds:
			combined = local_aabb
			has_bounds = true
		else:
			combined = combined.merge(local_aabb)

	temp.free()
	if not has_bounds:
		combined = AABB(Vector3.ZERO, Vector3.ONE)

	_bounds_cache[asset_path] = combined
	return combined


func _compute_scale_for_target(asset_path: String, target_size: float, measure_by_width: bool) -> float:
	var aabb: AABB = _get_model_aabb(asset_path)
	var ref_size: float
	if measure_by_width:
		ref_size = maxf(maxf(aabb.size.x, aabb.size.z), 0.05)
	else:
		var top_y: float = maxf(aabb.position.y + aabb.size.y, aabb.size.y)
		ref_size = maxf(top_y, 0.05)
	return target_size / ref_size


func _spawn_trail_stones(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	count: int,
	asset_paths: Array[String],
	trail_dirs: Array[Vector3],
	spawn_point: Vector3,
	rng: RandomNumberGenerator
) -> void:
	if asset_paths.is_empty():
		return

	var buckets: Array = []
	buckets.resize(asset_paths.size())
	for i: int in range(asset_paths.size()):
		var arr: Array[Transform3D] = []
		buckets[i] = arr

	var placed: int = 0
	var attempts: int = 0
	while placed < count and attempts < count * 8:
		attempts += 1
		var dir: Vector3 = trail_dirs[rng.randi_range(0, trail_dirs.size() - 1)]
		var sample: Dictionary = hollow_sphere.sample_surface_fast(dir)
		if float(sample["elev"]) < (hollow_sphere.water_level_elevation + 0.12):
			continue
		var surface_pos: Vector3 = sample["pos"] as Vector3
		if surface_pos.distance_to(spawn_point) < 4.0:
			continue
		if not hollow_sphere.is_space_free(dir, 0.95):
			continue

		var idx: int = rng.randi_range(0, asset_paths.size() - 1)
		var chosen_path: String = asset_paths[idx]
		var target_size: float = rng.randf_range(1.40, 2.30)
		var s: float = _compute_scale_for_target(chosen_path, target_size, true)
		var xform: Transform3D = hollow_sphere.compute_grounded_transform(dir, rng.randf_range(0.0, TAU), Vector3(s, s, s), 0.95, target_size * 0.45, 0.02)
		var bucket: Array[Transform3D] = buckets[idx] as Array[Transform3D]
		bucket.append(xform)
		hollow_sphere.register_obstacle(dir, target_size * 0.48)
		placed += 1

	for i: int in range(asset_paths.size()):
		var bucket: Array[Transform3D] = buckets[i] as Array[Transform3D]
		if bucket.is_empty():
			continue
		var path: String = asset_paths[i]
		var prepared_mesh: ArrayMesh = _extract_batched_mesh(path, 0.0, 0.0, true, false, false)
		if prepared_mesh == null:
			continue
		_spawn_chunked_multimesh(parent, "MM_Trail_" + path.get_file().get_basename(), prepared_mesh, bucket, 2.5)


func _spawn_solid_group(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	count: int,
	asset_paths: Array[String],
	spawn_point: Vector3,
	rng: RandomNumberGenerator,
	size_range: Vector2,
	measure_by_width: bool,
	embed_ratio: float,
	hitbox_mode: String,
	cast_shadows: bool,
	wind_strength: float,
	autumn_override: float,
	out_anchors: Array[Vector3],
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	avoid_trails: bool,
	respect_spawn_clear: bool,
	min_elevation: float,
	max_elevation: float,
	align_to_slope: float = 0.2,
	max_slope_deg: float = 35.0,
	footprint_ratio: float = 0.10,
	obstacle_radius_ratio: float = 0.16,
	biome_id: int = -1
) -> void:
	if asset_paths.is_empty():
		return

	var buckets: Dictionary = {}
	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = count * 28
	var target_col_body: StaticBody3D = _tree_colliders_body if hitbox_mode == "bark_model" else _rock_colliders_body

	while placed < count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3 = _pick_direction(rng, cluster_anchors, cluster_chance, 0.14)
		if avoid_trails and hollow_sphere.get_trail_mask_at(dir) > 0.30:
			continue

		if biome_id >= 0 and rng.randf() > _biome_weight(dir, biome_id):
			continue

		var elev: float = hollow_sphere.get_elevation_at(dir)
		if elev < min_elevation or elev > max_elevation:
			continue
		if hollow_sphere.is_underwater_at(dir, 0.14):
			continue

		var hit: Dictionary = hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > max_slope_deg:
			continue

		var surface_pos: Vector3 = hit["pos"] as Vector3
		if respect_spawn_clear and surface_pos.distance_to(spawn_point) < spawn_clear_radius:
			continue

		var target_size: float = rng.randf_range(size_range.x, size_range.y)
		var obs_radius: float = maxf(target_size * obstacle_radius_ratio, 1.45 if hitbox_mode == "bark_model" else 0.75)
		if not hollow_sphere.is_space_free(dir, obs_radius):
			continue

		var chosen_path: String = asset_paths[rng.randi_range(0, asset_paths.size() - 1)]
		var autumn_mix: float = autumn_override
		if autumn_override < 0.0:
			autumn_mix = 0.75 if (elev > 0.6 and rng.randf() < 0.28) else 0.0

		var s: float = _compute_scale_for_target(chosen_path, target_size, measure_by_width)
		var scale_vec: Vector3 = Vector3(s, s, s)
		var fp_r: float = target_size * footprint_ratio
		var base_emb: float = target_size * embed_ratio
		var root_xf: Transform3D = hollow_sphere.compute_grounded_transform(dir, rng.randf_range(0.0, TAU), scale_vec, align_to_slope, fp_r, base_emb)

		var b_key: String = "%s|%d|%.2f|%.2f" % [chosen_path, int(cast_shadows), wind_strength, autumn_mix]
		if not buckets.has(b_key):
			var xf_arr: Array[Transform3D] = []
			buckets[b_key] = {
				"path": chosen_path,
				"wind": wind_strength,
				"autumn": autumn_mix,
				"shadow": cast_shadows,
				"xforms": xf_arr,
			}
		(buckets[b_key]["xforms"] as Array[Transform3D]).append(root_xf)

		if create_colliders and hitbox_mode != "none":
			_append_shared_hitbox(target_col_body, chosen_path, hitbox_mode, root_xf)

		hollow_sphere.register_obstacle(dir, obs_radius)
		out_anchors.append(dir)
		placed += 1

	var vis_end: float = 185.0 if cast_shadows else 135.0
	var aabb_pad: float = 18.0 if hitbox_mode == "bark_model" else 7.0
	for b_key_v: Variant in buckets.keys():
		var rec: Dictionary = buckets[b_key_v] as Dictionary
		var p_str: String = str(rec["path"])
		var mm_mesh: ArrayMesh = _extract_batched_mesh(p_str, float(rec["wind"]), float(rec["autumn"]), true, false, false)
		if mm_mesh == null:
			continue
		_spawn_solid_chunked_mm(parent, "MM_Solid_" + p_str.get_file().get_basename(), mm_mesh, rec["xforms"] as Array[Transform3D], bool(rec["shadow"]), aabb_pad, vis_end)


func _biome_weight(dir: Vector3, biome_id: int) -> float:
	var d: Vector3 = Vector3(-dir.z, -dir.x, dir.y) if _is_night_map else dir
	var conifer_score: float = d.x * 0.6 + d.y * 0.8
	var autumn_score: float = d.z * 0.8 - d.x * 0.5
	match biome_id:
		0:
			return 0.96 if conifer_score > 0.10 else 0.18
		1:
			return 0.95 if autumn_score > 0.15 else 0.20
		2:
			return 0.95 if (conifer_score <= 0.25 and autumn_score <= 0.30) else 0.22
		_:
			return 1.0


func _spawn_multimesh_group(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	total_count: int,
	asset_paths: Array[String],
	rng: RandomNumberGenerator,
	size_range: Vector2,
	measure_by_width: bool,
	embed_ratio: float,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	avoid_trails: bool,
	is_foliage_group: bool,
	extra_trail_anchors: Array[Vector3],
	enable_dist_fade: bool = true,
	align_to_slope: float = 0.78
) -> void:
	if asset_paths.is_empty() or total_count <= 0:
		return

	var transforms_per_path: Array = []
	transforms_per_path.resize(asset_paths.size())
	for i: int in range(asset_paths.size()):
		var arr: Array[Transform3D] = []
		transforms_per_path[i] = arr

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = total_count * 6

	while placed < total_count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3
		if not extra_trail_anchors.is_empty() and rng.randf() < 0.45:
			var td: Vector3 = extra_trail_anchors[rng.randi_range(0, extra_trail_anchors.size() - 1)]
			var off: Vector3 = Vector3(rng.randf_range(-0.11, 0.11), rng.randf_range(-0.11, 0.11), rng.randf_range(-0.11, 0.11))
			off -= td * off.dot(td)
			dir = (td + off).normalized()
		else:
			dir = _pick_direction(rng, cluster_anchors, cluster_chance, 0.12)

		var sample: Dictionary = hollow_sphere.sample_surface_fast(dir)
		if avoid_trails and (float(sample["trail"]) >= 0.22 or float(sample.get("arid", 0.0)) >= 0.22):
			continue
		if is_foliage_group and float(sample.get("arid", 0.0)) >= 0.22:
			continue
		if float(sample["elev"]) < (hollow_sphere.water_level_elevation + 0.08):
			continue

		var idx: int = rng.randi_range(0, asset_paths.size() - 1)
		var chosen_path: String = asset_paths[idx]
		var target_size: float = rng.randf_range(size_range.x, size_range.y)
		var s: float = _compute_scale_for_target(chosen_path, target_size, measure_by_width)
		var xform: Transform3D
		if size_range.x >= 0.90:
			xform = hollow_sphere.compute_grounded_transform(
				dir,
				rng.randf_range(0.0, TAU),
				Vector3(s, s, s),
				align_to_slope,
				target_size * 0.28,
				target_size * embed_ratio
			)
		else:
			var base_embed: float = maxf(target_size * embed_ratio, 0.05)
			var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
			xform = Transform3D(basis, (sample["pos"] as Vector3) + dir * base_embed)

		var bucket: Array[Transform3D] = transforms_per_path[idx] as Array[Transform3D]
		bucket.append(xform)
		placed += 1

	for i: int in range(asset_paths.size()):
		var bucket: Array[Transform3D] = transforms_per_path[i] as Array[Transform3D]
		if bucket.is_empty():
			continue

		var path: String = asset_paths[i]
		var prepared_mesh: ArrayMesh = _extract_batched_mesh(path, wind_strength, autumn_mix, use_scissor, is_foliage_group, enable_dist_fade)
		if prepared_mesh == null:
			continue

		_spawn_chunked_multimesh(parent, "MM_" + path.get_file().get_basename(), prepared_mesh, bucket, 2.0)


func _spawn_chunked_multimesh(
	parent: Node3D,
	base_name: String,
	mesh: ArrayMesh,
	bucket: Array[Transform3D],
	aabb_pad: float
) -> void:
	_queue_multimesh(parent, base_name, mesh, bucket, false, aabb_pad)


func _spawn_solid_chunked_mm(
	parent: Node3D,
	base_name: String,
	mesh: ArrayMesh,
	bucket: Array[Transform3D],
	cast_shadows: bool,
	aabb_pad: float,
	_base_vis_end: float
) -> void:
	_queue_multimesh(parent, base_name, mesh, bucket, cast_shadows, aabb_pad)


func _queue_multimesh(
	parent: Node3D,
	base_name: String,
	mesh: ArrayMesh,
	bucket: Array[Transform3D],
	cast_shadows: bool,
	aabb_pad: float
) -> void:
	if mesh == null or bucket.is_empty():
		return
	var pool_key: String = "%d|%d" % [mesh.get_instance_id(), int(cast_shadows)]
	if not _mm_pool.has(pool_key):
		var xf_list: Array[Transform3D] = []
		_mm_pool[pool_key] = {
			"parent": parent,
			"name": base_name,
			"mesh": mesh,
			"shadow": cast_shadows,
			"pad": aabb_pad,
			"xforms": xf_list,
		}
	var rec: Dictionary = _mm_pool[pool_key] as Dictionary
	var dst: Array[Transform3D] = rec["xforms"] as Array[Transform3D]
	dst.append_array(bucket)
	rec["pad"] = maxf(float(rec["pad"]), aabb_pad)


func _flush_multimesh_pool() -> void:
	for pk_v: Variant in _mm_pool.keys():
		var rec: Dictionary = _mm_pool[pk_v] as Dictionary
		var parent: Node3D = rec["parent"] as Node3D
		var arr: Array[Transform3D] = rec["xforms"] as Array[Transform3D]
		var mesh: ArrayMesh = rec["mesh"] as ArrayMesh
		if parent == null or mesh == null or arr.is_empty():
			continue
		var aabb_pad: float = float(rec["pad"])
		var base_name: String = str(rec["name"])

		# Split instances into 8 spatial sphere octants so Frustum Culling skips ~65-75% behind camera.
		var octants: Array = []
		octants.resize(8)
		for o: int in range(8):
			var empty_arr: Array[Transform3D] = []
			octants[o] = empty_arr
		for xf: Transform3D in arr:
			var p: Vector3 = xf.origin
			var oct: int = (1 if p.x >= 0.0 else 0) | (2 if p.y >= 0.0 else 0) | (4 if p.z >= 0.0 else 0)
			(octants[oct] as Array[Transform3D]).append(xf)

		for oct: int in range(8):
			var sub_arr: Array[Transform3D] = octants[oct] as Array[Transform3D]
			if sub_arr.is_empty():
				continue
			var combined: AABB = AABB(sub_arr[0].origin, Vector3.ZERO)
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = sub_arr.size()
			for j: int in range(sub_arr.size()):
				var xf: Transform3D = sub_arr[j]
				mm.set_instance_transform(j, xf)
				combined = combined.expand(xf.origin)
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "%s_Oct%d" % [base_name, oct]
			mmi.multimesh = mm
			mmi.custom_aabb = combined.grow(aabb_pad)
			# All static world props use the baked static cubemap shadow atlas; disable runtime shadow passes.
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 0.0
			parent.add_child(mmi)
	_mm_pool.clear()


func _append_shared_hitbox(target_body: StaticBody3D, asset_path: String, hitbox_mode: String, root_xf: Transform3D) -> void:
	if target_body == null:
		return
	var cache_key: String = "%s|%s" % [hitbox_mode, asset_path]
	if not _hitbox_cache.has(cache_key):
		var baked_entries: Array = _build_baked_convex_entries(asset_path)
		if not baked_entries.is_empty():
			_hitbox_cache[cache_key] = baked_entries
		else:
			var packed: PackedScene = load(asset_path) as PackedScene
			if packed != null:
				var temp_m: Node3D = packed.instantiate() as Node3D
				if temp_m != null:
					_hitbox_cache[cache_key] = _build_bark_compound_convex(temp_m) if hitbox_mode == "bark_model" else _build_convex_shapes(temp_m)
					temp_m.free()
	var entries: Array = _hitbox_cache.get(cache_key, []) as Array
	for entry_var: Variant in entries:
		var entry: Dictionary = entry_var as Dictionary
		var sn: CollisionShape3D = CollisionShape3D.new()
		sn.shape = entry["shape"] as Shape3D
		sn.transform = root_xf * (entry["xform"] as Transform3D)
		target_body.add_child(sn)


func _extract_batched_mesh(
	asset_path: String,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	is_foliage_group: bool,
	enable_dist_fade: bool = true
) -> ArrayMesh:
	var cache_key: String = "%s|%.2f|%.2f|%d|%d|%d" % [asset_path, wind_strength, autumn_mix, int(use_scissor), int(is_foliage_group), int(enable_dist_fade)]
	if _solid_mesh_cache.has(cache_key):
		return _solid_mesh_cache[cache_key] as ArrayMesh

	var packed: PackedScene = load(asset_path) as PackedScene
	if packed == null:
		return null

	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return null

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(temp, mesh_instances)
	if mesh_instances.is_empty():
		temp.free()
		return null

	# Collect EVERY MeshInstance3D surface inside the GLTF (grouped strictly per unique material).
	var surf_batches: Dictionary = {}
	for src_mi: MeshInstance3D in mesh_instances:
		if src_mi.mesh == null:
			continue
		var rel_xform: Transform3D = _relative_transform(temp, src_mi)
		var surface_count: int = src_mi.mesh.get_surface_count()
		for s: int in range(surface_count):
			var src_mat: Material = src_mi.get_active_material(s)
			var mat: Material = _get_or_create_material(src_mat, wind_strength, autumn_mix, use_scissor, is_foliage_group, enable_dist_fade) if src_mat != null else null
			var m_key: int = mat.get_instance_id() if mat != null else 0
			if not surf_batches.has(m_key):
				var st_new: SurfaceTool = SurfaceTool.new()
				st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
				surf_batches[m_key] = {"st": st_new, "mat": mat}
			(surf_batches[m_key]["st"] as SurfaceTool).append_from(src_mi.mesh, s, rel_xform)

	var mesh_copy: ArrayMesh = ArrayMesh.new()
	for m_key_v: Variant in surf_batches.keys():
		var rec: Dictionary = surf_batches[m_key_v] as Dictionary
		var st_out: SurfaceTool = rec["st"] as SurfaceTool
		var surf_idx: int = mesh_copy.get_surface_count()
		st_out.commit(mesh_copy)
		var mat_out: Material = rec["mat"] as Material
		if mat_out != null and surf_idx < mesh_copy.get_surface_count():
			mesh_copy.surface_set_material(surf_idx, mat_out)

	temp.free()
	if mesh_copy.get_surface_count() == 0:
		return null
	_solid_mesh_cache[cache_key] = mesh_copy
	return mesh_copy


func _apply_cached_materials(
	node: Node,
	cast_shadows: bool,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool
) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if cast_shadows
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		if mi.mesh != null:
			var surface_count: int = mi.mesh.get_surface_count()
			for s: int in range(surface_count):
				var mat: Material = mi.get_active_material(s)
				if mat == null:
					continue
				var cached: Material = _get_or_create_material(mat, wind_strength, autumn_mix, use_scissor, false, false)
				mi.set_surface_override_material(s, cached)

	for child: Node in node.get_children():
		_apply_cached_materials(child, cast_shadows, wind_strength, autumn_mix, use_scissor)


func _get_or_create_material(
	src_mat: Material,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	force_foliage: bool,
	enable_dist_fade: bool = false
) -> Material:
	var mat_name: String = src_mat.resource_name.to_lower()
	var is_foliage: bool = force_foliage or _is_foliage_material(mat_name)
	if mat_name.contains("mushroom") or mat_name.contains("rock") or mat_name.contains("bark"):
		is_foliage = false

	var tex_path: String = ""
	var col_key: String = ""
	if src_mat is BaseMaterial3D:
		var bm_k: BaseMaterial3D = src_mat as BaseMaterial3D
		tex_path = bm_k.albedo_texture.resource_path if bm_k.albedo_texture != null else ""
		col_key = bm_k.albedo_color.to_html(true)
	var cache_key: String = "%s|%s|%s_%.2f_%.2f_%d_%d_%d" % [mat_name, tex_path, col_key, wind_strength, autumn_mix, int(use_scissor), int(is_foliage), int(enable_dist_fade)]
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as Material

	var out_mat: Material = src_mat
	if is_foliage and _foliage_shader != null and src_mat is BaseMaterial3D:
		var base_mat: BaseMaterial3D = src_mat as BaseMaterial3D
		var smat: ShaderMaterial = ShaderMaterial.new()
		smat.shader = _foliage_shader
		if base_mat.albedo_texture != null:
			smat.set_shader_parameter("albedo_texture", base_mat.albedo_texture)
		smat.set_shader_parameter("tint_color", base_mat.albedo_color)
		smat.set_shader_parameter("alpha_scissor", 0.20)
		smat.set_shader_parameter("use_alpha_scissor", 1.0 if use_scissor else 0.0)
		smat.set_shader_parameter("autumn_mix", autumn_mix)
		smat.set_shader_parameter("wind_strength", wind_strength if wind_strength > 0.0 else 0.09)
		smat.set_shader_parameter("wind_height_factor", 0.25 if mat_name.contains("leaves") or mat_name.contains("leaf") else 0.72)
		smat.set_shader_parameter("use_distance_fade", 1.0 if enable_dist_fade else 0.0)
		smat.set_shader_parameter("fade_dist_scale", _view_dist_scale)
		out_mat = smat
	elif src_mat is BaseMaterial3D:
		var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
		dup.metallic = 0.0
		dup.roughness = 0.88
		if mat_name.contains("bark") or mat_name.contains("rock") or mat_name.contains("mushroom"):
			dup.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		if mat_name.contains("bark") and dup is StandardMaterial3D:
			var bark_mat: StandardMaterial3D = dup as StandardMaterial3D
			bark_mat.normal_enabled = true
			bark_mat.normal_scale = 0.55
			if bark_mat.normal_texture == null:
				var bkey: String = "twistedtree" if mat_name.contains("twisted") else ("deadtree" if mat_name.contains("dead") else "normaltree")
				if _bark_normal_fallbacks.has(bkey):
					bark_mat.normal_texture = _bark_normal_fallbacks[bkey] as Texture2D
		elif (mat_name.contains("rock") or mat_name.contains("pathrocks")) and dup is StandardMaterial3D and _rock_normal_tex != null:
			var rock_mat: StandardMaterial3D = dup as StandardMaterial3D
			rock_mat.normal_enabled = true
			rock_mat.normal_texture = _rock_normal_tex
			rock_mat.normal_scale = 0.25
		if _toon_shader != null and dup is StandardMaterial3D:
			var sm_dup: StandardMaterial3D = dup as StandardMaterial3D
			var fb_norm: Texture2D = sm_dup.normal_texture if sm_dup.normal_enabled else null
			var n_str: float = clampf(sm_dup.normal_scale * 0.65, 0.0, 0.45) if fb_norm != null else 0.0
			out_mat = ToonMaterialHelper.create_toon_material(
				_toon_shader,
				sm_dup,
				_material_cache,
				"ps_toon|" + cache_key,
				Color.WHITE,
				Color(0.24, 0.36, 0.54, 1.0),
				Color(0.95, 0.90, 0.72, 1.0),
				0.18,
				3.0,
				fb_norm,
				n_str,
				false,
				0.0,
				0.06
			)
		else:
			out_mat = dup

	_material_cache[cache_key] = out_mat
	return out_mat


func _is_foliage_material(mat_name: String) -> bool:
	return (
		mat_name.contains("leaves")
		or mat_name.contains("leaf")
		or mat_name.contains("flower")
		or mat_name.contains("grass")
		or mat_name.contains("petal")
		or mat_name.contains("clover")
		or mat_name.contains("plant")
	)


func _attach_cached_hitbox(root: Node3D, model: Node3D, asset_path: String, hitbox_mode: String) -> void:
	var cache_key: String = "%s|%s" % [hitbox_mode, asset_path]
	if not _hitbox_cache.has(cache_key):
		var baked_entries: Array = _build_baked_convex_entries(asset_path)
		if not baked_entries.is_empty():
			_hitbox_cache[cache_key] = baked_entries
		elif hitbox_mode == "bark_model":
			_hitbox_cache[cache_key] = _build_bark_compound_convex(model)
		else:
			_hitbox_cache[cache_key] = _build_convex_shapes(model)

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0

	var entries: Array = _hitbox_cache[cache_key] as Array
	if entries != null and not entries.is_empty():
		for entry_var: Variant in entries:
			var entry: Dictionary = entry_var as Dictionary
			var sn: CollisionShape3D = CollisionShape3D.new()
			sn.shape = entry["shape"] as Shape3D
			sn.transform = entry["xform"] as Transform3D
			body.add_child(sn)
		root.add_child(body)


func _build_baked_convex_entries(asset_path: String) -> Array:
	if not _baked_colliders.has(asset_path):
		return []
	var raw_hulls: Variant = _baked_colliders[asset_path]
	if not (raw_hulls is Array):
		return []
	var result: Array = []
	for hull_var: Variant in (raw_hulls as Array):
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
		var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		shape.points = pts
		result.append({
			"shape": shape,
			"xform": Transform3D.IDENTITY,
		})
	return result


func _build_bark_compound_convex(model: Node3D) -> Array:
	var all_pts: Array[Vector3] = []
	var min_y: float = INF
	var max_y: float = -INF
	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(model, mesh_instances)

	for mi: MeshInstance3D in mesh_instances:
		if mi.mesh == null:
			continue
		var rel_xform: Transform3D = _relative_transform(model, mi)
		var surface_count: int = mi.mesh.get_surface_count()
		var has_bark_surface: bool = false
		for s: int in range(surface_count):
			var mat: Material = mi.get_active_material(s)
			if mat != null and mat.resource_name.to_lower().contains("bark"):
				has_bark_surface = true
				break

		for s: int in range(surface_count):
			var mat: Material = mi.get_active_material(s)
			var mat_name: String = mat.resource_name.to_lower() if mat != null else ""
			if has_bark_surface and not mat_name.contains("bark"):
				continue
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			for v: Vector3 in verts:
				var tv: Vector3 = rel_xform * v
				all_pts.append(tv)
				if tv.y < min_y:
					min_y = tv.y
				if tv.y > max_y:
					max_y = tv.y

	var result: Array = []
	if all_pts.size() >= 8 and max_y > min_y:
		var h: float = maxf(max_y - min_y, 0.1)
		var slices: Array[Vector2] = [
			Vector2(0.00, 0.20),
			Vector2(0.17, 0.39),
			Vector2(0.36, 0.58),
		]
		for sl: Vector2 in slices:
			var y0: float = min_y + h * sl.x
			var y1: float = min_y + h * sl.y
			var slice_pts: Array[Vector3] = []
			var ext_min_x: Vector3 = Vector3(INF, 0.0, 0.0)
			var ext_max_x: Vector3 = Vector3(-INF, 0.0, 0.0)
			var ext_min_z: Vector3 = Vector3(0.0, 0.0, INF)
			var ext_max_z: Vector3 = Vector3(0.0, 0.0, -INF)
			var ext_min_y: Vector3 = Vector3(0.0, INF, 0.0)
			var ext_max_y: Vector3 = Vector3(0.0, -INF, 0.0)

			for pt: Vector3 in all_pts:
				if pt.y >= y0 and pt.y <= y1:
					slice_pts.append(pt)
					if pt.x < ext_min_x.x:
						ext_min_x = pt
					if pt.x > ext_max_x.x:
						ext_max_x = pt
					if pt.z < ext_min_z.z:
						ext_min_z = pt
					if pt.z > ext_max_z.z:
						ext_max_z = pt
					if pt.y < ext_min_y.y:
						ext_min_y = pt
					if pt.y > ext_max_y.y:
						ext_max_y = pt

			if slice_pts.size() >= 8:
				var hull_pts: PackedVector3Array = PackedVector3Array()
				var max_samples: int = 66
				var step: float = maxf(float(slice_pts.size()) / float(max_samples), 1.0)
				var cursor: float = 0.0
				while int(cursor) < slice_pts.size() and hull_pts.size() < max_samples:
					hull_pts.append(slice_pts[int(cursor)])
					cursor += step
				hull_pts.append(ext_min_x)
				hull_pts.append(ext_max_x)
				hull_pts.append(ext_min_z)
				hull_pts.append(ext_max_z)
				hull_pts.append(ext_min_y)
				hull_pts.append(ext_max_y)

				var convex: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
				convex.points = hull_pts
				result.append({
					"shape": convex,
					"xform": Transform3D.IDENTITY,
				})

	if not result.is_empty():
		return result

	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.48
	cyl.height = 4.6
	result.append({
		"shape": cyl,
		"xform": Transform3D(Basis.IDENTITY, Vector3(0.0, cyl.height * 0.5, 0.0)),
	})
	return result


func _build_convex_shapes(model: Node3D) -> Array:
	var result: Array = []
	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(model, mesh_instances)
	for mi: MeshInstance3D in mesh_instances:
		if mi.mesh == null:
			continue
		var convex: ConvexPolygonShape3D = mi.mesh.create_convex_shape(true, true)
		if convex != null:
			result.append({
				"shape": convex,
				"xform": _relative_transform(model, mi),
			})
	return result


func _pick_direction(
	rng: RandomNumberGenerator,
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	max_tangent: float
) -> Vector3:
	if cluster_chance > 0.0 and not cluster_anchors.is_empty() and rng.randf() < cluster_chance:
		var anchor: Vector3 = cluster_anchors[rng.randi_range(0, cluster_anchors.size() - 1)]
		var tangent_offset: Vector3 = Vector3(
			rng.randf_range(-max_tangent, max_tangent),
			rng.randf_range(-max_tangent, max_tangent),
			rng.randf_range(-max_tangent, max_tangent)
		)
		tangent_offset -= anchor * tangent_offset.dot(anchor)
		if tangent_offset.length() > 0.025:
			return (anchor + tangent_offset).normalized()

	var u: float = rng.randf_range(-1.0, 1.0)
	var phi: float = rng.randf_range(0.0, TAU)
	var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
	return Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()


func _basis_from_up(up: Vector3, yaw: float) -> Basis:
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	return Basis(right, up, forward).rotated(up, yaw)


func _collect_mesh_instances(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances(child, out_list)


func _relative_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xform: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform
