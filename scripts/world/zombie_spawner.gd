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

	_pickups_root = Node3D.new()
	_pickups_root.name = "ZombiePickups"
	add_child(_pickups_root)

	reset_zombies()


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
		pickup.global_transform = Transform3D(Basis(right, up, forward), world_pos + up * 0.85)
		pickup.collected.connect(func(bonus: int) -> void: pickup_collected.emit(bonus))
		_pickups_root.add_child(pickup)


func _on_zombie_attack() -> void:
	zombie_attack_sfx.emit()


func _prune_invalid() -> void:
	for i: int in range(_active_zombies.size() - 1, -1, -1):
		if not is_instance_valid(_active_zombies[i]):
			_active_zombies.remove_at(i)
