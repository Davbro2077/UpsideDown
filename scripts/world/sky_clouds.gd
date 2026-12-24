class_name SkyClouds
extends Node3D

const WIND_AXIS: Vector3 = Vector3(0.16, 1.0, 0.10)

@export var central_sun_path: NodePath
@export var cloud_count: int = 18
@export var min_orbit_radius: float = 40.0
@export var max_orbit_radius: float = 47.0
@export var drift_speed: float = 0.016

var _sun: Node3D = null
var _cloud_mat: ShaderMaterial = null
var _wind_axis: Vector3 = Vector3.UP
var _clusters: Array[Node3D] = []
var _offsets: Array[Vector3] = []
var _speeds: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	_wind_axis = WIND_AXIS.normalized()
	if not central_sun_path.is_empty():
		_sun = get_node_or_null(central_sun_path) as Node3D

	var shader: Shader = load("res://shaders/ghibli_cloud.gdshader") as Shader
	if shader != null:
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = shader
		if _sun != null:
			_cloud_mat.set_shader_parameter("sun_world_pos", _sun.global_position)

	_build_clouds()


func _process(delta: float) -> void:
	var sun_center: Vector3 = _sun.global_position if _sun != null else Vector3.ZERO
	if _cloud_mat != null and _sun != null:
		_cloud_mat.set_shader_parameter("sun_world_pos", sun_center)

	for i: int in range(_clusters.size()):
		var c: Node3D = _clusters[i]
		var q: Quaternion = Quaternion(_wind_axis, _speeds[i] * delta)
		var rel_pos: Vector3 = q * _offsets[i]
		_offsets[i] = rel_pos
		c.position = sun_center + rel_pos
		if rel_pos.length_squared() > 0.0001:
			c.transform.basis = _cloud_basis_for_dir(rel_pos.normalized())


func _build_clouds() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 409

	var ref_axis: Vector3 = Vector3.FORWARD if absf(_wind_axis.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var wind_u: Vector3 = ref_axis.cross(_wind_axis).normalized()
	var wind_v: Vector3 = _wind_axis.cross(wind_u).normalized()

	var sun_center: Vector3 = _sun.global_position if _sun != null else Vector3.ZERO
	var chosen_dirs: Array[Vector3] = []
	var golden_angle: float = PI * (3.0 - sqrt(5.0))

	for i: int in range(cloud_count):
		var dir: Vector3 = Vector3.RIGHT
		var found: bool = false
		for attempt: int in range(24):
			var t: float = float(i) / float(maxi(cloud_count - 1, 1))
			var y_wind: float = lerpf(-0.78, 0.78, t) + rng.randf_range(-0.08, 0.08)
			y_wind = clampf(y_wind, -0.78, 0.78)
			var r_band: float = sqrt(maxf(0.0, 1.0 - y_wind * y_wind))
			var theta: float = golden_angle * float(i) + float(attempt) * 0.42
			var candidate: Vector3 = (
				wind_u * (cos(theta) * r_band)
				+ _wind_axis * y_wind
				+ wind_v * (sin(theta) * r_band)
			).normalized()

			var clear: bool = true
			for existing: Vector3 in chosen_dirs:
				if candidate.dot(existing) >= 0.90:
					clear = false
					break
			if clear:
				dir = candidate
				found = true
				break

		if not found:
			var t_fb: float = float(i) / float(maxi(cloud_count - 1, 1))
			var y_fb: float = lerpf(-0.78, 0.78, t_fb)
			var r_fb: float = sqrt(maxf(0.0, 1.0 - y_fb * y_fb))
			var theta_fb: float = golden_angle * float(i)
			dir = (
				wind_u * (cos(theta_fb) * r_fb)
				+ _wind_axis * y_fb
				+ wind_v * (sin(theta_fb) * r_fb)
			).normalized()

		chosen_dirs.append(dir)
		var orbit_r: float = rng.randf_range(min_orbit_radius, max_orbit_radius)
		var rel_pos: Vector3 = dir * orbit_r

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Cloud_%d" % i
		mi.mesh = _build_cluster_mesh(rng)
		if _cloud_mat != null:
			mi.material_override = _cloud_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(_cloud_basis_for_dir(dir), sun_center + rel_pos)
		add_child(mi)

		_clusters.append(mi)
		_offsets.append(rel_pos)
		_speeds.append(drift_speed * rng.randf_range(0.90, 1.10))


func _cloud_basis_for_dir(dir: Vector3) -> Basis:
	var radial_up: Vector3 = -dir
	var wind_fwd_raw: Vector3 = _wind_axis.cross(dir)
	if wind_fwd_raw.length_squared() < 0.0001:
		var fallback_ref: Vector3 = Vector3.FORWARD if absf(radial_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		wind_fwd_raw = fallback_ref.cross(radial_up)
	var wind_fwd: Vector3 = wind_fwd_raw.normalized()
	var right: Vector3 = radial_up.cross(wind_fwd).normalized()
	return Basis(right, radial_up, wind_fwd)


func _build_cluster_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Central main dome
	_append_puff(st, Vector3(0.0, 0.55, 0.0), rng.randf_range(2.7, 3.1), 0.80)

	# 2. Fluffy top cap
	_append_puff(
		st,
		Vector3(rng.randf_range(-0.4, 0.4), 1.35, rng.randf_range(-0.4, 0.4)),
		rng.randf_range(2.0, 2.35),
		0.88
	)

	# 3. 6 tightly overlapping side lobes in an elliptical ring elongated along wind (+Z)
	for k: int in range(6):
		var angle: float = (float(k) / 6.0) * TAU + rng.randf_range(-0.22, 0.22)
		var dist_x: float = rng.randf_range(1.35, 1.85)
		var dist_z: float = rng.randf_range(1.65, 2.25)
		var pos: Vector3 = Vector3(
			cos(angle) * dist_x,
			rng.randf_range(0.05, 0.45),
			sin(angle) * dist_z
		)
		var rad: float = rng.randf_range(1.65, 2.15)
		var squash_y: float = rng.randf_range(0.74, 0.84)
		_append_puff(st, pos, rad, squash_y)

	return st.commit()


func _append_puff(st: SurfaceTool, pos: Vector3, rad: float, squash_y: float) -> void:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = rad
	sphere.height = rad * 2.0 * squash_y
	sphere.radial_segments = 14
	sphere.rings = 9
	st.append_from(sphere, 0, Transform3D(Basis.IDENTITY, pos))
