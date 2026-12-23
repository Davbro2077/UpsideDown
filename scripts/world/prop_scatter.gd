class_name PropScatter
extends Node3D

@export var hollow_sphere_path: NodePath
@export var nature_assets_dir: String = "res://assets/models/stylized_nature"
@export var scatter_seed: int = 202
@export var spawn_clear_radius: float = 9.0

@export var common_tree_count: int = 45
@export var pine_count: int = 35
@export var twisted_tree_count: int = 16
@export var dead_tree_count: int = 8
@export var rock_count: int = 55
@export var pebble_count: int = 70
@export var bush_count: int = 95
@export var fern_count: int = 85
@export var flower_count: int = 130
@export var mushroom_count: int = 45

var _foliage_shader: Shader = null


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

	var trees_root: Node3D = _make_group("Trees")
	var rocks_root: Node3D = _make_group("Rocks")
	var bushes_root: Node3D = _make_group("Bushes")
	var flora_root: Node3D = _make_group("Flora")

	var common_trees: Array[String] = _existing_paths(["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4"])
	var pines: Array[String] = _existing_paths(["Pine_1", "Pine_2", "Pine_3"])
	var twisted_trees: Array[String] = _existing_paths(["TwistedTree_1", "TwistedTree_2", "TwistedTree_3"])
	var dead_trees: Array[String] = _existing_paths(["DeadTree_1"])
	var rocks: Array[String] = _existing_paths(["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"])
	var pebbles: Array[String] = _existing_paths(["RockPath_Round_Wide", "Pebble_Round_1", "Pebble_Round_2"])
	var bushes: Array[String] = _existing_paths(["Bush_Common", "Bush_Common_Flowers"])
	var ferns: Array[String] = _existing_paths(["Fern_1"])
	var plants: Array[String] = _existing_paths(["Plant_1_Big", "Plant_7_Big"])
	var flowers: Array[String] = _existing_paths(["Flower_3_Group", "Flower_4_Group", "Clover_1", "Clover_2"])
	var mushrooms: Array[String] = _existing_paths(["Mushroom_Common", "Mushroom_Laetiporus"])

	# Primary landmarks (trees and boulders) with accurate hitboxes and shadows.
	_spawn_group(trees_root, hollow_sphere, common_tree_count, common_trees, spawn_point, rng, Vector2(0.95, 1.45), 0.35, "bark_trimesh", true, 0.14, true, anchor_dirs, 0.0, true)
	_spawn_group(trees_root, hollow_sphere, pine_count, pines, spawn_point, rng, Vector2(1.0, 1.55), 0.35, "bark_trimesh", true, 0.11, true, anchor_dirs, 0.0, true)
	_spawn_group(trees_root, hollow_sphere, twisted_tree_count, twisted_trees, spawn_point, rng, Vector2(0.55, 0.85), 0.40, "bark_trimesh", true, 0.13, true, anchor_dirs, 0.0, true)
	_spawn_group(trees_root, hollow_sphere, dead_tree_count, dead_trees, spawn_point, rng, Vector2(0.85, 1.25), 0.35, "bark_trimesh", true, 0.0, true, anchor_dirs, 0.0, true)

	_spawn_group(rocks_root, hollow_sphere, rock_count, rocks, spawn_point, rng, Vector2(0.85, 1.75), 0.45, "convex", true, 0.0, true, anchor_dirs, 0.0, true)
	_spawn_group(rocks_root, hollow_sphere, pebble_count, pebbles, spawn_point, rng, Vector2(0.8, 1.6), 0.15, "rockpath_convex", true, 0.0, false, anchor_dirs, 0.45, false)

	# Clustered undergrowth around trees and rocks for natural groves and clearings.
	_spawn_group(bushes_root, hollow_sphere, bush_count, bushes, spawn_point, rng, Vector2(0.85, 1.45), 0.22, "none", true, 0.09, false, anchor_dirs, 0.65, false)
	var fern_half: int = maxi(fern_count / 2, 1)
	_spawn_group(flora_root, hollow_sphere, fern_half, ferns, spawn_point, rng, Vector2(0.24, 0.42), 0.12, "none", false, 0.09, false, anchor_dirs, 0.72, false)
	_spawn_group(flora_root, hollow_sphere, fern_count - fern_half, plants, spawn_point, rng, Vector2(0.75, 1.25), 0.12, "none", false, 0.08, false, anchor_dirs, 0.62, false)
	_spawn_group(flora_root, hollow_sphere, flower_count, flowers, spawn_point, rng, Vector2(0.9, 1.6), 0.06, "none", false, 0.06, false, anchor_dirs, 0.42, false)
	_spawn_group(flora_root, hollow_sphere, mushroom_count, mushrooms, spawn_point, rng, Vector2(0.9, 1.7), 0.08, "none", false, 0.0, false, anchor_dirs, 0.85, false)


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


func _spawn_group(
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
	record_anchor: bool,
	cluster_anchors: Array[Vector3],
	cluster_chance: float,
	respect_spawn_clear: bool
) -> void:
	if asset_paths.is_empty():
		return

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = count * 10

	while placed < count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3
		if cluster_chance > 0.0 and not cluster_anchors.is_empty() and rng.randf() < cluster_chance:
			var anchor: Vector3 = cluster_anchors[rng.randi_range(0, cluster_anchors.size() - 1)]
			var tangent_offset: Vector3 = Vector3(
				rng.randf_range(-0.14, 0.14),
				rng.randf_range(-0.14, 0.14),
				rng.randf_range(-0.14, 0.14)
			)
			tangent_offset -= anchor * tangent_offset.dot(anchor)
			if tangent_offset.length() < 0.04:
				continue
			dir = (anchor + tangent_offset).normalized()
		else:
			var u: float = rng.randf_range(-1.0, 1.0)
			var phi: float = rng.randf_range(0.0, TAU)
			var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
			dir = Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()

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

		_process_nature_materials(model, cast_shadows, wind_strength)

		if hitbox_mode == "bark_trimesh":
			_add_bark_trimesh_hitbox(root, model)
		elif hitbox_mode == "convex":
			_add_convex_hitbox(root, model)
		elif hitbox_mode == "rockpath_convex" and chosen_path.to_lower().contains("rockpath"):
			_add_convex_hitbox(root, model)

		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward).rotated(up, rng.randf_range(0.0, TAU))

		var s: float = rng.randf_range(scale_range.x, scale_range.y)
		basis = basis.scaled(Vector3(s, s, s))

		root.transform = Transform3D(basis, surface_pos - dir * embed)
		parent.add_child(root)
		if record_anchor:
			cluster_anchors.append(dir)
		placed += 1


func _process_nature_materials(node: Node, cast_shadows: bool, wind_strength: float) -> void:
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
				var mat_name: String = mat.resource_name.to_lower()
				var is_foliage: bool = _is_foliage_material(mat_name)
				if is_foliage and _foliage_shader != null and mat is BaseMaterial3D:
					var base_mat: BaseMaterial3D = mat as BaseMaterial3D
					var smat: ShaderMaterial = ShaderMaterial.new()
					smat.shader = _foliage_shader
					if base_mat.albedo_texture != null:
						smat.set_shader_parameter("albedo_texture", base_mat.albedo_texture)
					smat.set_shader_parameter("tint_color", base_mat.albedo_color)
					smat.set_shader_parameter("alpha_scissor", 0.45)
					smat.set_shader_parameter("wind_strength", wind_strength if wind_strength > 0.0 else 0.09)
					smat.set_shader_parameter("wind_height_factor", 0.25 if mat_name.contains("leaves") or mat_name.contains("leaf") else 0.75)
					mi.set_surface_override_material(s, smat)
				elif mat is BaseMaterial3D:
					var dup: BaseMaterial3D = mat.duplicate() as BaseMaterial3D
					dup.metallic = 0.0
					dup.roughness = 0.88
					if mat_name.contains("bark") or mat_name.contains("rock") or mat_name.contains("mushroom"):
						dup.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					mi.set_surface_override_material(s, dup)

	for child: Node in node.get_children():
		_process_nature_materials(child, cast_shadows, wind_strength)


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


func _add_bark_trimesh_hitbox(root: Node3D, model: Node3D) -> void:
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

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape_node: CollisionShape3D = CollisionShape3D.new()

	if added_surfaces > 0:
		var trimesh: ConcavePolygonShape3D = combined_mesh.create_trimesh_shape()
		if trimesh != null:
			shape_node.shape = trimesh
			body.add_child(shape_node)
			root.add_child(body)
			return

	# Fallback cylinder trunk collider
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.48
	cyl.height = 4.6
	shape_node.shape = cyl
	shape_node.position = Vector3(0.0, 2.3, 0.0)
	body.add_child(shape_node)
	root.add_child(body)


func _add_convex_hitbox(root: Node3D, model: Node3D) -> void:
	var mesh_instances: Array[MeshInstance3D] = []
	_collect_mesh_instances(model, mesh_instances)
	if mesh_instances.is_empty():
		return

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0

	var created: bool = false
	for mi: MeshInstance3D in mesh_instances:
		if mi.mesh == null:
			continue
		var convex: ConvexPolygonShape3D = mi.mesh.create_convex_shape(true, true)
		if convex != null:
			var shape_node: CollisionShape3D = CollisionShape3D.new()
			shape_node.shape = convex
			shape_node.transform = _relative_transform(model, mi)
			body.add_child(shape_node)
			created = true

	if created:
		root.add_child(body)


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
