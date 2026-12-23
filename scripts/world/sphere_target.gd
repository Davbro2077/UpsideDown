class_name SphereTarget
extends StaticBody3D

signal target_destroyed(points: int, target_node: SphereTarget)

@export var max_hp: float = 50.0
@export var points: int = 100
@export var is_small: bool = false
@export var is_moving: bool = false
@export var move_radius: float = 5.5
@export var move_speed: float = 1.15
@export var spin_speed: float = 1.4
@export var bob_amp: float = 0.22

var _hp: float = 50.0
var _visual_pivot: Node3D = null
var _col_shape: CollisionShape3D = null
var _time: float = 0.0
var _base_visual_y: float = 0.0
var _destroyed: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _base_position: Vector3 = Vector3.ZERO
var _move_axis: Vector3 = Vector3.RIGHT


func _ready() -> void:
	collision_layer = 8
	collision_mask = 0
	_rng.randomize()
	_hp = max_hp
	_time = _rng.randf_range(0.0, TAU)
	_base_position = position
	_move_axis = (global_transform.basis.x if _rng.randf() < 0.5 else global_transform.basis.z).normalized()

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	add_child(_visual_pivot)

	var model_path: String = (
		"res://assets/models/weapons/kenney_blaster/target-small.glb"
		if is_small
		else "res://assets/models/weapons/kenney_blaster/target-large.glb"
	)
	var packed: PackedScene = load(model_path) as PackedScene
	if packed != null:
		var model: Node3D = packed.instantiate() as Node3D
		if model != null:
			var s: float = 5.75 if is_small else 4.85
			model.scale = Vector3.ONE * s
			_visual_pivot.add_child(model)
	else:
		var fallback_mesh: SphereMesh = SphereMesh.new()
		fallback_mesh.radius = 0.75 if is_small else 1.05
		fallback_mesh.height = fallback_mesh.radius * 2.0
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		fallback_mat.albedo_color = Color(0.95, 0.3, 0.2)
		var fallback: MeshInstance3D = MeshInstance3D.new()
		fallback.mesh = fallback_mesh
		fallback.material_override = fallback_mat
		_visual_pivot.add_child(fallback)

	_col_shape = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.58 if is_small else 0.83
	cyl.height = 0.45 if is_small else 0.55
	_col_shape.shape = cyl
	_col_shape.rotation.z = PI * 0.5
	add_child(_col_shape)

	# Glowing vertical tether visually anchoring the target to the inner sphere wall.
	var pole_mesh: CylinderMesh = CylinderMesh.new()
	pole_mesh.top_radius = 0.04
	pole_mesh.bottom_radius = 0.08
	pole_mesh.height = 1.9
	pole_mesh.radial_segments = 8

	var pole_mat: StandardMaterial3D = StandardMaterial3D.new()
	pole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pole_mat.albedo_color = Color(0.95, 0.35, 0.25, 0.65)

	var pole: MeshInstance3D = MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.material_override = pole_mat
	pole.position = Vector3(0.0, -0.95, 0.0)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pole)


func _process(delta: float) -> void:
	_time += delta
	if is_moving:
		global_position = _base_position + _move_axis * sin(_time * move_speed) * move_radius
	var bob_y: float = _base_visual_y + sin(_time * 2.4) * bob_amp
	if _visual_pivot != null:
		_visual_pivot.rotation.y += spin_speed * delta
		_visual_pivot.position.y = bob_y
	if _col_shape != null and _visual_pivot != null:
		_col_shape.rotation.y = _visual_pivot.rotation.y
		_col_shape.position.y = bob_y


func on_hit(damage: float, _hit_pos: Vector3, _hit_normal: Vector3) -> void:
	if _destroyed:
		return

	_hp -= damage
	if _hp <= 0.0:
		_destroyed = true
		_spawn_destroy_burst()
		target_destroyed.emit(points, self)
		queue_free()
	elif _visual_pivot != null:
		_visual_pivot.scale = Vector3.ONE * 1.25
		var tween: Tween = create_tween()
		tween.tween_property(_visual_pivot, "scale", Vector3.ONE, 0.12)


func _spawn_destroy_burst() -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var origin: Vector3 = global_position
	var shard_mat: StandardMaterial3D = StandardMaterial3D.new()
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.95) if is_small else Color(1.0, 0.8, 0.25, 0.95)

	var shard_mesh: BoxMesh = BoxMesh.new()
	shard_mesh.size = Vector3.ONE * (0.24 if is_small else 0.32)

	for _i: int in range(6):
		var shard: MeshInstance3D = MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = shard_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.global_position = origin
		scene_root.add_child(shard)

		var vel_dir: Vector3 = Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0)
		).normalized()
		var target_pos: Vector3 = origin + vel_dir * _rng.randf_range(1.6, 3.4)
		var target_rot: Vector3 = Vector3(
			_rng.randf_range(-4.0, 4.0),
			_rng.randf_range(-4.0, 4.0),
			_rng.randf_range(-4.0, 4.0)
		)

		var tween: Tween = shard.create_tween()
		tween.set_parallel(true)
		tween.tween_property(shard, "global_position", target_pos, 0.45)
		tween.tween_property(shard, "rotation", target_rot, 0.45)
		tween.tween_property(shard, "scale", Vector3.ONE * 0.05, 0.45)
		tween.set_parallel(false)
		tween.tween_callback(shard.queue_free)
