class_name GrassScatter
extends MultiMeshInstance3D

const GRASS_CARD_GLB: String = "res://assets/models/blender/binbun_grass_quad.glb"
const ATLAS_PATH: String = "res://assets/textures/binbun_grass/grass_basic_atlas.png"
const CHUNK_COUNT: int = 24

@export var hollow_sphere_path: NodePath
@export var grass_count: int = 64000
@export var tuft_width: float = 1.32
@export var tuft_height: float = 0.84
@export var scatter_seed: int = 101

var _chunks: Array[MultiMeshInstance3D] = []
var _chunk_counts: PackedInt32Array = PackedInt32Array()
var _density_ratio: float = 1.0
var _view_dist_scale: float = 1.0
var _shared_mat: ShaderMaterial = null
var _populated: bool = false


func set_density_scale(ratio: float) -> void:
	_density_ratio = clampf(ratio, 0.0, 1.0)
	for i: int in range(_chunks.size()):
		var ci: MultiMeshInstance3D = _chunks[i]
		if is_instance_valid(ci) and ci.multimesh != null:
			var cnt: int = _chunk_counts[i]
			ci.multimesh.visible_instance_count = clampi(int(float(cnt) * _density_ratio), 0, cnt)


func set_view_distance_scale(ratio: float) -> void:
	_view_dist_scale = clampf(ratio, 0.4, 1.2)
	if _shared_mat != null:
		_shared_mat.set_shader_parameter("fade_dist_scale", _view_dist_scale)
	for ci: MultiMeshInstance3D in _chunks:
		if is_instance_valid(ci):
			ci.visibility_range_end = 115.0 * _view_dist_scale


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


func rebuild_grass() -> void:
	for c: Node in get_children():
		c.queue_free()
	_chunks.clear()
	_chunk_counts.clear()
	_populated = false
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere != null:
		call_deferred("_populate", hollow_sphere)


func _ready() -> void:
	var hollow_sphere: HollowSphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if hollow_sphere == null:
		push_warning("GrassScatter: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	# Defer so GravityGeyserSpawner and BuildingSpawner finish registering clearance before grass scatters.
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

	var weapon_pad_positions: Array[Vector3] = []
	var sp_node: Node = get_parent().get_node_or_null("ShooterPropSpawner") if get_parent() != null else null
	if sp_node != null and sp_node.has_method("get_weapon_pad_positions"):
		var raw_wp: Variant = sp_node.call("get_weapon_pad_positions")
		if raw_wp is Array:
			for item: Variant in (raw_wp as Array):
				if item is Vector3:
					weapon_pad_positions.append(item as Vector3)

	# Prepare 24 spatial cube-sphere quadrant buckets (6 faces x 2x2) for tight hardware frustum culling.
	var chunk_xforms: Array = []
	var chunk_custom: Array = []
	var chunk_has_aabb: PackedByteArray = PackedByteArray()
	var chunk_aabbs: Array[AABB] = []
	chunk_xforms.resize(CHUNK_COUNT)
	chunk_custom.resize(CHUNK_COUNT)
	chunk_has_aabb.resize(CHUNK_COUNT)
	chunk_has_aabb.fill(0)
	chunk_aabbs.resize(CHUNK_COUNT)
	for ci: int in range(CHUNK_COUNT):
		var xf_arr: Array[Transform3D] = []
		var cu_arr: Array[Color] = []
		chunk_xforms[ci] = xf_arr
		chunk_custom[ci] = cu_arr
		chunk_aabbs[ci] = AABB()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = (scatter_seed + 2801) if _get_map_index() == 1 else scatter_seed
	var placed: int = 0
	var max_attempts: int = int(float(grass_count) * 1.9)
	var num_fertile: int = fertile_faces.size()
	var geyser_clear_sq: float = 2.05 * 2.05
	var weapon_pad_clear_sq: float = 2.65 * 2.65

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
		if not skip_clear:
			for wp: Vector3 in weapon_pad_positions:
				if pos_on_tri.distance_squared_to(wp) < weapon_pad_clear_sq:
					skip_clear = true
					break
		if skip_clear:
			continue

		var dir: Vector3 = pos_on_tri.normalized()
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

		# Precompute Binbun meadow noise, highlight pick, and wind phase once on CPU (eliminates 13.4M vertex hashes/frame!).
		var meadow_n: float = _binbun_meadow_noise(pos)
		var rand_pick: float = rng.randf()
		var wind_phase: float = fposmod(pos.dot(Vector3(0.14, 0.1022, 0.1666)), TAU)

		var cid: int = _chunk_index_for_dir(dir)
		(chunk_xforms[cid] as Array[Transform3D]).append(Transform3D(basis, pos))
		(chunk_custom[cid] as Array[Color]).append(Color(meadow_n, rand_pick, wind_phase, 1.0))
		if chunk_has_aabb[cid] == 0:
			chunk_aabbs[cid] = AABB(pos, Vector3.ZERO)
			chunk_has_aabb[cid] = 1
		else:
			chunk_aabbs[cid] = chunk_aabbs[cid].expand(pos)
		placed += 1

	var shared_mesh: ArrayMesh = _load_or_build_grass_card()
	var shared_mat: ShaderMaterial = null
	var shader: Shader = load("res://shaders/grass_wind.gdshader") as Shader
	if shader != null:
		shared_mat = ShaderMaterial.new()
		shared_mat.shader = shader
		if ResourceLoader.exists(ATLAS_PATH):
			var atlas_tex: Texture2D = load(ATLAS_PATH) as Texture2D
			if atlas_tex != null:
				shared_mat.set_shader_parameter("shape_atlas", atlas_tex)
				shared_mat.set_shader_parameter("use_atlas", true)

	multimesh = null
	_chunks.clear()
	_chunk_counts.clear()
	for ci: int in range(CHUNK_COUNT):
		var xf_list: Array[Transform3D] = chunk_xforms[ci] as Array[Transform3D]
		var cu_list: Array[Color] = chunk_custom[ci] as Array[Color]
		var cnt: int = xf_list.size()
		if cnt == 0:
			continue
		var chunk_center: Vector3 = chunk_aabbs[ci].get_center()
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = shared_mesh
		mm.instance_count = cnt
		for j: int in range(cnt):
			var local_xf: Transform3D = xf_list[j]
			local_xf.origin -= chunk_center
			mm.set_instance_transform(j, local_xf)
			mm.set_instance_custom_data(j, cu_list[j])
		mm.visible_instance_count = clampi(int(float(cnt) * _density_ratio), 0, cnt)

		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "GrassChunk_%d" % ci
		mmi.position = chunk_center
		mmi.multimesh = mm
		mmi.custom_aabb = AABB(chunk_aabbs[ci].position - chunk_center, chunk_aabbs[ci].size).grow(1.8)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 115.0 * _view_dist_scale
		if shared_mat != null:
			_shared_mat = shared_mat
			_shared_mat.set_shader_parameter("fade_dist_scale", _view_dist_scale)
			mmi.material_override = shared_mat
		add_child(mmi)
		_chunks.append(mmi)
		_chunk_counts.append(cnt)


func _chunk_index_for_dir(dir: Vector3) -> int:
	var ax: float = absf(dir.x)
	var ay: float = absf(dir.y)
	var az: float = absf(dir.z)
	var face: int = 0
	var u: float = 0.0
	var v: float = 0.0
	if ax >= ay and ax >= az:
		face = 0 if dir.x >= 0.0 else 1
		u = dir.y
		v = dir.z
	elif ay >= ax and ay >= az:
		face = 2 if dir.y >= 0.0 else 3
		u = dir.x
		v = dir.z
	else:
		face = 4 if dir.z >= 0.0 else 5
		u = dir.x
		v = dir.y
	var quad: int = (1 if u >= 0.0 else 0) + (2 if v >= 0.0 else 0)
	return face * 4 + quad


func _hash31(p: Vector3) -> float:
	var px: float = fposmod(p.x * 0.1031, 1.0)
	var py: float = fposmod(p.y * 0.1031, 1.0)
	var pz: float = fposmod(p.z * 0.1031, 1.0)
	var d: float = px * (py + 33.33) + py * (pz + 33.33) + pz * (px + 33.33)
	px += d
	py += d
	pz += d
	return fposmod((px + py) * pz, 1.0)


func _value_noise_3d(p: Vector3) -> float:
	var ix: float = floorf(p.x)
	var iy: float = floorf(p.y)
	var iz: float = floorf(p.z)
	var fx: float = p.x - ix
	var fy: float = p.y - iy
	var fz: float = p.z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	fz = fz * fz * (3.0 - 2.0 * fz)

	var n000: float = _hash31(Vector3(ix, iy, iz))
	var n100: float = _hash31(Vector3(ix + 1.0, iy, iz))
	var n010: float = _hash31(Vector3(ix, iy + 1.0, iz))
	var n110: float = _hash31(Vector3(ix + 1.0, iy + 1.0, iz))
	var n001: float = _hash31(Vector3(ix, iy, iz + 1.0))
	var n101: float = _hash31(Vector3(ix + 1.0, iy, iz + 1.0))
	var n011: float = _hash31(Vector3(ix, iy + 1.0, iz + 1.0))
	var n111: float = _hash31(Vector3(ix + 1.0, iy + 1.0, iz + 1.0))

	var nx00: float = lerpf(n000, n100, fx)
	var nx10: float = lerpf(n010, n110, fx)
	var nx01: float = lerpf(n001, n101, fx)
	var nx11: float = lerpf(n011, n111, fx)
	var nxy0: float = lerpf(nx00, nx10, fy)
	var nxy1: float = lerpf(nx01, nx11, fy)
	return lerpf(nxy0, nxy1, fz)


func _binbun_meadow_noise(p: Vector3) -> float:
	var macro: float = _value_noise_3d(p * 0.048)
	var detail: float = _value_noise_3d(p * 0.13 + Vector3(17.3, 5.1, 11.7))
	return clampf(macro * 0.72 + detail * 0.28, 0.0, 1.0)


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
