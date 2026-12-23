class_name PropScatter
extends Node3D

@export var hollow_sphere_path: NodePath
@export var tree_count: int = 55
@export var rock_count: int = 75
@export var scatter_seed: int = 202
@export var nature_assets_dir: String = "res://assets/models/nature"
@export var spawn_clear_radius: float = 8.0


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("PropScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	_populate(hollow_sphere)


func _populate(hollow_sphere: HollowSphere) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var tree_paths: Array[String] = _find_glb_paths(["tree", "pine"])
	var rock_paths: Array[String] = _find_glb_paths(["rock", "stone"])

	var spawn_dir: Vector3 = Vector3.DOWN
	var spawn_point: Vector3 = hollow_sphere.get_surface_point_at(spawn_dir)

	var trees_root: Node3D = Node3D.new()
	trees_root.name = "Trees"
	add_child(trees_root)

	var rocks_root: Node3D = Node3D.new()
	rocks_root.name = "Rocks"
	add_child(rocks_root)

	_spawn_group(
		trees_root,
		hollow_sphere,
		tree_count,
		tree_paths,
		true,
		spawn_point,
		rng,
		Vector2(0.85, 1.35)
	)
	_spawn_group(
		rocks_root,
		hollow_sphere,
		rock_count,
		rock_paths,
		false,
		spawn_point,
		rng,
		Vector2(0.7, 1.65)
	)


func _find_glb_paths(keywords: Array[String]) -> Array[String]:
	var result: Array[String] = []
	var dir: DirAccess = DirAccess.open(nature_assets_dir)
	if dir == null:
		return result

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			var lower: String = file_name.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				for kw: String in keywords:
					if lower.contains(kw):
						result.append(nature_assets_dir.path_join(file_name))
						break
		file_name = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result


func _spawn_group(
	parent: Node3D,
	hollow_sphere: HollowSphere,
	count: int,
	asset_paths: Array[String],
	is_tree: bool,
	spawn_point: Vector3,
	rng: RandomNumberGenerator,
	scale_range: Vector2
) -> void:
	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = count * 8

	while placed < count and attempts < max_attempts:
		attempts += 1
		var u: float = rng.randf_range(-1.0, 1.0)
		var phi: float = rng.randf_range(0.0, TAU)
		var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
		var dir: Vector3 = Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
		var surface_pos: Vector3 = hollow_sphere.get_surface_point_at(dir)

		if surface_pos.distance_to(spawn_point) < spawn_clear_radius:
			continue

		var prop_root: Node3D = _instantiate_prop(asset_paths, is_tree, rng)
		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward).rotated(up, rng.randf_range(0.0, TAU))

		var s: float = rng.randf_range(scale_range.x, scale_range.y)
		basis = basis.scaled(Vector3(s, s, s))

		var embed: float = 0.25 if is_tree else 0.18
		prop_root.transform = Transform3D(basis, surface_pos - dir * embed)
		parent.add_child(prop_root)
		placed += 1


func _instantiate_prop(
	asset_paths: Array[String],
	is_tree: bool,
	rng: RandomNumberGenerator
) -> Node3D:
	var root: Node3D = Node3D.new()
	if asset_paths.size() > 0:
		var chosen_path: String = asset_paths[rng.randi_range(0, asset_paths.size() - 1)]
		var packed: PackedScene = load(chosen_path) as PackedScene
		if packed != null:
			var model: Node = packed.instantiate()
			root.add_child(model)
			_add_simple_collider(root, is_tree)
			return root

	if is_tree:
		_build_fallback_tree(root)
	else:
		_build_fallback_rock(root)
	_add_simple_collider(root, is_tree)
	return root


func _add_simple_collider(root: Node3D, is_tree: bool) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	if is_tree:
		var cyl: CylinderShape3D = CylinderShape3D.new()
		cyl.radius = 0.35
		cyl.height = 3.2
		shape_node.shape = cyl
		shape_node.position = Vector3(0.0, 1.6, 0.0)
	else:
		var sph: SphereShape3D = SphereShape3D.new()
		sph.radius = 0.75
		shape_node.shape = sph
		shape_node.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(shape_node)
	root.add_child(body)


func _build_fallback_tree(root: Node3D) -> void:
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.18
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 2.4
	trunk_mesh.radial_segments = 6

	var trunk_mat: StandardMaterial3D = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.36, 0.23, 0.13)
	trunk_mat.roughness = 0.95

	var trunk: MeshInstance3D = MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.material_override = trunk_mat
	trunk.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(trunk)

	var crown_mat: StandardMaterial3D = StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.16, 0.42, 0.17)
	crown_mat.roughness = 0.9

	var cone1_mesh: CylinderMesh = CylinderMesh.new()
	cone1_mesh.top_radius = 0.0
	cone1_mesh.bottom_radius = 1.65
	cone1_mesh.height = 2.9
	cone1_mesh.radial_segments = 7
	var cone1: MeshInstance3D = MeshInstance3D.new()
	cone1.mesh = cone1_mesh
	cone1.material_override = crown_mat
	cone1.position = Vector3(0.0, 3.1, 0.0)
	root.add_child(cone1)

	var cone2_mesh: CylinderMesh = CylinderMesh.new()
	cone2_mesh.top_radius = 0.0
	cone2_mesh.bottom_radius = 1.2
	cone2_mesh.height = 2.2
	cone2_mesh.radial_segments = 7
	var cone2: MeshInstance3D = MeshInstance3D.new()
	cone2.mesh = cone2_mesh
	cone2.material_override = crown_mat
	cone2.position = Vector3(0.0, 4.7, 0.0)
	root.add_child(cone2)


func _build_fallback_rock(root: Node3D) -> void:
	var rock_mesh: SphereMesh = SphereMesh.new()
	rock_mesh.radius = 0.85
	rock_mesh.height = 1.25
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3

	var rock_mat: StandardMaterial3D = StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.46, 0.47, 0.49)
	rock_mat.roughness = 0.92

	var rock: MeshInstance3D = MeshInstance3D.new()
	rock.mesh = rock_mesh
	rock.material_override = rock_mat
	rock.position = Vector3(0.0, 0.4, 0.0)
	root.add_child(rock)
