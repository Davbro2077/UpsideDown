class_name ZombieSpawner
extends Node3D

signal counts_changed(active_count: int, max_cap: int, killed_total: int)
signal zombie_killed(points: int, world_pos: Vector3, up_dir: Vector3, is_brute: bool)
signal zombie_attack_sfx
signal pickup_collected(bonus_points: int)

@export var hollow_sphere_path: NodePath
@export var player_path: NodePath
@export var water_sphere_path: NodePath
@export var max_active_zombies: int = 14
@export var spawn_interval: float = 1.75
@export var initial_wave_count: int = 6

var _hollow_sphere: HollowSphere = null
var _player: PlayerController = null
var _water_sphere: WaterSphere = null
var _active_zombies: Array[ZombieNPC] = []
var _pickups_root: Node3D = null
var _spawn_timer: float = 1.2
var _killed_total: int = 0
var _resource_pool: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	_player = get_node_or_null(player_path) as PlayerController
	if not water_sphere_path.is_empty():
		_water_sphere = get_node_or_null(water_sphere_path) as WaterSphere

	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		max_active_zombies = clampi(int(gs.get("max_active_zombies")), 1, 32)

	_build_resource_pool()

	_pickups_root = Node3D.new()
	_pickups_root.name = "ZombiePickups"
	add_child(_pickups_root)

	reset_zombies()


func _build_resource_pool() -> void:
	var packed_map: Dictionary = {}
	var aabb_map: Dictionary = {}
	for path: String in [ZombieNPC.ZOMBIE_MODEL_PATH, ZombieNPC.SKELETON_MODEL_PATH]:
		if not ResourceLoader.exists(path):
			continue
		var packed: PackedScene = load(path) as PackedScene
		if packed == null:
			continue
		packed_map[path] = packed
		var temp: Node3D = packed.instantiate() as Node3D
		if temp != null:
			aabb_map[path] = _measure_aabb(temp)
			temp.free()

	var capsules: Dictionary = {}
	for arch_val: int in [ZombieNPC.Archetype.SHAMBLER, ZombieNPC.Archetype.RUNNER, ZombieNPC.Archetype.BRUTE]:
		var cap: CapsuleShape3D = CapsuleShape3D.new()
		cap.radius = 0.54 if arch_val == ZombieNPC.Archetype.BRUTE else 0.42
		cap.height = 2.60 if arch_val == ZombieNPC.Archetype.BRUTE else (1.98 if arch_val == ZombieNPC.Archetype.RUNNER else 2.15)
		capsules[arch_val] = cap

	var flash_mat: StandardMaterial3D = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.albedo_color = Color(1.0, 0.45, 0.38)

	var eye_mesh: SphereMesh = SphereMesh.new()
	eye_mesh.radius = 0.022
	eye_mesh.height = 0.044
	eye_mesh.radial_segments = 6
	eye_mesh.rings = 4

	var eye_mats: Dictionary = {}
	var eye_colors: Dictionary = {
		ZombieNPC.Archetype.SHAMBLER: Color(0.32, 1.0, 0.28),
		ZombieNPC.Archetype.RUNNER: Color(1.0, 0.68, 0.16),
		ZombieNPC.Archetype.BRUTE: Color(1.0, 0.20, 0.14),
	}
	for k: int in eye_colors.keys():
		var em: StandardMaterial3D = StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = eye_colors[k] as Color
		eye_mats[k] = em

	var hp_bg_mesh: QuadMesh = QuadMesh.new()
	hp_bg_mesh.size = Vector2(0.92, 0.11)
	var hp_bg_mat: StandardMaterial3D = StandardMaterial3D.new()
	hp_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hp_bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hp_bg_mat.albedo_color = Color(0.06, 0.08, 0.10, 0.82)
	hp_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var hp_fill_mesh: QuadMesh = QuadMesh.new()
	hp_fill_mesh.size = Vector2(0.86, 0.065)
	var hp_fill_mat: StandardMaterial3D = StandardMaterial3D.new()
	hp_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hp_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hp_fill_mat.albedo_color = Color(0.95, 0.28, 0.20, 0.96)

	var shard_mesh: BoxMesh = BoxMesh.new()
	shard_mesh.size = Vector3.ONE * 0.22

	var brute_armor_packed: PackedScene = null
	const BRUTE_ARMOR_PATH: String = "res://assets/models/blender/brute_armor.glb"
	if ResourceLoader.exists(BRUTE_ARMOR_PATH):
		brute_armor_packed = load(BRUTE_ARMOR_PATH) as PackedScene

	var toon_shader: Shader = null
	if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH):
		toon_shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader

	var hit_vfx_packed: PackedScene = null
	const HIT_VFX_PATH: String = "res://gearcw_vfx/effects/slash_hit.tscn"
	if ResourceLoader.exists(HIT_VFX_PATH):
		hit_vfx_packed = load(HIT_VFX_PATH) as PackedScene

	var shadow_mesh: QuadMesh = QuadMesh.new()
	shadow_mesh.size = Vector2(1.15, 1.15)
	var shadow_shader: Shader = Shader.new()
	shadow_shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, blend_mix;
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float alpha = (1.0 - smoothstep(0.18, 0.96, r)) * 0.42;
	ALBEDO = vec3(0.05, 0.09, 0.06);
	ALPHA = alpha;
}
"""
	var shadow_mat: ShaderMaterial = ShaderMaterial.new()
	shadow_mat.shader = shadow_shader

	var growl_stream: AudioStreamWAV = _build_growl_wav()

	_resource_pool = {
		"packed": packed_map,
		"aabb": aabb_map,
		"capsules": capsules,
		"mat_cache": {},
		"flash_mat": flash_mat,
		"eye_mesh": eye_mesh,
		"eye_mats": eye_mats,
		"hp_bg_mesh": hp_bg_mesh,
		"hp_bg_mat": hp_bg_mat,
		"hp_fill_mesh": hp_fill_mesh,
		"hp_fill_mat": hp_fill_mat,
		"shard_mesh": shard_mesh,
		"brute_armor_packed": brute_armor_packed,
		"toon_shader": toon_shader,
		"hit_vfx_packed": hit_vfx_packed,
		"shadow_mesh": shadow_mesh,
		"shadow_mat": shadow_mat,
		"growl_stream": growl_stream,
		"burst_mats": {},
	}


func _build_growl_wav() -> AudioStreamWAV:
	var mix_rate: int = 22050
	var duration: float = 0.34
	var count: int = int(duration * float(mix_rate))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	var prev: float = 0.0
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 404
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(mix_rate)
		var freq: float = lerpf(115.0, 78.0, t) + sin(TAU * 18.0 * secs) * 14.0
		phase += TAU * maxf(freq, 40.0) / float(mix_rate)
		var env: float = sin(t * PI) * pow(1.0 - t, 0.55)
		var tone: float = sin(phase) * 0.62 + sin(phase * 2.0) * 0.24
		prev = lerpf(prev, local_rng.randf_range(-1.0, 1.0), 0.24)
		var s_val: float = clampf((tone + prev * 0.55) * env, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(s_val * 32767.0), -32768, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav


func _measure_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_mi(root, list)
	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var local_box: AABB = xf * mi.get_aabb()
		if not has_bounds:
			combined = local_box
			has_bounds = true
		else:
			combined = combined.merge(local_box)
	if not has_bounds:
		return AABB(Vector3(-0.25, 0.0, -0.25), Vector3(0.5, 0.7, 0.5))
	return combined


func _collect_mi(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_mi(c, out_list)


func _process(delta: float) -> void:
	_prune_invalid()
	if _hollow_sphere == null or _player == null or _player.is_dead:
		return

	if _active_zombies.size() >= max_active_zombies:
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = spawn_interval
		if _active_zombies.size() < max_active_zombies:
			_spawn_one_zombie()
			counts_changed.emit(_active_zombies.size(), max_active_zombies, _killed_total)


func reset_zombies() -> void:
	for z: ZombieNPC in _active_zombies:
		if is_instance_valid(z):
			z.queue_free()
	_active_zombies.clear()

	if _pickups_root != null:
		for p: Node in _pickups_root.get_children():
			p.queue_free()

	_killed_total = 0
	_spawn_timer = spawn_interval

	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		max_active_zombies = clampi(int(gs.get("max_active_zombies")), 1, 32)

	var first_wave: int = mini(initial_wave_count, max_active_zombies)
	for _i: int in range(first_wave):
		_spawn_one_zombie()

	counts_changed.emit(_active_zombies.size(), max_active_zombies, _killed_total)


func get_killed_total() -> int:
	return _killed_total


func get_active_count() -> int:
	_prune_invalid()
	return _active_zombies.size()


func get_active_zombies() -> Array[ZombieNPC]:
	_prune_invalid()
	return _active_zombies


func _spawn_one_zombie() -> void:
	if _hollow_sphere == null or _player == null:
		return

	var chosen_dir: Vector3 = Vector3.UP
	var player_pos: Vector3 = _player.global_position
	var found: bool = false

	for _attempt: int in range(36):
		var u: float = _rng.randf_range(-1.0, 1.0)
		var phi: float = _rng.randf_range(0.0, TAU)
		var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
		var dir: Vector3 = Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
		if _hollow_sphere.is_underwater_at(dir, 0.25):
			continue
		var surf_pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
		var chord_dist: float = surf_pos.distance_to(player_pos)
		if chord_dist < 28.0 or chord_dist > 82.0:
			continue
		chosen_dir = dir
		found = true
		break

	if not found:
		return

	var spawn_pos: Vector3 = _hollow_sphere.get_surface_point_at(chosen_dir) - chosen_dir * 0.15
	var up: Vector3 = -chosen_dir
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	var basis: Basis = Basis(right, up, forward).rotated(up, _rng.randf_range(0.0, TAU))

	var roll: float = _rng.randf()
	var arch: int = ZombieNPC.Archetype.SHAMBLER
	if roll > 0.85:
		arch = ZombieNPC.Archetype.BRUTE
	elif roll > 0.60:
		arch = ZombieNPC.Archetype.RUNNER

	var z: ZombieNPC = ZombieNPC.new()
	z.archetype = arch
	z.hollow_sphere = _hollow_sphere
	z.water_sphere = _water_sphere
	z.player = _player
	z.resource_pool = _resource_pool
	z.transform = Transform3D(basis, spawn_pos)
	z.died.connect(_on_zombie_died)
	z.attacked_player.connect(_on_zombie_attack)
	add_child(z)
	_active_zombies.append(z)


func _on_zombie_died(zombie: ZombieNPC, pts: int, world_pos: Vector3, up_dir: Vector3, is_brute: bool) -> void:
	_active_zombies.erase(zombie)
	_prune_invalid()
	_killed_total += 1
	zombie_killed.emit(pts, world_pos, up_dir, is_brute)
	counts_changed.emit(_active_zombies.size(), max_active_zombies, _killed_total)

	# Drop energy/health pickup: 100% from Brutes, 28% from normal zombies.
	if _pickups_root != null and (is_brute or _rng.randf() < 0.28):
		var up: Vector3 = up_dir.normalized()
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		var pickup: EnergyPickup = EnergyPickup.new()
		pickup.collected.connect(func(bonus: int) -> void: pickup_collected.emit(bonus))
		_pickups_root.add_child(pickup)
		pickup.global_transform = Transform3D(Basis(right, up, forward), world_pos + up * 0.85)


func _on_zombie_attack() -> void:
	zombie_attack_sfx.emit()


func _prune_invalid() -> void:
	for i: int in range(_active_zombies.size() - 1, -1, -1):
		if not is_instance_valid(_active_zombies[i]):
			_active_zombies.remove_at(i)
