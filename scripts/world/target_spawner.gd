class_name TargetSpawner
extends Node3D

signal score_changed(score: int, destroyed_count: int, combo: int)
signal target_destroyed_sfx

@export var hollow_sphere_path: NodePath
@export var active_target_count: int = 22
@export var respawn_delay: float = 1.6
@export var combo_duration: float = 4.5
@export var max_combo: int = 5
@export var spawn_seed: int = 303
@export var spawn_clear_radius: float = 10.0

var _hollow_sphere: HollowSphere = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _score: int = 0
var _destroyed_count: int = 0
var _combo: int = 1
var _combo_timer: float = 0.0
const TARGET_PREFAB_PATH: String = "res://scenes/prefabs/sphere_target_prefab.tscn"

var _target_prefab_packed: PackedScene = null
var _spawn_point: Vector3 = Vector3.ZERO


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("TargetSpawner: HollowSphere node not found at path %s" % hollow_sphere_path)
		return
	if ResourceLoader.exists(TARGET_PREFAB_PATH):
		_target_prefab_packed = load(TARGET_PREFAB_PATH) as PackedScene

	var nm: Node = get_node_or_null("/root/NetworkManager")
	var is_night_map: bool = nm != null and int(nm.call("get_active_map_index")) == 1
	_rng.seed = (spawn_seed + 1907) if is_night_map else spawn_seed
	_spawn_point = _hollow_sphere.get_pole_spawn_point()
	reset_round()


func _process(delta: float) -> void:
	if _combo_timer > 0.0:
		_combo_timer = maxf(_combo_timer - delta, 0.0)
		if _combo_timer <= 0.0 and _combo > 1:
			_combo = 1
			score_changed.emit(_score, _destroyed_count, _combo)


func reset_round() -> void:
	for child: Node in get_children():
		child.queue_free()

	_score = 0
	_destroyed_count = 0
	_combo = 1
	_combo_timer = 0.0

	for _i: int in range(active_target_count):
		_spawn_one_target()

	score_changed.emit(_score, _destroyed_count, _combo)


func get_score() -> int:
	return _score


func get_destroyed_count() -> int:
	return _destroyed_count


func get_combo() -> int:
	return _combo


func add_bonus_score(bonus: int) -> void:
	if bonus <= 0:
		return
	_score += bonus
	score_changed.emit(_score, _destroyed_count, _combo)


func _spawn_one_target() -> void:
	if _hollow_sphere == null or not is_inside_tree():
		return

	var chosen_dir: Vector3 = Vector3.UP
	var roll: float = _rng.randf()
	var is_drone: bool = roll < 0.30
	var prefer_landmark: bool = _rng.randf() < 0.55
	for _attempt: int in range(42):
		var u: float = _rng.randf_range(-1.0, 1.0)
		var phi: float = _rng.randf_range(0.0, TAU)
		var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
		var dir: Vector3 = Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
		var hit: Dictionary = _hollow_sphere.get_exact_surface_hit(dir)
		var candidate_pos: Vector3 = hit["pos"] as Vector3
		if candidate_pos.distance_to(_spawn_point) < spawn_clear_radius:
			continue
		if not is_drone:
			if _hollow_sphere.is_underwater_at(dir, 0.12):
				continue
			if float(hit["slope_deg"]) > 28.0:
				continue
			if not _hollow_sphere.is_space_free(dir, 1.35):
				continue
		if prefer_landmark:
			var on_ridge: bool = _hollow_sphere.get_elevation_at(dir) > 0.4
			var near_trail: bool = _hollow_sphere.get_trail_mask_at(dir) > 0.25
			if not on_ridge and not near_trail:
				continue
		chosen_dir = dir
		break

	var is_over_water: bool = _hollow_sphere.is_underwater_at(chosen_dir, 0.0)
	var surface_pos: Vector3 = (chosen_dir * _hollow_sphere.get_water_radius()) if (is_drone and is_over_water) else (_hollow_sphere.get_exact_surface_hit(chosen_dir)["pos"] as Vector3)
	var up: Vector3 = -chosen_dir
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	var basis: Basis = Basis(right, up, forward).rotated(up, _rng.randf_range(0.0, TAU))

	var target: SphereTarget = (_target_prefab_packed.instantiate() as SphereTarget) if _target_prefab_packed != null else SphereTarget.new()
	target.hollow_sphere = _hollow_sphere
	target.base_dir = chosen_dir
	if is_drone:
		target.is_moving = true
		target.is_small = true
		target.max_hp = 25.0
		target.points = 300
		target.move_radius = _rng.randf_range(4.2, 6.8)
		target.move_speed = _rng.randf_range(0.95, 1.45)
	elif roll < 0.60:
		target.is_small = true
		target.max_hp = 25.0
		target.points = 200
	else:
		target.is_small = false
		target.max_hp = 50.0
		target.points = 100

	target.spin_speed = _rng.randf_range(1.1, 2.2) * (1.0 if _rng.randf() < 0.5 else -1.0)
	target.transform = Transform3D(basis, surface_pos + up * (2.95 if target.is_moving else 1.95))
	target.target_destroyed.connect(_on_target_destroyed)
	add_child(target)


func _on_target_destroyed(points: int, _target_node: SphereTarget) -> void:
	if _combo_timer > 0.0:
		_combo = mini(_combo + 1, max_combo)
	else:
		_combo = 1
	_combo_timer = combo_duration

	_score += points * _combo
	_destroyed_count += 1
	score_changed.emit(_score, _destroyed_count, _combo)
	target_destroyed_sfx.emit()
	get_tree().create_timer(respawn_delay).timeout.connect(_spawn_one_target)
