class_name BuildingSpawner
extends Node3D

@export var hollow_sphere_path: NodePath
@export var building_count: int = 9
@export var scatter_seed: int = 505
@export var create_colliders: bool = true
@export var min_spacing: float = 36.0

const SS_PILLAR_PATH: String = "res://assets/models/buildings/space_station/wall-pillar.glb"
const BK_COLUMN_PATH: String = "res://assets/models/buildings/building_kit/column.glb"

const WALL_THICK: float = 0.44
const FLOOR_TOP_Y: float = 0.32
const PLINTH_DEPTH: float = 2.60
const LEVEL_H: float = 3.88
const SLAB_THICK: float = 0.34
const ROOF_LIP_H: float = 0.22
const DOOR_WIDTH: float = 2.80
const WIDE_DOOR_WIDTH: float = 3.40
const DOOR_HEIGHT: float = 3.10
const WIN_WIDTH: float = 3.10
const WIN_SILL_H: float = 1.08
const WIN_TOP_Y: float = 2.72
const RAMP_LEN: float = 2.15
const RAMP_BOTTOM_Y: float = -0.08

const BUILDING_PREFAB_PATH: String = "res://scenes/prefabs/building_prefab.tscn"

static var _prefab_blueprint_cache: Dictionary = {}

var _hollow_sphere: HollowSphere = null
var _toon_shader: Shader = null
var _building_prefab_packed: PackedScene = null
var _mat_cache: Dictionary = {}
var _packed_cache: Dictionary = {}
var _mesh_parts_cache: Dictionary = {}

# Clean watertight stylized materials (zero rainbow colormap bleed, zero missing backfaces).
var _beacon_mat: StandardMaterial3D = null
var _beacon_warm_mat: StandardMaterial3D = null
var _trim_mat: Material = null
var _trim_night_mat: Material = null
var _wall_day_mat: Material = null
var _wall_day_low_mat: Material = null
var _slab_day_mat: Material = null
var _roof_day_mat: Material = null
var _wall_night_mat: Material = null
var _wall_night_low_mat: Material = null
var _slab_night_mat: Material = null
var _ceiling_night_mat: Material = null
var _roof_night_mat: Material = null
var _unit_box_mesh: BoxMesh = null

var _building_footprints: Array[Dictionary] = []
var _building_positions: Array[Vector3] = []
var _building_records: Array[Dictionary] = []
var _doorway_records: Array[Dictionary] = []
var _spawn_transforms: Array[Transform3D] = []
var _entrance_lamp_anchors: Array[Dictionary] = []
var _cur_building_idx: int = 0
var _cur_building_xf: Transform3D = Transform3D.IDENTITY
var _cur_building_is_night: bool = false
var _cur_building_root: Node3D = null
var _building_light_count: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Per-building merged geometry accumulators grouped STRICTLY by unique material instance.
var _mat_batches: Dictionary = {}
var _cur_body: StaticBody3D = null
var _cur_col_entries: Array = []


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("BuildingSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return
	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		_toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader
	if ResourceLoader.exists(BUILDING_PREFAB_PATH):
		_building_prefab_packed = load(BUILDING_PREFAB_PATH) as PackedScene

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mat.albedo_color = Color(0.28, 0.92, 1.0, 1.0)

	_beacon_warm_mat = StandardMaterial3D.new()
	_beacon_warm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_warm_mat.albedo_color = Color(1.0, 0.78, 0.38, 1.0)

	_trim_mat = _make_arch_mat("day_trim", Color(0.24, 0.31, 0.39, 1.0), Color(0.14, 0.22, 0.34, 1.0), 0.08)
	_trim_night_mat = _make_arch_mat("night_trim", Color(0.14, 0.17, 0.25, 1.0), Color(0.06, 0.09, 0.16, 1.0), 0.12)

	_wall_day_mat = _make_arch_mat("day_wall", Color(0.68, 0.74, 0.80, 1.0), Color(0.32, 0.44, 0.60, 1.0), 0.10)
	_wall_day_low_mat = _make_arch_mat("day_wall_low", Color(0.36, 0.44, 0.54, 1.0), Color(0.20, 0.30, 0.44, 1.0), 0.08)
	_slab_day_mat = _make_arch_mat("day_slab", Color(0.56, 0.63, 0.70, 1.0), Color(0.28, 0.38, 0.52, 1.0), 0.08)
	_roof_day_mat = _make_arch_mat("day_roof", Color(0.30, 0.36, 0.44, 1.0), Color(0.18, 0.26, 0.38, 1.0), 0.06)

	_wall_night_mat = _make_arch_mat("night_wall", Color(0.26, 0.33, 0.48, 1.0), Color(0.11, 0.15, 0.25, 1.0), 0.12)
	_wall_night_low_mat = _make_arch_mat("night_wall_low", Color(0.14, 0.18, 0.27, 1.0), Color(0.08, 0.11, 0.19, 1.0), 0.08)
	_slab_night_mat = _make_arch_mat("night_slab", Color(0.26, 0.31, 0.42, 1.0), Color(0.12, 0.16, 0.25, 1.0), 0.08)
	_ceiling_night_mat = _make_arch_mat("night_ceiling", Color(0.32, 0.38, 0.52, 1.0), Color(0.14, 0.18, 0.28, 1.0), 0.06)
	_roof_night_mat = _make_arch_mat("night_roof", Color(0.15, 0.18, 0.25, 1.0), Color(0.09, 0.12, 0.19, 1.0), 0.06)

	_unit_box_mesh = BoxMesh.new()
	_unit_box_mesh.size = Vector3(1.0, 1.0, 1.0)

	_spawn_buildings()


func _make_arch_mat(key: String, col: Color, shadow_tint: Color, rim_blend: float) -> Material:
	var src: StandardMaterial3D = StandardMaterial3D.new()
	src.albedo_color = col
	src.metallic = 0.05
	src.roughness = 0.80
	var out: Material = ToonMaterialHelper.create_toon_material(
		_toon_shader,
		src,
		_mat_cache,
		"arch|" + key,
		Color.WHITE,
		shadow_tint,
		Color(0.95, 0.90, 0.78, 1.0),
		rim_blend,
		3.0,
		null,
		0.0,
		false,
		0.0
	)
	if out is ShaderMaterial:
		(out as ShaderMaterial).set_shader_parameter("shadow_tint_amount", 0.32)
	return out


func get_building_footprints() -> Array[Dictionary]:
	return _building_footprints


func get_building_positions() -> Array[Vector3]:
	return _building_positions


func get_building_records() -> Array[Dictionary]:
	return _building_records


func get_building_doorways() -> Array[Dictionary]:
	return _doorway_records


func get_building_stairs() -> Array[Dictionary]:
	return []


func get_building_balconies() -> Array[Dictionary]:
	return []


func get_spawn_count() -> int:
	return _spawn_transforms.size()


func get_entrance_lamp_anchors() -> Array[Dictionary]:
	return _entrance_lamp_anchors


func get_building_light_count() -> int:
	return _building_light_count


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
	_building_records.clear()
	_doorway_records.clear()
	_spawn_transforms.clear()
	_entrance_lamp_anchors.clear()
	_building_light_count = 0
	if _hollow_sphere != null:
		_spawn_buildings()


func _spawn_buildings() -> void:
	_building_footprints.clear()
	_building_positions.clear()
	_building_records.clear()
	_doorway_records.clear()
	_spawn_transforms.clear()
	_entrance_lamp_anchors.clear()
	_building_light_count = 0

	var is_night_map: bool = (_get_map_index() == 1)
	_rng.seed = (scatter_seed + 3701) if is_night_map else scatter_seed

	var pads: Array[Dictionary] = _hollow_sphere.get_building_pads()
	if pads.is_empty():
		return

	var placed: int = 0
	for pad: Dictionary in pads:
		var dir: Vector3 = (pad["dir"] as Vector3).normalized()
		var base_elev: float = float(pad["base_elev"])
		var surf_pos: Vector3 = dir * (_hollow_sphere.sphere_radius - base_elev)
		var yaw: float = float(pad["yaw"])
		var archetype: int = int(pad["archetype"]) % 5
		var w_len: float = float(pad["half_w"]) * 2.0
		var d_len: float = float(pad["half_d"]) * 2.0
		var fp_radius: float = float(pad["flat_radius"])

		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var basis: Basis = Basis(right, up, forward).rotated(up, yaw)

		var root: Node3D = (_building_prefab_packed.instantiate() as Node3D) if _building_prefab_packed != null else Node3D.new()
		root.name = "%s_1F_Box_%d_A%d" % ["Lunar" if is_night_map else "Solar", placed, archetype]
		root.transform = Transform3D(basis, surf_pos)
		add_child(root)

		_cur_building_idx = placed
		_cur_building_is_night = is_night_map
		_cur_building_xf = root.transform
		_cur_building_root = root
		_assemble_single_story_building(root, w_len, d_len, archetype, is_night_map)

		var spawn_pts: Array[Vector3] = _get_archetype_spawn_points(archetype)
		for sp_local: Vector3 in spawn_pts:
			_spawn_transforms.append(Transform3D(basis, root.transform * sp_local))

		_building_positions.append(surf_pos)
		_building_footprints.append({"pos": surf_pos, "radius": fp_radius})
		_building_records.append({
			"index": placed,
			"name": root.name,
			"archetype": archetype,
			"stories": 1,
			"is_night": is_night_map,
			"xform": root.transform,
			"width": w_len,
			"depth": d_len,
			"floor_top_y": FLOOR_TOP_Y,
			"roof_top_y": FLOOR_TOP_Y + LEVEL_H + SLAB_THICK,
			"plinth_depth": PLINTH_DEPTH,
			"flat_radius": fp_radius,
		})

		var core_r: float = sqrt(w_len * w_len + d_len * d_len) * 0.5 + 1.55
		_hollow_sphere.register_obstacle(dir, core_r)
		placed += 1


func _get_archetype_spawn_points(archetype: int) -> Array[Vector3]:
	var y: float = FLOOR_TOP_Y + 0.08
	match archetype:
		1:
			return [Vector3(-2.85, y, 0.0), Vector3(2.85, y, 0.0)]
		2:
			return [Vector3(0.0, y, 2.35), Vector3(0.0, y, -2.55)]
		3:
			return [Vector3(0.0, y, -2.75), Vector3(0.0, y, 2.75)]
		4:
			return [Vector3(-0.35, y, -0.55)]
		_:
			return [Vector3(0.0, y, 0.0)]


func _assemble_single_story_building(root: Node3D, w: float, d: float, archetype: int, is_night: bool) -> void:
	_mat_batches.clear()
	_cur_col_entries.clear()
	var visuals_root: Node3D = root.get_node_or_null("Visuals") as Node3D
	if visuals_root == null:
		visuals_root = root
	var lights_root: Node3D = root.get_node_or_null("Lights") as Node3D
	if lights_root == null:
		lights_root = root

	if create_colliders:
		var existing_body: StaticBody3D = root.get_node_or_null("BuildingCollider") as StaticBody3D
		if existing_body != null:
			_cur_body = existing_body
		else:
			_cur_body = StaticBody3D.new()
			_cur_body.name = "BuildingCollider"
			_cur_body.collision_layer = 1
			_cur_body.collision_mask = 0
			root.add_child(_cur_body)
	else:
		var existing_body_off: StaticBody3D = root.get_node_or_null("BuildingCollider") as StaticBody3D
		if existing_body_off != null:
			existing_body_off.queue_free()
		_cur_body = null

	var bp_key: String = "1F|%d|%d|%.2f|%.2f" % [1 if is_night else 0, archetype, w, d]
	if _prefab_blueprint_cache.has(bp_key):
		var cached_bp: Dictionary = _prefab_blueprint_cache[bp_key] as Dictionary
		if not create_colliders or not (cached_bp.get("colliders", []) as Array).is_empty():
			_instantiate_from_blueprint(root, visuals_root, lights_root, cached_bp)
			return

	var hw: float = w * 0.5
	var hd: float = d * 0.5
	var corner_asset: String = BK_COLUMN_PATH if is_night else SS_PILLAR_PATH
	var wall_mat: Material = _wall_night_mat if is_night else _wall_day_mat
	var wall_low_mat: Material = _wall_night_low_mat if is_night else _wall_day_low_mat
	var slab_mat: Material = _slab_night_mat if is_night else _slab_day_mat
	var ceil_mat: Material = _ceiling_night_mat if is_night else _slab_day_mat
	var roof_mat: Material = _roof_night_mat if is_night else _roof_day_mat
	var trim_mat: Material = _trim_night_mat if is_night else _trim_mat
	var beacon_mat: Material = _beacon_warm_mat if is_night else _beacon_mat

	# 1. Heavy leveled watertight foundation plinth (6-sided closed box, recessed edges prevent Z-fighting).
	var plinth_h: float = FLOOR_TOP_Y + PLINTH_DEPTH
	var plinth_y: float = FLOOR_TOP_Y - plinth_h * 0.5
	_append_solid_box("slab", slab_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, plinth_y, 0.0)), Vector3(w + 0.52, plinth_h, d + 0.52))

	# 2. Four full-height structural corner pillars running cleanly from plinth to roof underside.
	var p_bot: float = FLOOR_TOP_Y - 0.06
	var p_top: float = FLOOR_TOP_Y + LEVEL_H + 0.02
	var p_h: float = p_top - p_bot
	var p_mid_y: float = (p_bot + p_top) * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_append_solid_part(
				corner_asset,
				Transform3D(Basis.IDENTITY, Vector3(sx * hw, p_mid_y, sz * hd)),
				Vector3(0.76, p_h, 0.76),
				Vector3(0.76, p_h, 0.76)
			)

	var ns_span: float = w - WALL_THICK
	var ew_span: float = d - WALL_THICK
	var inner_hx: float = hw - WALL_THICK * 0.5
	var inner_hz: float = hd - WALL_THICK * 0.5
	var room_col: Color = Color(1.0, 0.85, 0.60) if is_night else Color(0.93, 0.97, 1.0)
	var main_energy: float = 3.60 if is_night else 1.50
	var fade_d: float = 72.0
	var ceil_under_y: float = FLOOR_TOP_Y + LEVEL_H

	# 3. Five distinct 1-story tactical box layouts — pure architectural geometry, ZERO interior clutter props!
	match archetype:
		0:
			# Compact Square Outpost (8.2 x 8.2 m): through-corridor N/S doors + E/W windows, open single hall.
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hd, 0.0, ns_span, DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(0, 0, 1))
			_build_door_face(FLOOR_TOP_Y, LEVEL_H, -hd, 0.0, ns_span, DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(0, 0, -1))
			_build_window_face(FLOOR_TOP_Y, LEVEL_H,  hw, PI * 0.5, ew_span, 2.90, WIN_SILL_H, WIN_TOP_Y, 0.0, wall_mat, wall_low_mat, trim_mat)
			_build_window_face(FLOOR_TOP_Y, LEVEL_H, -hw, PI * 0.5, ew_span, 2.90, WIN_SILL_H, WIN_TOP_Y, 0.0, wall_mat, wall_low_mat, trim_mat)
			_append_ceiling_fixture(0.0, ceil_under_y, 0.0, 3.0, trim_mat, beacon_mat)
			_add_building_omni_light(lights_root, "RoomLight_Main", Vector3(0.0, FLOOR_TOP_Y + 2.85, 0.0), room_col, main_energy, 11.2, 0.72, fade_d)

		1:
			# Wide Two-Room Pavilion (11.6 x 7.8 m): dual door+window facades + clean interior partition with wide doorway.
			_build_dual_door_window_face(FLOOR_TOP_Y, LEVEL_H,  hd, 0.0, ns_span, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, Vector3(0, 0, 1))
			_build_dual_door_window_face(FLOOR_TOP_Y, LEVEL_H, -hd, 0.0, ns_span, false, wall_mat, wall_low_mat, trim_mat, beacon_mat, Vector3(0, 0, -1))
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hw, PI * 0.5, ew_span, 2.65, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(1, 0, 0))
			_build_window_face(FLOOR_TOP_Y, LEVEL_H, -hw, PI * 0.5, ew_span, 2.85, WIN_SILL_H, WIN_TOP_Y, 0.0, wall_mat, wall_low_mat, trim_mat)
			# Clean dividing partition wall at X = 0.0 with a wide framed interior doorway (2.95 m wide).
			_build_door_face(FLOOR_TOP_Y, LEVEL_H, 0.0, PI * 0.5, inner_hz * 2.0, 2.95, DOOR_HEIGHT, 0.0, false, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(1, 0, 0))
			_append_ceiling_fixture(-2.85, ceil_under_y, 0.0, 2.8, trim_mat, beacon_mat)
			_append_ceiling_fixture( 2.85, ceil_under_y, 0.0, 2.8, trim_mat, beacon_mat)
			_add_building_omni_light(lights_root, "RoomLight_W", Vector3(-2.85, FLOOR_TOP_Y + 2.85, 0.0), room_col, main_energy * 0.92, 9.6, 0.75, fade_d)
			_add_building_omni_light(lights_root, "RoomLight_E", Vector3( 2.85, FLOOR_TOP_Y + 2.85, 0.0), room_col, main_energy * 0.92, 9.6, 0.75, fade_d)

		2:
			# Cross-Hall Box (9.8 x 9.8 m): wide South entrance + E/W doors + North window + central baffle wall.
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hd, 0.0, ns_span, WIDE_DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, true, Vector3(0, 0, 1))
			_build_window_face(FLOOR_TOP_Y, LEVEL_H, -hd, 0.0, ns_span, 3.30, WIN_SILL_H, WIN_TOP_Y, 0.0, wall_mat, wall_low_mat, trim_mat)
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hw, PI * 0.5, ew_span, DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(1, 0, 0))
			_build_door_face(FLOOR_TOP_Y, LEVEL_H, -hw, PI * 0.5, ew_span, DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(-1, 0, 0))
			# Clean central structural baffle wall with trim end-caps (2.75 m+ clear lanes on both left & right sides).
			var baffle_w: float = 3.40
			var baffle_z: float = -0.35
			_append_two_tone_wall_box(Transform3D(Basis.IDENTITY, Vector3(0.0, FLOOR_TOP_Y + LEVEL_H * 0.5, baffle_z)), Vector3(baffle_w, LEVEL_H, WALL_THICK), wall_mat, wall_low_mat)
			for sx: float in [-1.0, 1.0]:
				_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(sx * (baffle_w * 0.5 + 0.09), FLOOR_TOP_Y + LEVEL_H * 0.5, baffle_z)), Vector3(0.18, LEVEL_H, WALL_THICK + 0.10))
			_append_ceiling_fixture(0.0, ceil_under_y, -2.35, 3.0, trim_mat, beacon_mat)
			_append_ceiling_fixture(0.0, ceil_under_y,  2.10, 3.0, trim_mat, beacon_mat)
			_add_building_omni_light(lights_root, "RoomLight_Main", Vector3(0.0, FLOOR_TOP_Y + 2.95, 1.45), room_col, main_energy * 1.08, 12.6, 0.70, fade_d)

		3:
			# Long Corridor Depot (8.0 x 11.4 m): dual windows East + side door+window West + interior archway wings.
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hd, 0.0, ns_span, 3.30, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, true, Vector3(0, 0, 1))
			_build_door_face(FLOOR_TOP_Y, LEVEL_H, -hd, 0.0, ns_span, DOOR_WIDTH, DOOR_HEIGHT, 0.0, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(0, 0, -1))
			_build_dual_window_face(FLOOR_TOP_Y, LEVEL_H,  hw, PI * 0.5, ew_span, wall_mat, wall_low_mat, trim_mat)
			_build_dual_door_window_face(FLOOR_TOP_Y, LEVEL_H, -hw, PI * 0.5, ew_span, false, wall_mat, wall_low_mat, trim_mat, beacon_mat, Vector3(-1, 0, 0))
			# Two symmetrical interior wing walls creating a clean 4.06 m archway dividing North & South bays.
			var wing_len: float = 1.75
			for sx: float in [-1.0, 1.0]:
				var wx: float = sx * (inner_hx - wing_len * 0.5)
				_append_two_tone_wall_box(Transform3D(Basis.IDENTITY, Vector3(wx, FLOOR_TOP_Y + LEVEL_H * 0.5, 0.0)), Vector3(wing_len, LEVEL_H, WALL_THICK), wall_mat, wall_low_mat)
				_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(sx * (inner_hx - wing_len - 0.09), FLOOR_TOP_Y + LEVEL_H * 0.5, 0.0)), Vector3(0.18, LEVEL_H, WALL_THICK + 0.10))
			var lintel_h: float = 0.68
			_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, ceil_under_y - lintel_h * 0.5, 0.0)), Vector3((inner_hx - wing_len) * 2.0, lintel_h, WALL_THICK + 0.08))
			_append_ceiling_fixture(0.0, ceil_under_y, -2.75, 2.8, trim_mat, beacon_mat)
			_append_ceiling_fixture(0.0, ceil_under_y,  2.75, 2.8, trim_mat, beacon_mat)
			_add_building_omni_light(lights_root, "RoomLight_N", Vector3(0.0, FLOOR_TOP_Y + 2.85, -2.75), room_col, main_energy * 0.92, 9.8, 0.75, fade_d)
			_add_building_omni_light(lights_root, "RoomLight_S", Vector3(0.0, FLOOR_TOP_Y + 2.85,  2.75), room_col, main_energy * 0.92, 9.8, 0.75, fade_d)

		_:
			# Compact Corner Bunker (7.4 x 8.8 m): L-entry doors + wide North window + high West firing slit.
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hd, 0.0, ns_span, 2.65, DOOR_HEIGHT, -0.35, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(0, 0, 1))
			_build_window_face(FLOOR_TOP_Y, LEVEL_H, -hd, 0.0, ns_span, 2.65, WIN_SILL_H, WIN_TOP_Y, 0.0, wall_mat, wall_low_mat, trim_mat)
			_build_door_face(FLOOR_TOP_Y, LEVEL_H,  hw, PI * 0.5, ew_span, 2.65, DOOR_HEIGHT, -0.45, true, wall_mat, wall_low_mat, trim_mat, beacon_mat, false, Vector3(1, 0, 0))
			_build_window_face(FLOOR_TOP_Y, LEVEL_H, -hw, PI * 0.5, ew_span, 2.80, 1.38, 2.48, 0.0, wall_mat, wall_low_mat, trim_mat)
			_append_ceiling_fixture(0.0, ceil_under_y, 0.0, 2.8, trim_mat, beacon_mat)
			_add_building_omni_light(lights_root, "RoomLight_Main", Vector3(0.0, FLOOR_TOP_Y + 2.85, 0.0), room_col, main_energy, 10.6, 0.72, fade_d)

	# 4. Flat overhanging armored roof slab + clean low perimeter lip + subtle expansion ribs (zero roof clutter!).
	var roof_y: float = ceil_under_y
	_append_slab_box("roof_slab", roof_mat, ceil_mat, Vector3(0.0, roof_y + SLAB_THICK * 0.5, 0.0), Vector3(w + 0.64, SLAB_THICK, d + 0.64))
	var rib_span: float = maxf(d - 0.80, 1.2)
	for rx: float in [-w * 0.28, 0.0, w * 0.28]:
		_append_visual_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(rx, roof_y + SLAB_THICK + 0.03, 0.0)), Vector3(0.24, 0.06, rib_span), false)
	_append_parapet_ring(w + 0.36, d + 0.36, roof_y + SLAB_THICK, ROOF_LIP_H, trim_mat)

	# 5. Emissive roof fascia beacons for clean night/day silhouette readability.
	var beacon_w: float = minf(w * 0.58, 5.2)
	for sz: float in [-1.0, 1.0]:
		_append_visual_box("beacon", beacon_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, roof_y + SLAB_THICK * 0.5, sz * (hd + 0.35))), Vector3(beacon_w, 0.12, 0.08), false)

	# 6. Register West-side exterior lamp anchor on Night map so non-door facades stay lit.
	var west_lamp_local: Vector3 = Vector3(-hw - 3.00, 0.0, 0.0)
	var west_lamp_world: Vector3 = _cur_building_xf * west_lamp_local
	var west_face_world: Vector3 = (_cur_building_xf * Vector3(-hw, 0.0, 0.0)) - west_lamp_world
	_entrance_lamp_anchors.append({
		"dir": west_lamp_world.normalized(),
		"face_dir": west_face_world,
		"building_idx": _cur_building_idx,
	})

	# Commit every material batch independently and store reusable prefab blueprint!
	var mesh_entries: Array = []
	var b_idx: int = 0
	for b_key: Variant in _mat_batches.keys():
		var batch: Dictionary = _mat_batches[b_key] as Dictionary
		var st_b: SurfaceTool = batch["st"] as SurfaceTool
		var am: ArrayMesh = st_b.commit() if st_b != null else null
		if am == null or am.get_surface_count() == 0:
			continue
		var cast_sh: bool = bool(batch["shadow"])
		var b_name: String = "Batch_%d_%s" % [b_idx, str(batch["label"])]
		var b_mat: Material = batch["mat"] as Material
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = b_name
		mi.mesh = am
		if b_mat != null:
			mi.material_override = b_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 0.0
		visuals_root.add_child(mi)
		mesh_entries.append({
			"name": b_name,
			"mesh": am,
			"mat": b_mat,
			"shadow": cast_sh,
			"vis_end": 0.0,
		})
		b_idx += 1

	var col_entries: Array = _cur_col_entries.duplicate()
	var bld_occluder: ArrayOccluder3D = _build_building_occluder(col_entries)
	_attach_building_occluder(root, bld_occluder)

	var light_entries: Array = []
	for lch: Node in lights_root.get_children():
		if lch is OmniLight3D:
			var ol: OmniLight3D = lch as OmniLight3D
			light_entries.append({
				"name": ol.name,
				"pos": ol.position,
				"col": ol.light_color,
				"energy": ol.light_energy,
				"range": ol.omni_range,
				"atten": ol.omni_attenuation,
				"fade_begin": ol.distance_fade_begin,
			})

	var local_doors: Array = []
	for dr: Dictionary in _doorway_records:
		if int(dr["building_idx"]) == _cur_building_idx:
			local_doors.append({
				"door_center_local": dr["door_center_local"],
				"outside_local": dr["outside_local"],
				"inside_local": dr["inside_local"],
				"outward_local": dr["outward_local"],
				"door_width": dr["door_width"],
			})

	var local_lamps: Array = []
	for lr: Dictionary in _entrance_lamp_anchors:
		if int(lr["building_idx"]) == _cur_building_idx:
			local_lamps.append({
				"local_pos": _cur_building_xf.affine_inverse() * ((lr["dir"] as Vector3) * _hollow_sphere.sphere_radius),
				"face_local": _cur_building_xf.basis.inverse() * (lr["face_dir"] as Vector3),
			})

	_prefab_blueprint_cache[bp_key] = {
		"meshes": mesh_entries,
		"colliders": col_entries,
		"occluder": bld_occluder,
		"lights": light_entries,
		"doors": local_doors,
		"lamps": local_lamps,
	}


static func _build_building_occluder(col_entries: Array) -> ArrayOccluder3D:
	var box_occ: BoxOccluder3D = BoxOccluder3D.new()
	box_occ.size = Vector3.ONE
	var unit_verts: PackedVector3Array = box_occ.get_vertices()
	var unit_indices: PackedInt32Array = box_occ.get_indices()
	if unit_verts.is_empty() or unit_indices.is_empty():
		return null

	var all_verts: PackedVector3Array = PackedVector3Array()
	var all_indices: PackedInt32Array = PackedInt32Array()
	var v_per_box: int = unit_verts.size()
	var box_count: int = 0

	for cv: Variant in col_entries:
		var c_rec: Dictionary = cv as Dictionary
		var box: BoxShape3D = c_rec.get("shape") as BoxShape3D
		if box == null:
			continue
		var sz: Vector3 = box.size
		var d0: float = minf(sz.x, minf(sz.y, sz.z))
		var d2: float = maxf(sz.x, maxf(sz.y, sz.z))
		var d1: float = (sz.x + sz.y + sz.z) - d0 - d2
		# Only solid structural walls, slabs, roof & plinth (skip thin jambs/lips/trims).
		if d0 < 0.20 or d1 < 0.65 or d2 < 0.85:
			continue
		var inset_sz: Vector3 = Vector3(maxf(sz.x - 0.10, 0.08), maxf(sz.y - 0.10, 0.08), maxf(sz.z - 0.10, 0.08))
		var xf: Transform3D = (c_rec["xf"] as Transform3D) * Transform3D(Basis.IDENTITY.scaled(inset_sz), Vector3.ZERO)
		var base_idx: int = box_count * v_per_box
		for vi: int in range(v_per_box):
			all_verts.append(xf * unit_verts[vi])
		for ii: int in range(unit_indices.size()):
			all_indices.append(base_idx + unit_indices[ii])
		box_count += 1

	if box_count == 0:
		return null
	var arr_occ: ArrayOccluder3D = ArrayOccluder3D.new()
	arr_occ.set_arrays(all_verts, all_indices)
	return arr_occ


func _attach_building_occluder(root: Node3D, occluder: ArrayOccluder3D) -> void:
	if root == null:
		return
	var existing: OccluderInstance3D = root.get_node_or_null("BuildingOccluder") as OccluderInstance3D
	if occluder == null:
		if existing != null:
			existing.queue_free()
		return
	if existing == null:
		existing = OccluderInstance3D.new()
		existing.name = "BuildingOccluder"
		root.add_child(existing)
	existing.occluder = occluder


func _instantiate_from_blueprint(root: Node3D, visuals_root: Node3D, lights_root: Node3D, bp: Dictionary) -> void:
	for mv: Variant in (bp["meshes"] as Array):
		var m_rec: Dictionary = mv as Dictionary
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = str(m_rec["name"])
		mi.mesh = m_rec["mesh"] as Mesh
		var b_mat: Material = m_rec["mat"] as Material
		if b_mat != null:
			mi.material_override = b_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = float(m_rec["vis_end"])
		visuals_root.add_child(mi)

	if _cur_body != null:
		for cv: Variant in (bp["colliders"] as Array):
			var c_rec: Dictionary = cv as Dictionary
			var col: CollisionShape3D = CollisionShape3D.new()
			col.shape = c_rec["shape"] as Shape3D
			col.transform = c_rec["xf"] as Transform3D
			_cur_body.add_child(col)

	_attach_building_occluder(root, bp.get("occluder") as ArrayOccluder3D)

	for lv: Variant in (bp["lights"] as Array):
		var l_rec: Dictionary = lv as Dictionary
		_add_building_omni_light(
			lights_root,
			str(l_rec["name"]),
			l_rec["pos"] as Vector3,
			l_rec["col"] as Color,
			float(l_rec["energy"]),
			float(l_rec["range"]),
			float(l_rec["atten"]),
			float(l_rec["fade_begin"])
		)

	for dv: Variant in (bp["doors"] as Array):
		var d_rec: Dictionary = dv as Dictionary
		var dc: Vector3 = d_rec["door_center_local"] as Vector3
		var ol: Vector3 = d_rec["outside_local"] as Vector3
		var ow: Vector3 = d_rec["outward_local"] as Vector3
		_doorway_records.append({
			"building_idx": _cur_building_idx,
			"building_xf": _cur_building_xf,
			"door_center_local": dc,
			"outside_local": ol,
			"inside_local": d_rec["inside_local"],
			"outward_local": ow,
			"door_width": d_rec["door_width"],
			"outside_world": _cur_building_xf * ol,
			"door_world": _cur_building_xf * dc,
		})
		var clear_w: Vector3 = _cur_building_xf * (dc + ow * (RAMP_LEN + 1.25))
		_hollow_sphere.register_obstacle(clear_w.normalized(), 3.0)

	for lpv: Variant in (bp["lamps"] as Array):
		var lp_rec: Dictionary = lpv as Dictionary
		var lp_world: Vector3 = _cur_building_xf * (lp_rec["local_pos"] as Vector3)
		var f_world: Vector3 = _cur_building_xf.basis * (lp_rec["face_local"] as Vector3)
		_entrance_lamp_anchors.append({
			"dir": lp_world.normalized(),
			"face_dir": f_world,
			"building_idx": _cur_building_idx,
		})


func _append_ceiling_fixture(cx: float, slab_bottom_y: float, cz: float, length: float, trim_mat: Material, beacon_mat: Material) -> void:
	_append_visual_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(cx, slab_bottom_y - 0.045, cz)), Vector3(0.50, 0.09, length + 0.24), false)
	_append_visual_box("beacon", beacon_mat, Transform3D(Basis.IDENTITY, Vector3(cx, slab_bottom_y - 0.120, cz)), Vector3(0.26, 0.04, length), false)


func _add_building_omni_light(root: Node3D, node_name: String, local_pos: Vector3, col: Color, energy: float, range_m: float, atten: float, fade_begin: float) -> void:
	if root == null:
		return
	var omni: OmniLight3D = OmniLight3D.new()
	omni.name = node_name
	omni.position = local_pos
	omni.light_color = col
	omni.light_energy = energy
	omni.omni_range = range_m
	omni.omni_attenuation = atten
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = fade_begin
	omni.distance_fade_length = 22.0
	root.add_child(omni)
	_building_light_count += 1


func _append_porch_sconce(_root: Node3D, wall_basis: Basis, door_x: float, sconce_y: float, offset_z: float, _outward_local: Vector3, trim_mat: Material, beacon_mat: Material, _is_night: bool) -> void:
	var out_sign: float = 1.0 if offset_z >= 0.0 else -1.0
	var bracket_z: float = offset_z + out_sign * (WALL_THICK * 0.5 + 0.21)
	var lens_z: float = offset_z + out_sign * (WALL_THICK * 0.5 + 0.28)
	_append_visual_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(door_x, sconce_y, bracket_z)), Vector3(0.76, 0.18, 0.24), false)
	_append_visual_box("beacon", beacon_mat, Transform3D(wall_basis, wall_basis * Vector3(door_x, sconce_y - 0.145, lens_z)), Vector3(0.60, 0.09, 0.14), false)


func _append_slab_box(label: String, top_mat: Material, bottom_mat: Material, center_pos: Vector3, box_size: Vector3) -> void:
	var half_h: float = box_size.y * 0.5
	_append_visual_box(label, top_mat, Transform3D(Basis.IDENTITY, center_pos + Vector3(0.0, half_h * 0.5, 0.0)), Vector3(box_size.x, half_h, box_size.z), true)
	_append_visual_box(label + "_ceil", bottom_mat, Transform3D(Basis.IDENTITY, center_pos - Vector3(0.0, half_h * 0.5, 0.0)), Vector3(box_size.x, half_h, box_size.z), true)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = box_size
	var col_xf: Transform3D = Transform3D(Basis.IDENTITY, center_pos)
	_cur_col_entries.append({"shape": box, "xf": col_xf})
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = box
		col.transform = col_xf
		_cur_body.add_child(col)


func _append_parapet_ring(w: float, d: float, floor_y: float, para_h: float, trim_mat: Material) -> void:
	var hw: float = w * 0.5
	var hd: float = d * 0.5
	var py: float = floor_y + para_h * 0.5
	var lip_t: float = 0.26
	var ns_w: float = maxf(w + lip_t, 1.0)
	var ew_d: float = maxf(d - lip_t, 1.0)
	_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, py, -hd)), Vector3(ns_w, para_h, lip_t))
	_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(0.0, py,  hd)), Vector3(ns_w, para_h, lip_t))
	_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3(-hw, py, 0.0)), Vector3(lip_t, para_h, ew_d))
	_append_solid_box("trim", trim_mat, Transform3D(Basis.IDENTITY, Vector3( hw, py, 0.0)), Vector3(lip_t, para_h, ew_d))


func _append_two_tone_wall_box(xf: Transform3D, box_size: Vector3, upper_mat: Material, lower_mat: Material) -> void:
	var base_h: float = minf(1.05, box_size.y * 0.34)
	var upper_h: float = maxf(box_size.y - base_h, 0.05)
	var bot_y: float = -box_size.y * 0.5
	var low_xf: Transform3D = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, bot_y + base_h * 0.5, 0.0))
	var up_xf: Transform3D = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, bot_y + base_h + upper_h * 0.5, 0.0))
	_append_visual_box("wall_low", lower_mat, low_xf, Vector3(box_size.x, base_h, box_size.z), true)
	_append_visual_box("wall_up", upper_mat, up_xf, Vector3(box_size.x, upper_h, box_size.z), true)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = box_size
	_cur_col_entries.append({"shape": box, "xf": xf})
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = box
		col.transform = xf
		_cur_body.add_child(col)


func _build_solid_face(base_y: float, level_h: float, offset_z: float, rot_y: float, span: float, wall_mat: Material, wall_low_mat: Material) -> void:
	var wall_basis: Basis = Basis(Vector3.UP, rot_y)
	_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(0.0, base_y + level_h * 0.5, offset_z)), Vector3(span, level_h, WALL_THICK), wall_mat, wall_low_mat)


func _build_door_face(
	base_y: float,
	level_h: float,
	offset_z: float,
	rot_y: float,
	span: float,
	door_w: float,
	door_h: float,
	door_offset_x: float,
	has_ramp: bool,
	wall_mat: Material,
	wall_low_mat: Material,
	trim_mat: Material,
	beacon_mat: Material,
	is_wide_header: bool,
	outward_local: Vector3
) -> void:
	var wall_basis: Basis = Basis(Vector3.UP, rot_y)
	var half_span: float = span * 0.5
	var frame_thick: float = 0.20
	var header_h: float = 0.20
	var total_open_w: float = door_w + frame_thick * 2.0
	var left_edge: float = door_offset_x - total_open_w * 0.5
	var right_edge: float = door_offset_x + total_open_w * 0.5
	var left_w: float = maxf(left_edge - (-half_span), 0.0)
	var right_w: float = maxf(half_span - right_edge, 0.0)

	if left_w > 0.12:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(-half_span + left_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(left_w, level_h, WALL_THICK), wall_mat, wall_low_mat)
	if right_w > 0.12:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(half_span - right_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(right_w, level_h, WALL_THICK), wall_mat, wall_low_mat)

	for sx: float in [-1.0, 1.0]:
		var jamb_x: float = door_offset_x + sx * (door_w * 0.5 + frame_thick * 0.5)
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(jamb_x, base_y + door_h * 0.5, offset_z)), Vector3(frame_thick, door_h, WALL_THICK + 0.12))

	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(door_offset_x, base_y + door_h + header_h * 0.5, offset_z)), Vector3(total_open_w, header_h, WALL_THICK + 0.16))

	var lintel_bot: float = door_h + header_h
	var lintel_h: float = level_h - lintel_bot
	if lintel_h > 0.08:
		_append_solid_box("wall_up", wall_mat, Transform3D(wall_basis, wall_basis * Vector3(door_offset_x, base_y + lintel_bot + lintel_h * 0.5, offset_z)), Vector3(total_open_w, lintel_h, WALL_THICK))

	if is_wide_header and has_ramp:
		var sig_z: float = offset_z + (0.30 if offset_z >= 0.0 else -0.30)
		_append_visual_box("beacon", beacon_mat, Transform3D(wall_basis, wall_basis * Vector3(door_offset_x, base_y + door_h + header_h + 0.16, sig_z)), Vector3(door_w * 0.80, 0.12, 0.08), false)

	if has_ramp:
		var sconce_y: float = base_y + minf(door_h + header_h + 0.14, level_h - 0.18)
		_append_porch_sconce(_cur_building_root, wall_basis, door_offset_x, sconce_y, offset_z, outward_local, trim_mat, beacon_mat, _cur_building_is_night)
		_append_entrance_ramp_and_register(wall_basis, offset_z, door_w, door_offset_x, trim_mat, outward_local)


func _build_window_face(
	base_y: float,
	level_h: float,
	offset_z: float,
	rot_y: float,
	span: float,
	win_w: float,
	sill_h: float,
	top_y: float,
	win_offset_x: float,
	wall_mat: Material,
	wall_low_mat: Material,
	trim_mat: Material
) -> void:
	var wall_basis: Basis = Basis(Vector3.UP, rot_y)
	var win_frame_w: float = 0.16
	var win_trim_h: float = 0.14
	var eff_win_w: float = minf(win_w, maxf(span - 1.50 - win_frame_w * 2.0, 1.20))
	var total_win_w: float = eff_win_w + win_frame_w * 2.0
	var half_span: float = span * 0.5
	var left_w: float = maxf((win_offset_x - total_win_w * 0.5) - (-half_span), 0.0)
	var right_w: float = maxf(half_span - (win_offset_x + total_win_w * 0.5), 0.0)

	if left_w > 0.12:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(-half_span + left_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(left_w, level_h, WALL_THICK), wall_mat, wall_low_mat)
	if right_w > 0.12:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(half_span - right_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(right_w, level_h, WALL_THICK), wall_mat, wall_low_mat)

	var sill_wall_h: float = maxf(sill_h - win_trim_h, 0.20)
	_append_solid_box("wall_low", wall_low_mat, Transform3D(wall_basis, wall_basis * Vector3(win_offset_x, base_y + sill_wall_h * 0.5, offset_z)), Vector3(total_win_w, sill_wall_h, WALL_THICK))
	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(win_offset_x, base_y + sill_h - win_trim_h * 0.5, offset_z)), Vector3(total_win_w, win_trim_h, WALL_THICK + 0.16))

	var win_open_h: float = maxf(top_y - sill_h, 0.40)
	for sx: float in [-1.0, 1.0]:
		var jx: float = win_offset_x + sx * (eff_win_w * 0.5 + win_frame_w * 0.5)
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(jx, base_y + sill_h + win_open_h * 0.5, offset_z)), Vector3(win_frame_w, win_open_h, WALL_THICK + 0.12))

	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(win_offset_x, base_y + top_y + win_trim_h * 0.5, offset_z)), Vector3(total_win_w, win_trim_h, WALL_THICK + 0.16))

	var lintel_bot_w: float = top_y + win_trim_h
	var top_h: float = level_h - lintel_bot_w
	if top_h > 0.08:
		_append_solid_box("wall_up", wall_mat, Transform3D(wall_basis, wall_basis * Vector3(win_offset_x, base_y + lintel_bot_w + top_h * 0.5, offset_z)), Vector3(total_win_w, top_h, WALL_THICK))


func _build_dual_door_window_face(
	base_y: float,
	level_h: float,
	offset_z: float,
	rot_y: float,
	span: float,
	door_on_left: bool,
	wall_mat: Material,
	wall_low_mat: Material,
	trim_mat: Material,
	beacon_mat: Material,
	outward_local: Vector3
) -> void:
	var wall_basis: Basis = Basis(Vector3.UP, rot_y)
	var half_span: float = span * 0.5
	var door_w: float = 2.60
	var win_w: float = 2.45
	var d_frame: float = 0.20
	var w_frame: float = 0.16
	var d_tot: float = door_w + d_frame * 2.0
	var w_tot: float = win_w + w_frame * 2.0
	var slot_cx: float = clampf(span * 0.24, 2.35, 2.85)
	var door_x: float = -slot_cx if door_on_left else slot_cx
	var win_x: float = slot_cx if door_on_left else -slot_cx

	# Outer wall piers + central dividing pier computed strictly with zero overlap.
	var left_item_edge: float = minf(door_x - d_tot * 0.5, win_x - w_tot * 0.5)
	var right_item_edge: float = maxf(door_x + d_tot * 0.5, win_x + w_tot * 0.5)
	var mid_left: float = (door_x + d_tot * 0.5) if door_on_left else (win_x + w_tot * 0.5)
	var mid_right: float = (win_x - w_tot * 0.5) if door_on_left else (door_x - d_tot * 0.5)

	var left_w: float = maxf(left_item_edge - (-half_span), 0.0)
	var right_w: float = maxf(half_span - right_item_edge, 0.0)
	var mid_w: float = maxf(mid_right - mid_left, 0.0)
	if left_w > 0.10:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(-half_span + left_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(left_w, level_h, WALL_THICK), wall_mat, wall_low_mat)
	if mid_w > 0.10:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3((mid_left + mid_right) * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(mid_w, level_h, WALL_THICK), wall_mat, wall_low_mat)
	if right_w > 0.10:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(half_span - right_w * 0.5, base_y + level_h * 0.5, offset_z)), Vector3(right_w, level_h, WALL_THICK), wall_mat, wall_low_mat)

	# Door frame, lintel, porch sconce & ramp
	var header_h: float = 0.20
	for sx: float in [-1.0, 1.0]:
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(door_x + sx * (door_w * 0.5 + d_frame * 0.5), base_y + DOOR_HEIGHT * 0.5, offset_z)), Vector3(d_frame, DOOR_HEIGHT, WALL_THICK + 0.12))
	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(door_x, base_y + DOOR_HEIGHT + header_h * 0.5, offset_z)), Vector3(d_tot, header_h, WALL_THICK + 0.16))
	var d_lintel_h: float = level_h - (DOOR_HEIGHT + header_h)
	if d_lintel_h > 0.08:
		_append_solid_box("wall_up", wall_mat, Transform3D(wall_basis, wall_basis * Vector3(door_x, base_y + DOOR_HEIGHT + header_h + d_lintel_h * 0.5, offset_z)), Vector3(d_tot, d_lintel_h, WALL_THICK))
	var sconce_y: float = base_y + minf(DOOR_HEIGHT + header_h + 0.14, level_h - 0.18)
	_append_porch_sconce(_cur_building_root, wall_basis, door_x, sconce_y, offset_z, outward_local, trim_mat, beacon_mat, _cur_building_is_night)
	_append_entrance_ramp_and_register(wall_basis, offset_z, door_w, door_x, trim_mat, outward_local)

	# Window sill, frame & lintel
	var w_trim_h: float = 0.14
	var sill_wall_h: float = maxf(WIN_SILL_H - w_trim_h, 0.20)
	_append_solid_box("wall_low", wall_low_mat, Transform3D(wall_basis, wall_basis * Vector3(win_x, base_y + sill_wall_h * 0.5, offset_z)), Vector3(w_tot, sill_wall_h, WALL_THICK))
	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(win_x, base_y + WIN_SILL_H - w_trim_h * 0.5, offset_z)), Vector3(w_tot, w_trim_h, WALL_THICK + 0.16))
	var w_open_h: float = maxf(WIN_TOP_Y - WIN_SILL_H, 0.40)
	for sx: float in [-1.0, 1.0]:
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(win_x + sx * (win_w * 0.5 + w_frame * 0.5), base_y + WIN_SILL_H + w_open_h * 0.5, offset_z)), Vector3(w_frame, w_open_h, WALL_THICK + 0.12))
	_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(win_x, base_y + WIN_TOP_Y + w_trim_h * 0.5, offset_z)), Vector3(w_tot, w_trim_h, WALL_THICK + 0.16))
	var w_lintel_h: float = level_h - (WIN_TOP_Y + w_trim_h)
	if w_lintel_h > 0.08:
		_append_solid_box("wall_up", wall_mat, Transform3D(wall_basis, wall_basis * Vector3(win_x, base_y + WIN_TOP_Y + w_trim_h + w_lintel_h * 0.5, offset_z)), Vector3(w_tot, w_lintel_h, WALL_THICK))


func _build_dual_window_face(
	base_y: float,
	level_h: float,
	offset_z: float,
	rot_y: float,
	span: float,
	wall_mat: Material,
	wall_low_mat: Material,
	trim_mat: Material
) -> void:
	var wall_basis: Basis = Basis(Vector3.UP, rot_y)
	var half_span: float = span * 0.5
	var win_w: float = 2.45
	var w_frame: float = 0.16
	var w_tot: float = win_w + w_frame * 2.0
	var slot_cx: float = clampf(span * 0.24, 2.35, 2.75)

	var outer_w: float = maxf(half_span - (slot_cx + w_tot * 0.5), 0.0)
	var mid_w: float = maxf((slot_cx - w_tot * 0.5) * 2.0, 0.0)
	if outer_w > 0.10:
		for sx: float in [-1.0, 1.0]:
			_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(sx * (half_span - outer_w * 0.5), base_y + level_h * 0.5, offset_z)), Vector3(outer_w, level_h, WALL_THICK), wall_mat, wall_low_mat)
	if mid_w > 0.10:
		_append_two_tone_wall_box(Transform3D(wall_basis, wall_basis * Vector3(0.0, base_y + level_h * 0.5, offset_z)), Vector3(mid_w, level_h, WALL_THICK), wall_mat, wall_low_mat)

	var w_trim_h: float = 0.14
	var sill_wall_h: float = maxf(WIN_SILL_H - w_trim_h, 0.20)
	var w_open_h: float = maxf(WIN_TOP_Y - WIN_SILL_H, 0.40)
	var w_lintel_h: float = level_h - (WIN_TOP_Y + w_trim_h)
	for wx: float in [-slot_cx, slot_cx]:
		_append_solid_box("wall_low", wall_low_mat, Transform3D(wall_basis, wall_basis * Vector3(wx, base_y + sill_wall_h * 0.5, offset_z)), Vector3(w_tot, sill_wall_h, WALL_THICK))
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(wx, base_y + WIN_SILL_H - w_trim_h * 0.5, offset_z)), Vector3(w_tot, w_trim_h, WALL_THICK + 0.16))
		for sx: float in [-1.0, 1.0]:
			_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(wx + sx * (win_w * 0.5 + w_frame * 0.5), base_y + WIN_SILL_H + w_open_h * 0.5, offset_z)), Vector3(w_frame, w_open_h, WALL_THICK + 0.12))
		_append_solid_box("trim", trim_mat, Transform3D(wall_basis, wall_basis * Vector3(wx, base_y + WIN_TOP_Y + w_trim_h * 0.5, offset_z)), Vector3(w_tot, w_trim_h, WALL_THICK + 0.16))
		if w_lintel_h > 0.08:
			_append_solid_box("wall_up", wall_mat, Transform3D(wall_basis, wall_basis * Vector3(wx, base_y + WIN_TOP_Y + w_trim_h + w_lintel_h * 0.5, offset_z)), Vector3(w_tot, w_lintel_h, WALL_THICK))


func _append_entrance_ramp_and_register(wall_basis: Basis, offset_z: float, door_w: float, door_offset_x: float, trim_mat: Material, outward_local: Vector3) -> void:
	var out_sign: float = 1.0 if offset_z >= 0.0 else -1.0
	var ramp_dy: float = FLOOR_TOP_Y - RAMP_BOTTOM_Y
	var ramp_thick: float = 0.22
	var ramp_slope_len: float = sqrt(RAMP_LEN * RAMP_LEN + ramp_dy * ramp_dy)
	var pitch_abs: float = atan2(ramp_dy, RAMP_LEN)
	var ramp_pitch: float = pitch_abs * out_sign
	var plinth_edge: float = absf(offset_z) + 0.26
	var z_mid: float = plinth_edge + RAMP_LEN * 0.5 - sin(pitch_abs) * (ramp_thick * 0.5)
	var y_mid: float = (FLOOR_TOP_Y + RAMP_BOTTOM_Y) * 0.5 - cos(pitch_abs) * (ramp_thick * 0.5)
	var ramp_local_pos: Vector3 = wall_basis * Vector3(door_offset_x, y_mid, out_sign * z_mid)
	_append_solid_box("trim", trim_mat, Transform3D(wall_basis * Basis(Vector3.RIGHT, ramp_pitch), ramp_local_pos), Vector3(door_w, ramp_thick, ramp_slope_len))

	var door_center_local: Vector3 = wall_basis * Vector3(door_offset_x, FLOOR_TOP_Y, offset_z)
	var outside_local: Vector3 = door_center_local + outward_local * (WALL_THICK * 0.5 + RAMP_LEN + 1.95)
	var inside_local: Vector3 = door_center_local - outward_local * 2.15
	var outside_world: Vector3 = _cur_building_xf * outside_local
	_doorway_records.append({
		"building_idx": _cur_building_idx,
		"building_xf": _cur_building_xf,
		"door_center_local": door_center_local,
		"outside_local": outside_local,
		"inside_local": inside_local,
		"outward_local": outward_local,
		"door_width": door_w,
		"outside_world": outside_world,
		"door_world": _cur_building_xf * door_center_local,
	})

	var clear_world: Vector3 = _cur_building_xf * (door_center_local + outward_local * (RAMP_LEN + 1.25))
	_hollow_sphere.register_obstacle(clear_world.normalized(), 3.0)

	var lamp_offset_z: float = offset_z + out_sign * (WALL_THICK * 0.5 + RAMP_LEN + 0.60)
	var lamp_sides: Array[float] = [1.0]
	if _cur_building_is_night and (offset_z > 0.0 or outward_local.x > 0.5):
		lamp_sides = [-1.0, 1.0]
	for sgn: float in lamp_sides:
		var lamp_local: Vector3 = wall_basis * Vector3(door_offset_x + sgn * (door_w * 0.5 + 1.35), 0.0, lamp_offset_z)
		var lamp_world: Vector3 = _cur_building_xf * lamp_local
		var face_world: Vector3 = (_cur_building_xf * (wall_basis * Vector3(door_offset_x, 0.0, lamp_offset_z))) - lamp_world
		_entrance_lamp_anchors.append({
			"dir": lamp_world.normalized(),
			"face_dir": face_world,
			"building_idx": _cur_building_idx,
		})


func _get_batch_st(label: String, mat: Material, cast_shadow: bool) -> SurfaceTool:
	var key: int = mat.get_instance_id()
	if _mat_batches.has(key):
		if cast_shadow:
			(_mat_batches[key] as Dictionary)["shadow"] = true
		return (_mat_batches[key] as Dictionary)["st"] as SurfaceTool
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mat_batches[key] = {
		"st": st,
		"mat": mat,
		"label": label,
		"shadow": cast_shadow,
	}
	return st


func _append_visual_box(label: String, mat: Material, local_xf: Transform3D, box_size: Vector3, cast_shadow: bool) -> void:
	if _unit_box_mesh == null or mat == null:
		return
	var scale_xf: Transform3D = local_xf * Transform3D(Basis.IDENTITY.scaled(box_size), Vector3.ZERO)
	var st: SurfaceTool = _get_batch_st(label, mat, cast_shadow)
	st.append_from(_unit_box_mesh, 0, scale_xf)


func _append_solid_box(label: String, mat: Material, local_xf: Transform3D, box_size: Vector3) -> void:
	_append_visual_box(label, mat, local_xf, box_size, true)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = box_size
	_cur_col_entries.append({"shape": box, "xf": local_xf})
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = box
		col.transform = local_xf
		_cur_body.add_child(col)


func _append_solid_part(asset_path: String, local_xf: Transform3D, target_size: Vector3, col_size: Vector3) -> void:
	_append_visual_part(asset_path, local_xf, target_size)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = col_size
	_cur_col_entries.append({"shape": box, "xf": local_xf})
	if _cur_body != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = box
		col.transform = local_xf
		_cur_body.add_child(col)


func _append_visual_part(asset_path: String, local_xf: Transform3D, target_size: Vector3) -> void:
	if not ResourceLoader.exists(asset_path):
		return
	var entry: Dictionary = _get_mesh_entry(asset_path)
	if entry.is_empty():
		return
	var aabb: AABB = entry["aabb"] as AABB
	var scale_vec: Vector3 = Vector3(
		target_size.x / maxf(aabb.size.x, 0.05),
		target_size.y / maxf(aabb.size.y, 0.05),
		target_size.z / maxf(aabb.size.z, 0.05)
	)
	var center: Vector3 = (aabb.position + aabb.size * 0.5) * scale_vec
	var part_root_xf: Transform3D = local_xf * Transform3D(Basis.IDENTITY, -center) * Transform3D(Basis.IDENTITY.scaled(scale_vec), Vector3.ZERO)
	var lbl: String = asset_path.get_file().get_basename()
	var cast_sh: bool = asset_path.contains("pillar") or asset_path.contains("column")
	for p_var: Variant in (entry["parts"] as Array):
		var part: Dictionary = p_var as Dictionary
		var mat_ref: Material = part["mat"] as Material
		var st: SurfaceTool = _get_batch_st(lbl, mat_ref, cast_sh)
		st.append_from(part["mesh"] as Mesh, int(part["surface"]), part_root_xf * (part["rel_xf"] as Transform3D))


func _get_mesh_entry(asset_path: String) -> Dictionary:
	if _mesh_parts_cache.has(asset_path):
		return _mesh_parts_cache[asset_path] as Dictionary

	var packed: PackedScene = _packed_cache.get(asset_path) as PackedScene
	if packed == null:
		packed = load(asset_path) as PackedScene
		if packed == null:
			return {}
		_packed_cache[asset_path] = packed

	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return {}
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(temp, meshes)

	var has_b: bool = false
	var combined: AABB = AABB()
	var parts: Array = []
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var rel: Transform3D = _rel_transform(temp, mi)
		var lb: AABB = rel * mi.get_aabb()
		if not has_b:
			combined = lb
			has_b = true
		else:
			combined = combined.merge(lb)
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = _get_stylized_mat(asset_path, mi.get_active_material(s))
			parts.append({
				"mesh": mi.mesh,
				"surface": s,
				"rel_xf": rel,
				"mat": mat,
			})
	temp.free()
	var out: Dictionary = {"aabb": combined, "parts": parts} if has_b else {}
	_mesh_parts_cache[asset_path] = out
	return out


func _get_stylized_mat(asset_path: String, src_mat: Material) -> Material:
	if not (src_mat is BaseMaterial3D):
		return src_mat
	var base: BaseMaterial3D = src_mat as BaseMaterial3D
	var tex_path: String = base.albedo_texture.resource_path if base.albedo_texture != null else ""
	var pack_dir: String = asset_path.get_base_dir().get_file()
	var key: String = "bld|%s|%s|%s" % [pack_dir, tex_path, base.albedo_color.to_html(true)]
	if tex_path == "":
		key += "|%s" % str(src_mat.get_rid())
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	var cached: Material = ToonMaterialHelper.create_toon_material(
		_toon_shader,
		src_mat,
		_mat_cache,
		key,
		Color(0.96, 0.98, 1.0, 1.0),
		Color(0.24, 0.36, 0.56, 1.0),
		Color(0.98, 0.90, 0.72, 1.0),
		0.14,
		3.0,
		null,
		0.0,
		false,
		0.0,
		-1.0,
		true
	)
	if cached == src_mat:
		var dup: BaseMaterial3D = src_mat.duplicate() as BaseMaterial3D
		dup.metallic = 0.0
		dup.roughness = 0.78
		dup.cull_mode = BaseMaterial3D.CULL_DISABLED
		cached = dup
		_mat_cache[key] = cached
	return cached


func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_list)


func _rel_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
