class_name GravityGeyserSpawner
extends Node3D

signal geyser_launched

@export var hollow_sphere_path: NodePath
@export var player_path: NodePath
@export var geyser_count: int = 8
@export var scatter_seed: int = 909
@export var launch_speed: float = 47.25

const GEYSER_PREFAB_PATH: String = "res://scenes/prefabs/gravity_geyser_prefab.tscn"

var _hollow_sphere: HollowSphere = null
var _player: PlayerController = null
var _geyser_prefab_packed: PackedScene = null
var _geyser_positions: Array[Vector3] = []
var _geyser_rings: Array[Dictionary] = []
var _trigger_areas: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _expired_cooldown_ids: Array[int] = []
var _anim_time: float = 0.0


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	_player = get_node_or_null(player_path) as PlayerController
	if ResourceLoader.exists(GEYSER_PREFAB_PATH):
		_geyser_prefab_packed = load(GEYSER_PREFAB_PATH) as PackedScene
	if _hollow_sphere == null:
		push_warning("GravityGeyserSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return
	_spawn_geysers()


func get_geyser_positions() -> Array[Vector3]:
	return _geyser_positions


func rebuild_geysers() -> void:
	for c: Node in get_children():
		c.queue_free()
	_geyser_positions.clear()
	_geyser_rings.clear()
	_trigger_areas.clear()
	_cooldowns.clear()
	if _hollow_sphere != null:
		_spawn_geysers()


func _physics_process(_delta: float) -> void:
	# Continuous distance-gated overlap check (zero array allocations per tick).
	if _player == null or _player.is_dead:
		return
	var p_pos: Vector3 = _player.global_position
	for entry: Dictionary in _trigger_areas:
		if (entry["pos"] as Vector3).distance_squared_to(p_pos) > 36.0:
			continue
		var area: Area3D = entry.get("area") as Area3D
		if not is_instance_valid(area) or not area.monitoring:
			continue
		if area.overlaps_body(_player):
			_on_body_entered_geyser(_player, entry["up"] as Vector3)


func _process(delta: float) -> void:
	_anim_time += delta
	if not _cooldowns.is_empty():
		_expired_cooldown_ids.clear()
		for id_key: Variant in _cooldowns:
			var rem: float = float(_cooldowns[id_key]) - delta
			if rem <= 0.0:
				_expired_cooldown_ids.append(int(id_key))
			else:
				_cooldowns[id_key] = rem
		for ex_id: int in _expired_cooldown_ids:
			_cooldowns.erase(ex_id)

	var p_pos: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	var has_p: bool = _player != null
	for rec: Dictionary in _geyser_rings:
		var anchor: Node3D = rec["anchor"] as Node3D
		if not is_instance_valid(anchor):
			continue
		if has_p and anchor.global_position.distance_squared_to(p_pos) > 7225.0:
			continue
		var rings: Array = rec["rings"] as Array
		var phase_off: float = float(rec["phase"])
		for idx: int in range(rings.size()):
			var r_node: Node3D = rings[idx] as Node3D
			var frac: float = fposmod(_anim_time * 0.72 + float(idx) * 0.333 + phase_off, 1.0)
			r_node.position.y = 0.35 + frac * 9.6
			r_node.rotation.y += delta * 1.1
			var sc: float = lerpf(1.02, 0.52, frac)
			r_node.scale = Vector3(sc, 1.0, sc)


func _get_map_index() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	return 0


static var _merged_pad_mesh: ArrayMesh = null
static var _merged_ring_mesh: ArrayMesh = null


static func _merge_packed_meshes(packed: PackedScene, style_cb: Callable) -> ArrayMesh:
	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return null
	if style_cb.is_valid():
		style_cb.call(temp)
	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [temp]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			meshes.append(cur as MeshInstance3D)
		for ch: Node in cur.get_children():
			stack.append(ch)
	var batches: Dictionary = {}
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var rel: Transform3D = Transform3D.IDENTITY
		var node_cur: Node = mi
		while node_cur != null and node_cur != temp:
			if node_cur is Node3D:
				rel = (node_cur as Node3D).transform * rel
			node_cur = node_cur.get_parent()
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			var m_key: int = mat.get_instance_id() if mat != null else 0
			if not batches.has(m_key):
				var st_new: SurfaceTool = SurfaceTool.new()
				st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
				batches[m_key] = {"st": st_new, "mat": mat}
			(batches[m_key]["st"] as SurfaceTool).append_from(mi.mesh, s, rel)
	var merged: ArrayMesh = ArrayMesh.new()
	for mk_v: Variant in batches.keys():
		var rec: Dictionary = batches[mk_v] as Dictionary
		var s_idx: int = merged.get_surface_count()
		(rec["st"] as SurfaceTool).commit(merged)
		var m_out: Material = rec["mat"] as Material
		if m_out != null and s_idx < merged.get_surface_count():
			merged.surface_set_material(s_idx, m_out)
	temp.free()
	return merged if merged.get_surface_count() > 0 else null


func _spawn_geysers() -> void:
	var map_idx: int = _get_map_index()
	var is_night_map: bool = (map_idx == 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = (scatter_seed + 4409) if is_night_map else scatter_seed
	var eff_count: int = 8 if is_night_map else 7
	var spawn_pt: Vector3 = _hollow_sphere.get_pole_spawn_point()

	# Shared meshes & materials across all 8 geysers (zero duplicate allocations).
	var base_mesh: CylinderMesh = CylinderMesh.new()
	base_mesh.top_radius = 1.55
	base_mesh.bottom_radius = 1.85
	base_mesh.height = 0.28
	base_mesh.radial_segments = 16

	var base_mat: StandardMaterial3D = StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.18, 0.24, 0.30)
	base_mat.roughness = 0.48
	base_mat.metallic = 0.55

	var core_mesh: CylinderMesh = CylinderMesh.new()
	core_mesh.top_radius = 1.15
	core_mesh.bottom_radius = 1.15
	core_mesh.height = 0.12
	core_mesh.radial_segments = 16

	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(0.24, 0.88, 0.96)

	var pylon_mesh: BoxMesh = BoxMesh.new()
	pylon_mesh.size = Vector3(0.24, 1.05, 0.30)

	var ring_mesh: TorusMesh = TorusMesh.new()
	ring_mesh.inner_radius = 1.08
	ring_mesh.outer_radius = 1.22
	ring_mesh.rings = 16
	ring_mesh.ring_segments = 6

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_BACK
	ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.62)

	var beam_mesh: CylinderMesh = CylinderMesh.new()
	beam_mesh.top_radius = 1.10
	beam_mesh.bottom_radius = 1.32
	beam_mesh.height = 10.5
	beam_mesh.radial_segments = 14

	var beam_mat: StandardMaterial3D = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_BACK
	beam_mat.albedo_color = Color(0.22, 0.92, 1.0, 0.16)

	var pad_packed: PackedScene = null
	const PAD_GLB: String = "res://assets/models/blender/gravity_geyser_pad.glb"
	if ResourceLoader.exists(PAD_GLB):
		pad_packed = load(PAD_GLB) as PackedScene

	var ring_packed: PackedScene = null
	const RING_GLB: String = "res://assets/models/blender/gravity_geyser_ring.glb"
	if ResourceLoader.exists(RING_GLB):
		ring_packed = load(RING_GLB) as PackedScene

	var toon_sh: Shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH) else null
	var mat_cache: Dictionary = {}

	# Expanded & buried trigger volume catches uphill, downhill, and edge approaches reliably.
	var trigger_shape: CylinderShape3D = CylinderShape3D.new()
	trigger_shape.radius = 2.05
	trigger_shape.height = 4.0

	# Collect all building pads so NO gravity geyser can EVER spawn inside or near a building!
	var bld_pads: Array[Dictionary] = _hollow_sphere.get_building_pads()
	var bld_excl: Array[Dictionary] = []
	for bp: Dictionary in bld_pads:
		var b_dir: Vector3 = (bp["dir"] as Vector3).normalized()
		var b_pos: Vector3 = b_dir * (_hollow_sphere.sphere_radius - float(bp["base_elev"]))
		bld_excl.append({
			"pos": b_pos,
			"min_d": float(bp["flat_radius"]) + 7.5,
		})

	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	var map_rot: Basis = (Basis(Vector3.UP, 2.24) * Basis(Vector3.RIGHT, 1.18)) if is_night_map else Basis.IDENTITY
	var first_cand: Vector3 = (map_rot * Vector3(0.32, -0.88, 0.35)).normalized() if is_night_map else Vector3(0.0, -0.96, -0.28).normalized()

	# Build a pool of 260 valid land candidates strictly outside EVERY building exclusion zone.
	var valid_cands: Array[Dictionary] = []
	for i: int in range(260):
		var y: float = 1.0 - (float(i) / 259.0) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i) + rng.randf_range(-0.10, 0.10)
		var base_d: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		var dir: Vector3 = (map_rot * base_d).normalized()
		if _hollow_sphere.is_underwater_at(dir, 0.35):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 18.5:
			continue
		var surf_pos: Vector3 = hit["pos"] as Vector3
		if surf_pos.distance_to(spawn_pt) < 13.5:
			continue
		var near_bld: bool = false
		for ex: Dictionary in bld_excl:
			if surf_pos.distance_to(ex["pos"] as Vector3) < float(ex["min_d"]):
				near_bld = true
				break
		if near_bld:
			continue
		valid_cands.append({"dir": dir, "pos": surf_pos})

	# Farthest-Point Sampling (Maximin dispersion): spread jump ramps evenly around the whole sphere.
	var chosen_cands: Array[Dictionary] = []
	if not valid_cands.is_empty():
		var first_idx: int = 0
		var best_first_dot: float = -2.0
		for i: int in range(valid_cands.size()):
			var d_dot: float = (valid_cands[i]["dir"] as Vector3).dot(first_cand)
			if d_dot > best_first_dot:
				best_first_dot = d_dot
				first_idx = i
		chosen_cands.append(valid_cands[first_idx])
		var used: PackedByteArray = PackedByteArray()
		used.resize(valid_cands.size())
		used.fill(0)
		used[first_idx] = 1
		var min_geyser_dist: float = 38.0
		while chosen_cands.size() < eff_count:
			var best_i: int = -1
			var best_min_d: float = -1.0
			for i: int in range(valid_cands.size()):
				if used[i] != 0:
					continue
				var cp: Vector3 = valid_cands[i]["pos"] as Vector3
				var md: float = 9999.0
				for ch: Dictionary in chosen_cands:
					md = minf(md, cp.distance_to(ch["pos"] as Vector3))
				if md > best_min_d:
					best_min_d = md
					best_i = i
			if best_i < 0 or best_min_d < min_geyser_dist:
				break
			used[best_i] = 1
			chosen_cands.append(valid_cands[best_i])

	var placed: int = 0
	for ch: Dictionary in chosen_cands:
		var dir: Vector3 = ch["dir"] as Vector3

		var up_dir: Vector3 = -dir
		var g_node: Node3D = (_geyser_prefab_packed.instantiate() as Node3D) if _geyser_prefab_packed != null else Node3D.new()
		g_node.name = "GravityGeyser_%d" % placed
		g_node.transform = _hollow_sphere.compute_grounded_transform(dir, rng.randf_range(0.0, TAU), Vector3.ONE, 0.85, 1.45, 0.15)

		# Purely visual pad without blocking StaticBody3D rim collider so nothing can ever snag the player.
		var pad_visual: Node3D = g_node.get_node_or_null("PadVisual") as Node3D
		if pad_visual == null:
			pad_visual = Node3D.new()
			pad_visual.name = "PadVisual"
			g_node.add_child(pad_visual)
		pad_visual.scale = Vector3(1.0, 0.58, 1.0)
		if pad_packed != null:
			if _merged_pad_mesh == null:
				_merged_pad_mesh = _merge_packed_meshes(pad_packed, func(n: Node) -> void: _style_geyser_node(n, toon_sh, mat_cache, core_mat, "pad", false))
			if _merged_pad_mesh != null:
				var p_mi: MeshInstance3D = MeshInstance3D.new()
				p_mi.name = "PadMergedMesh"
				p_mi.mesh = _merged_pad_mesh
				p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				p_mi.visibility_range_end = 0.0
				pad_visual.add_child(p_mi)
		else:
			var b_mi: MeshInstance3D = MeshInstance3D.new()
			b_mi.mesh = base_mesh
			b_mi.material_override = base_mat
			b_mi.position = Vector3(0.0, 0.14, 0.0)
			b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_mi.visibility_range_end = 0.0
			pad_visual.add_child(b_mi)

			var c_mi: MeshInstance3D = MeshInstance3D.new()
			c_mi.mesh = core_mesh
			c_mi.material_override = core_mat
			c_mi.position = Vector3(0.0, 0.28, 0.0)
			c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c_mi.visibility_range_end = 0.0
			g_node.add_child(c_mi)

			for k: int in range(3):
				var ang: float = (float(k) / 3.0) * TAU
				var pylon: MeshInstance3D = MeshInstance3D.new()
				pylon.mesh = pylon_mesh
				pylon.material_override = base_mat
				pylon.position = Vector3(cos(ang) * 1.48, 0.45, sin(ang) * 1.48)
				pylon.rotation = Vector3(0.0, -ang, -0.32)
				pylon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pylon.visibility_range_end = 0.0
				g_node.add_child(pylon)

		# Translucent vertical updraft column
		var beam: MeshInstance3D = g_node.get_node_or_null("Beam") as MeshInstance3D
		if beam == null:
			beam = MeshInstance3D.new()
			beam.position = Vector3(0.0, 5.4, 0.0)
			g_node.add_child(beam)
		beam.mesh = beam_mesh
		beam.material_override = beam_mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visibility_range_end = 0.0

		# 3 animated rising rings
		var rings_root: Node3D = g_node.get_node_or_null("Rings") as Node3D
		if rings_root == null:
			rings_root = Node3D.new()
			g_node.add_child(rings_root)
		var ring_list: Array[Node3D] = []
		if ring_packed != null and _merged_ring_mesh == null:
			_merged_ring_mesh = _merge_packed_meshes(ring_packed, func(n: Node) -> void: _style_geyser_node(n, toon_sh, mat_cache, ring_mat, "ring", true))
		for r_idx: int in range(3):
			var r_mi: MeshInstance3D = MeshInstance3D.new()
			r_mi.mesh = _merged_ring_mesh if _merged_ring_mesh != null else ring_mesh
			if _merged_ring_mesh == null:
				r_mi.material_override = ring_mat
			r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			r_mi.visibility_range_end = 0.0
			r_mi.position = Vector3(0.0, 0.6 + float(r_idx) * 2.8, 0.0)
			rings_root.add_child(r_mi)
			ring_list.append(r_mi)

		# Launch trigger area
		var area: Area3D = g_node.get_node_or_null("TriggerArea") as Area3D
		if area == null:
			area = Area3D.new()
			area.collision_layer = 0
			area.collision_mask = 4
			area.monitoring = true
			area.monitorable = false
			g_node.add_child(area)
		else:
			area.collision_mask = 4
		var a_col: CollisionShape3D = area.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if a_col == null:
			a_col = CollisionShape3D.new()
			area.add_child(a_col)
		a_col.shape = trigger_shape
		a_col.position = Vector3(0.0, 1.35, 0.0)
		area.body_entered.connect(func(entered: Node3D) -> void: _on_body_entered_geyser(entered, up_dir))

		add_child(g_node)
		_trigger_areas.append({"area": area, "up": up_dir, "pos": g_node.global_position})
		_hollow_sphere.register_obstacle(dir, 3.6)
		_geyser_positions.append(g_node.global_position)
		_geyser_rings.append({
			"anchor": g_node,
			"rings": ring_list,
			"phase": float(placed) * 0.19,
		})
		placed += 1


func _on_body_entered_geyser(body: Node3D, geyser_up: Vector3) -> void:
	if body == null:
		return
	var id_key: int = body.get_instance_id()
	if _cooldowns.has(id_key):
		return
	_cooldowns[id_key] = 0.50

	if body is PlayerController:
		(body as PlayerController).launch_from_geyser(geyser_up, launch_speed)
		geyser_launched.emit()


func _style_geyser_node(node: Node, toon_sh: Shader, mat_cache: Dictionary, glow_mat: Material, asset_tag: String = "geyser", force_glow: bool = false) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if force_glow or nm.contains("core") or nm.contains("strip") or nm.contains("glow"):
			mi.material_override = glow_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif toon_sh != null and mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat == null:
					continue
				var key: String = "geyser|%s" % asset_tag
				if src_mat is BaseMaterial3D:
					var bm: BaseMaterial3D = src_mat as BaseMaterial3D
					var tex_p: String = bm.albedo_texture.resource_path if bm.albedo_texture != null else ""
					key += "|%s|%s|%d" % [tex_p, bm.albedo_color.to_html(true), bm.cull_mode]
					if tex_p == "":
						key += "|%s" % str(src_mat.get_rid())
				else:
					key += "|%s" % str(src_mat.get_rid())
				var tm: Material = ToonMaterialHelper.create_toon_material(
					toon_sh, src_mat, mat_cache, key, Color.WHITE,
					Color(0.18, 0.28, 0.42, 1.0), Color(0.28, 0.90, 1.0, 1.0), 0.24, 3.0, null, 0.35, false, 0.0, -1.0, true
				)
				if tm != src_mat:
					mi.set_surface_override_material(s, tm)
	for c: Node in node.get_children():
		_style_geyser_node(c, toon_sh, mat_cache, glow_mat, asset_tag, force_glow)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)


func _set_vis_range_recursive(node: Node, end_dist: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = end_dist
	for c: Node in node.get_children():
		_set_vis_range_recursive(c, end_dist)
