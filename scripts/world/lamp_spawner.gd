class_name LampSpawner
extends Node3D

@export var hollow_sphere_path: NodePath
@export var building_spawner_path: NodePath
@export var shooter_props_path: NodePath
@export var geyser_spawner_path: NodePath
@export var create_colliders: bool = true

const LAMP_SINGLE_GLB: String = "res://assets/models/blender/street_lamppost_single.glb"
const LAMP_DOUBLE_GLB: String = "res://assets/models/blender/street_lamppost_double.glb"

var _hollow_sphere: HollowSphere = null
var _building_spawner: BuildingSpawner = null
var _shooter_props: ShooterPropSpawner = null
var _geyser_spawner: GravityGeyserSpawner = null
var _fixtures_root: Node3D = null
var _colliders_body: StaticBody3D = null
var _lamp_count: int = 0
var _street_lamp_positions: Array[Vector3] = []
var _lamp_records: Array[Dictionary] = []
var _is_night_active: bool = false
var _low_power_mode: bool = false
var _spawned: bool = false

var _mm_single_xfs: Array[Transform3D] = []
var _mm_double_xfs: Array[Transform3D] = []
var _mm_lantern_xfs: Array[Transform3D] = []
var _mm_bulb_xfs: Array[Transform3D] = []
var _mm_halo_xfs: Array[Transform3D] = []

static var _lamp_mesh_cache: Dictionary = {}


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if not building_spawner_path.is_empty():
		_building_spawner = get_node_or_null(building_spawner_path) as BuildingSpawner
	if not shooter_props_path.is_empty():
		_shooter_props = get_node_or_null(shooter_props_path) as ShooterPropSpawner
	if not geyser_spawner_path.is_empty():
		_geyser_spawner = get_node_or_null(geyser_spawner_path) as GravityGeyserSpawner

	if _hollow_sphere == null:
		push_warning("LampSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return

	_fixtures_root = Node3D.new()
	_fixtures_root.name = "NightFixtures"
	_fixtures_root.visible = false
	add_child(_fixtures_root)

	if create_colliders:
		_colliders_body = StaticBody3D.new()
		_colliders_body.name = "LampPostColliders"
		_colliders_body.collision_layer = 2
		_colliders_body.collision_mask = 0
		add_child(_colliders_body)

	# Defer so BuildingSpawner, ShooterPropSpawner, and GravityGeyserSpawner finish placing anchors.
	call_deferred("_populate_deferred")


func get_lamp_count() -> int:
	return _lamp_count


func get_lamp_positions() -> Array[Vector3]:
	return _street_lamp_positions


func get_lamp_records() -> Array[Dictionary]:
	return _lamp_records


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


func rebuild_lamps() -> void:
	if _fixtures_root != null:
		for c: Node in _fixtures_root.get_children():
			c.queue_free()
	if _colliders_body != null:
		for c: Node in _colliders_body.get_children():
			c.queue_free()
	_lamp_count = 0
	_street_lamp_positions.clear()
	_lamp_records.clear()
	_mm_single_xfs.clear()
	_mm_double_xfs.clear()
	_mm_lantern_xfs.clear()
	_mm_bulb_xfs.clear()
	_mm_halo_xfs.clear()
	_spawned = false
	if _hollow_sphere != null:
		call_deferred("_populate_deferred")


func set_night_mode(is_night: bool) -> void:
	_is_night_active = is_night
	if _fixtures_root != null:
		_fixtures_root.visible = is_night
		_fixtures_root.process_mode = Node.PROCESS_MODE_INHERIT if is_night else Node.PROCESS_MODE_DISABLED
	if _colliders_body != null:
		_colliders_body.process_mode = Node.PROCESS_MODE_INHERIT if is_night else Node.PROCESS_MODE_DISABLED
		for c: Node in _colliders_body.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).disabled = not is_night


func _populate_deferred() -> void:
	if _spawned or _hollow_sphere == null:
		return
	_spawned = true

	var single_packed: PackedScene = load(LAMP_SINGLE_GLB) as PackedScene if ResourceLoader.exists(LAMP_SINGLE_GLB) else null
	var double_packed: PackedScene = load(LAMP_DOUBLE_GLB) as PackedScene if ResourceLoader.exists(LAMP_DOUBLE_GLB) else null

	var geyser_positions: Array[Vector3] = []
	if _geyser_spawner != null:
		geyser_positions = _geyser_spawner.get_geyser_positions()

	var halo_mesh: SphereMesh = SphereMesh.new()
	halo_mesh.radius = 0.36
	halo_mesh.height = 0.72
	halo_mesh.radial_segments = 10
	halo_mesh.rings = 6

	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.albedo_color = Color(1.0, 0.78, 0.40, 0.13)

	var bulb_mesh: SphereMesh = SphereMesh.new()
	bulb_mesh.radius = 0.16
	bulb_mesh.height = 0.32
	bulb_mesh.radial_segments = 8
	bulb_mesh.rings = 5

	var bulb_mat: StandardMaterial3D = StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.albedo_color = Color(1.5, 1.12, 0.56, 1.0)

	var pole_col_shape: CylinderShape3D = CylinderShape3D.new()
	pole_col_shape.radius = 0.14
	pole_col_shape.height = 3.5

	var placed_dirs: Array[Vector3] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2917 if _get_map_index() == 1 else 977

	# 1. Street lamp posts flanking building entrances (round-robin across all buildings so every building is lit).
	var max_building_lamps: int = 36
	if _building_spawner != null:
		var anchors: Array[Dictionary] = _building_spawner.get_entrance_lamp_anchors()
		var by_bld: Dictionary = {}
		var bld_order: Array[int] = []
		for rec: Dictionary in anchors:
			var b_id: int = int(rec.get("building_idx", 0))
			if not by_bld.has(b_id):
				by_bld[b_id] = []
				bld_order.append(b_id)
			(by_bld[b_id] as Array).append(rec)
		var b_lamp_i: int = 0
		var round_idx: int = 0
		var any_added: bool = true
		while b_lamp_i < max_building_lamps and any_added:
			any_added = false
			for b_id: int in bld_order:
				if b_lamp_i >= max_building_lamps:
					break
				var list_a: Array = by_bld[b_id] as Array
				if round_idx >= list_a.size():
					continue
				any_added = true
				var rec: Dictionary = list_a[round_idx] as Dictionary
				var dir: Vector3 = (rec["dir"] as Vector3).normalized()
				var pos: Vector3 = _hollow_sphere.get_exact_surface_hit(dir)["pos"] as Vector3
				if _is_too_close_to_list(pos, geyser_positions, 3.6):
					continue
				if _is_dir_too_close(dir, placed_dirs, 0.044):
					continue
				var use_double: bool = (b_lamp_i % 3 == 0) and double_packed != null
				var packed: PackedScene = double_packed if use_double else single_packed
				var xf: Transform3D = _compute_lamp_xf(dir, rec.get("face_dir", Vector3.ZERO) as Vector3)
				_spawn_fixture(
					"BuildingLamp_%d" % b_lamp_i,
					xf,
					packed,
					4.1,
					true,
					use_double,
					bulb_mesh,
					bulb_mat,
					halo_mesh,
					halo_mat,
					pole_col_shape
				)
				placed_dirs.append(dir)
				b_lamp_i += 1
			round_idx += 1

	# 2. Street lamp posts near jump pads (offset safely 4.4 m away so ramps stay 100% clear).
	var pad_idx: int = 0
	for g_pos: Vector3 in geyser_positions:
		if pad_idx >= 10:
			break
		var g_dir: Vector3 = g_pos.normalized()
		var up_n: Vector3 = -g_dir
		var ref_a: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var side: Vector3 = ref_a.cross(up_n).normalized()
		var ang: float = rng.randf_range(0.0, TAU)
		var offset_dir: Vector3 = side.rotated(up_n, ang)
		var cand_pos: Vector3 = g_pos + offset_dir * 4.4
		var cand_dir: Vector3 = cand_pos.normalized()
		if _hollow_sphere.is_underwater_at(cand_dir, 0.25):
			continue
		var surf_pos: Vector3 = _hollow_sphere.get_exact_surface_hit(cand_dir)["pos"] as Vector3
		if _is_too_close_to_list(surf_pos, geyser_positions, 3.6):
			continue
		if _is_dir_too_close(cand_dir, placed_dirs, 0.10):
			continue
		var use_double: bool = (pad_idx % 2 == 0) and double_packed != null
		var xf: Transform3D = _compute_lamp_xf(cand_dir, g_pos - surf_pos)
		_spawn_fixture(
			"GeyserLamp_%d" % pad_idx,
			xf,
			double_packed if use_double else single_packed,
			4.0,
			true,
			use_double,
			bulb_mesh,
			bulb_mat,
			halo_mesh,
			halo_mat,
			pole_col_shape
		)
		placed_dirs.append(cand_dir)
		pad_idx += 1

	# 3. Street lamp posts lining the edges of main lunar avenues / trails (clear of roadways & doors).
	var avenue_lamps: int = 0
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	var bld_positions: Array[Vector3] = _building_spawner.get_building_positions() if _building_spawner != null else []
	for ti: int in range(900):
		if avenue_lamps >= 18:
			break
		var yy: float = 1.0 - (float(ti) / 899.0) * 2.0
		var rr: float = sqrt(maxf(0.0, 1.0 - yy * yy))
		var theta: float = golden_angle * float(ti) + 0.37
		var t_dir: Vector3 = Vector3(cos(theta) * rr, yy, sin(theta) * rr).normalized()
		var t_mask: float = _hollow_sphere.get_trail_mask_at(t_dir)
		if t_mask < 0.36 or t_mask > 0.78:
			continue
		if _hollow_sphere.is_underwater_at(t_dir, 0.30):
			continue
		var hit_t: Dictionary = _hollow_sphere.get_exact_surface_hit(t_dir)
		if float(hit_t["slope_deg"]) > 20.0:
			continue
		var t_pos: Vector3 = hit_t["pos"] as Vector3
		if _is_too_close_to_list(t_pos, bld_positions, 9.5):
			continue
		if _is_too_close_to_list(t_pos, geyser_positions, 4.2):
			continue
		if _is_dir_too_close(t_dir, placed_dirs, 0.215):
			continue
		var use_double_t: bool = (avenue_lamps % 3 == 0) and double_packed != null
		var xf_t: Transform3D = _compute_lamp_xf(t_dir, Vector3.ZERO)
		_spawn_fixture(
			"AvenueLamp_%d" % avenue_lamps,
			xf_t,
			double_packed if use_double_t else single_packed,
			4.2,
			true,
			use_double_t,
			bulb_mesh,
			bulb_mat,
			halo_mesh,
			halo_mat,
			pole_col_shape
		)
		placed_dirs.append(t_dir)
		avenue_lamps += 1

	# 4. Warm lamp posts near weapon pickup pedestals (clear 3.6 m offset).
	if _shooter_props != null:
		var wp_list: Array[Vector3] = _shooter_props.get_weapon_pad_positions()
		var wp_idx: int = 0
		for wp_pos: Vector3 in wp_list:
			if wp_idx >= 6:
				break
			var wp_dir: Vector3 = wp_pos.normalized()
			var up_w: Vector3 = -wp_dir
			var ref_w: Vector3 = Vector3.FORWARD if absf(up_w.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
			var side_w: Vector3 = ref_w.cross(up_w).normalized().rotated(up_w, rng.randf_range(0.0, TAU))
			var cand_wp_dir: Vector3 = (wp_pos + side_w * 3.6).normalized()
			if _hollow_sphere.is_underwater_at(cand_wp_dir, 0.25):
				continue
			var wp_surf: Vector3 = _hollow_sphere.get_exact_surface_hit(cand_wp_dir)["pos"] as Vector3
			if _is_too_close_to_list(wp_surf, geyser_positions, 3.8):
				continue
			if _is_dir_too_close(cand_wp_dir, placed_dirs, 0.12):
				continue
			var xf_wp: Transform3D = _compute_lamp_xf(cand_wp_dir, wp_pos - wp_surf)
			_spawn_fixture(
				"WeaponLamp_%d" % wp_idx,
				xf_wp,
				single_packed,
				3.85,
				true,
				false,
				bulb_mesh,
				bulb_mat,
				halo_mesh,
				halo_mat,
				pole_col_shape
			)
			placed_dirs.append(cand_wp_dir)
			wp_idx += 1

	_commit_lamp_multimesh("MM_StreetSingle", _extract_lamp_mesh(LAMP_SINGLE_GLB, single_packed, 4.1, bulb_mat), _mm_single_xfs, 5.0)
	_commit_lamp_multimesh("MM_StreetDouble", _extract_lamp_mesh(LAMP_DOUBLE_GLB, double_packed, 4.1, bulb_mat), _mm_double_xfs, 5.0)
	var bulb_mm_mesh: SphereMesh = bulb_mesh.duplicate() as SphereMesh
	bulb_mm_mesh.material = bulb_mat
	_commit_lamp_multimesh("MM_LampBulbs", bulb_mm_mesh, _mm_bulb_xfs, 1.0)
	var halo_mm_mesh: SphereMesh = halo_mesh.duplicate() as SphereMesh
	halo_mm_mesh.material = halo_mat
	_commit_lamp_multimesh("MM_LampHalos", halo_mm_mesh, _mm_halo_xfs, 1.5)

	set_night_mode(_is_night_active)


func _compute_lamp_xf(dir: Vector3, face_dir: Vector3) -> Transform3D:
	var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
	var surf_pos: Vector3 = hit["pos"] as Vector3
	var up_n: Vector3 = -dir
	var fwd: Vector3 = face_dir - up_n * face_dir.dot(up_n)
	if fwd.length_squared() < 0.001:
		var ref_a: Vector3 = Vector3.FORWARD if absf(up_n.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		fwd = ref_a.cross(up_n).normalized()
	else:
		fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(up_n).normalized()
	return Transform3D(Basis(right, up_n, -fwd).orthonormalized(), surf_pos - up_n * 0.08)


func _spawn_fixture(
	node_name: String,
	xf: Transform3D,
	_packed: PackedScene,
	_target_h: float,
	is_street_post: bool,
	is_double: bool,
	_bulb_mesh: SphereMesh,
	_bulb_mat: Material,
	_halo_mesh: SphereMesh,
	_halo_mat: Material,
	pole_col_shape: CylinderShape3D
) -> void:
	# Batch visual pole/bulb/halo geometry into shared MultiMeshInstance3D (saves ~210 Draw Calls on Night Map!).
	if is_street_post and is_double:
		_mm_double_xfs.append(xf)
	elif is_street_post:
		_mm_single_xfs.append(xf)
	else:
		_mm_lantern_xfs.append(xf)

	var bulb_offsets: Array[Vector3] = []
	if is_street_post and is_double:
		bulb_offsets.append(Vector3(-0.84, 3.60, 0.0))
		bulb_offsets.append(Vector3(0.84, 3.60, 0.0))
	elif is_street_post:
		bulb_offsets.append(Vector3(0.0, 3.56, -0.82))
	else:
		bulb_offsets.append(Vector3(0.0, 0.30, 0.0))

	var b_sc: float = 0.9 if is_street_post else 0.52
	var h_sc: float = 1.15 if is_street_post else 0.58
	for boff: Vector3 in bulb_offsets:
		_mm_bulb_xfs.append(xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * b_sc), boff))
		_mm_halo_xfs.append(xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * h_sc), boff))

	# Non-shadowed warm OmniLight3D with tighter distance fade for high laptop / 4K FPS.
	var omni: OmniLight3D = OmniLight3D.new()
	omni.name = node_name + "_Light"
	omni.light_color = Color(1.0, 0.78, 0.44)
	omni.light_energy = 2.90 if is_street_post else 1.85
	omni.omni_range = 17.5 if is_street_post else 9.5
	omni.omni_attenuation = 1.05
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = 22.0 if _low_power_mode else 68.0
	omni.distance_fade_length = 8.0 if _low_power_mode else 24.0
	omni.position = xf * (Vector3(0.0, 3.45, 0.0) if is_street_post else Vector3(0.0, 0.55, 0.0))
	_fixtures_root.add_child(omni)

	_street_lamp_positions.append(xf.origin)
	_lamp_records.append({
		"name": node_name,
		"pos": xf.origin,
		"dir": xf.origin.normalized(),
		"is_street_post": is_street_post,
	})
	_lamp_count += 1

	if is_street_post and _colliders_body != null and pole_col_shape != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = pole_col_shape
		col.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.75, 0.0))
		_colliders_body.add_child(col)


func set_low_power_mode(enabled: bool) -> void:
	_low_power_mode = enabled
	if _fixtures_root == null:
		return
	var f_begin: float = 22.0 if enabled else 68.0
	var f_len: float = 8.0 if enabled else 24.0
	for ch: Node in _fixtures_root.get_children():
		if ch is OmniLight3D:
			var om: OmniLight3D = ch as OmniLight3D
			om.distance_fade_enabled = true
			om.distance_fade_begin = f_begin
			om.distance_fade_length = f_len


func _commit_lamp_multimesh(mm_name: String, mesh: Mesh, xforms: Array[Transform3D], pad: float) -> void:
	if mesh == null or xforms.is_empty():
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	var aabb: AABB = AABB(xforms[0].origin, Vector3.ZERO)
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		aabb = aabb.expand(xforms[i].origin)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = mm_name
	mmi.multimesh = mm
	mmi.custom_aabb = aabb.grow(pad)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 0.0
	_fixtures_root.add_child(mmi)


func _extract_lamp_mesh(key: String, packed: PackedScene, target_h: float, bulb_mat: Material) -> ArrayMesh:
	if _lamp_mesh_cache.has(key):
		return _lamp_mesh_cache[key] as ArrayMesh
	if packed == null:
		return null
	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return null
	var raw_aabb: AABB = _compute_aabb(temp)
	var sc: float = target_h / maxf(raw_aabb.size.y, 0.1)
	var root_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), Vector3(0.0, -raw_aabb.position.y * sc, 0.0))
	var toon_sh: Shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH) else null
	var lamp_mat_cache: Dictionary = {}
	var batches: Dictionary = {}
	var stack: Array[Node] = [temp]
	while not stack.is_empty():
		var cur_n: Node = stack.pop_back()
		if cur_n is MeshInstance3D:
			var mi: MeshInstance3D = cur_n as MeshInstance3D
			if mi.mesh != null:
				var rel_xf: Transform3D = Transform3D.IDENTITY
				var walk: Node = mi
				while walk != null and walk != temp:
					if walk is Node3D:
						rel_xf = (walk as Node3D).transform * rel_xf
					walk = walk.get_parent()
				var nm: String = mi.name.to_lower()
				var is_bulb: bool = nm.contains("bulb") or nm.contains("glasscore") or nm.contains("glow")
				for s: int in range(mi.mesh.get_surface_count()):
					var raw_mat: Material = mi.get_active_material(s)
					var mat: Material = bulb_mat if is_bulb else ToonMaterialHelper.create_toon_material(
						toon_sh,
						raw_mat,
						lamp_mat_cache,
						"lamp|" + key + "|" + nm + "|" + str(s),
						Color.WHITE,
						Color(0.18, 0.28, 0.46, 1.0),
						Color(0.95, 0.88, 0.70, 1.0),
						0.18,
						3.0,
						null,
						0.0,
						false,
						0.0,
						0.18
					)
					var m_key: int = mat.get_instance_id() if mat != null else 0
					if not batches.has(m_key):
						var st_new: SurfaceTool = SurfaceTool.new()
						st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
						batches[m_key] = {"st": st_new, "mat": mat}
					(batches[m_key]["st"] as SurfaceTool).append_from(mi.mesh, s, root_xf * rel_xf)
		for ch: Node in cur_n.get_children():
			stack.append(ch)
	var am: ArrayMesh = ArrayMesh.new()
	for mk_v: Variant in batches.keys():
		var rec: Dictionary = batches[mk_v] as Dictionary
		var s_idx: int = am.get_surface_count()
		(rec["st"] as SurfaceTool).commit(am)
		var mat_o: Material = rec["mat"] as Material
		if mat_o != null and s_idx < am.get_surface_count():
			am.surface_set_material(s_idx, mat_o)
	temp.free()
	if am.get_surface_count() == 0:
		return null
	_lamp_mesh_cache[key] = am
	return am


func _configure_lamp_meshes(node: Node, bulb_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 0.0
		var nm: String = mi.name.to_lower()
		if nm.contains("bulb") or nm.contains("glasscore") or nm.contains("glow"):
			mi.material_override = bulb_mat
	for c: Node in node.get_children():
		_configure_lamp_meshes(c, bulb_mat)


func _compute_aabb(root: Node3D) -> AABB:
	var has_b: bool = false
	var combined: AABB = AABB()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur_n: Node = stack.pop_back()
		if cur_n is MeshInstance3D:
			var mi: MeshInstance3D = cur_n as MeshInstance3D
			if mi.mesh != null:
				var xf: Transform3D = Transform3D.IDENTITY
				var walk: Node = mi
				while walk != null and walk != root:
					if walk is Node3D:
						xf = (walk as Node3D).transform * xf
					walk = walk.get_parent()
				var box: AABB = xf * mi.get_aabb()
				if not has_b:
					combined = box
					has_b = true
				else:
					combined = combined.merge(box)
		for ch: Node in cur_n.get_children():
			stack.append(ch)
	if not has_b:
		return AABB(Vector3(-0.2, 0.0, -0.2), Vector3(0.4, 1.0, 0.4))
	return combined


func _is_too_close_to_list(pos: Vector3, list: Array[Vector3], min_d: float) -> bool:
	var min_sq: float = min_d * min_d
	for other: Vector3 in list:
		if pos.distance_squared_to(other) < min_sq:
			return true
	return false


func _is_dir_too_close(dir: Vector3, dirs: Array[Vector3], min_d: float) -> bool:
	var min_sq: float = min_d * min_d
	for other: Vector3 in dirs:
		if dir.distance_squared_to(other) < min_sq:
			return true
	return false
