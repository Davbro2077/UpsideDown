class_name BuildingSpawner
extends Node3D

@export var hollow_sphere_path: NodePath
@export var building_count: int = 10
@export var scatter_seed: int = 505
@export var create_colliders: bool = true
@export var min_spacing: float = 25.0

const SS_WALL_PATH: String = "res://assets/models/buildings/space_station/wall.glb"
const SS_PILLAR_PATH: String = "res://assets/models/buildings/space_station/wall-pillar.glb"
const SS_FLOOR_PATH: String = "res://assets/models/buildings/space_station/floor.glb"
const SS_FLOOR_DETAIL_PATH: String = "res://assets/models/buildings/space_station/floor-detail.glb"
const SS_CONTAINER_PATH: String = "res://assets/models/buildings/space_station/container.glb"
const SS_BARRIER_PATH: String = "res://assets/models/buildings/space_station/structure-barrier.glb"
const SS_CONSOLE_PATH: String = "res://assets/models/buildings/space_station/computer-system.glb"
const BK_ROOF_PATH: String = "res://assets/models/buildings/building_kit/roof-flat-center.glb"

const WALL_THICK: float = 0.44
const WALL_HEIGHT: float = 4.20
const DOOR_WIDTH: float = 2.80
const DOOR_HEIGHT: float = 3.15
const WIN_WIDTH: float = 3.40
const WIN_SILL_H: float = 1.18
const WIN_TOP_Y: float = 2.65
const FLOOR_TOP_Y: float = 0.28
const PLINTH_DEPTH: float = 2.60

var _hollow_sphere: HollowSphere = null
var _toon_shader: Shader = null
var _mat_cache: Dictionary = {}
var _packed_cache: Dictionary = {}
var _mesh_parts_cache: Dictionary = {}
var _beacon_mat: StandardMaterial3D = null
var _trim_mat: StandardMaterial3D = null
var _beacon_mesh: BoxMesh = null
var _building_footprints: Array[Dictionary] = []
var _building_positions: Array[Vector3] = []
var _spawn_transforms: Array[Transform3D] = []
var _entrance_lamp_anchors: Array[Dictionary] = []
var _cur_building_has_lamp: bool = false
var _cur_building_xf: Transform3D = Transform3D.IDENTITY
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Per-building merge accumulators (eliminates ~160 redundant draw calls and ~150 StaticBody3D nodes).
var _ss_st: SurfaceTool = null
var _bk_st: SurfaceTool = null
var _trim_st: SurfaceTool = null
var _beacon_st: SurfaceTool = null
var _ss_mat_ref: Material = null
var _bk_mat_ref: Material = null
var _cur_body: StaticBody3D = null


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("BuildingSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return
	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		_toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.albedo_color = Color(0.28, 0.92, 1.0, 1.0)

	_trim_mat = StandardMaterial3D.new()
	_trim_mat.albedo_color = Color(0.22, 0.28, 0.36, 1.0)
	_trim_mat.metallic = 0.08
	_trim_mat.roughness = 0.72

	_beacon_mesh = BoxMesh.new()
	_beacon_mesh.size = Vector3(1.0, 1.0, 1.0)

	_spawn_buildings()


func get_building_footprints() -> Array[Dictionary]:
	return _building_footprints


func get_building_positions() -> Array[Vector3]:
	return _building_positions


func get_spawn_count() -> int:
	return _spawn_transforms.size()


func get_entrance_lamp_anchors() -> Array[Dictionary]:
	return _entrance_lamp_anchors


func pick_spawn_transform(avoid_positions: Array[Vector3], deterministic_seed: int = -1) -> Transform3D:
	if _spawn_transforms.is_empty():
		if _hollow_sphere != null:
			var fallback_pos: Vector3 = _hollow_sphere.get_surface_point_at(Vector3.DOWN) + Vector3.UP * 0.35
			return Transform3D(Basis.IDENTITY, fallback_pos)
		return Transform3D(Basis.IDENTITY, Vector3(0.0, -58.0, 0.0))

	if avoid_positions.is_empty():
		var r: RandomNumberGenerator = RandomNumberGenerator.new()
		if deterministic_seed >= 0:
			r.seed = deterministic_seed
		else:
			r.randomize()
		return _spawn_transforms[r.randi_range(0, _spawn_transforms.size() - 1)]

	var scored: Array[Dictionary] = []
	for i: int in range(_spawn_transforms.size()):
		var sp_pos: Vector3 = _spawn_transforms[i].origin
		var min_d: float = 9999.0
		for op: Vector3 in avoid_positions:
			min_d = minf(min_d, sp_pos.distance_to(op))
		scored.append({"idx": i, "dist": min_d})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) > float(b["dist"])
	)
	var pool_n: int = mini(3, scored.size())
	var rng_pick: RandomNumberGenerator = RandomNumberGenerator.new()
	if deterministic_seed >= 0:
		rng_pick.seed = deterministic_seed
	else:
		rng_pick.randomize()
	var pick_idx: int = int(scored[rng_pick.randi_range(0, pool_n - 1)]["idx"])
	return _spawn_transforms[pick_idx]


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


func rebuild_buildings() -> void:
	for c: Node in get_children():
		c.queue_free()
	_building_footprints.clear()
	_building_positions.clear()
	_spawn_transforms.clear()
	_entrance_lamp_anchors.clear()
	if _hollow_sphere != null:
		_spawn_buildings()


func _spawn_buildings() -> void:
	_building_footprints.clear()
	_building_positions.clear()
	_spawn_transforms.clear()
	_entrance_lamp_anchors.clear()
	var is_night_map: bool = (_get_map_index() == 1)
	_rng.seed = (scatter_seed + 3701) if is_night_map else scatter_seed
	var eff_count: int = (building_count + 1) if (is_night_map and create_colliders) else building_count
	var eff_spacing: float = (min_spacing - 1.5) if is_night_map else min_spacing

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = 560

	var geyser_positions: Array[Vector3] = []
	var gs_node: Node = get_parent().get_node_or_null("GravityGeyserSpawner") if get_parent() != null else null
	if gs_node != null and gs_node.has_method("get_geyser_positions"):
		var raw_g: Variant = gs_node.call("get_geyser_positions")
		if raw_g is Array:
			for g_var: Variant in (raw_g as Array):
				if g_var is Vector3:
					geyser_positions.append(g_var as Vector3)

	while placed < eff_count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3 = _random_dir()
		if not is_night_map and placed == 0 and attempts <= 18:
			var jitter: Vector3 = Vector3(_rng.randf_range(-0.22, 0.22), 0.0, _rng.randf_range(-0.22, 0.22))
			dir = (Vector3.DOWN + jitter).normalized()

		if _hollow_sphere.is_underwater_at(dir, 0.85):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		var surf_pos: Vector3 = hit["pos"] as Vector3
		var slope_deg: float = float(hit["slope_deg"])
		if slope_deg > (22.0 if attempts > 260 else 15.5):
			continue

		var too_close: bool = false
		for bp: Vector3 in _building_positions:
			if surf_pos.distance_to(bp) < eff_spacing:
				too_close = true
				break
		if not too_close:
			for gp: Vector3 in geyser_positions:
				if surf_pos.distance_to(gp) < 10.5:
					too_close = true
					break
		if too_close:
			continue

		var archetype: int = ((placed + 1) % 3) if is_night_map else (placed % 3)
		var w_len: float = 8.4 if archetype == 1 else 7.6
		var d_len: float = 6.8 if archetype == 1 else 7.6
		var fp_radius: float = sqrt(w_len * w_len + d_len * d_len) * 0.5 + 1.6

		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var yaw: float = _rng.randf_range(0.0, TAU)
		var basis: Basis = Basis(right, up, forward).rotated(up, yaw)

		var root: Node3D = Node3D.new()
		root.name = "OutpostBuilding_%d" % placed
		root.transform = Transform3D(basis, surf_pos)
		add_child(root)

		_assemble_building_merged(root, w_len, d_len, archetype)

		var spawn_local: Vector3 = Vector3(0.0, FLOOR_TOP_Y + 0.08, 0.0)
		_spawn_transforms.append(Transform3D(basis, root.transform * spawn_local))
		_building_positions.append(surf_pos)
		_building_footprints.append({"pos": surf_pos, "radius": fp_radius})
		_hollow_sphere.register_obstacle(dir, fp_radius + 0.9)
		placed += 1


func _assemble_building_merged(root: Node3D, w: float, d: float, archetype: int) -> void:
	_ss_st = SurfaceTool.new()
	_ss_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bk_st = SurfaceTool.new()
	_bk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trim_st = SurfaceTool.new()
	_trim_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_beacon_st = SurfaceTool.new()
	_beacon_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	if create_colliders:
		_cur_body = StaticBody3D.new()
		_cur_body.name = "BuildingCollider"
		_cur_body.collision_layer = 1
		_cur_body.collision_mask = 0
		root.add_child(_cur_body)
	else:
		_cur_body = null
	_cur_building_has_lamp = false
	_cur_building_xf = root.transform

	var hw: float = w * 0.5
	var hd: float = d * 0.5

	# 1. Heavy leveled foundation plinth + floor detail inlay
	var plinth_h: float = FLOOR_TOP_Y + PLINTH_DEPTH
	var plinth_y: float = FLOOR_TOP_Y - plinth_h * 0.5
	_append_solid_part(SS_FLOOR_PATH, Transform3D(Basis.IDENTITY, Vector3(0.0, plinth_y, 0.0)), Vector3(w + 0.6, plinth_h, d + 0.6), Vector3(w + 0.6, plinth_h, d + 0.6))
	_append_visual_part(SS_FLOOR_DETAIL_PATH, Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + 0.008, 0.0)), Vector3(w - 0.8, 0.06, d - 0.8))

	# 2. Corner pillars
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_append_solid_part(
				SS_PILLAR_PATH,
				Transform3D(Basis.IDENTITY, Vector3(sx * hw, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, sz * hd)),
				Vector3(0.68, WALL_HEIGHT + 0.12, 1.24),
				Vector3(0.62, WALL_HEIGHT + 0.12, 0.62)
			)

	# 3. Four perimeter walls (0=door, 1=window, 2=solid)
	var sides: Array[int] = [0, 0, 1, 1]
	if archetype == 1:
		sides = [0, 1, 0, 0]
	elif archetype == 2:
		sides = [0, 1, 0, 1]

	_build_wall_side(w, 0.0, Vector3(0.0, 0.0, hd), sides[0])
	_build_wall_side(w, PI, Vector3(0.0, 0.0, -hd), sides[1])
	_build_wall_side(d, PI * 0.5, Vector3(hw, 0.0, 0.0), sides[2])
	_build_wall_side(d, -PI * 0.5, Vector3(-hw, 0.0, 0.0), sides[3])

	# 4. Overhanging flat armored roof
	var roof_h: float = 0.44
	_append_solid_part(
		BK_ROOF_PATH,
		Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT + roof_h * 0.5, 0.0)),
		Vector3((w + 1.4) * 0.5, roof_h * 2.5, (d + 1.4) * 0.5),
		Vector3(w + 1.2, roof_h, d + 1.2)
	)

	# Roof beacon strips
	for sz_b: float in [-1.0, 1.0]:
		var b_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, 0.14, 0.18)), Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT + 0.18, sz_b * (hd + 0.58)))
		_beacon_st.append_from(_beacon_mesh, 0, b_xf)

	# 5. Interior tactical cover props
	if archetype == 0:
		_append_solid_part(SS_CONTAINER_PATH, Transform3D(Basis(Vector3.UP, 0.35), Vector3(-1.85, FLOOR_TOP_Y + 0.62, -1.65)), Vector3(1.95, 2.05, 1.95), Vector3(1.12, 1.23, 1.12))
		_append_solid_part(SS_CONSOLE_PATH, Transform3D(Basis(Vector3.UP, -0.6), Vector3(2.0, FLOOR_TOP_Y + 0.56, 1.85)), Vector3(1.45, 1.85, 1.45), Vector3(1.30, 1.12, 1.0))
	elif archetype == 1:
		_append_solid_part(SS_BARRIER_PATH, Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + 0.62, -1.75)), Vector3(1.35, 1.24, 0.65), Vector3(1.48, 1.24, 0.72))
		_append_solid_part(SS_CONTAINER_PATH, Transform3D(Basis(Vector3.UP, 0.1), Vector3(2.45, FLOOR_TOP_Y + 0.56, 1.35)), Vector3(1.7, 1.85, 1.7), Vector3(0.98, 1.12, 0.98))
	else:
		_append_solid_part(SS_CONTAINER_PATH, Transform3D(Basis(Vector3.UP, -0.25), Vector3(-1.85, FLOOR_TOP_Y + 0.62, 1.75)), Vector3(1.9, 2.05, 1.9), Vector3(1.10, 1.23, 1.10))
		_append_solid_part(SS_BARRIER_PATH, Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(1.75, FLOOR_TOP_Y + 0.62, -1.75)), Vector3(1.35, 1.24, 0.65), Vector3(1.48, 1.24, 0.72))

	_commit_merged_mesh(root, "WallsAndInterior", _ss_st.commit(), _ss_mat_ref, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_commit_merged_mesh(root, "Roof", _bk_st.commit(), _bk_mat_ref, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_commit_merged_mesh(root, "Ramps", _trim_st.commit(), _trim_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_commit_merged_mesh(root, "Beacons", _beacon_st.commit(), _beacon_mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	_ss_st = null
	_bk_st = null
	_trim_st = null
	_beacon_st = null
	_cur_body = null


func _commit_merged_mesh(
	parent: Node3D,
	node_name: String,
	mesh: ArrayMesh,
	mat: Material,
	shadow_mode: GeometryInstance3D.ShadowCastingSetting
) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.cast_shadow = shadow_mode
	mi.visibility_range_end = 155.0
	parent.add_child(mi)


func _build_wall_side(span: float, rot_y: float, offset: Vector3, kind: int) -> void:
	var side_xf: Transform3D = Transform3D(Basis(Vector3.UP, rot_y), offset)
	if kind == 0:
		var wing_w: float = maxf((span - DOOR_WIDTH) * 0.5, 0.8)
		var wing_x: float = (DOOR_WIDTH + wing_w) * 0.5
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(-wing_x, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0)), Vector3(wing_w, WALL_HEIGHT, WALL_THICK * 3.33), Vector3(wing_w, WALL_HEIGHT, WALL_THICK))
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(wing_x, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0)), Vector3(wing_w, WALL_HEIGHT, WALL_THICK * 3.33), Vector3(wing_w, WALL_HEIGHT, WALL_THICK))
		var lintel_h: float = WALL_HEIGHT - DOOR_HEIGHT
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + DOOR_HEIGHT + lintel_h * 0.5, 0.0)), Vector3(DOOR_WIDTH + 0.2, lintel_h, WALL_THICK * 3.45), Vector3(DOOR_WIDTH + 0.1, lintel_h, WALL_THICK))
		var s_xf: Transform3D = side_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(DOOR_WIDTH - 0.15, 0.08, 0.12)), Vector3(0.0, FLOOR_TOP_Y + DOOR_HEIGHT + 0.02, 0.25))
		_beacon_st.append_from(_beacon_mesh, 0, s_xf)
		_add_ramp(side_xf, DOOR_WIDTH + 0.3, 2.85)
		if not _cur_building_has_lamp:
			_cur_building_has_lamp = true
			var lamp_local: Vector3 = side_xf * Vector3(2.15, 0.0, 2.35)
			var lamp_world: Vector3 = _cur_building_xf * lamp_local
			var lamp_dir: Vector3 = lamp_world.normalized()
			var face_world: Vector3 = (_cur_building_xf.basis * side_xf.basis * Vector3(-0.7, 0.0, -0.7)).normalized()
			_entrance_lamp_anchors.append({"dir": lamp_dir, "face_dir": face_world})
	elif kind == 1:
		var wing_w2: float = maxf((span - WIN_WIDTH) * 0.5, 0.8)
		var wing_x2: float = (WIN_WIDTH + wing_w2) * 0.5
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(-wing_x2, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0)), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK * 3.33), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK))
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(wing_x2, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0)), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK * 3.33), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK))
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + WIN_SILL_H * 0.5, 0.0)), Vector3(WIN_WIDTH + 0.1, WIN_SILL_H, WALL_THICK * 3.33), Vector3(WIN_WIDTH + 0.05, WIN_SILL_H, WALL_THICK))
		var top_h: float = WALL_HEIGHT - WIN_TOP_Y
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + WIN_TOP_Y + top_h * 0.5, 0.0)), Vector3(WIN_WIDTH + 0.1, top_h, WALL_THICK * 3.33), Vector3(WIN_WIDTH + 0.05, top_h, WALL_THICK))
	else:
		_append_solid_part(SS_WALL_PATH, side_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0)), Vector3(span, WALL_HEIGHT, WALL_THICK * 3.33), Vector3(span, WALL_HEIGHT, WALL_THICK))


func _add_ramp(side_xf: Transform3D, width: float, length: float) -> void:
	var slope_len: float = sqrt(length * length + FLOOR_TOP_Y * FLOOR_TOP_Y)
	var tilt: float = atan2(FLOOR_TOP_Y, length)
	var local_xf: Transform3D = side_xf * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0.0, FLOOR_TOP_Y * 0.5 - 0.15, length * 0.5 + 0.14))
	var mesh_xf: Transform3D = Transform3D(local_xf.basis.scaled(Vector3(width, 0.24, slope_len)), local_xf.origin)
	_trim_st.append_from(_beacon_mesh, 0, mesh_xf)
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(width, 0.24, slope_len)
		col.shape = box
		col.transform = local_xf
		_cur_body.add_child(col)


func _append_solid_part(asset_path: String, local_xf: Transform3D, scale_v: Vector3, col_size: Vector3) -> void:
	_append_visual_part(asset_path, local_xf, scale_v)
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = col_size
		col.shape = box
		col.transform = local_xf
		_cur_body.add_child(col)


func _append_visual_part(asset_path: String, local_xf: Transform3D, scale_v: Vector3) -> void:
	var parts: Array = _get_mesh_parts(asset_path)
	if parts.is_empty():
		return
	var is_bk: bool = asset_path.contains("building_kit")
	var target_st: SurfaceTool = _bk_st if is_bk else _ss_st
	var raw_h: float = 0.30 if asset_path.ends_with("floor.glb") or asset_path.ends_with("floor-detail.glb") else (0.40 if asset_path.contains("roof-flat") else (0.60 if asset_path.contains("container") or asset_path.contains("computer") else 1.0))
	var model_xf: Transform3D = local_xf * Transform3D(Basis.IDENTITY.scaled(scale_v), Vector3(0.0, -raw_h * 0.5 * scale_v.y, 0.0))

	for entry_var: Variant in parts:
		var entry: Dictionary = entry_var as Dictionary
		var mesh: Mesh = entry["mesh"] as Mesh
		var sub_xf: Transform3D = entry["xform"] as Transform3D
		var surf_idx: int = int(entry["surface"])
		var mat: Material = entry["mat"] as Material
		if is_bk and _bk_mat_ref == null:
			_bk_mat_ref = mat
		elif not is_bk and _ss_mat_ref == null:
			_ss_mat_ref = mat
		target_st.append_from(mesh, surf_idx, model_xf * sub_xf)


func _get_mesh_parts(asset_path: String) -> Array:
	if _mesh_parts_cache.has(asset_path):
		return _mesh_parts_cache[asset_path] as Array
	var out: Array = []
	var packed: PackedScene = _get_packed(asset_path)
	if packed == null:
		_mesh_parts_cache[asset_path] = out
		return out
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		_mesh_parts_cache[asset_path] = out
		return out
	var mis: Array[MeshInstance3D] = []
	_collect_meshes(model, mis)
	for mi: MeshInstance3D in mis:
		if mi.mesh == null:
			continue
		var rel_xf: Transform3D = _rel_transform(model, mi)
		for s: int in range(mi.mesh.get_surface_count()):
			var src_mat: Material = mi.get_active_material(s)
			var key: String = "bld|" + ("bk" if asset_path.contains("building_kit") else "ss") + "|" + (src_mat.resource_name if src_mat != null and src_mat.resource_name != "" else str(s))
			var toon_mat: Material = ToonMaterialHelper.create_toon_material(
				_toon_shader,
				src_mat,
				_mat_cache,
				key,
				Color.WHITE,
				Color(0.24, 0.36, 0.54, 1.0),
				Color(0.95, 0.90, 0.72, 1.0),
				0.16,
				3.0,
				null,
				0.0,
				false,
				0.0
			)
			out.append({
				"mesh": mi.mesh,
				"surface": s,
				"xform": rel_xf,
				"mat": toon_mat,
			})
	model.free()
	_mesh_parts_cache[asset_path] = out
	return out


func _get_packed(path: String) -> PackedScene:
	if _packed_cache.has(path):
		return _packed_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var p: PackedScene = load(path) as PackedScene
	if p != null:
		_packed_cache[path] = p
	return p


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_meshes(c, out)


func _rel_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _random_dir() -> Vector3:
	var u: float = _rng.randf_range(-1.0, 1.0)
	var phi: float = _rng.randf_range(0.0, TAU)
	var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
	return Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
