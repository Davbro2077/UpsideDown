class_name LampSpawner
extends Node3D

@export var hollow_sphere_path: NodePath
@export var building_spawner_path: NodePath
@export var shooter_props_path: NodePath
@export var geyser_spawner_path: NodePath
@export var create_colliders: bool = true

const LAMP_SINGLE_GLB: String = "res://assets/models/blender/street_lamppost_single.glb"
const LAMP_DOUBLE_GLB: String = "res://assets/models/blender/street_lamppost_double.glb"
const LANTERN_GLB: String = "res://assets/models/blender/camp_lantern.glb"

var _hollow_sphere: HollowSphere = null
var _building_spawner: BuildingSpawner = null
var _shooter_props: ShooterPropSpawner = null
var _geyser_spawner: GravityGeyserSpawner = null
var _fixtures_root: Node3D = null
var _colliders_body: StaticBody3D = null
var _lamp_count: int = 0
var _street_lamp_positions: Array[Vector3] = []
var _is_night_active: bool = false
var _spawned: bool = false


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
	var lantern_packed: PackedScene = load(LANTERN_GLB) as PackedScene if ResourceLoader.exists(LANTERN_GLB) else null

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
	halo_mat.albedo_color = Color(1.0, 0.80, 0.42, 0.11)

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

	# 1. Street lamp posts outside every outpost building entrance (never blocking doorway/ramp).
	if _building_spawner != null:
		var anchors: Array[Dictionary] = _building_spawner.get_entrance_lamp_anchors()
		for i: int in range(anchors.size()):
			var rec: Dictionary = anchors[i]
			var dir: Vector3 = (rec["dir"] as Vector3).normalized()
			var pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
			if _is_too_close_to_list(pos, geyser_positions, 3.6):
				continue
			var use_double: bool = (i % 3 == 0) and double_packed != null
			var packed: PackedScene = double_packed if use_double else single_packed
			var xf: Transform3D = _compute_lamp_xf(dir, rec.get("face_dir", Vector3.ZERO) as Vector3)
			_spawn_fixture(
				"BuildingLamp_%d" % i,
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

	# 2. Street lamp posts near jump pads (offset safely 4.2 m away so ramps stay 100% clear).
	var pad_idx: int = 0
	for g_pos: Vector3 in geyser_positions:
		if pad_idx >= 8:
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
		var surf_pos: Vector3 = _hollow_sphere.get_surface_point_at(cand_dir)
		if _is_too_close_to_list(surf_pos, geyser_positions, 3.6):
			continue
		if _is_dir_too_close(cand_dir, placed_dirs, 0.12):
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

	# 3. Warm camp lanterns beside survivor camps & cover clusters.
	if _shooter_props != null:
		var anchors_c: Array[Vector3] = _shooter_props.get_cover_anchors()
		var l_count: int = 0
		for c_pos: Vector3 in anchors_c:
			if l_count >= 6:
				break
			var c_dir: Vector3 = c_pos.normalized()
			var up_c: Vector3 = -c_dir
			var ref_c: Vector3 = Vector3.RIGHT if absf(up_c.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
			var side_c: Vector3 = ref_c.cross(up_c).normalized().rotated(up_c, rng.randf_range(0.0, TAU))
			var l_dir: Vector3 = (c_pos + side_c * 1.65).normalized()
			if _hollow_sphere.is_underwater_at(l_dir, 0.20):
				continue
			var l_pos: Vector3 = _hollow_sphere.get_surface_point_at(l_dir)
			if _is_too_close_to_list(l_pos, geyser_positions, 3.6):
				continue
			var xf: Transform3D = _compute_lamp_xf(l_dir, side_c)
			_spawn_fixture(
				"CampLantern_%d" % l_count,
				xf,
				lantern_packed,
				0.58,
				false,
				false,
				bulb_mesh,
				bulb_mat,
				halo_mesh,
				halo_mat,
				null
			)
			l_count += 1

	set_night_mode(_is_night_active)


func _compute_lamp_xf(dir: Vector3, face_dir: Vector3) -> Transform3D:
	var surf_pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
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
	packed: PackedScene,
	target_h: float,
	is_street_post: bool,
	is_double: bool,
	bulb_mesh: SphereMesh,
	bulb_mat: Material,
	halo_mesh: SphereMesh,
	halo_mat: Material,
	pole_col_shape: CylinderShape3D
) -> void:
	var root_n: Node3D = Node3D.new()
	root_n.name = node_name
	root_n.transform = xf

	if packed != null:
		var inst: Node3D = packed.instantiate() as Node3D
		if inst != null:
			var raw_aabb: AABB = _compute_aabb(inst)
			var raw_h: float = maxf(raw_aabb.size.y, 0.1)
			var sc: float = target_h / raw_h
			inst.scale = Vector3.ONE * sc
			inst.position = Vector3(0.0, -raw_aabb.position.y * sc, 0.0)
			_configure_lamp_meshes(inst, bulb_mat)
			root_n.add_child(inst)

	# Warm glowing bulb core + soft halo visible across the whole 144 m sphere.
	var bulb_offsets: Array[Vector3] = []
	if is_street_post and is_double:
		bulb_offsets.append(Vector3(-0.84, 3.60, 0.0))
		bulb_offsets.append(Vector3(0.84, 3.60, 0.0))
	elif is_street_post:
		bulb_offsets.append(Vector3(0.0, 3.56, -0.82))
	else:
		bulb_offsets.append(Vector3(0.0, 0.30, 0.0))

	for boff: Vector3 in bulb_offsets:
		var b_mi: MeshInstance3D = MeshInstance3D.new()
		b_mi.mesh = bulb_mesh
		b_mi.material_override = bulb_mat
		b_mi.position = boff
		b_mi.scale = Vector3.ONE * (0.9 if is_street_post else 0.52)
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(b_mi)

		var h_mi: MeshInstance3D = MeshInstance3D.new()
		h_mi.mesh = halo_mesh
		h_mi.material_override = halo_mat
		h_mi.position = boff
		h_mi.scale = Vector3.ONE * (1.15 if is_street_post else 0.58)
		h_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(h_mi)

	# Non-shadowed warm OmniLight3D with distance fade for high FPS on Night Map #2.
	var omni: OmniLight3D = OmniLight3D.new()
	omni.light_color = Color(1.0, 0.76, 0.40)
	omni.light_energy = 2.45 if is_street_post else 1.65
	omni.omni_range = 15.0 if is_street_post else 9.5
	omni.omni_attenuation = 1.25
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = 68.0
	omni.distance_fade_length = 26.0
	omni.position = Vector3(0.0, 3.45, 0.0) if is_street_post else Vector3(0.0, 0.55, 0.0)
	root_n.add_child(omni)

	_fixtures_root.add_child(root_n)
	_street_lamp_positions.append(xf.origin)
	_lamp_count += 1

	if is_street_post and _colliders_body != null and pole_col_shape != null:
		var col: CollisionShape3D = CollisionShape3D.new()
		col.shape = pole_col_shape
		col.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.75, 0.0))
		_colliders_body.add_child(col)


func _configure_lamp_meshes(node: Node, bulb_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 135.0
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
