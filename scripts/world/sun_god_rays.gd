class_name SunGodRays
extends Node3D

@export var beam_count: int = 12
@export var rotation_speed: float = 0.025

var _ray_mat: ShaderMaterial = null


func set_night_mode(is_night: bool) -> void:
	if _ray_mat == null:
		return
	if is_night:
		_ray_mat.set_shader_parameter("ray_color", Color(0.48, 0.70, 1.0))
		_ray_mat.set_shader_parameter("intensity", 0.032)
	else:
		_ray_mat.set_shader_parameter("ray_color", Color(1.0, 0.89, 0.56))
		_ray_mat.set_shader_parameter("intensity", 0.085)


func _ready() -> void:
	_build_beams()


func _process(delta: float) -> void:
	rotation.y += delta * rotation_speed
	rotation.x += delta * (rotation_speed * 0.45)


func _build_beams() -> void:
	var shader: Shader = load("res://shaders/god_ray.gdshader") as Shader
	if shader == null:
		return

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	_ray_mat = mat

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 902

	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var segs: int = 12
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(beam_count):
		var y: float = 1.0 - (float(i) / float(maxi(beam_count - 1, 1))) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var dir: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()

		var beam_len: float = rng.randf_range(54.0, 64.0)
		var top_r: float = rng.randf_range(1.2, 1.7)
		var bottom_r: float = rng.randf_range(7.5, 10.2)
		var seed_u: float = float(i) / float(maxi(beam_count, 1))

		var ref_axis: Vector3 = Vector3.FORWARD if absf(dir.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(dir).normalized()
		var forward: Vector3 = dir.cross(right).normalized()

		var near_center: Vector3 = dir * 2.8
		var far_center: Vector3 = dir * (2.8 + beam_len)

		for s: int in range(segs):
			var a0: float = (float(s) / float(segs)) * TAU
			var a1: float = (float(s + 1) / float(segs)) * TAU
			var n0: Vector3 = (right * cos(a0) + forward * sin(a0)).normalized()
			var n1: Vector3 = (right * cos(a1) + forward * sin(a1)).normalized()

			var v00: Vector3 = near_center + n0 * top_r
			var v01: Vector3 = near_center + n1 * top_r
			var v10: Vector3 = far_center + n0 * bottom_r
			var v11: Vector3 = far_center + n1 * bottom_r

			st.set_normal(n0)
			st.set_uv(Vector2(seed_u, 0.0))
			st.add_vertex(v00)
			st.set_normal(n1)
			st.set_uv(Vector2(seed_u, 0.0))
			st.add_vertex(v01)
			st.set_normal(n1)
			st.set_uv(Vector2(seed_u, 1.0))
			st.add_vertex(v11)

			st.set_normal(n0)
			st.set_uv(Vector2(seed_u, 0.0))
			st.add_vertex(v00)
			st.set_normal(n1)
			st.set_uv(Vector2(seed_u, 1.0))
			st.add_vertex(v11)
			st.set_normal(n0)
			st.set_uv(Vector2(seed_u, 1.0))
			st.add_vertex(v10)

	var combined_mesh: ArrayMesh = st.commit()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "MergedGodRays"
	mi.mesh = combined_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
