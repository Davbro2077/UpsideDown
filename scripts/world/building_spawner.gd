class_name BuildingSpawner
extends Node3D

@export var hollow_sphere_path: NodePath
@export var building_count: int = 10
@export var scatter_seed: int = 505
@export var create_colliders: bool = true
@export var min_spacing: float = 25.0

const SS_WALL_PATH: String = "res://assets/models/buildings/space_station/wall.glb"
const SS_WALL_DETAIL_PATH: String = "res://assets/models/buildings/space_station/wall-detail.glb"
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
var _beacon_mat: StandardMaterial3D = null
var _trim_mat: StandardMaterial3D = null
var _building_footprints: Array[Dictionary] = []
var _building_positions: Array[Vector3] = []
var _spawn_transforms: Array[Transform3D] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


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

	_spawn_buildings()


func get_building_footprints() -> Array[Dictionary]:
	return _building_footprints


func get_building_positions() -> Array[Vector3]:
	return _building_positions


func get_spawn_count() -> int:
	return _spawn_transforms.size()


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

	# Score each building by nearest opponent distance, then pick randomly among the top 3 safest buildings.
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


func _spawn_buildings() -> void:
	_building_footprints.clear()
	_building_positions.clear()
	_spawn_transforms.clear()
	_rng.seed = scatter_seed

	var placed: int = 0
	var attempts: int = 0
	var max_attempts: int = 520

	# Always try placing first building near southern pole so players spawn near a scenic vista immediately.
	var geyser_positions: Array[Vector3] = []
	var gs_node: Node = get_parent().get_node_or_null("GravityGeyserSpawner") if get_parent() != null else null
	if gs_node != null and gs_node.has_method("get_geyser_positions"):
		var raw_g: Variant = gs_node.call("get_geyser_positions")
		if raw_g is Array:
			for g_var: Variant in (raw_g as Array):
				if g_var is Vector3:
					geyser_positions.append(g_var as Vector3)

	while placed < building_count and attempts < max_attempts:
		attempts += 1
		var dir: Vector3 = _random_dir()
		if placed == 0 and attempts <= 18:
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
			if surf_pos.distance_to(bp) < min_spacing:
				too_close = true
				break
		if not too_close:
			for gp: Vector3 in geyser_positions:
				if surf_pos.distance_to(gp) < 10.5:
					too_close = true
					break
		if too_close:
			continue

		# Build archetype (0=Bunker, 1=Pavilion, 2=Depot)
		var archetype: int = placed % 3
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

		_assemble_building(root, w_len, d_len, archetype)

		var spawn_local: Vector3 = Vector3(0.0, FLOOR_TOP_Y + 0.08, 0.0)
		var spawn_world: Vector3 = root.transform * spawn_local
		var spawn_basis: Basis = basis
		_spawn_transforms.append(Transform3D(spawn_basis, spawn_world))
		_building_positions.append(surf_pos)
		_building_footprints.append({"pos": surf_pos, "radius": fp_radius})
		_hollow_sphere.register_obstacle(dir, fp_radius + 0.9)
		placed += 1


func _assemble_building(root: Node3D, w: float, d: float, archetype: int) -> void:
	var hw: float = w * 0.5
	var hd: float = d * 0.5

	# 1. Heavy leveled foundation plinth (prevents curved sphere wall from ever poking through or leaving gaps).
	var plinth_h: float = FLOOR_TOP_Y + PLINTH_DEPTH
	var plinth_y: float = FLOOR_TOP_Y - plinth_h * 0.5
	_add_solid_part(root, SS_FLOOR_PATH, Vector3(0.0, plinth_y, 0.0), Vector3(w + 0.6, plinth_h, d + 0.6), 0.0, Vector3(w + 0.6, plinth_h, d + 0.6))

	# Clean sci-fi inner floor plate inlay for sharp visual contrast
	_add_visual_part(root, SS_FLOOR_DETAIL_PATH, Vector3(0.0, FLOOR_TOP_Y + 0.008, 0.0), Vector3(w - 0.8, 0.06, d - 0.8), 0.0)

	# 2. Corner structural pillars
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_solid_part(
				root,
				SS_PILLAR_PATH,
				Vector3(sx * hw, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, sz * hd),
				Vector3(0.68, WALL_HEIGHT + 0.12, 1.24),
				0.0,
				Vector3(0.62, WALL_HEIGHT + 0.12, 0.62)
			)

	# 3. Four perimeter walls (0=door, 1=window, 2=solid) per archetype
	# Order: Front (+Z), Back (-Z), Right (+X), Left (-X)
	var sides: Array[int] = [0, 0, 1, 1]
	if archetype == 1:
		sides = [0, 1, 0, 0]
	elif archetype == 2:
		sides = [0, 1, 0, 1]

	_build_wall_side(root, w, hd, 0.0, Vector3(0.0, 0.0, hd), sides[0])      # +Z Front
	_build_wall_side(root, w, hd, PI, Vector3(0.0, 0.0, -hd), sides[1])      # -Z Back
	_build_wall_side(root, d, hw, PI * 0.5, Vector3(hw, 0.0, 0.0), sides[2]) # +X Right
	_build_wall_side(root, d, hw, -PI * 0.5, Vector3(-hw, 0.0, 0.0), sides[3]) # -X Left

	# 4. Overhanging flat armored roof (protects against opposite-hemisphere snipers!)
	var roof_h: float = 0.44
	_add_solid_part(
		root,
		BK_ROOF_PATH,
		Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT + roof_h * 0.5, 0.0),
		Vector3((w + 1.4) * 0.5, roof_h * 2.5, (d + 1.4) * 0.5),
		0.0,
		Vector3(w + 1.2, roof_h, d + 1.2)
	)

	# Glowing roof-corner marker strips so players visually read buildings across the sphere
	var beacon_mesh: BoxMesh = BoxMesh.new()
	beacon_mesh.size = Vector3(1.1, 0.14, 0.18)
	for sz_b: float in [-1.0, 1.0]:
		var b_mi: MeshInstance3D = MeshInstance3D.new()
		b_mi.mesh = beacon_mesh
		b_mi.material_override = _beacon_mat
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_mi.position = Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT + 0.18, sz_b * (hd + 0.58))
		root.add_child(b_mi)

	# 5. Interior tactical cover props (keeps center spawn point 0,FLOOR_TOP_Y,0 clear!)
	if archetype == 0:
		_add_solid_part(root, SS_CONTAINER_PATH, Vector3(-1.85, FLOOR_TOP_Y + 0.62, -1.65), Vector3(1.95, 2.05, 1.95), 0.35, Vector3(1.12, 1.23, 1.12))
		_add_solid_part(root, SS_CONSOLE_PATH, Vector3(2.0, FLOOR_TOP_Y + 0.56, 1.85), Vector3(1.45, 1.85, 1.45), -0.6, Vector3(1.30, 1.12, 1.0))
	elif archetype == 1:
		_add_solid_part(root, SS_BARRIER_PATH, Vector3(0.0, FLOOR_TOP_Y + 0.62, -1.75), Vector3(1.35, 1.24, 0.65), 0.0, Vector3(1.48, 1.24, 0.72))
		_add_solid_part(root, SS_CONTAINER_PATH, Vector3(2.45, FLOOR_TOP_Y + 0.56, 1.35), Vector3(1.7, 1.85, 1.7), 0.1, Vector3(0.98, 1.12, 0.98))
	else:
		_add_solid_part(root, SS_CONTAINER_PATH, Vector3(-1.85, FLOOR_TOP_Y + 0.62, 1.75), Vector3(1.9, 2.05, 1.9), -0.25, Vector3(1.10, 1.23, 1.10))
		_add_solid_part(root, SS_BARRIER_PATH, Vector3(1.75, FLOOR_TOP_Y + 0.62, -1.75), Vector3(1.35, 1.24, 0.65), PI * 0.25, Vector3(1.48, 1.24, 0.72))


func _build_wall_side(root: Node3D, span: float, _dist: float, rot_y: float, offset: Vector3, kind: int) -> void:
	var side_node: Node3D = Node3D.new()
	side_node.position = offset
	side_node.rotation.y = rot_y
	root.add_child(side_node)

	if kind == 0:
		# Wide open doorway (DOOR_WIDTH x DOOR_HEIGHT) — 100% hollow & walkable!
		var wing_w: float = maxf((span - DOOR_WIDTH) * 0.5, 0.8)
		var wing_x: float = (DOOR_WIDTH + wing_w) * 0.5
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(-wing_x, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0), Vector3(wing_w, WALL_HEIGHT, WALL_THICK * 3.33), 0.0, Vector3(wing_w, WALL_HEIGHT, WALL_THICK))
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(wing_x, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0), Vector3(wing_w, WALL_HEIGHT, WALL_THICK * 3.33), 0.0, Vector3(wing_w, WALL_HEIGHT, WALL_THICK))
		# Lintel header above doorway (clean flat wall panel, no protruding roof caps)
		var lintel_h: float = WALL_HEIGHT - DOOR_HEIGHT
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(0.0, FLOOR_TOP_Y + DOOR_HEIGHT + lintel_h * 0.5, 0.0), Vector3(DOOR_WIDTH + 0.2, lintel_h, WALL_THICK * 3.45), 0.0, Vector3(DOOR_WIDTH + 0.1, lintel_h, WALL_THICK))
		# Glowing doorway threshold bar
		var strip_m: BoxMesh = BoxMesh.new()
		strip_m.size = Vector3(DOOR_WIDTH - 0.15, 0.08, 0.12)
		var strip_mi: MeshInstance3D = MeshInstance3D.new()
		strip_mi.mesh = strip_m
		strip_mi.material_override = _beacon_mat
		strip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip_mi.position = Vector3(0.0, FLOOR_TOP_Y + DOOR_HEIGHT + 0.02, 0.25)
		side_node.add_child(strip_mi)
		# Gentle entry ramp leading from terrain up to floor level
		_add_ramp(side_node, DOOR_WIDTH + 0.2, 2.2)
	elif kind == 1:
		# Wide tactical shooting window (sill 1.18m, open slit 1.18..2.65m, header 2.65..4.20m)
		var wing_w2: float = maxf((span - WIN_WIDTH) * 0.5, 0.8)
		var wing_x2: float = (WIN_WIDTH + wing_w2) * 0.5
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(-wing_x2, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK * 3.33), 0.0, Vector3(wing_w2, WALL_HEIGHT, WALL_THICK))
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(wing_x2, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0), Vector3(wing_w2, WALL_HEIGHT, WALL_THICK * 3.33), 0.0, Vector3(wing_w2, WALL_HEIGHT, WALL_THICK))
		# Lower sill wall
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(0.0, FLOOR_TOP_Y + WIN_SILL_H * 0.5, 0.0), Vector3(WIN_WIDTH + 0.1, WIN_SILL_H, WALL_THICK * 3.33), 0.0, Vector3(WIN_WIDTH + 0.05, WIN_SILL_H, WALL_THICK))
		# Upper header wall
		var top_h: float = WALL_HEIGHT - WIN_TOP_Y
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(0.0, FLOOR_TOP_Y + WIN_TOP_Y + top_h * 0.5, 0.0), Vector3(WIN_WIDTH + 0.1, top_h, WALL_THICK * 3.33), 0.0, Vector3(WIN_WIDTH + 0.05, top_h, WALL_THICK))
	else:
		_add_solid_part(side_node, SS_WALL_PATH, Vector3(0.0, FLOOR_TOP_Y + WALL_HEIGHT * 0.5, 0.0), Vector3(span, WALL_HEIGHT, WALL_THICK * 3.33), 0.0, Vector3(span, WALL_HEIGHT, WALL_THICK))


func _add_ramp(side_node: Node3D, width: float, length: float) -> void:
	var slope_len: float = sqrt(length * length + FLOOR_TOP_Y * FLOOR_TOP_Y)
	var tilt: float = atan2(FLOOR_TOP_Y, length)
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(width, 0.24, slope_len)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = _trim_mat
	mi.position = Vector3(0.0, FLOOR_TOP_Y * 0.5 - 0.12, length * 0.5 + 0.14)
	mi.rotation.x = tilt
	side_node.add_child(mi)
	if create_colliders:
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(width, 0.24, slope_len)
		col.shape = box
		body.position = mi.position
		body.rotation = mi.rotation
		body.add_child(col)
		side_node.add_child(body)


func _add_solid_part(parent: Node3D, asset_path: String, center_pos: Vector3, scale_v: Vector3, rot_y: float, col_size: Vector3) -> void:
	_add_visual_part(parent, asset_path, center_pos, scale_v, rot_y)
	if create_colliders:
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = center_pos
		body.rotation.y = rot_y
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = col_size
		col.shape = box
		body.add_child(col)
		parent.add_child(body)


func _add_visual_part(parent: Node3D, asset_path: String, center_pos: Vector3, scale_v: Vector3, rot_y: float) -> void:
	var packed: PackedScene = _get_packed(asset_path)
	if packed == null:
		return
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		return
	# Center model vertically around center_pos (Kenney GLB origins sit at bottom y=0)
	var holder: Node3D = Node3D.new()
	holder.position = center_pos
	holder.rotation.y = rot_y
	holder.add_child(model)
	model.scale = scale_v
	var raw_h: float = 0.30 if asset_path.ends_with("floor.glb") or asset_path.ends_with("floor-detail.glb") else (0.40 if asset_path.contains("roof-flat") else (0.60 if asset_path.contains("container") or asset_path.contains("computer") else 1.0))
	model.position.y = -raw_h * 0.5 * scale_v.y
	_apply_toon_materials(model)
	parent.add_child(holder)


func _get_packed(path: String) -> PackedScene:
	if _packed_cache.has(path):
		return _packed_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var p: PackedScene = load(path) as PackedScene
	if p != null:
		_packed_cache[path] = p
	return p


func _apply_toon_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat == null:
					continue
				var key: String = "bld|" + (src_mat.resource_name if src_mat.resource_name != "" else str(src_mat.get_rid()))
				var cached: Material = ToonMaterialHelper.create_toon_material(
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
				mi.set_surface_override_material(s, cached)
	for c: Node in node.get_children():
		_apply_toon_materials(c)


func _random_dir() -> Vector3:
	var u: float = _rng.randf_range(-1.0, 1.0)
	var phi: float = _rng.randf_range(0.0, TAU)
	var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
	return Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
