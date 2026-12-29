class_name GravityGeyserSpawner
extends Node3D

signal geyser_launched

@export var hollow_sphere_path: NodePath
@export var player_path: NodePath
@export var geyser_count: int = 8
@export var scatter_seed: int = 909
@export var launch_speed: float = 47.25

var _hollow_sphere: HollowSphere = null
var _player: PlayerController = null
var _geyser_positions: Array[Vector3] = []
var _geyser_rings: Array[Dictionary] = []
var _trigger_areas: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _anim_time: float = 0.0


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	_player = get_node_or_null(player_path) as PlayerController
	if _hollow_sphere == null:
		push_warning("GravityGeyserSpawner: HollowSphere not found at %s" % hollow_sphere_path)
		return
	_spawn_geysers()


func get_geyser_positions() -> Array[Vector3]:
	return _geyser_positions


func _physics_process(_delta: float) -> void:
	# Continuous overlap check guarantees launch even if entered during cooldown or from a steep edge.
	for entry: Dictionary in _trigger_areas:
		var area: Area3D = entry.get("area") as Area3D
		if not is_instance_valid(area) or not area.monitoring:
			continue
		var up_dir: Vector3 = entry.get("up") as Vector3
		for body: Node3D in area.get_overlapping_bodies():
			_on_body_entered_geyser(body, up_dir)


func _process(delta: float) -> void:
	_anim_time += delta
	for id_key: Variant in _cooldowns.keys():
		var rem: float = float(_cooldowns[id_key]) - delta
		if rem <= 0.0:
			_cooldowns.erase(id_key)
		else:
			_cooldowns[id_key] = rem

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


func _spawn_geysers() -> void:
	var map_idx: int = _get_map_index()
	var is_night_map: bool = (map_idx == 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = (scatter_seed + 4409) if is_night_map else scatter_seed
	var eff_count: int = (geyser_count + 2) if is_night_map else geyser_count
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
	ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.62)

	var beam_mesh: CylinderMesh = CylinderMesh.new()
	beam_mesh.top_radius = 1.10
	beam_mesh.bottom_radius = 1.32
	beam_mesh.height = 10.5
	beam_mesh.radial_segments = 14

	var beam_mat: StandardMaterial3D = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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

	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	var placed: int = 0
	var attempts: int = 0

	# Place the first geyser close in front of player spawn so it is immediately discoverable.
	var map_rot: Basis = (Basis(Vector3.UP, 2.24) * Basis(Vector3.RIGHT, 1.18)) if is_night_map else Basis.IDENTITY
	var first_cand: Vector3 = (map_rot * Vector3(0.32, -0.88, 0.35)).normalized() if is_night_map else Vector3(0.0, -0.96, -0.28).normalized()
	var candidate_dirs: Array[Vector3] = [first_cand]
	for i: int in range(64):
		var y: float = 1.0 - (float(i) / 63.0) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i) + rng.randf_range(-0.18, 0.18)
		var base_d: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()
		candidate_dirs.append((map_rot * base_d).normalized())

	for dir: Vector3 in candidate_dirs:
		if placed >= eff_count:
			break
		attempts += 1
		if _hollow_sphere.is_underwater_at(dir, 0.35):
			continue
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		if float(hit["slope_deg"]) > 18.5:
			continue
		var surf_pos: Vector3 = hit["pos"] as Vector3
		if surf_pos.distance_to(spawn_pt) < 12.0:
			continue
		if not _hollow_sphere.is_space_free(dir, 2.4):
			continue

		var up_dir: Vector3 = -dir
		var g_node: Node3D = Node3D.new()
		g_node.name = "GravityGeyser_%d" % placed
		g_node.transform = _hollow_sphere.compute_grounded_transform(dir, rng.randf_range(0.0, TAU), Vector3.ONE, 0.85, 1.45, 0.15)

		# Purely visual pad without blocking StaticBody3D rim collider so nothing can ever snag the player.
		var pad_visual: Node3D = Node3D.new()
		pad_visual.name = "PadVisual"
		pad_visual.scale = Vector3(1.0, 0.58, 1.0)
		if pad_packed != null:
			var pad_node: Node3D = pad_packed.instantiate() as Node3D
			if pad_node != null:
				_style_geyser_node(pad_node, toon_sh, mat_cache, core_mat)
				pad_visual.add_child(pad_node)
		else:
			var b_mi: MeshInstance3D = MeshInstance3D.new()
			b_mi.mesh = base_mesh
			b_mi.material_override = base_mat
			b_mi.position = Vector3(0.0, 0.14, 0.0)
			pad_visual.add_child(b_mi)

			var c_mi: MeshInstance3D = MeshInstance3D.new()
			c_mi.mesh = core_mesh
			c_mi.material_override = core_mat
			c_mi.position = Vector3(0.0, 0.28, 0.0)
			c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_node.add_child(c_mi)

			for k: int in range(3):
				var ang: float = (float(k) / 3.0) * TAU
				var pylon: MeshInstance3D = MeshInstance3D.new()
				pylon.mesh = pylon_mesh
				pylon.material_override = base_mat
				pylon.position = Vector3(cos(ang) * 1.48, 0.45, sin(ang) * 1.48)
				pylon.rotation = Vector3(0.0, -ang, -0.32)
				g_node.add_child(pylon)
		g_node.add_child(pad_visual)

		# Translucent vertical updraft column
		var beam: MeshInstance3D = MeshInstance3D.new()
		beam.mesh = beam_mesh
		beam.material_override = beam_mat
		beam.position = Vector3(0.0, 5.4, 0.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_node.add_child(beam)

		# 3 animated rising rings
		var ring_list: Array[Node3D] = []
		for r_idx: int in range(3):
			var r_node: Node3D
			if ring_packed != null:
				r_node = ring_packed.instantiate() as Node3D
				_style_geyser_node(r_node, toon_sh, mat_cache, ring_mat)
				_disable_shadows_recursive(r_node)
			else:
				var r_mi: MeshInstance3D = MeshInstance3D.new()
				r_mi.mesh = ring_mesh
				r_mi.material_override = ring_mat
				r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				r_node = r_mi
			r_node.position = Vector3(0.0, 0.6 + float(r_idx) * 2.8, 0.0)
			g_node.add_child(r_node)
			ring_list.append(r_node)

		# Launch trigger area
		var area: Area3D = Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 4 | 16
		area.monitoring = true
		area.monitorable = false
		var a_col: CollisionShape3D = CollisionShape3D.new()
		a_col.shape = trigger_shape
		a_col.position = Vector3(0.0, 1.35, 0.0)
		area.add_child(a_col)
		area.body_entered.connect(func(entered: Node3D) -> void: _on_body_entered_geyser(entered, up_dir))
		g_node.add_child(area)
		_trigger_areas.append({"area": area, "up": up_dir})

		add_child(g_node)
		_hollow_sphere.register_obstacle(dir, 2.25)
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


func _style_geyser_node(node: Node, toon_sh: Shader, mat_cache: Dictionary, glow_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if nm.contains("core") or nm.contains("strip") or nm.contains("glow"):
			mi.material_override = glow_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif toon_sh != null and mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat == null:
					continue
				var key: String = "geyser|%s" % src_mat.resource_name
				var tm: Material = ToonMaterialHelper.create_toon_material(
					toon_sh, src_mat, mat_cache, key, Color.WHITE,
					Color(0.18, 0.28, 0.42, 1.0), Color(0.28, 0.90, 1.0, 1.0), 0.24, 3.0, null, 0.35, true, 0.06
				)
				if tm != src_mat:
					mi.set_surface_override_material(s, tm)
	for c: Node in node.get_children():
		_style_geyser_node(c, toon_sh, mat_cache, glow_mat)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows_recursive(c)
