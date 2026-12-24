class_name GrassScatter
extends MultiMeshInstance3D

@export var hollow_sphere_path: NodePath
@export var grass_count: int = 55000
@export var blade_height: float = 0.34
@export var blade_width: float = 0.15
@export var scatter_seed: int = 101

var _total_placed: int = 0


func set_density_scale(ratio: float) -> void:
	if multimesh != null and _total_placed > 0:
		multimesh.visible_instance_count = clampi(int(float(_total_placed) * ratio), 0, _total_placed)


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("GrassScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	_populate(hollow_sphere)


func _populate(hollow_sphere: HollowSphere) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _build_tuft_mesh()
	mm.instance_count = grass_count

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = scatter_seed

	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	var candidate_count: int = int(float(grass_count) * 1.45)
	var placed: int = 0

	for i: int in range(candidate_count):
		if placed >= grass_count:
			break

		var y: float = 1.0 - (float(i) / float(maxi(candidate_count - 1, 1))) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)

		var base_dir: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r)
		var jitter: Vector3 = Vector3(
			rng.randf_range(-0.036, 0.036),
			rng.randf_range(-0.036, 0.036),
			rng.randf_range(-0.036, 0.036)
		)
		var dir: Vector3 = (base_dir + jitter).normalized()

		# Keep ochre-sand trails and lakebeds clean (single-pass surface sample).
		var sample: Dictionary = hollow_sphere.sample_surface_fast(dir)
		if float(sample["trail"]) > 0.46:
			continue
		if float(sample["elev"]) < (hollow_sphere.water_level_elevation + 0.04):
			continue

		var pos: Vector3 = (sample["pos"] as Vector3) - dir * 0.03
		var up: Vector3 = -dir

		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward)

		basis = basis.rotated(up, rng.randf_range(0.0, TAU))
		var scale_factor: float = rng.randf_range(0.80, 1.35)
		basis = basis.scaled(Vector3(scale_factor, scale_factor, scale_factor))

		mm.set_instance_transform(placed, Transform3D(basis, pos))
		placed += 1

	_total_placed = placed
	mm.visible_instance_count = placed
	multimesh = mm
	custom_aabb = AABB(Vector3(-90.0, -90.0, -90.0), Vector3(180.0, 180.0, 180.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var shader: Shader = load("res://shaders/grass_wind.gdshader") as Shader
	if shader != null:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		material_override = mat


func _build_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = blade_width * 0.5
	var root_color: Color = Color(0.0, 0.0, 0.0, 1.0)
	var tip_color: Color = Color(1.0, 1.0, 1.0, 1.0)

	for i: int in range(4):
		var angle: float = (float(i) / 4.0) * PI
		var rot: Basis = Basis(Vector3.UP, angle)
		var tilt_x: float = 0.14 * (float(i % 2) * 2.0 - 1.0)
		var height_var: float = blade_height * (0.86 + 0.12 * float(i % 3))

		var p0: Vector3 = rot * Vector3(-half_w, 0.0, 0.0)
		var p1: Vector3 = rot * Vector3(half_w, 0.0, 0.0)
		var p2: Vector3 = rot * Vector3(tilt_x, height_var, 0.12)

		st.set_normal(Vector3.UP)
		st.set_color(root_color)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.set_color(root_color)
		st.add_vertex(p1)
		st.set_normal(Vector3.UP)
		st.set_color(tip_color)
		st.add_vertex(p2)

	return st.commit()
