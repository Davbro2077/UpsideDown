class_name TargetSpawner
extends Node3D

signal score_changed(score: int, destroyed_count: int)
signal target_destroyed_sfx

@export var hollow_sphere_path: NodePath
@export var active_target_count: int = 18
@export var respawn_delay: float = 1.8
@export var spawn_seed: int = 303
@export var spawn_clear_radius: float = 10.0

var _hollow_sphere: HollowSphere = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _score: int = 0
var _destroyed_count: int = 0
var _spawn_point: Vector3 = Vector3.ZERO


func _ready() -> void:
	_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if _hollow_sphere == null:
		push_warning("TargetSpawner: HollowSphere node not found at path %s" % hollow_sphere_path)
		return

	_rng.seed = spawn_seed
	_spawn_point = _hollow_sphere.get_surface_point_at(Vector3.DOWN)

	for _i: int in range(active_target_count):
		_spawn_one_target()

	score_changed.emit(_score, _destroyed_count)


func get_score() -> int:
	return _score


func get_destroyed_count() -> int:
	return _destroyed_count


func _spawn_one_target() -> void:
	if _hollow_sphere == null or not is_inside_tree():
		return

	var chosen_dir: Vector3 = Vector3.UP
	for _attempt: int in range(24):
		var u: float = _rng.randf_range(-1.0, 1.0)
		var phi: float = _rng.randf_range(0.0, TAU)
		var rad: float = sqrt(maxf(0.0, 1.0 - u * u))
		var dir: Vector3 = Vector3(cos(phi) * rad, u, sin(phi) * rad).normalized()
		var candidate_pos: Vector3 = _hollow_sphere.get_surface_point_at(dir)
		if candidate_pos.distance_to(_spawn_point) >= spawn_clear_radius:
			chosen_dir = dir
			break

	var surface_pos: Vector3 = _hollow_sphere.get_surface_point_at(chosen_dir)
	var up: Vector3 = -chosen_dir
	var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var right: Vector3 = ref_axis.cross(up).normalized()
	var forward: Vector3 = up.cross(right).normalized()
	var basis: Basis = Basis(right, up, forward).rotated(up, _rng.randf_range(0.0, TAU))

	var target: SphereTarget = SphereTarget.new()
	var small: bool = _rng.randf() < 0.35
	target.is_small = small
	target.max_hp = 25.0 if small else 50.0
	target.points = 200 if small else 100
	target.spin_speed = _rng.randf_range(1.1, 2.2) * (1.0 if _rng.randf() < 0.5 else -1.0)
	target.transform = Transform3D(basis, surface_pos + up * 2.1)
	target.target_destroyed.connect(_on_target_destroyed)
	add_child(target)


func _on_target_destroyed(points: int, _target_node: SphereTarget) -> void:
	_score += points
	_destroyed_count += 1
	score_changed.emit(_score, _destroyed_count)
	target_destroyed_sfx.emit()
	get_tree().create_timer(respawn_delay).timeout.connect(_spawn_one_target)
