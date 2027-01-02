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
var _building_pads: Array[Dictionary] = []
var _pads_ready: bool = false

var _map_index: int = 0
var _flat_pole_dir: Vector3 = Vector3.DOWN
var _macro_freq: float = 0.0115
var _ridge_freq: float = 0.0135
var _trail_freq: float = 0.016
var _trail_warp: float = 10.5
var _arid_freq: float = 0.0145
var _night_canyon_mode: bool = false
var _sector_meshes: Array[MeshInstance3D] = []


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
		# Map 1 (Night — Lunar Sphere): cleaner basalt plateaus, wide avenues, smooth crater lakes & rotated pole.
		noise_seed = 317
		hill_amplitude = 5.40
		terrace_amplitude = 1.65
		terrace_steps = 2.0
		water_level_elevation = -1.78
		max_water_depth = 1.16
		_flat_pole_dir = Vector3(0.58, -0.56, 0.59).normalized()
		_macro_freq = 0.0124
		_ridge_freq = 0.0138
		_trail_freq = 0.0172
		_trail_warp = 12.2
		_arid_freq = 0.0155
		_night_canyon_mode = true
	else:
		# Map 0 (Day — Solar Sphere): gentle rolling hills, smooth meadow-to-plaza transitions & wide meadows.
		noise_seed = 42
		hill_amplitude = 5.15
		terrace_amplitude = 1.55
		terrace_steps = 2.0
		water_level_elevation = -1.75
		max_water_depth = 1.18
		_flat_pole_dir = Vector3.DOWN
		_macro_freq = 0.0110
		_ridge_freq = 0.0128
		_trail_freq = 0.0160
		_trail_warp = 10.5
		_arid_freq = 0.0145
		_night_canyon_mode = false
	_noise_ready = false
	_pads_ready = false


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


func get_building_pads() -> Array[Dictionary]:
	if not _pads_ready:
		_plan_building_pads()
	return _building_pads


func _plan_building_pads() -> void:
	if not _noise_ready:
		_setup_noise()
	_building_pads.clear()
	_pads_ready = true

	var target_count: int = 9
	var min_center_dist: float = 35.0 if _night_canyon_mode else 36.0
	var min_elev: float = water_level_elevation + 0.55
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4207 if _night_canyon_mode else 505

	# Precompute 320 uniform Fibonacci sphere candidates across the whole hollow sphere.
	var rot_b: Basis = (Basis(Vector3.UP, 2.24) * Basis(Vector3.RIGHT, 1.18)) if _night_canyon_mode else Basis.IDENTITY
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	var valid_cands: Array[Dictionary] = []
	for i: int in range(320):
		var y: float = 1.0 - (float(i) / 319.0) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i) + rng.randf_range(-0.06, 0.06)
		var base_d: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		var cand_d: Vector3 = (rot_b * base_d).normalized()
		var base_s: Dictionary = _eval_base_elev_and_trail(cand_d)
		var base_elev: float = float(base_s["elev"])
		if base_elev < min_elev:
			continue
		var approx_pos: Vector3 = cand_d * (sphere_radius - base_elev)
		if approx_pos.distance_to(_flat_pole_dir * sphere_radius) < 20.0:
			continue
		# Ensure the outer pad ring (r ~= 9.6 m) does not sink into water basins.
		var ring_ok: bool = true
		var up_v: Vector3 = -cand_d
		var ref_a: Vector3 = Vector3.FORWARD if absf(up_v.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var rt_v: Vector3 = ref_a.cross(up_v).normalized()
		var fw_v: Vector3 = up_v.cross(rt_v).normalized()
		for k: int in range(8):
			var ang: float = (float(k) / 8.0) * TAU
			var off_d: Vector3 = (cand_d + (rt_v * cos(ang) + fw_v * sin(ang)) * (9.6 / sphere_radius)).normalized()
			if float(_eval_base_elev_and_trail(off_d)["elev"]) < water_level_elevation + 0.05:
				ring_ok = false
				break
		if not ring_ok:
			continue
		valid_cands.append({
			"dir": cand_d,
			"pos": approx_pos,
			"base_elev": clampf(base_elev, water_level_elevation + 0.55, 6.2),
		})

	if valid_cands.is_empty():
		return

	# Farthest-Point Sampling (Maximin dispersion): first building sits near 22..30 m from player spawn.
	var picked_indices: Array[int] = []
	var placed_positions: Array[Vector3] = []
	var spawn_ref: Vector3 = _flat_pole_dir * sphere_radius
	var first_idx: int = 0
	var first_score: float = 9999.0
	for i: int in range(valid_cands.size()):
		var d_spawn: float = (valid_cands[i]["pos"] as Vector3).distance_to(spawn_ref)
		var score: float = absf(d_spawn - 26.0)
		if d_spawn < 22.0 or d_spawn > 34.0:
			score += 50.0
		if score < first_score:
			first_score = score
			first_idx = i
	picked_indices.append(first_idx)
	placed_positions.append(valid_cands[first_idx]["pos"] as Vector3)

	while picked_indices.size() < target_count:
		var best_idx: int = -1
		var best_min_d: float = -1.0
		for i: int in range(valid_cands.size()):
			if picked_indices.has(i):
				continue
			var cp: Vector3 = valid_cands[i]["pos"] as Vector3
			var min_d: float = 9999.0
			for bp: Vector3 in placed_positions:
				min_d = minf(min_d, cp.distance_to(bp))
			if min_d > best_min_d:
				best_min_d = min_d
				best_idx = i
		if best_idx < 0 or best_min_d < min_center_dist:
			break
		picked_indices.append(best_idx)
		placed_positions.append(valid_cands[best_idx]["pos"] as Vector3)

	for idx: int in range(picked_indices.size()):
		var chosen: Dictionary = valid_cands[picked_indices[idx]]
		var cand_d: Vector3 = chosen["dir"] as Vector3
		var clamped_pad_elev: float = float(chosen["base_elev"])
		var archetype: int = ((idx + 2) % 5) if _night_canyon_mode else (idx % 5)
		var half_w: float = 4.1
		var half_d: float = 4.1
		match archetype:
			0: # Compact Square Outpost — 8.2 x 8.2 m
				half_w = 4.1
				half_d = 4.1
			1: # Wide Two-Room Pavilion — 11.6 x 7.8 m
				half_w = 5.8
				half_d = 3.9
			2: # Large Cross-Hall Box — 9.8 x 9.8 m
				half_w = 4.9
				half_d = 4.9
			3: # Long Corridor Depot — 8.0 x 11.4 m
				half_w = 4.0
				half_d = 5.7
			4: # Compact Corner Bunker — 7.4 x 8.8 m
				half_w = 3.7
				half_d = 4.4

		var diag: float = sqrt(half_w * half_w + half_d * half_d)
		var flat_radius: float = diag + 2.25
		var blend_radius: float = flat_radius + 4.2

		_building_pads.append({
			"index": idx,
			"dir": cand_d,
			"yaw": rng.randf_range(0.0, TAU),
			"archetype": archetype,
			"half_w": half_w,
			"half_d": half_d,
			"flat_radius": flat_radius,
			"blend_radius": blend_radius,
			"base_elev": clamped_pad_elev,
		})


func get_trail_mask_at(unit_dir: Vector3) -> float:
	if not _noise_ready:
		_setup_noise()
	var dir: Vector3 = unit_dir.normalized()
	var n: float = absf(_trail_noise.get_noise_3dv(dir * sphere_radius))
	var trail: float = 1.0 - smoothstep(0.048 if _night_canyon_mode else 0.032, 0.215 if _night_canyon_mode else 0.165, n)
	var spawn_clear: float = 1.0 - smoothstep(0.06, 0.16, dir.distance_to(_flat_pole_dir))
	return clampf(maxf(trail, spawn_clear * 0.85), 0.0, 1.0)


func _eval_base_elev_and_trail(dir: Vector3) -> Dictionary:
	var pos3d: Vector3 = dir * sphere_radius
	var n: float = absf(_trail_noise.get_noise_3dv(pos3d))
	var trail_raw: float = 1.0 - smoothstep(0.048 if _night_canyon_mode else 0.032, 0.215 if _night_canyon_mode else 0.165, n)
	var spawn_clear: float = 1.0 - smoothstep(0.06, 0.16, dir.distance_to(_flat_pole_dir))
	var trail: float = clampf(maxf(trail_raw, spawn_clear * 0.85), 0.0, 1.0)

	var hills: float = _macro_noise.get_noise_3dv(pos3d) * hill_amplitude

	var raw_ridge: float = clampf((_ridge_noise.get_noise_3dv(pos3d) + 1.0) * 0.5, 0.0, 1.0)
	if _night_canyon_mode:
		var plateau_raw: float = 1.0 - absf(_ridge_noise.get_noise_3dv(pos3d * 0.92))
		raw_ridge = lerpf(raw_ridge, plateau_raw, 0.38)
	var scaled_r: float = raw_ridge * terrace_steps
	var stepped: float = (floorf(scaled_r) + smoothstep(0.18, 0.86, fmod(scaled_r, 1.0))) / maxf(terrace_steps, 1.0)
	var terraces: float = (stepped - 0.35) * terrace_amplitude

	var elev: float = hills + terraces

	# Smoothly deepen natural basins into swimmable/wadeable lake beds without harsh rims.
	var basin_t: float = smoothstep(-0.90, -3.50, elev)
	elev = lerpf(elev, water_level_elevation - basin_t * 1.08, basin_t * 0.68)

	# Keep trails as gentle dry sandy causeways / lunar avenues without carving grooves into hillsides.
	var trail_target: float = maxf(lerpf(elev, -0.05 if _night_canyon_mode else -0.15, 0.62 if _night_canyon_mode else 0.55), water_level_elevation + 0.42)
	elev = lerpf(elev, trail_target, trail * (0.76 if _night_canyon_mode else 0.68))

	var spawn_flat: float = 1.0 - smoothstep(0.05, 0.15, dir.distance_to(_flat_pole_dir))
	elev = lerpf(elev, 0.0, spawn_flat)

	var clamped_elev: float = clampf(elev, water_level_elevation - max_water_depth, 8.8)
	var trail_arid: float = smoothstep(0.16, 0.46, trail)
	var raw_arid: float = (_arid_noise.get_noise_3dv(pos3d) + 1.0) * 0.5
	var dry_patch: float = smoothstep(0.62, 0.78, raw_arid) * smoothstep(water_level_elevation + 0.55, water_level_elevation + 1.60, clamped_elev)
	var arid: float = clampf(maxf(trail_arid, dry_patch), 0.0, 1.0)

	return {
		"elev": clamped_elev,
		"trail": trail,
		"arid": arid,
	}


func _get_pad_blend_info(dir: Vector3) -> Dictionary:
	var best_w: float = 0.0
	var best_elev: float = 0.0
	var best_arid: float = 0.0
	for pad: Dictionary in _building_pads:
		var pd: Vector3 = pad["dir"] as Vector3
		var d_chord: float = dir.distance_to(pd) * sphere_radius
		var blend_r: float = float(pad["blend_radius"])
		if d_chord >= blend_r:
			continue
		var flat_r: float = float(pad["flat_radius"])
		var w: float = 1.0
		if d_chord > flat_r:
			var t: float = clampf((d_chord - flat_r) / maxf(blend_r - flat_r, 0.1), 0.0, 1.0)
			w = 0.5 + 0.5 * cos(PI * t)
		if w > best_w:
			best_w = w
			var r_center: float = sphere_radius - float(pad["base_elev"])
			var cos_theta: float = clampf(dir.dot(pd), 0.85, 1.0)
			# Tangent-plane compensation: makes the concave hollow sphere flat in local building space!
			best_elev = sphere_radius - (r_center / cos_theta)
			best_arid = 1.0 - smoothstep(flat_r - 0.8, flat_r + 1.4, d_chord)
	return {"w": best_w, "elev": best_elev, "arid": best_arid}


func _eval_elev_and_trail(dir: Vector3) -> Dictionary:
	if not _noise_ready:
		_setup_noise()
	var res: Dictionary = _eval_base_elev_and_trail(dir)
	if not _building_pads.is_empty():
		var pinfo: Dictionary = _get_pad_blend_info(dir)
		var pw: float = float(pinfo["w"])
		if pw > 0.0001:
			var base_e: float = float(res["elev"])
			var target_e: float = float(pinfo["elev"])
			res["elev"] = clampf(lerpf(base_e, target_e, pw), water_level_elevation - max_water_depth, 8.8)
			res["arid"] = clampf(maxf(float(res["arid"]), float(pinfo["arid"])), 0.0, 1.0)
	return res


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
	_plan_building_pads()
	_obstacles.clear()
	# Pre-register every building pad immediately so NO spawner can ever place objects or geysers inside a house!
	for pad: Dictionary in _building_pads:
		register_obstacle(pad["dir"] as Vector3, float(pad["flat_radius"]) + 2.5)

	var mesh: ArrayMesh = _generate_icosphere_mesh()
	_mesh_instance.mesh = mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Keep full mesh hidden for rendering (used by StaticShadowBaker & physics); render 8 octant sectors for Frustum Culling.
	_mesh_instance.visible = false

	var shader: Shader = load("res://shaders/sphere_ground.gdshader") as Shader
	var ground_mat: ShaderMaterial = null
	if shader != null:
		ground_mat = ShaderMaterial.new()
		ground_mat.shader = shader
		const ARID_TEX_PATH: String = "res://assets/textures/blender/arid_earth_detail.png"
		if ResourceLoader.exists(ARID_TEX_PATH):
			var arid_tex: Texture2D = load(ARID_TEX_PATH) as Texture2D
			if arid_tex != null:
				ground_mat.set_shader_parameter("arid_detail_tex", arid_tex)
		_mesh_instance.material_override = ground_mat

	_rebuild_octant_render_sectors(mesh, ground_mat)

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

	var pad_weights: PackedFloat32Array = PackedFloat32Array()
	pad_weights.resize(vert_count)
	for i: int in range(vert_count):
		var dir: Vector3 = vertices[i]
		var s: Dictionary = _eval_elev_and_trail(dir)
		var elev: float = float(s["elev"])
		var trail: float = float(s["trail"])
		var arid: float = float(s["arid"])
		var pinfo: Dictionary = _get_pad_blend_info(dir)
		pad_weights[i] = float(pinfo["w"])
		var wetness: float = 1.0 - smoothstep(water_level_elevation - 0.15, water_level_elevation + 0.55, elev)
		var pos: Vector3 = dir * (sphere_radius - elev)
		displaced_packed[i] = pos
		_unit_verts[i] = dir
		_displaced_verts[i] = pos
		_vertex_arid[i] = arid
		_vertex_wetness[i] = wetness
		colors_packed[i] = Color(arid, clampf((elev + 7.5) / 17.0, 0.0, 1.0), wetness, trail)
		smooth_normals[i] = Vector3.ZERO

	# 2-pass radial Laplacian positional smoothing removes micro-pits while preserving flat building foundation pads.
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
			var eff_lambda: float = smooth_lambda * (1.0 - clampf(pad_weights[i] * 1.15, 0.0, 1.0))
			if c > 0 and eff_lambda > 0.001:
				var avg: Vector3 = neighbor_sums[i] / float(c)
				var udir: Vector3 = _unit_verts[i]
				var new_r: float = lerpf(displaced_packed[i].dot(udir), avg.dot(udir), eff_lambda)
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


func _rebuild_octant_render_sectors(full_mesh: ArrayMesh, ground_mat: Material) -> void:
	for smi: MeshInstance3D in _sector_meshes:
		if is_instance_valid(smi):
			smi.queue_free()
	_sector_meshes.clear()
	if full_mesh == null or full_mesh.get_surface_count() == 0:
		return

	var src_arrays: Array = full_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = src_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var norms: PackedVector3Array = src_arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var cols: PackedColorArray = src_arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var idx_arr: PackedInt32Array = src_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	if verts.is_empty() or idx_arr.is_empty():
		_mesh_instance.visible = true
		return

	var sector_indices: Array = []
	sector_indices.resize(8)
	for s: int in range(8):
		sector_indices[s] = PackedInt32Array()

	var tri_count: int = idx_arr.size() / 3
	for ti: int in range(tri_count):
		var b: int = ti * 3
		var i0: int = idx_arr[b]
		var i1: int = idx_arr[b + 1]
		var i2: int = idx_arr[b + 2]
		var c: Vector3 = (verts[i0] + verts[i1] + verts[i2]) * (1.0 / 3.0)
		var oct: int = (1 if c.x >= 0.0 else 0) | (2 if c.y >= 0.0 else 0) | (4 if c.z >= 0.0 else 0)
		var arr: PackedInt32Array = sector_indices[oct] as PackedInt32Array
		arr.append(i0)
		arr.append(i1)
		arr.append(i2)
		sector_indices[oct] = arr

	for oct: int in range(8):
		var s_idx: PackedInt32Array = sector_indices[oct] as PackedInt32Array
		if s_idx.is_empty():
			continue
		var remap: Dictionary = {}
		var sub_verts: PackedVector3Array = PackedVector3Array()
		var sub_norms: PackedVector3Array = PackedVector3Array()
		var sub_cols: PackedColorArray = PackedColorArray()
		var sub_idx: PackedInt32Array = PackedInt32Array()
		sub_idx.resize(s_idx.size())
		for k: int in range(s_idx.size()):
			var orig_i: int = s_idx[k]
			var new_i: int
			if remap.has(orig_i):
				new_i = int(remap[orig_i])
			else:
				new_i = sub_verts.size()
				remap[orig_i] = new_i
				sub_verts.append(verts[orig_i])
				sub_norms.append(norms[orig_i])
				sub_cols.append(cols[orig_i])
			sub_idx[k] = new_i

		var sub_arrays: Array = []
		sub_arrays.resize(Mesh.ARRAY_MAX)
		sub_arrays[Mesh.ARRAY_VERTEX] = sub_verts
		sub_arrays[Mesh.ARRAY_NORMAL] = sub_norms
		sub_arrays[Mesh.ARRAY_COLOR] = sub_cols
		sub_arrays[Mesh.ARRAY_INDEX] = sub_idx
		var sub_mesh: ArrayMesh = ArrayMesh.new()
		sub_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sub_arrays)

		var smi: MeshInstance3D = MeshInstance3D.new()
		smi.name = "SphereSector_%d" % oct
		smi.mesh = sub_mesh
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ground_mat != null:
			smi.material_override = ground_mat
		add_child(smi)
		_sector_meshes.append(smi)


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
