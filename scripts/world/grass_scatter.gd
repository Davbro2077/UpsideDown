class_name GrassScatter
extends MultiMeshInstance3D

@export var hollow_sphere_path: NodePath
@export var grass_count: int = 72000
@export var blade_height: float = 0.58
@export var blade_width: float = 0.34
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
		if float(sample["trail"]) > 0.52:
			continue
		if float(sample["elev"]) < (hollow_sphere.water_level_elevation + 0.04):
			continue

		# Inside a hollow sphere +dir pushes roots outward INTO the ground so blades never float.
		var pos: Vector3 = (sample["pos"] as Vector3) + dir * 0.055
		var up: Vector3 = -dir

		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward)

		basis = basis.rotated(up, rng.randf_range(0.0, TAU))
		var scale_factor: float = rng.randf_range(0.92, 1.48)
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
		const ATLAS_PATH: String = "res://assets/textures/binbun_grass/grass_basic_atlas.png"
		if ResourceLoader.exists(ATLAS_PATH):
			var atlas_tex: Texture2D = load(ATLAS_PATH) as Texture2D
			if atlas_tex != null:
				mat.set_shader_parameter("shape_atlas", atlas_tex)
				mat.set_shader_parameter("use_atlas", true)
		material_override = mat


func _build_tuft_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 5 curved 2-segment quads with UVs for the Binbun 2x2 hand-drawn grass blade atlas.
	var half_w: float = blade_width * 0.5
	var blade_count: int = 5
	var ring_radius: float = 0.20

	for i: int in range(blade_count):
		var angle: float = (float(i) / float(blade_count)) * TAU + float(i % 2) * 0.18
		var rot: Basis = Basis(Vector3.UP, angle)
		var g_var: float = float(i) / float(maxi(blade_count - 1, 1))
		var tile_var: float = float(i % 4) / 3.0
		var h_var: float = blade_height * (0.84 + 0.16 * float((i * 3) % 4) / 3.0)
		var mid_h: float = h_var * 0.52
		var mid_w: float = half_w * 0.92
		var top_w: float = half_w * 0.78
		var lean_mid: float = 0.08 + 0.03 * float(i % 2)
		var lean_tip: float = 0.22 + 0.05 * float((i + 1) % 2)
		var offset: Vector3 = rot * Vector3(0.0, 0.0, ring_radius * (0.65 + 0.35 * float(i % 2)))

		var b0: Vector3 = offset + rot * Vector3(-half_w, 0.0, 0.0)
		var b1: Vector3 = offset + rot * Vector3(half_w, 0.0, 0.0)
		var m0: Vector3 = offset + rot * Vector3(-mid_w, mid_h, lean_mid)
		var m1: Vector3 = offset + rot * Vector3(mid_w, mid_h, lean_mid)
		var t0: Vector3 = offset + rot * Vector3(-top_w, h_var, lean_tip)
		var t1: Vector3 = offset + rot * Vector3(top_w, h_var, lean_tip)

		var c_root: Color = Color(0.0, g_var, tile_var, 1.0)
		var c_mid: Color = Color(0.52, g_var, tile_var, 1.0)
		var c_tip: Color = Color(1.0, g_var, tile_var, 1.0)

		# Lower quad (UV.y = 1.0 at root -> 0.48 at mid)
		st.set_normal(Vector3.UP)
		st.set_color(c_root)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(b0)
		st.set_normal(Vector3.UP)
		st.set_color(c_root)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(b1)
		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(1.0, 0.48))
		st.add_vertex(m1)

		st.set_normal(Vector3.UP)
		st.set_color(c_root)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(b0)
		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(1.0, 0.48))
		st.add_vertex(m1)
		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(0.0, 0.48))
		st.add_vertex(m0)

		# Upper quad (UV.y = 0.48 at mid -> 0.0 at tip for Binbun blade atlas alpha)
		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(0.0, 0.48))
		st.add_vertex(m0)
		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(1.0, 0.48))
		st.add_vertex(m1)
		st.set_normal(Vector3.UP)
		st.set_color(c_tip)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(t1)

		st.set_normal(Vector3.UP)
		st.set_color(c_mid)
		st.set_uv(Vector2(0.0, 0.48))
		st.add_vertex(m0)
		st.set_normal(Vector3.UP)
		st.set_color(c_tip)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(t1)
		st.set_normal(Vector3.UP)
		st.set_color(c_tip)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(t0)

	return st.commit()
