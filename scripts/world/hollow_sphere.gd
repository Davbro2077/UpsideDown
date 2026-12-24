@tool
class_name HollowSphere
extends Node3D

@export var sphere_radius: float = 72.0
@export_range(1, 5, 1) var subdivisions: int = 5
@export var hill_amplitude: float = 6.2
@export var terrace_amplitude: float = 3.8
@export var terrace_steps: float = 3.0
@export var detail_amplitude: float = 0.45
@export var water_level_elevation: float = -1.75
@export var max_water_depth: float = 1.18
@export var noise_seed: int = 42

@onready var _mesh_instance: MeshInstance3D = $SphereMeshInstance
@onready var _collision_shape: CollisionShape3D = $SphereCollider/CollisionShape3D

var _macro_noise: FastNoiseLite = FastNoiseLite.new()
var _ridge_noise: FastNoiseLite = FastNoiseLite.new()
var _trail_noise: FastNoiseLite = FastNoiseLite.new()
var _noise_ready: bool = false


func _ready() -> void:
	_setup_noise()
	rebuild()


func _setup_noise() -> void:
	_macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_macro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_macro_noise.fractal_octaves = 3
	_macro_noise.frequency = 0.016
	_macro_noise.seed = noise_seed

	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge_noise.fractal_octaves = 2
	_ridge_noise.frequency = 0.021
	_ridge_noise.seed = noise_seed + 17

	_trail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_trail_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_trail_noise.frequency = 0.019
	_trail_noise.domain_warp_enabled = true
	_trail_noise.domain_warp_amplitude = 18.0
	_trail_noise.domain_warp_frequency = 0.02
	_trail_noise.seed = noise_seed + 53

	_noise_ready = true


func get_trail_mask_at(unit_dir: Vector3) -> float:
	if not _noise_ready:
		_setup_noise()
	var dir: Vector3 = unit_dir.normalized()
	var n: float = absf(_trail_noise.get_noise_3dv(dir * sphere_radius))
	var trail: float = 1.0 - smoothstep(0.032, 0.105, n)
	var spawn_clear: float = 1.0 - smoothstep(0.06, 0.16, dir.distance_to(Vector3.DOWN))
	return clampf(maxf(trail, spawn_clear * 0.85), 0.0, 1.0)


func get_elevation_at(unit_dir: Vector3) -> float:
	if not _noise_ready:
		_setup_noise()
	var dir: Vector3 = unit_dir.normalized()
	var pos3d: Vector3 = dir * sphere_radius

	var hills: float = _macro_noise.get_noise_3dv(pos3d) * hill_amplitude

	var raw_ridge: float = clampf((_ridge_noise.get_noise_3dv(pos3d) + 1.0) * 0.5, 0.0, 1.0)
	var scaled_r: float = raw_ridge * terrace_steps
	var stepped: float = (floorf(scaled_r) + smoothstep(0.55, 0.95, fmod(scaled_r, 1.0))) / maxf(terrace_steps, 1.0)
	var terraces: float = (stepped - 0.35) * terrace_amplitude

	var micro: float = _macro_noise.get_noise_3dv(pos3d * 3.7) * detail_amplitude
	var elev: float = hills + terraces + micro

	# Smoothly deepen natural basins into swimmable/wadeable lake beds.
	if elev < -1.10:
		var basin_t: float = smoothstep(-1.10, -3.50, elev)
		elev = lerpf(elev, water_level_elevation - basin_t * 1.15, 0.76)

	# Keep trails as dry sandy causeways between lakes.
	var trail: float = get_trail_mask_at(dir)
	var trail_target: float = maxf(elev * 0.28 - 0.22, water_level_elevation + 0.34)
	elev = lerpf(elev, trail_target, trail * 0.90)

	var spawn_flat: float = 1.0 - smoothstep(0.05, 0.15, dir.distance_to(Vector3.DOWN))
	elev = lerpf(elev, 0.0, spawn_flat)

	# Clamp max depth below crouch eye height (1.32 m) so camera never clips underwater.
	return clampf(elev, water_level_elevation - max_water_depth, 9.5)


func get_water_radius() -> float:
	return sphere_radius - water_level_elevation


func get_water_depth_at(unit_dir: Vector3) -> float:
	return maxf(0.0, water_level_elevation - get_elevation_at(unit_dir))


func is_underwater_at(unit_dir: Vector3, margin: float = 0.0) -> bool:
	return get_elevation_at(unit_dir) < (water_level_elevation + margin)


func get_surface_radius_at(unit_dir: Vector3) -> float:
	# Inside a hollow sphere, higher elevation extends inward toward the central sun.
	return sphere_radius - get_elevation_at(unit_dir)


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

	var vert_count: int = vertices.size()
	var displaced: Array[Vector3] = []
	var vert_colors: Array[Color] = []
	var smooth_normals: Array[Vector3] = []
	displaced.resize(vert_count)
	vert_colors.resize(vert_count)
	smooth_normals.resize(vert_count)

	for i: int in range(vert_count):
		var dir: Vector3 = vertices[i]
		var elev: float = get_elevation_at(dir)
		var trail: float = get_trail_mask_at(dir)
		var wetness: float = 1.0 - smoothstep(water_level_elevation - 0.15, water_level_elevation + 0.55, elev)
		displaced[i] = dir * (sphere_radius - elev)
		vert_colors[i] = Color(trail, clampf((elev + 7.5) / 17.0, 0.0, 1.0), wetness, 1.0)
		smooth_normals[i] = Vector3.ZERO

	# Orient winding inward (CW in Godot 4) and accumulate smooth vertex normals.
	var oriented_faces: Array[Vector3i] = []
	oriented_faces.resize(faces.size())
	for fi: int in range(faces.size()):
		var f: Vector3i = faces[fi]
		var i0: int = f.x
		var i1: int = f.y
		var i2: int = f.z
		var v0: Vector3 = displaced[i0]
		var v1: Vector3 = displaced[i1]
		var v2: Vector3 = displaced[i2]
		var center: Vector3 = (v0 + v1 + v2) / 3.0
		var inward: Vector3 = -center.normalized()

		if (v2 - v0).cross(v1 - v0).dot(inward) < 0.0:
			var tmp_i: int = i1
			i1 = i2
			i2 = tmp_i
			var tmp_v: Vector3 = v1
			v1 = v2
			v2 = tmp_v

		var fn: Vector3 = (v2 - v0).cross(v1 - v0)
		if fn.dot(inward) < 0.0:
			fn = -fn
		smooth_normals[i0] += fn
		smooth_normals[i1] += fn
		smooth_normals[i2] += fn
		oriented_faces[fi] = Vector3i(i0, i1, i2)

	for i: int in range(vert_count):
		if smooth_normals[i].length_squared() > 0.00001:
			smooth_normals[i] = smooth_normals[i].normalized()
		else:
			smooth_normals[i] = -vertices[i]

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for f: Vector3i in oriented_faces:
		st.set_normal(smooth_normals[f.x])
		st.set_color(vert_colors[f.x])
		st.add_vertex(displaced[f.x])

		st.set_normal(smooth_normals[f.y])
		st.set_color(vert_colors[f.y])
		st.add_vertex(displaced[f.y])

		st.set_normal(smooth_normals[f.z])
		st.set_color(vert_colors[f.z])
		st.add_vertex(displaced[f.z])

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
