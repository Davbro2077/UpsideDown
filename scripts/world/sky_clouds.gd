class_name SkyClouds
extends Node3D

@export var central_sun_path: NodePath
@export var cloud_count: int = 18
@export var min_orbit_radius: float = 18.5
@export var max_orbit_radius: float = 27.5
@export var drift_speed: float = 0.018

var _sun: Node3D = null
var _cloud_mat: ShaderMaterial = null
var _clusters: Array[Node3D] = []
var _offsets: Array[Vector3] = []
var _axes: Array[Vector3] = []
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _shadows_enabled: bool = true
var _speed_scale: float = 1.0


func _ready() -> void:
	if not central_sun_path.is_empty():
		_sun = get_node_or_null(central_sun_path) as Node3D

	var shader: Shader = load("res://shaders/ghibli_cloud.gdshader") as Shader
	if shader != null:
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = shader
		if _sun != null:
			_cloud_mat.set_shader_parameter("sun_world_pos", _sun.global_position)

	_build_clouds()


func set_night_mode(is_night: bool) -> void:
	_speed_scale = 0.30 if is_night else 1.0
	if _cloud_mat == null:
		return
	if is_night:
		_cloud_mat.set_shader_parameter("lit_color", Color(0.36, 0.46, 0.64))
		_cloud_mat.set_shader_parameter("shadow_color", Color(0.09, 0.14, 0.25))
		_cloud_mat.set_shader_parameter("rim_color", Color(0.62, 0.78, 1.0))
		_cloud_mat.set_shader_parameter("emission_scale", 0.18)
	else:
		_cloud_mat.set_shader_parameter("lit_color", Color(1.03, 0.98, 0.90))
		_cloud_mat.set_shader_parameter("shadow_color", Color(0.60, 0.76, 0.93))
		_cloud_mat.set_shader_parameter("rim_color", Color(1.08, 0.96, 0.78))
		_cloud_mat.set_shader_parameter("emission_scale", 1.0)


func set_shadows_enabled(enabled: bool) -> void:
	_shadows_enabled = enabled
	var mode: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if enabled
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for c: Node3D in _clusters:
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = mode


func _process(delta: float) -> void:
	var sun_center: Vector3 = _sun.global_position if _sun != null else Vector3.ZERO
	if _cloud_mat != null and _sun != null:
		_cloud_mat.set_shader_parameter("sun_world_pos", sun_center)

	for i: int in range(_clusters.size()):
		var c: Node3D = _clusters[i]
		var axis: Vector3 = _axes[i]
		var angle: float = _speeds[i] * _speed_scale * delta
		var q: Quaternion = Quaternion(axis, angle)
		var rel_pos: Vector3 = q * _offsets[i]
		_offsets[i] = rel_pos
		c.position = sun_center + rel_pos
		if rel_pos.length_squared() > 0.0001:
			var radial_up: Vector3 = -rel_pos.normalized()
			var cur_up_raw: Vector3 = c.transform.basis.y
			if cur_up_raw.length_squared() > 0.0001:
				var cur_up: Vector3 = cur_up_raw.normalized()
				var align: Quaternion = Quaternion(cur_up, radial_up)
				c.transform.basis = (Basis(align) * c.transform.basis).orthonormalized()


func _build_clouds() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 409

	var sun_center: Vector3 = _sun.global_position if _sun != null else Vector3.ZERO
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(cloud_count):
		var y: float = 1.0 - (float(i) / float(maxi(cloud_count - 1, 1))) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var dir: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		var orbit_r: float = rng.randf_range(min_orbit_radius, max_orbit_radius)
		var rel_pos: Vector3 = dir * orbit_r

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Cloud_%d" % i
		mi.mesh = _build_cluster_mesh(rng)
		if _cloud_mat != null:
			mi.material_override = _cloud_mat
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if _shadows_enabled
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)

		var radial_up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(radial_up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(radial_up).normalized()
		var forward: Vector3 = radial_up.cross(right).normalized()
		mi.transform = Transform3D(Basis(right, radial_up, forward).rotated(radial_up, rng.randf_range(0.0, TAU)), sun_center + rel_pos)
		add_child(mi)

		var drift_axis: Vector3 = (dir.cross(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)))).normalized()
		if drift_axis.length_squared() < 0.01:
			drift_axis = Vector3.UP

		_clusters.append(mi)
		_offsets.append(rel_pos)
		_axes.append(drift_axis)
		_speeds.append(drift_speed * rng.randf_range(0.65, 1.45))


func _build_cluster_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var puff_count: int = rng.randi_range(7, 9)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for p: int in range(puff_count):
		var spread_x: float = rng.randf_range(-4.2, 4.2) if p > 0 else 0.0
		var spread_z: float = rng.randf_range(-2.6, 2.6) if p > 0 else 0.0
		var spread_y: float = rng.randf_range(-0.35, 1.35) if p > 0 else 0.65
		var rad: float = rng.randf_range(1.55, 2.75) if p > 0 else rng.randf_range(2.6, 3.4)
		var squash_y: float = rng.randf_range(0.58, 0.78)

		var sphere: SphereMesh = SphereMesh.new()
		sphere.radius = rad
		sphere.height = rad * 2.0 * squash_y
		sphere.radial_segments = 10
		sphere.rings = 6

		var xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(spread_x, spread_y, spread_z))
		st.append_from(sphere, 0, xform)

	return st.commit()
