class_name PropScatter
extends Node3D

@export var hollow_sphere_path: NodePath
@export var nature_assets_dir: String = "res://assets/models/stylized_nature"
@export var scatter_seed: int = 202
@export var spawn_clear_radius: float = 10.0

@export var cliff_count: int = 18
@export var rock_count: int = 48
@export var rockpath_count: int = 45
@export var twisted_tree_count: int = 22
@export var common_tree_count: int = 48
@export var pine_count: int = 38
@export var dead_tree_count: int = 8
@export var bush_count: int = 105
@export var grass_3d_count: int = 1800
@export var fern_count: int = 75
@export var plant_count: int = 65
@export var flower_count: int = 220
@export var mushroom_count: int = 75
@export var pebble_count: int = 140

var _foliage_shader: Shader = null
var _material_cache: Dictionary = {}
var _hitbox_cache: Dictionary = {}
var _world_aabb: AABB = AABB(Vector3(-90.0, -90.0, -90.0), Vector3(180.0, 180.0, 180.0))


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("PropScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	_foliage_shader = load("res://shaders/foliage_wind.gdshader") as Shader
	_populate(hollow_sphere)


func _populate(hollow_sphere: HollowSphere) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var spawn_point: Vector3 = hollow_sphere.get_surface_point_at(Vector3.DOWN)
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
	var bushes_root: Node3D = _make_group("Bushes")
	var flora_root: Node3D = _make_group("FloraMultiMesh")

	var common_trees: Array[String] = _existing_paths(["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5"])
	var pines: Array[String] = _existing_paths(["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"])
	var twisted_trees: Array[String] = _existing_paths(["TwistedTree_1", "TwistedTree_2", "TwistedTree_3", "TwistedTree_4", "TwistedTree_5"])
	var dead_trees: Array[String] = _existing_paths(["DeadTree_1", "DeadTree_2"])
	var rocks: Array[String] = _existing_paths(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"])
	var rockpaths: Array[String] = _existing_paths(["RockPath_Round_Wide", "RockPath_Round_Small_1", "RockPath_Round_Thin"])
	var pebbles: Array[String] = _existing_paths(["Pebble_Round_1", "Pebble_Round_2", "Pebble_Square_1", "Pebble_Square_2"])
	var bushes: Array[String] = _existing_paths(["Bush_Common", "Bush_Common_Flowers"])
	var grasses_3d: Array[String] = _existing_paths(["Grass_Common_Tall", "Grass_Wispy_Tall", "Grass_Common_Short"])
	var ferns: Array[String] = _existing_paths(["Fern_1"])
	var plants: Array[String] = _existing_paths(["Plant_1_Big", "Plant_7_Big"])
	var flowers: Array[String] = _existing_paths(["Flower_3_Group", "Flower_4_Group", "Clover_1", "Clover_2"])
	var mushrooms: Array[String] = _existing_paths(["Mushroom_Common", "Mushroom_Laetiporus"])

	# 1. Massive cliff outcrops on slopes/highlands (climbable & dramatic silhouettes).
	_spawn_solid_group(rocks_root, hollow_sphere, cliff_count, rocks, spawn_point, rng, Vector2(2.3, 3.8), 0.75, "convex", true, 0.0, 0.0, true, [], 0.0, true, true, 0.5, 99.0)

	# 2. Medium boulders around the world.
	_spawn_solid_group(rocks_root, hollow_sphere, rock_count, rocks, spawn_point, rng, Vector2(1.0, 1.85), 0.48, "convex", true, 0.0, 0.0, true, [], 0.0, true, true, -99.0, 99.0)

	# 3. Stepping-stone paths inlaid strictly along winding trails.
	if not trail_dirs.is_empty():
		_spawn_trail_stones(rocks_root, hollow_sphere, rockpath_count, rockpaths, trail_dirs, spawn_point, rng)

	# 4. Fiery orange autumn landmark trees on hilltops (twisted silhouette).
	_spawn_solid_group(trees_root, hollow_sphere, twisted_tree_count, twisted_trees, spawn_point, rng, Vector2(0.68, 1.02), 0.45, "bark_trimesh", true, 0.14, 0.92, true, [], 0.0, true, true, 1.0, 99.0)

	# 5. Forest deciduous trees (20% golden-autumn accents on high ground).
	_spawn_solid_group(trees_root, hollow_sphere, common_tree_count, common_trees, spawn_point, rng, Vector2(1.10, 1.65), 0.38, "bark_trimesh", true, 0.15, -1.0, true, [], 0.0, true, true, -99.0, 99.0)

	# 6. Tall forest pines.
	_spawn_solid_group(trees_root, hollow_sphere, pine_count, pines, spawn_point, rng, Vector2(1.20, 1.85), 0.38, "bark_trimesh", true, 0.11, 0.0, true, [], 0.0, true, true, -99.0, 99.0)

	# 7. Dead contrast trees.
	_spawn_solid_group(trees_root, hollow_sphere, dead_tree_count, dead_trees, spawn_point, rng, Vector2(0.95, 1.35), 0.38, "bark_trimesh", true, 0.0, 0.0, true, [], 0.0, true, true, -99.0, 99.0)

	# 8. Fluffy bushes clustered around trees & cliffs with wind and shadows.
	_spawn_solid_group(bushes_root, hollow_sphere, bush_count, bushes, spawn_point, rng, Vector2(1.05, 1.70), 0.25, "none", true, 0.09, 0.0, false, anchor_dirs, 0.72, true, false, -99.0, 99.0)

	# 9. High-performance MultiMesh batched undergrowth (single draw call per mesh type).
	_spawn_multimesh_group(flora_root, hollow_sphere, grass_3d_count, grasses_3d, rng, Vector2(0.55, 0.95), 0.08, 0.12, 0.0, false, anchor_dirs, 0.55, true, true, trail_dirs)
	_spawn_multimesh_group(flora_root, hollow_sphere, fern_count, ferns, rng, Vector2(0.26, 0.45), 0.12, 0.10, 0.0, true, anchor_dirs, 0.75, false, true, [])
	_spawn_multimesh_group(flora_root, hollow_sphere, plant_count, plants, rng, Vector2(0.85, 1.40), 0.12, 0.09, 0.0, true, anchor_dirs, 0.65, false, true, [])
	_spawn_multimesh_group(flora_root, hollow_sphere, flower_count, flowers, rng, Vector2(1.25, 2.10), 0.06, 0.07, 0.0, true, anchor_dirs, 0.50, false, true, [])
	_spawn_multimesh_group(flora_root, hollow_sphere, mushroom_count, mushrooms, rng, Vector2(1.35, 2.25), 0.08, 0.0, 0.0, true, anchor_dirs, 0.88, false, false, [])
	_spawn_multimesh_group(flora_root, hollow_sphere, pebble_count, pebbles, rng, Vector2(0.90, 1.80), 0.10, 0.0, 0.0, true, anchor_dirs, 0.60, false, false, trail_dirs)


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

	var placed: int = 0
	var attempts: int = 0
	while placed < count and attempts < count * 6:
		attempts += 1
		var dir: Vector3 = trail_dirs[rng.randi_range(0, trail_dirs.size() - 1)]
		var surface_pos: Vector3 = hollow_sphere.get_surface_point_at(dir)
		if surface_pos.distance_to(spawn_point) < 4.0:
			continue

		var chosen_path: String = asset_paths[rng.randi_range(0, asset_paths.size() - 1)]
		var packed: PackedScene = load(chosen_path) as PackedScene
		if packed == null:
			continue

		var root: Node3D = Node3D.new()
		var model: Node3D = packed.instantiate() as Node3D
		if model == null:
			continue
		root.add_child(model)
		_apply_cached_materials(model, false, 0.0, 0.0, true)
		_attach_cached_hitbox(root, model, chosen_path, "convex")

		var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU))
		var s: float = rng.randf_range(1.0, 1.6)
		basis = basis.scaled(Vector3(s, s, s))
		root.transform = Transform3D(basis, surface_pos - dir * 0.08)
		parent.add_child(root)
		placed += 1


func _spawn_solid_group(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	count: int,
	asset_paths: Array[String],
	spawn_point: Vector3,
	rng: RandomNumberGenerator,
	scale_range: Vector2,
	embed: float,
	hitbox_mode: String,
	cast_shadows: bool,
	wind_strength: float,
	autumn_override: float,
	record_anchor: bool,
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	avoid_trails: bool,
	respect_spawn_clear: bool,
	min_elevation: float,
	max_elevation: float
) -> void:
	if asset_paths.is_empty():
		return

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = count * 18

	while placed < count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3 = _pick_direction(rng, cluster_anchors, cluster_chance, 0.13)
		if avoid_trails and hollow_sphere.get_trail_mask_at(dir) > 0.32:
			continue

		var elev: float = hollow_sphere.get_elevation_at(dir)
		if elev < min_elevation or elev > max_elevation:
			continue

		var surface_pos: Vector3 = hollow_sphere.get_surface_point_at(dir)
		if respect_spawn_clear and surface_pos.distance_to(spawn_point) < spawn_clear_radius:
			continue

		var chosen_path: String = asset_paths[rng.randi_range(0, asset_paths.size() - 1)]
		var packed: PackedScene = load(chosen_path) as PackedScene
		if packed == null:
			continue

		var root: Node3D = Node3D.new()
		var model: Node3D = packed.instantiate() as Node3D
		if model == null:
			continue
		root.add_child(model)

		var autumn_mix: float = autumn_override
		if autumn_override < 0.0:
			# Common trees: ~20% golden-autumn accents on higher ridges.
			autumn_mix = 0.75 if (elev > 0.6 and rng.randf() < 0.28) else 0.0

		_apply_cached_materials(model, cast_shadows, wind_strength, autumn_mix, true)
		if hitbox_mode != "none":
			_attach_cached_hitbox(root, model, chosen_path, hitbox_mode)

		var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU))
		var s: float = rng.randf_range(scale_range.x, scale_range.y)
		basis = basis.scaled(Vector3(s, s, s))

		root.transform = Transform3D(basis, surface_pos - dir * embed)
		parent.add_child(root)
		if record_anchor:
			cluster_anchors.append(dir)
		placed += 1


func _spawn_multimesh_group(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	total_count: int,
	asset_paths: Array[String],
	rng: RandomNumberGenerator,
	scale_range: Vector2,
	embed: float,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	avoid_trails: bool,
	is_foliage_group: bool,
	extra_trail_anchors: Array[Vector3]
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

		if avoid_trails and hollow_sphere.get_trail_mask_at(dir) > 0.42:
			continue

		var surface_pos: Vector3 = hollow_sphere.get_surface_point_at(dir)
		var basis: Basis = _basis_from_up(-dir, rng.randf_range(0.0, TAU))
		var s: float = rng.randf_range(scale_range.x, scale_range.y)
		basis = basis.scaled(Vector3(s, s, s))

		var idx: int = rng.randi_range(0, asset_paths.size() - 1)
		var bucket: Array[Transform3D] = transforms_per_path[idx] as Array[Transform3D]
		bucket.append(Transform3D(basis, surface_pos - dir * embed))
		placed += 1

	for i: int in range(asset_paths.size()):
		var bucket: Array[Transform3D] = transforms_per_path[i] as Array[Transform3D]
		if bucket.is_empty():
			continue

		var path: String = asset_paths[i]
		var prepared_mesh: ArrayMesh = _extract_batched_mesh(path, wind_strength, autumn_mix, use_scissor, is_foliage_group)
		if prepared_mesh == null:
			continue

		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = prepared_mesh
		mm.instance_count = bucket.size()
		for j: int in range(bucket.size()):
			mm.set_instance_transform(j, bucket[j])

		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "MM_" + path.get_file().get_basename()
		mmi.multimesh = mm
		mmi.custom_aabb = _world_aabb
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)


func _extract_batched_mesh(
	asset_path: String,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	is_foliage_group: bool
) -> ArrayMesh:
	var packed: PackedScene = load(asset_path) as PackedScene
	if packed == null:
		return null

	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return null

	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(temp, mesh_instances)
	if mesh_instances.is_empty() or mesh_instances[0].mesh == null:
		temp.free()
		return null

	var src_mi: MeshInstance3D = mesh_instances[0]
	var rel_xform: Transform3D = _relative_transform(temp, src_mi)
	var mesh_copy: ArrayMesh = ArrayMesh.new()
	var surface_count: int = src_mi.mesh.get_surface_count()

	for s: int in range(surface_count):
		var arrays: Array = src_mi.mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		if rel_xform != Transform3D.IDENTITY:
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			if not verts.is_empty():
				var tv: PackedVector3Array = PackedVector3Array()
				tv.resize(verts.size())
				for k: int in range(verts.size()):
					tv[k] = rel_xform * verts[k]
				arrays[Mesh.ARRAY_VERTEX] = tv
		mesh_copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		var src_mat: Material = src_mi.get_active_material(s)
		if src_mat != null:
			var mat: Material = _get_or_create_material(src_mat, wind_strength, autumn_mix, use_scissor, is_foliage_group)
			mesh_copy.surface_set_material(s, mat)

	temp.free()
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
				var cached: Material = _get_or_create_material(mat, wind_strength, autumn_mix, use_scissor, false)
				mi.set_surface_override_material(s, cached)

	for child: Node in node.get_children():
		_apply_cached_materials(child, cast_shadows, wind_strength, autumn_mix, use_scissor)


func _get_or_create_material(
	src_mat: Material,
	wind_strength: float,
	autumn_mix: float,
	use_scissor: bool,
	force_foliage: bool
) -> Material:
	var mat_name: String = src_mat.resource_name.to_lower()
	var is_foliage: bool = force_foliage or _is_foliage_material(mat_name)
	if mat_name.contains("mushroom") or mat_name.contains("rock") or mat_name.contains("bark"):
		is_foliage = false

	var cache_key: String = "%s_%.2f_%.2f_%d_%d" % [mat_name, wind_strength, autumn_mix, int(use_scissor), int(is_foliage)]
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
		out_mat = smat
	elif src_mat is BaseMaterial3D:
		var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
		dup.metallic = 0.0
		dup.roughness = 0.88
		if mat_name.contains("bark") or mat_name.contains("rock") or mat_name.contains("mushroom"):
			dup.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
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
		if hitbox_mode == "bark_trimesh":
			_hitbox_cache[cache_key] = _build_bark_trimesh_shape(model)
		elif hitbox_mode == "convex":
			_hitbox_cache[cache_key] = _build_convex_shapes(model)

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0

	if hitbox_mode == "bark_trimesh":
		var shape: Shape3D = _hitbox_cache[cache_key] as Shape3D
		if shape != null:
			var sn: CollisionShape3D = CollisionShape3D.new()
			sn.shape = shape
			if shape is CylinderShape3D:
				sn.position = Vector3(0.0, 2.3, 0.0)
			body.add_child(sn)
			root.add_child(body)
	elif hitbox_mode == "convex":
		var entries: Array = _hitbox_cache[cache_key] as Array
		if entries != null and not entries.is_empty():
			for entry_var: Variant in entries:
				var entry: Dictionary = entry_var as Dictionary
				var sn: CollisionShape3D = CollisionShape3D.new()
				sn.shape = entry["shape"] as Shape3D
				sn.transform = entry["xform"] as Transform3D
				body.add_child(sn)
			root.add_child(body)


func _build_bark_trimesh_shape(model: Node3D) -> Shape3D:
	var combined_mesh: ArrayMesh = ArrayMesh.new()
	var added_surfaces: int = 0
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
			if verts.is_empty():
				continue
			var transformed_verts: PackedVector3Array = PackedVector3Array()
			transformed_verts.resize(verts.size())
			for i: int in range(verts.size()):
				transformed_verts[i] = rel_xform * verts[i]
			arrays[Mesh.ARRAY_VERTEX] = transformed_verts
			combined_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			added_surfaces += 1

	if added_surfaces > 0:
		var trimesh: ConcavePolygonShape3D = combined_mesh.create_trimesh_shape()
		if trimesh != null:
			return trimesh

	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.48
	cyl.height = 4.6
	return cyl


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
