class_name WaterSphere
extends Node3D

@export var hollow_sphere_path: NodePath
@export var central_sun_path: NodePath
@export_range(4, 6, 1) var subdivisions: int = 5

var _hollow_sphere: HollowSphere = null
var _sun: Node3D = null
var _mesh_instance: MeshInstance3D = null
var _water_mat: ShaderMaterial = null
var _splash_ring_mesh: CylinderMesh = null
var _splash_drop_mesh: SphereMesh = null
var _splash_ring_mat: StandardMaterial3D = null
var _splash_drop_mat: StandardMaterial3D = null
const SPLASH_RING_CAP: int = 12
const SPLASH_DROP_CAP: int = 48

var _splash_pool_root: Node3D = null
var _ring_pool: Array[Dictionary] = []
var _ring_cursor: int = 0
var _active_ring_count: int = 0
var _mm_drops: MultiMesh = null
var _drop_life: PackedFloat32Array = PackedFloat32Array()
var _drop_dur: PackedFloat32Array = PackedFloat32Array()
var _drop_start: PackedVector3Array = PackedVector3Array()
var _drop_end: PackedVector3Array = PackedVector3Array()
var _drop_cursor: int = 0
var _active_drop_count: int = 0
var _last_splash_pos: Vector3 = Vector3(9999.0, 9999.0, 9999.0)
var _last_splash_msec: int = -1000
var _zero_xf: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_splash_ring_mesh = CylinderMesh.new()
	_splash_ring_mesh.top_radius = 0.42
	_splash_ring_mesh.bottom_radius = 0.42
	_splash_ring_mesh.height = 0.04
	_splash_ring_mesh.radial_segments = 16

	_splash_drop_mesh = SphereMesh.new()
	_splash_drop_mesh.radius = 0.08
	_splash_drop_mesh.height = 0.16
	_splash_drop_mesh.radial_segments = 6
	_splash_drop_mesh.rings = 4

	_splash_ring_mat = StandardMaterial3D.new()
	_splash_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splash_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splash_ring_mat.albedo_color = Color(0.92, 0.99, 1.0, 0.65)

	_splash_drop_mat = StandardMaterial3D.new()
	_splash_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splash_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splash_drop_mat.albedo_color = Color(0.84, 0.96, 1.0, 0.88)
	_splash_drop_mesh.material = _splash_drop_mat

	_init_splash_pool()

	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if not central_sun_path.is_empty():
		_sun = get_node_or_null(central_sun_path) as Node3D

	if _hollow_sphere == null:
		push_warning("WaterSphere: HollowSphere not found at %s" % hollow_sphere_path)
		return

	rebuild()


func set_night_mode(is_night: bool) -> void:
	if _water_mat == null:
		return
	if is_night:
		_water_mat.set_shader_parameter("shallow_color", Color(0.07, 0.22, 0.34, 0.56))
		_water_mat.set_shader_parameter("deep_color", Color(0.02, 0.08, 0.18, 0.90))
		_water_mat.set_shader_parameter("foam_color", Color(0.46, 0.62, 0.82, 0.70))
		_water_mat.set_shader_parameter("sky_reflect_color", Color(0.12, 0.22, 0.38))
	else:
		_water_mat.set_shader_parameter("shallow_color", Color(0.28, 0.86, 0.80, 0.48))
		_water_mat.set_shader_parameter("deep_color", Color(0.07, 0.42, 0.64, 0.85))
		_water_mat.set_shader_parameter("foam_color", Color(0.96, 0.99, 1.0, 0.95))
		_water_mat.set_shader_parameter("sky_reflect_color", Color(0.58, 0.84, 0.98))


func _init_splash_pool() -> void:
	_splash_pool_root = Node3D.new()
	_splash_pool_root.name = "SplashPool"
	_splash_pool_root.top_level = true
	add_child(_splash_pool_root)

	for i: int in range(SPLASH_RING_CAP):
		var rmat: StandardMaterial3D = StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.92, 0.99, 1.0, 0.0)
		var ring: MeshInstance3D = MeshInstance3D.new()
		ring.name = "SplashRing_%d" % i
		ring.mesh = _splash_ring_mesh
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		_splash_pool_root.add_child(ring)
		_ring_pool.append({"mi": ring, "mat": rmat, "life": 0.0, "dur": 0.38, "end_scale": 3.0})

	_mm_drops = MultiMesh.new()
	_mm_drops.transform_format = MultiMesh.TRANSFORM_3D
	_mm_drops.mesh = _splash_drop_mesh
	_mm_drops.instance_count = SPLASH_DROP_CAP
	for i: int in range(SPLASH_DROP_CAP):
		_mm_drops.set_instance_transform(i, _zero_xf)

	var mmi_drops: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi_drops.name = "SplashDropsMM"
	mmi_drops.multimesh = _mm_drops
	mmi_drops.custom_aabb = AABB(Vector3(-95.0, -95.0, -95.0), Vector3(190.0, 190.0, 190.0))
	mmi_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_pool_root.add_child(mmi_drops)

	_drop_life.resize(SPLASH_DROP_CAP)
	_drop_dur.resize(SPLASH_DROP_CAP)
	_drop_start.resize(SPLASH_DROP_CAP)
	_drop_end.resize(SPLASH_DROP_CAP)
	_drop_life.fill(0.0)
	_drop_dur.fill(0.36)


func _process(delta: float) -> void:
	if _water_mat != null and _sun != null:
		_water_mat.set_shader_parameter("sun_world_pos", _sun.global_position)

	if _active_ring_count > 0:
		var alive_r: int = 0
		for rec: Dictionary in _ring_pool:
			var life: float = float(rec["life"])
			if life <= 0.0:
				continue
			life -= delta
			rec["life"] = life
			var ring: MeshInstance3D = rec["mi"] as MeshInstance3D
			if life <= 0.0:
				ring.visible = false
			else:
				alive_r += 1
				var t: float = clampf(1.0 - life / float(rec["dur"]), 0.0, 1.0)
				var sc: float = lerpf(1.0, float(rec["end_scale"]), t)
				ring.scale = Vector3(sc, lerpf(1.0, 0.05, t), sc)
				(rec["mat"] as StandardMaterial3D).albedo_color.a = 0.65 * (1.0 - t)
		_active_ring_count = alive_r

	if _active_drop_count > 0:
		var alive_d: int = 0
		for i: int in range(SPLASH_DROP_CAP):
			var life_d: float = _drop_life[i]
			if life_d <= 0.0:
				continue
			life_d -= delta
			_drop_life[i] = life_d
			if life_d <= 0.0:
				_mm_drops.set_instance_transform(i, _zero_xf)
			else:
				alive_d += 1
				var td: float = clampf(1.0 - life_d / _drop_dur[i], 0.0, 1.0)
				var pos: Vector3 = _drop_start[i].lerp(_drop_end[i], td)
				var sc_d: float = lerpf(1.0, 0.05, td)
				_mm_drops.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc_d, sc_d, sc_d)), pos))
		_active_drop_count = alive_d


var _low_power_mode: bool = false
var _water_shader_high: Shader = null
var _water_shader_low: Shader = null


func set_low_power_mode(enabled: bool) -> void:
	if _low_power_mode == enabled and _water_mat != null:
		return
	_low_power_mode = enabled
	if _water_mat == null:
		return
	if _water_shader_high == null:
		_water_shader_high = load("res://shaders/ghibli_water.gdshader") as Shader
	if _water_shader_low == null and ResourceLoader.exists("res://shaders/ghibli_water_low.gdshader"):
		_water_shader_low = load("res://shaders/ghibli_water_low.gdshader") as Shader
	var target_sh: Shader = _water_shader_low if (enabled and _water_shader_low != null) else _water_shader_high
	if target_sh != null and _water_mat.shader != target_sh:
		_water_mat.shader = target_sh
		if _sun != null:
			_water_mat.set_shader_parameter("sun_world_pos", _sun.global_position)


func rebuild() -> void:
	if _hollow_sphere == null:
		return

	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "WaterMesh"
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh_instance)

	var mesh: ArrayMesh = _generate_water_mesh()
	_mesh_instance.mesh = mesh

	if _water_shader_high == null:
		_water_shader_high = load("res://shaders/ghibli_water.gdshader") as Shader
	if _water_shader_low == null and ResourceLoader.exists("res://shaders/ghibli_water_low.gdshader"):
		_water_shader_low = load("res://shaders/ghibli_water_low.gdshader") as Shader
	var shader: Shader = _water_shader_low if (_low_power_mode and _water_shader_low != null) else _water_shader_high
	if shader != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = shader
		if _sun != null:
			_water_mat.set_shader_parameter("sun_world_pos", _sun.global_position)
		_mesh_instance.material_override = _water_mat


func spawn_splash(world_pos: Vector3, up_dir: Vector3, intensity: float = 0.7) -> void:
	if _ring_pool.is_empty() or _mm_drops == null:
		return
	var now_msec: int = Time.get_ticks_msec()
	if (now_msec - _last_splash_msec) < 28 and world_pos.distance_squared_to(_last_splash_pos) < 2.25:
		return
	_last_splash_msec = now_msec
	_last_splash_pos = world_pos

	var up: Vector3 = up_dir.normalized()
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	var basis: Basis = Basis(right, up, forward)

	var r_rec: Dictionary = _ring_pool[_ring_cursor]
	_ring_cursor = (_ring_cursor + 1) % SPLASH_RING_CAP
	var ring: MeshInstance3D = r_rec["mi"] as MeshInstance3D
	var rmat: StandardMaterial3D = r_rec["mat"] as StandardMaterial3D
	ring.global_transform = Transform3D(basis, world_pos + up * 0.06)
	ring.scale = Vector3.ONE
	rmat.albedo_color = Color(0.92, 0.99, 1.0, 0.65)
	ring.visible = true
	r_rec["life"] = 0.38
	r_rec["dur"] = 0.38
	r_rec["end_scale"] = 1.9 + intensity * 2.2
	_active_ring_count = SPLASH_RING_CAP

	var drop_count: int = clampi(int(3.0 + intensity * 3.0), 4, 6)
	var start_d: Vector3 = world_pos + up * 0.10
	for i: int in range(drop_count):
		var d_idx: int = _drop_cursor
		_drop_cursor = (_drop_cursor + 1) % SPLASH_DROP_CAP
		var ang: float = (float(i) / float(drop_count)) * TAU + _rng.randf_range(-0.3, 0.3)
		var out_dir: Vector3 = (right * cos(ang) + forward * sin(ang)).normalized()
		var peak_pos: Vector3 = world_pos + out_dir * _rng.randf_range(0.45, 1.15) * (0.65 + intensity * 0.5) + up * _rng.randf_range(0.55, 1.25) * (0.6 + intensity * 0.4)
		_drop_start[d_idx] = start_d
		_drop_end[d_idx] = peak_pos
		_drop_dur[d_idx] = 0.36
		_drop_life[d_idx] = 0.36
		_mm_drops.set_instance_transform(d_idx, Transform3D(Basis.IDENTITY, start_d))
	_active_drop_count = SPLASH_DROP_CAP


func _generate_water_mesh() -> ArrayMesh:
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

	var cache: Dictionary = {}
	for _s: int in range(subdivisions):
		var next_faces: Array[Vector3i] = []
		for f: Vector3i in faces:
			var a: int = _get_mid(f.x, f.y, vertices, cache)
			var b: int = _get_mid(f.y, f.z, vertices, cache)
			var c: int = _get_mid(f.z, f.x, vertices, cache)
			next_faces.append(Vector3i(f.x, a, c))
			next_faces.append(Vector3i(f.y, b, a))
			next_faces.append(Vector3i(f.z, c, b))
			next_faces.append(Vector3i(a, b, c))
		faces = next_faces

	var water_r: float = _hollow_sphere.get_water_radius()
	var water_lvl: float = _hollow_sphere.water_level_elevation
	var vert_count: int = vertices.size()
	var elevs: PackedFloat32Array = PackedFloat32Array()
	var depths: PackedFloat32Array = PackedFloat32Array()
	elevs.resize(vert_count)
	depths.resize(vert_count)

	for i: int in range(vert_count):
		var elev: float = _hollow_sphere.get_elevation_at(vertices[i])
		elevs[i] = elev
		depths[i] = maxf(0.0, water_lvl - elev)

	var remap: PackedInt32Array = PackedInt32Array()
	remap.resize(vert_count)
	remap.fill(-1)

	var out_verts: PackedVector3Array = PackedVector3Array()
	var out_normals: PackedVector3Array = PackedVector3Array()
	var out_uvs: PackedVector2Array = PackedVector2Array()
	var out_indices: PackedInt32Array = PackedInt32Array()

	var emit_threshold: float = water_lvl + 0.65
	var emitted: int = 0
	for f: Vector3i in faces:
		if elevs[f.x] >= emit_threshold and elevs[f.y] >= emit_threshold and elevs[f.z] >= emit_threshold:
			continue

		var i0: int = f.x
		var i1: int = f.y
		var i2: int = f.z
		var v0: Vector3 = vertices[i0] * water_r
		var v1: Vector3 = vertices[i1] * water_r
		var v2: Vector3 = vertices[i2] * water_r
		var center: Vector3 = (v0 + v1 + v2) / 3.0
		var inward: Vector3 = -center.normalized()

		if (v2 - v0).cross(v1 - v0).dot(inward) < 0.0:
			var tmp_i: int = i1
			i1 = i2
			i2 = tmp_i

		for src_i: int in [i0, i1, i2]:
			if remap[src_i] == -1:
				remap[src_i] = out_verts.size()
				out_verts.append(vertices[src_i] * water_r)
				out_normals.append(-vertices[src_i])
				out_uvs.append(Vector2(depths[src_i], 0.0))
			out_indices.append(remap[src_i])
		emitted += 1

	if emitted == 0:
		return ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_normals
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	arrays[Mesh.ARRAY_INDEX] = out_indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _get_mid(i1: int, i2: int, vertices: Array[Vector3], cache: Dictionary) -> int:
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
