class_name GrassScatter
extends MultiMeshInstance3D

const GRASS_CARD_GLB: String = "res://assets/models/blender/binbun_grass_quad.glb"
const ATLAS_PATH: String = "res://assets/textures/binbun_grass/grass_basic_atlas.png"

@export var hollow_sphere_path: NodePath
@export var grass_count: int = 140000
@export var tuft_width: float = 1.04
@export var tuft_height: float = 0.78
@export var scatter_seed: int = 101

var _total_placed: int = 0
var _density_ratio: float = 1.0
var _populated: bool = false


func set_density_scale(ratio: float) -> void:
	_density_ratio = clampf(ratio, 0.0, 1.0)
	if multimesh != null and _total_placed > 0:
		multimesh.visible_instance_count = clampi(int(float(_total_placed) * _density_ratio), 0, _total_placed)


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("GrassScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	# Defer so GravityGeyserSpawner finishes placing launch pads before grass checks clearance.
	call_deferred("_populate", hollow_sphere)


func _populate(hollow_sphere: HollowSphere) -> void:
	if _populated:
		return
	_populated = true

	var faces: Array[Vector3i] = hollow_sphere.get_oriented_faces()
	var verts: PackedVector3Array = hollow_sphere.get_displaced_verts()
	var v_arid: PackedFloat32Array = hollow_sphere.get_vertex_arid()
	var v_wet: PackedFloat32Array = hollow_sphere.get_vertex_wetness()

	if faces.is_empty() or verts.is_empty() or v_arid.size() != verts.size() or v_wet.size() != verts.size():
		push_warning("GrassScatter: HollowSphere triangle buffers unavailable.")
		return

	# Collect fertile meadow triangles only (exclude pure arid soil, wet shores/lakebeds, and steep cliffs).
	var fertile_faces: PackedInt32Array = PackedInt32Array()
	var face_weights: PackedFloat32Array = PackedFloat32Array()
	var total_area: float = 0.0
	for fi: int in range(faces.size()):
		var f: Vector3i = faces[fi]
		var min_arid: float = minf(v_arid[f.x], minf(v_arid[f.y], v_arid[f.z]))
		if min_arid >= 0.28:
			continue
		var max_wet: float = maxf(v_wet[f.x], maxf(v_wet[f.y], v_wet[f.z]))
		if max_wet >= 0.30:
			continue
		var p0: Vector3 = verts[f.x]
		var p1: Vector3 = verts[f.y]
		var p2: Vector3 = verts[f.z]
		var cross_v: Vector3 = (p2 - p0).cross(p1 - p0)
		var area2: float = cross_v.length()
		if area2 < 0.0001:
			continue
		var tri_n: Vector3 = cross_v / area2
		var centroid: Vector3 = (p0 + p1 + p2) * (1.0 / 3.0)
		var radial_up: Vector3 = -centroid.normalized()
		if tri_n.dot(radial_up) < 0.0:
			tri_n = -tri_n
		var slope: float = 1.0 - clampf(tri_n.dot(radial_up), 0.0, 1.0)
		if slope >= 0.16:
			continue
		total_area += area2
		fertile_faces.append(fi)
		face_weights.append(total_area)

	if fertile_faces.is_empty() or total_area <= 0.0:
		push_warning("GrassScatter: No fertile triangles found!")
		return

	# Keep metallic gravity geyser pads and enterable building interiors free of grass tufts.
	var geyser_positions: Array[Vector3] = []
	var gs_node: Node = get_parent().get_node_or_null("GravityGeyserSpawner") if get_parent() != null else null
	if gs_node != null and gs_node.has_method("get_geyser_positions"):
		var raw_pos: Variant = gs_node.call("get_geyser_positions")
		if raw_pos is Array:
			for item: Variant in (raw_pos as Array):
				if item is Vector3:
					geyser_positions.append(item as Vector3)

	var building_footprints: Array[Dictionary] = []
	var bs_node: Node = get_parent().get_node_or_null("BuildingSpawner") if get_parent() != null else null
	if bs_node != null and bs_node.has_method("get_building_footprints"):
		var raw_fp: Variant = bs_node.call("get_building_footprints")
		if raw_fp is Array:
			for item: Variant in (raw_fp as Array):
				if item is Dictionary:
					building_footprints.append(item as Dictionary)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _load_or_build_grass_card()
	mm.instance_count = grass_count

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = scatter_seed
	var placed: int = 0
	var max_attempts: int = int(float(grass_count) * 1.9)
	var num_fertile: int = fertile_faces.size()
	var geyser_clear_sq: float = 2.05 * 2.05

	for _attempt: int in range(max_attempts):
		if placed >= grass_count:
			break

		# Area-weighted triangle selection (binary search over cumulative area).
		var target_w: float = rng.randf() * total_area
		var lo: int = 0
		var hi: int = num_fertile - 1
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if face_weights[mid] < target_w:
				lo = mid + 1
			else:
				hi = mid
		var f: Vector3i = faces[fertile_faces[lo]]

		# Uniform barycentric sample on real displaced sphere triangle.
		var r1: float = sqrt(rng.randf())
		var r2: float = rng.randf()
		var u: float = 1.0 - r1
		var v: float = r1 * (1.0 - r2)
		var w: float = r1 * r2

		var arid: float = u * v_arid[f.x] + v * v_arid[f.y] + w * v_arid[f.z]
		if arid >= 0.24:
			continue
		var wet: float = u * v_wet[f.x] + v * v_wet[f.y] + w * v_wet[f.z]
		if wet >= 0.18:
			continue

		var pos_on_tri: Vector3 = u * verts[f.x] + v * verts[f.y] + w * verts[f.z]
		var skip_clear: bool = false
		for gp: Vector3 in geyser_positions:
			if pos_on_tri.distance_squared_to(gp) < geyser_clear_sq:
				skip_clear = true
				break
		if not skip_clear:
			for bf: Dictionary in building_footprints:
				var bpos: Vector3 = bf["pos"] as Vector3
				var brad: float = float(bf["radius"]) + 0.55
				if pos_on_tri.distance_squared_to(bpos) < brad * brad:
					skip_clear = true
					break
		if skip_clear:
			continue

		var dir: Vector3 = pos_on_tri.normalized()
		# Double-check exact noise mask at point so no grass ever leaks into arid soil.
		if hollow_sphere.get_arid_mask_at(dir) >= 0.25:
			continue

		var up: Vector3 = -dir
		var pos: Vector3 = pos_on_tri + dir * 0.035

		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward)

		var edge_taper: float = 1.0
		if arid > 0.12:
			edge_taper = lerpf(1.0, 0.46, (arid - 0.12) / 0.12)
		var scale_factor: float = rng.randf_range(0.84, 1.28) * edge_taper
		basis = basis.scaled(Vector3(scale_factor, scale_factor, scale_factor))

		mm.set_instance_transform(placed, Transform3D(basis, pos))
		placed += 1

	_total_placed = placed
	mm.visible_instance_count = clampi(int(float(placed) * _density_ratio), 0, placed)
	multimesh = mm
	custom_aabb = AABB(Vector3(-90.0, -90.0, -90.0), Vector3(180.0, 180.0, 180.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var shader: Shader = load("res://shaders/grass_wind.gdshader") as Shader
	if shader != null:
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = shader
		if ResourceLoader.exists(ATLAS_PATH):
			var atlas_tex: Texture2D = load(ATLAS_PATH) as Texture2D
			if atlas_tex != null:
				mat.set_shader_parameter("shape_atlas", atlas_tex)
				mat.set_shader_parameter("use_atlas", true)
		material_override = mat


func _load_or_build_grass_card() -> ArrayMesh:
	if ResourceLoader.exists(GRASS_CARD_GLB):
		var packed: PackedScene = load(GRASS_CARD_GLB) as PackedScene
		if packed != null:
			var inst: Node = packed.instantiate()
			var mi: MeshInstance3D = _find_first_mesh_instance(inst)
			if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var arrays: Array = mi.mesh.surface_get_arrays(0)
				if not arrays.is_empty() and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
					var scaled_verts: PackedVector3Array = PackedVector3Array()
					scaled_verts.resize(src_verts.size())
					for i: int in range(src_verts.size()):
						var v: Vector3 = src_verts[i]
						scaled_verts[i] = Vector3(v.x * tuft_width, v.y * tuft_height, v.z * tuft_width)
					arrays[Mesh.ARRAY_VERTEX] = scaled_verts
					var scaled_mesh: ArrayMesh = ArrayMesh.new()
					scaled_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
					inst.free()
					return scaled_mesh
			inst.free()

	return _build_fallback_grass_card()


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for c: Node in node.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(c)
		if found != null:
			return found
	return null


func _build_fallback_grass_card() -> ArrayMesh:
	# 1x2 curved quad (4 triangles) matching Binbun 2x2 atlas UV convention (root UV.y=1, tip UV.y=0).
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = tuft_width * 0.5
	var mh: float = tuft_height * 0.5
	var curve_mid: float = 0.015 * tuft_width
	var curve_top: float = 0.06 * tuft_width

	var v_b0: Vector3 = Vector3(-hw, 0.0, 0.0)
	var v_b1: Vector3 = Vector3(hw, 0.0, 0.0)
	var v_m0: Vector3 = Vector3(-hw, mh, curve_mid)
	var v_m1: Vector3 = Vector3(hw, mh, curve_mid)
	var v_t0: Vector3 = Vector3(-hw, tuft_height, curve_top)
	var v_t1: Vector3 = Vector3(hw, tuft_height, curve_top)

	var verts: Array[Vector3] = [
		v_b0, v_b1, v_m1, v_b0, v_m1, v_m0,
		v_m0, v_m1, v_t1, v_m0, v_t1, v_t0,
	]
	var uvs: Array[Vector2] = [
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.5),
		Vector2(0.0, 1.0), Vector2(1.0, 0.5), Vector2(0.0, 0.5),
		Vector2(0.0, 0.5), Vector2(1.0, 0.5), Vector2(1.0, 0.0),
		Vector2(0.0, 0.5), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	]
	for i: int in range(verts.size()):
		st.set_normal(Vector3.UP)
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])
	return st.commit()
