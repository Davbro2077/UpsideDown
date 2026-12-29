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


func _process(_delta: float) -> void:
	if _water_mat != null and _sun != null:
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

	var shader: Shader = load("res://shaders/ghibli_water.gdshader") as Shader
	if shader != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = shader
		if _sun != null:
			_water_mat.set_shader_parameter("sun_world_pos", _sun.global_position)
		_mesh_instance.material_override = _water_mat


func spawn_splash(world_pos: Vector3, up_dir: Vector3, intensity: float = 0.7) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var up: Vector3 = up_dir.normalized()
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	var basis: Basis = Basis(right, up, forward)

	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = _splash_ring_mesh
	ring.material_override = _splash_ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(ring)
	ring.global_transform = Transform3D(basis, world_pos + up * 0.06)

	var end_scale: float = 1.9 + intensity * 2.2
	var r_tween: Tween = ring.create_tween()
	r_tween.tween_property(ring, "scale", Vector3(end_scale, 0.05, end_scale), 0.38)
	r_tween.tween_callback(ring.queue_free)

	var drop_count: int = clampi(int(3.0 + intensity * 3.0), 4, 6)
	for i: int in range(drop_count):
		var drop: MeshInstance3D = MeshInstance3D.new()
		drop.mesh = _splash_drop_mesh
		drop.material_override = _splash_drop_mat
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.add_child(drop)
		drop.global_position = world_pos + up * 0.10

		var ang: float = (float(i) / float(drop_count)) * TAU + _rng.randf_range(-0.3, 0.3)
		var out_dir: Vector3 = (right * cos(ang) + forward * sin(ang)).normalized()
		var peak_pos: Vector3 = world_pos + out_dir * _rng.randf_range(0.45, 1.15) * (0.65 + intensity * 0.5) + up * _rng.randf_range(0.55, 1.25) * (0.6 + intensity * 0.4)

		var d_tween: Tween = drop.create_tween()
		d_tween.set_parallel(true)
		d_tween.tween_property(drop, "global_position", peak_pos, 0.36)
		d_tween.tween_property(drop, "scale", Vector3.ONE * 0.02, 0.36)
		d_tween.set_parallel(false)
		d_tween.tween_callback(drop.queue_free)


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
