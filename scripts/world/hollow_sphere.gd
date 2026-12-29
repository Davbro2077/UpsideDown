@tool
class_name HollowSphere
extends Node3D

@export var sphere_radius: float = 72.0
@export_range(1, 6, 1) var subdivisions: int = 6
@export var hill_amplitude: float = 5.6
@export var terrace_amplitude: float = 1.85
@export var terrace_steps: float = 2.0
@export var detail_amplitude: float = 0.0
@export var water_level_elevation: float = -1.75
@export var max_water_depth: float = 1.18
@export var noise_seed: int = 42

@onready var _mesh_instance: MeshInstance3D = $SphereMeshInstance
@onready var _collision_shape: CollisionShape3D = $SphereCollider/CollisionShape3D

var _macro_noise: FastNoiseLite = FastNoiseLite.new()
var _ridge_noise: FastNoiseLite = FastNoiseLite.new()
var _trail_noise: FastNoiseLite = FastNoiseLite.new()
var _arid_noise: FastNoiseLite = FastNoiseLite.new()
var _noise_ready: bool = false

var _unit_verts: PackedVector3Array = PackedVector3Array()
var _displaced_verts: PackedVector3Array = PackedVector3Array()
var _vertex_arid: PackedFloat32Array = PackedFloat32Array()
var _vertex_wetness: PackedFloat32Array = PackedFloat32Array()
var _root_faces: Array[Vector3i] = []
var _level_faces: Array = []
var _oriented_faces: Array[Vector3i] = []
var _obstacles: Array[Dictionary] = []

var _map_index: int = 0
var _flat_pole_dir: Vector3 = Vector3.DOWN
var _macro_freq: float = 0.0115
var _ridge_freq: float = 0.0135
var _trail_freq: float = 0.016
var _trail_warp: float = 10.5
var _arid_freq: float = 0.0145
var _night_canyon_mode: bool = false


func _ready() -> void:
	if not Engine.is_editor_hint():
		var nm: Node = get_node_or_null("/root/NetworkManager")
		var map_idx: int = int(nm.call("get_active_map_index")) if nm != null else 0
		apply_map_profile(map_idx)
	_setup_noise()
	rebuild()


func get_pole_dir() -> Vector3:
	return _flat_pole_dir


func get_pole_spawn_point() -> Vector3:
	return get_surface_point_at(_flat_pole_dir)


func apply_map_profile(map_idx: int) -> void:
	_map_index = clampi(map_idx, 0, 1)
	if _map_index == 1:
		# Map 1 (Night — Lunar Sphere): dramatic mesa plateaus, canyons, raised crater lakes & rotated pole.
		noise_seed = 317
		hill_amplitude = 7.35
		terrace_amplitude = 3.10
		terrace_steps = 3.0
		water_level_elevation = -1.30
		max_water_depth = 1.22
		_flat_pole_dir = Vector3(0.58, -0.56, 0.59).normalized()
		_macro_freq = 0.0148
		_ridge_freq = 0.0185
		_trail_freq = 0.0205
		_trail_warp = 15.5
		_arid_freq = 0.0175
		_night_canyon_mode = true
	else:
		# Map 0 (Day — Solar Sphere): gentle rolling hills & bright wide meadows.
		noise_seed = 42
		hill_amplitude = 5.6
		terrace_amplitude = 1.85
		terrace_steps = 2.0
		water_level_elevation = -1.75
		max_water_depth = 1.18
		_flat_pole_dir = Vector3.DOWN
		_macro_freq = 0.0115
		_ridge_freq = 0.0135
		_trail_freq = 0.016
		_trail_warp = 10.5
		_arid_freq = 0.0145
		_night_canyon_mode = false
	_noise_ready = false


func _setup_noise() -> void:
	_macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_macro_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_macro_noise.fractal_octaves = 1
	_macro_noise.frequency = _macro_freq
	_macro_noise.seed = noise_seed

	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_ridge_noise.fractal_octaves = 1
	_ridge_noise.frequency = _ridge_freq
	_ridge_noise.seed = noise_seed + 17

	_trail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_trail_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_trail_noise.frequency = _trail_freq
	_trail_noise.domain_warp_enabled = true
	_trail_noise.domain_warp_amplitude = _trail_warp
	_trail_noise.domain_warp_frequency = 0.014
	_trail_noise.seed = noise_seed + 53

	_arid_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_arid_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_arid_noise.fractal_octaves = 1
	_arid_noise.frequency = _arid_freq
	_arid_noise.seed = noise_seed + 91

	_noise_ready = true


func get_arid_mask_at(unit_dir: Vector3) -> float:
	if not _noise_ready:
		_setup_noise()
	var s: Dictionary = _eval_elev_and_trail(unit_dir.normalized())
	return float(s["arid"])


func get_oriented_faces() -> Array[Vector3i]:
	return _oriented_faces


func get_displaced_verts() -> PackedVector3Array:
	return _displaced_verts


func get_vertex_arid() -> PackedFloat32Array:
	return _vertex_arid


func get_vertex_wetness() -> PackedFloat32Array:
	return _vertex_wetness


func get_trail_mask_at(unit_dir: Vector3) -> float:
	if not _noise_ready:
		_setup_noise()
	var dir: Vector3 = unit_dir.normalized()
	var n: float = absf(_trail_noise.get_noise_3dv(dir * sphere_radius))
	var trail: float = 1.0 - smoothstep(0.040 if _night_canyon_mode else 0.032, 0.185 if _night_canyon_mode else 0.165, n)
	var spawn_clear: float = 1.0 - smoothstep(0.06, 0.16, dir.distance_to(_flat_pole_dir))
	return clampf(maxf(trail, spawn_clear * 0.85), 0.0, 1.0)


func _eval_elev_and_trail(dir: Vector3) -> Dictionary:
	if not _noise_ready:
		_setup_noise()
	var pos3d: Vector3 = dir * sphere_radius
	var n: float = absf(_trail_noise.get_noise_3dv(pos3d))
	var trail_raw: float = 1.0 - smoothstep(0.040 if _night_canyon_mode else 0.032, 0.185 if _night_canyon_mode else 0.165, n)
	var spawn_clear: float = 1.0 - smoothstep(0.06, 0.16, dir.distance_to(_flat_pole_dir))
	var trail: float = clampf(maxf(trail_raw, spawn_clear * 0.85), 0.0, 1.0)

	var hills: float = _macro_noise.get_noise_3dv(pos3d) * hill_amplitude

	var raw_ridge: float = clampf((_ridge_noise.get_noise_3dv(pos3d) + 1.0) * 0.5, 0.0, 1.0)
	if _night_canyon_mode:
		var mesa_raw: float = 1.0 - absf(_ridge_noise.get_noise_3dv(pos3d * 1.12))
		raw_ridge = lerpf(raw_ridge, mesa_raw, 0.62)
	var scaled_r: float = raw_ridge * terrace_steps
	var stepped: float = (floorf(scaled_r) + smoothstep(0.12, 0.90, fmod(scaled_r, 1.0))) / maxf(terrace_steps, 1.0)
	var terraces: float = (stepped - 0.35) * terrace_amplitude

	var elev: float = hills + terraces

	# Smoothly deepen natural basins into swimmable/wadeable lake beds without harsh rims.
	var basin_t: float = smoothstep(-0.85, -3.40, elev)
	elev = lerpf(elev, water_level_elevation - basin_t * 1.15, basin_t * 0.72)

	# Keep trails as gentle dry sandy causeways without carving grooves into hillsides.
	var trail_target: float = maxf(lerpf(elev, -0.15, 0.55), water_level_elevation + 0.38)
	elev = lerpf(elev, trail_target, trail * 0.68)

	var spawn_flat: float = 1.0 - smoothstep(0.05, 0.15, dir.distance_to(_flat_pole_dir))
	elev = lerpf(elev, 0.0, spawn_flat)

	# Unified arid earth mask: dry trails/spawn pad + sun-baked arid highlands/patches (above shore).
	var clamped_elev: float = clampf(elev, water_level_elevation - max_water_depth, 9.5)
	var trail_arid: float = smoothstep(0.16, 0.46, trail)
	var raw_arid: float = (_arid_noise.get_noise_3dv(pos3d) + 1.0) * 0.5
	var dry_patch: float = smoothstep(0.62, 0.78, raw_arid) * smoothstep(water_level_elevation + 0.55, water_level_elevation + 1.60, clamped_elev)
	var arid: float = clampf(maxf(trail_arid, dry_patch), 0.0, 1.0)

	# Clamp max depth below crouch eye height (1.32 m) so camera never clips underwater.
	return {
		"elev": clamped_elev,
		"trail": trail,
		"arid": arid,
	}


func sample_surface_fast(unit_dir: Vector3) -> Dictionary:
	var dir: Vector3 = unit_dir.normalized()
	var s: Dictionary = _eval_elev_and_trail(dir)
	var elev: float = float(s["elev"])
	return {
		"elev": elev,
		"trail": float(s["trail"]),
		"arid": float(s["arid"]),
		"pos": dir * (sphere_radius - elev),
	}


func get_elevation_at(unit_dir: Vector3) -> float:
	var dir: Vector3 = unit_dir.normalized()
	return float(_eval_elev_and_trail(dir)["elev"])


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


func clear_obstacles() -> void:
	_obstacles.clear()


func register_obstacle(unit_dir: Vector3, radius_m: float) -> void:
	_obstacles.append({
		"dir": unit_dir.normalized(),
		"radius": maxf(radius_m, 0.25),
	})


func is_space_free(unit_dir: Vector3, radius_m: float) -> bool:
	var dir: Vector3 = unit_dir.normalized()
	var probe_pos: Vector3 = dir * sphere_radius
	for obs: Dictionary in _obstacles:
		var obs_dir: Vector3 = obs["dir"] as Vector3
		var obs_r: float = float(obs["radius"])
		var min_dist: float = radius_m + obs_r
		if probe_pos.distance_squared_to(obs_dir * sphere_radius) < (min_dist * min_dist):
			return false
	return true


func get_exact_surface_hit(unit_dir: Vector3) -> Dictionary:
	var dir: Vector3 = unit_dir.normalized()
	if _oriented_faces.is_empty() or _root_faces.is_empty() or _displaced_verts.is_empty():
		return {
			"pos": get_surface_point_at(dir),
			"normal": -dir,
			"slope_deg": 0.0,
		}

	# Hierarchical icosphere triangle lookup: O(20 + 4 * subdivisions) dot/cross ops.
	var best_idx: int = 0
	var best_score: float = -2.0
	for i: int in range(_root_faces.size()):
		var rf: Vector3i = _root_faces[i]
		var s: float = _tri_containment_score(rf, dir)
		if s > best_score:
			best_score = s
			best_idx = i

	for lvl: int in range(_level_faces.size()):
		var lvl_arr: Array = _level_faces[lvl] as Array
		var base_child: int = best_idx * 4
		var child_best_idx: int = base_child
		var child_best_score: float = -2.0
		for k: int in range(4):
			var ci: int = base_child + k
			if ci >= lvl_arr.size():
				continue
			var cf: Vector3i = lvl_arr[ci] as Vector3i
			var cs: float = _tri_containment_score(cf, dir)
			if cs > child_best_score:
				child_best_score = cs
				child_best_idx = ci
		best_idx = child_best_idx

	if best_idx >= _oriented_faces.size():
		return {
			"pos": get_surface_point_at(dir),
			"normal": -dir,
			"slope_deg": 0.0,
		}

	var f: Vector3i = _oriented_faces[best_idx]
	var v0: Vector3 = _displaced_verts[f.x]
	var v1: Vector3 = _displaced_verts[f.y]
	var v2: Vector3 = _displaced_verts[f.z]
	var radial_up: Vector3 = -dir
	var tri_n: Vector3 = (v2 - v0).cross(v1 - v0)
	if tri_n.length_squared() < 0.0000001:
		tri_n = radial_up
	else:
		tri_n = tri_n.normalized()
	if tri_n.dot(radial_up) < 0.0:
		tri_n = -tri_n

	var denom: float = dir.dot(tri_n)
	var hit_pos: Vector3
	if absf(denom) > 0.0001:
		var r_hit: float = v0.dot(tri_n) / denom
		hit_pos = dir * r_hit
	else:
		hit_pos = get_surface_point_at(dir)

	var slope_cos: float = clampf(tri_n.dot(radial_up), 0.0, 1.0)
	var slope_deg: float = rad_to_deg(acos(slope_cos))
	return {
		"pos": hit_pos,
		"normal": tri_n,
		"slope_deg": slope_deg,
	}


func compute_grounded_transform(
	unit_dir: Vector3,
	yaw: float,
	scale_vec: Vector3,
	align_to_slope: float,
	footprint_radius: float,
	base_embed: float
) -> Transform3D:
	var dir: Vector3 = unit_dir.normalized()
	var hit: Dictionary = get_exact_surface_hit(dir)
	var hit_pos: Vector3 = hit["pos"] as Vector3
	var tri_n: Vector3 = hit["normal"] as Vector3
	var radial_up: Vector3 = -dir
	var chosen_up: Vector3 = radial_up.lerp(tri_n, clampf(align_to_slope, 0.0, 1.0)).normalized()

	var rem_cos: float = clampf(tri_n.dot(chosen_up), 0.35, 1.0)
	var rem_tan: float = sqrt(maxf(0.0, 1.0 - rem_cos * rem_cos)) / rem_cos
	var sink: float = footprint_radius * rem_tan + base_embed

	var ref_axis: Vector3 = Vector3.FORWARD if absf(chosen_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(chosen_up).normalized()
	var forward: Vector3 = chosen_up.cross(right).normalized()
	var basis: Basis = Basis(right, chosen_up, forward).rotated(chosen_up, yaw).scaled(scale_vec)
	return Transform3D(basis, hit_pos - chosen_up * sink)


func _tri_containment_score(face: Vector3i, dir: Vector3) -> float:
	var u0: Vector3 = _unit_verts[face.x]
	var u1: Vector3 = _unit_verts[face.y]
	var u2: Vector3 = _unit_verts[face.z]
	var sgn: float = 1.0 if u0.cross(u1).dot(u2) >= 0.0 else -1.0
	var e0: float = u0.cross(u1).dot(dir) * sgn
	var e1: float = u1.cross(u2).dot(dir) * sgn
	var e2: float = u2.cross(u0).dot(dir) * sgn
	return minf(e0, minf(e1, e2))


func rebuild() -> void:
	if _mesh_instance == null:
		_mesh_instance = get_node_or_null("SphereMeshInstance") as MeshInstance3D
	if _collision_shape == null:
		_collision_shape = get_node_or_null("SphereCollider/CollisionShape3D") as CollisionShape3D
	if _mesh_instance == null:
		return

	_setup_noise()
	_obstacles.clear()

	var mesh: ArrayMesh = _generate_icosphere_mesh()
	_mesh_instance.mesh = mesh

	var shader: Shader = load("res://shaders/sphere_ground.gdshader") as Shader
	if shader != null:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		const ARID_TEX_PATH: String = "res://assets/textures/blender/arid_earth_detail.png"
		if ResourceLoader.exists(ARID_TEX_PATH):
			var arid_tex: Texture2D = load(ARID_TEX_PATH) as Texture2D
			if arid_tex != null:
				mat.set_shader_parameter("arid_detail_tex", arid_tex)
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

	_root_faces = faces.duplicate()
	_level_faces.clear()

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
		_level_faces.append(faces)

	var vert_count: int = vertices.size()
	var displaced_packed: PackedVector3Array = PackedVector3Array()
	var colors_packed: PackedColorArray = PackedColorArray()
	var smooth_normals: PackedVector3Array = PackedVector3Array()
	displaced_packed.resize(vert_count)
	colors_packed.resize(vert_count)
	smooth_normals.resize(vert_count)
	_unit_verts.resize(vert_count)
	_displaced_verts.resize(vert_count)
	_vertex_arid.resize(vert_count)
	_vertex_wetness.resize(vert_count)

	for i: int in range(vert_count):
		var dir: Vector3 = vertices[i]
		var s: Dictionary = _eval_elev_and_trail(dir)
		var elev: float = float(s["elev"])
		var trail: float = float(s["trail"])
		var arid: float = float(s["arid"])
		var wetness: float = 1.0 - smoothstep(water_level_elevation - 0.15, water_level_elevation + 0.55, elev)
		var pos: Vector3 = dir * (sphere_radius - elev)
		displaced_packed[i] = pos
		_unit_verts[i] = dir
		_displaced_verts[i] = pos
		_vertex_arid[i] = arid
		_vertex_wetness[i] = wetness
		colors_packed[i] = Color(arid, clampf((elev + 7.5) / 17.0, 0.0, 1.0), wetness, trail)
		smooth_normals[i] = Vector3.ZERO

	# 2-pass radial Laplacian positional smoothing removes micro-pits while preserving uniform vertex spacing.
	var neighbor_sums: PackedVector3Array = PackedVector3Array()
	var neighbor_counts: PackedInt32Array = PackedInt32Array()
	var smoothed_pos: PackedVector3Array = PackedVector3Array()
	neighbor_sums.resize(vert_count)
	neighbor_counts.resize(vert_count)
	smoothed_pos.resize(vert_count)
	var smooth_lambda: float = 0.42
	for _pass: int in range(2):
		neighbor_sums.fill(Vector3.ZERO)
		neighbor_counts.fill(0)
		for fi: int in range(faces.size()):
			var f: Vector3i = faces[fi]
			var p0: Vector3 = displaced_packed[f.x]
			var p1: Vector3 = displaced_packed[f.y]
			var p2: Vector3 = displaced_packed[f.z]
			neighbor_sums[f.x] += p1 + p2
			neighbor_counts[f.x] += 2
			neighbor_sums[f.y] += p0 + p2
			neighbor_counts[f.y] += 2
			neighbor_sums[f.z] += p0 + p1
			neighbor_counts[f.z] += 2
		for i: int in range(vert_count):
			var c: int = neighbor_counts[i]
			if c > 0:
				var avg: Vector3 = neighbor_sums[i] / float(c)
				var udir: Vector3 = _unit_verts[i]
				var new_r: float = lerpf(displaced_packed[i].dot(udir), avg.dot(udir), smooth_lambda)
				smoothed_pos[i] = udir * new_r
			else:
				smoothed_pos[i] = displaced_packed[i]
		var swap_arr: PackedVector3Array = displaced_packed
		displaced_packed = smoothed_pos
		smoothed_pos = swap_arr
	_displaced_verts = displaced_packed

	# Orient winding inward and accumulate raw smooth vertex normals.
	var oriented_faces: Array[Vector3i] = []
	oriented_faces.resize(faces.size())
	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize(faces.size() * 3)
	for fi: int in range(faces.size()):
		var f: Vector3i = faces[fi]
		var i0: int = f.x
		var i1: int = f.y
		var i2: int = f.z
		var v0: Vector3 = displaced_packed[i0]
		var v1: Vector3 = displaced_packed[i1]
		var v2: Vector3 = displaced_packed[i2]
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
		var base_idx: int = fi * 3
		indices[base_idx] = i0
		indices[base_idx + 1] = i1
		indices[base_idx + 2] = i2

	_oriented_faces = oriented_faces

	for i: int in range(vert_count):
		if smooth_normals[i].length_squared() > 0.00001:
			smooth_normals[i] = smooth_normals[i].normalized()
		else:
			smooth_normals[i] = -vertices[i]

	# 1-pass neighbor normal smoothing for soft rolling Ghibli hills.
	var smoothed_normals: PackedVector3Array = PackedVector3Array()
	smoothed_normals.resize(vert_count)
	for i: int in range(vert_count):
		smoothed_normals[i] = smooth_normals[i] * 2.0
	for f: Vector3i in oriented_faces:
		smoothed_normals[f.x] += smooth_normals[f.y] + smooth_normals[f.z]
		smoothed_normals[f.y] += smooth_normals[f.x] + smooth_normals[f.z]
		smoothed_normals[f.z] += smooth_normals[f.x] + smooth_normals[f.y]
	for i: int in range(vert_count):
		if smoothed_normals[i].length_squared() > 0.00001:
			smoothed_normals[i] = smoothed_normals[i].normalized()
		else:
			smoothed_normals[i] = -vertices[i]

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = displaced_packed
	arrays[Mesh.ARRAY_NORMAL] = smoothed_normals
	arrays[Mesh.ARRAY_COLOR] = colors_packed
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _get_midpoint_index(
	i1: int,
	i2: int,
	vertices: Array[Vector3],
	cache: Dictionary
) -> int:
	var lo: int = mini(i1, i2)
	var hi: int = maxi(i1, i2)
	var key: int = (lo << 20) | hi
	if cache.has(key):
		return cache[key] as int

	var mid: Vector3 = ((vertices[lo] + vertices[hi]) * 0.5).normalized()
	var idx: int = vertices.size()
	vertices.append(mid)
	cache[key] = idx
	return idx
