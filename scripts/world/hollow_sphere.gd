@tool
class_name HollowSphere
extends Node3D

@export var sphere_radius: float = 60.0
@export_range(1, 5, 1) var subdivisions: int = 4
@export var relief_amplitude: float = 2.0
@export var noise_frequency: float = 0.045
@export var noise_seed: int = 42

@onready var _mesh_instance: MeshInstance3D = $SphereMeshInstance
@onready var _collision_shape: CollisionShape3D = $SphereCollider/CollisionShape3D

var _noise: FastNoiseLite = FastNoiseLite.new()


func _ready() -> void:
	_setup_noise()
	rebuild()


func _setup_noise() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = noise_seed
	_noise.frequency = noise_frequency


func get_surface_radius_at(unit_dir: Vector3) -> float:
	var dir: Vector3 = unit_dir.normalized()
	return sphere_radius + _noise.get_noise_3dv(dir * sphere_radius) * relief_amplitude


func get_surface_point_at(unit_dir: Vector3) -> Vector3:
	var dir: Vector3 = unit_dir.normalized()
	return dir * get_surface_radius_at(dir)


func rebuild() -> void:
	if _mesh_instance == null:
		_mesh_instance = get_node_or_null("SphereMeshInstance") as MeshInstance3D
	if _collision_shape == null:
		_collision_shape = get_node_or_null("SphereCollider/CollisionShape3D") as CollisionShape3D
	if _mesh_instance == null:
		return

	_setup_noise()

	var mesh: ArrayMesh = _generate_icosphere_mesh()
	_mesh_instance.mesh = mesh

	var shader: Shader = load("res://shaders/sphere_ground.gdshader") as Shader
	if shader != null:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		_mesh_instance.material_override = mat

	if _collision_shape != null:
		_collision_shape.shape = mesh.create_trimesh_shape()
		var collider_body: StaticBody3D = _collision_shape.get_parent() as StaticBody3D
		if collider_body != null:
			collider_body.collision_layer = 1
			collider_body.collision_mask = 0


func _generate_icosphere_mesh() -> ArrayMesh:
	var t: float = (1.0 + sqrt(5.0)) * 0.5
	var vertices: Array[Vector3] = [
		Vector3(-1.0,  t,  0.0).normalized(),
		Vector3( 1.0,  t,  0.0).normalized(),
		Vector3(-1.0, -t,  0.0).normalized(),
		Vector3( 1.0, -t,  0.0).normalized(),
		Vector3( 0.0, -1.0,  t).normalized(),
		Vector3( 0.0,  1.0,  t).normalized(),
		Vector3( 0.0, -1.0, -t).normalized(),
		Vector3( 0.0,  1.0, -t).normalized(),
		Vector3( t,  0.0, -1.0).normalized(),
		Vector3( t,  0.0,  1.0).normalized(),
		Vector3(-t,  0.0, -1.0).normalized(),
		Vector3(-t,  0.0,  1.0).normalized(),
	]

	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]

	var midpoint_cache: Dictionary = {}
	for _s: int in range(subdivisions):
		var new_faces: Array[Vector3i] = []
		for f: Vector3i in faces:
			var a: int = _get_midpoint_index(f.x, f.y, vertices, midpoint_cache)
			var b: int = _get_midpoint_index(f.y, f.z, vertices, midpoint_cache)
			var c: int = _get_midpoint_index(f.z, f.x, vertices, midpoint_cache)
			new_faces.append(Vector3i(f.x, a, c))
			new_faces.append(Vector3i(f.y, b, a))
			new_faces.append(Vector3i(f.z, c, b))
			new_faces.append(Vector3i(a, b, c))
		faces = new_faces

	var displaced: Array[Vector3] = []
	displaced.resize(vertices.size())
	for i: int in range(vertices.size()):
		displaced[i] = get_surface_point_at(vertices[i])

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for f: Vector3i in faces:
		var v0: Vector3 = displaced[f.x]
		var v1: Vector3 = displaced[f.y]
		var v2: Vector3 = displaced[f.z]
		var center: Vector3 = (v0 + v1 + v2) / 3.0
		var inward: Vector3 = -center.normalized()

		# In Godot 4 SurfaceTool, CW winding defines front face and
		# (v2 - v0).cross(v1 - v0) matches generated vertex normal direction.
		if (v2 - v0).cross(v1 - v0).dot(inward) < 0.0:
			var tmp: Vector3 = v1
			v1 = v2
			v2 = tmp

		var face_normal: Vector3 = (v2 - v0).cross(v1 - v0).normalized()
		if face_normal.dot(inward) < 0.0:
			face_normal = -face_normal

		st.set_normal(face_normal)
		st.add_vertex(v0)
		st.set_normal(face_normal)
		st.add_vertex(v1)
		st.set_normal(face_normal)
		st.add_vertex(v2)

	return st.commit()


func _get_midpoint_index(
	i1: int,
	i2: int,
	vertices: Array[Vector3],
	cache: Dictionary
) -> int:
	var lo: int = mini(i1, i2)
	var hi: int = maxi(i1, i2)
	var key: String = "%d_%d" % [lo, hi]
	if cache.has(key):
		return cache[key] as int

	var mid: Vector3 = ((vertices[lo] + vertices[hi]) * 0.5).normalized()
	var idx: int = vertices.size()
	vertices.append(mid)
	cache[key] = idx
	return idx
