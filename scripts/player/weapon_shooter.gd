class_name WeaponShooter
extends Node3D

signal fired
signal hit_target
signal water_hit

@export var player_path: NodePath
@export var camera_path: NodePath
@export var viewmodel_path: NodePath
@export var crosshair_hud_path: NodePath
@export var hollow_sphere_path: NodePath
@export var water_sphere_path: NodePath
@export var fire_interval: float = 0.16
@export var max_range: float = 180.0
@export var damage: float = 25.0
@export var hip_base_spread_deg: float = 1.4
@export var hip_move_spread_deg: float = 1.6
@export var ads_spread_deg: float = 0.06
@export var spread_bloom_per_shot_deg: float = 0.45
@export var max_bloom_deg: float = 2.6

var _player: PlayerController = null
var _camera: Camera3D = null
var _viewmodel: FPSViewmodel = null
var _crosshair_hud: CrosshairHUD = null
var _hollow_sphere: HollowSphere = null
var _water_sphere: WaterSphere = null
var _cooldown: float = 0.0
var _bloom_deg: float = 0.0
var _tracer_unit_mesh: CylinderMesh = null
var _spark_mesh: SphereMesh = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_tracer_unit_mesh = CylinderMesh.new()
	_tracer_unit_mesh.top_radius = 1.0
	_tracer_unit_mesh.bottom_radius = 1.0
	_tracer_unit_mesh.height = 1.0
	_tracer_unit_mesh.radial_segments = 6

	_spark_mesh = SphereMesh.new()
	_spark_mesh.radius = 0.12
	_spark_mesh.height = 0.24
	_spark_mesh.radial_segments = 8
	_spark_mesh.rings = 4
	_player = get_node_or_null(player_path) as PlayerController
	_camera = get_node_or_null(camera_path) as Camera3D
	_viewmodel = get_node_or_null(viewmodel_path) as FPSViewmodel
	_crosshair_hud = get_node_or_null(crosshair_hud_path) as CrosshairHUD
	if not hollow_sphere_path.is_empty():
		_hollow_sphere = get_node_or_null(hollow_sphere_path) as HollowSphere
	if not water_sphere_path.is_empty():
		_water_sphere = get_node_or_null(water_sphere_path) as WaterSphere
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		if _hollow_sphere == null:
			_hollow_sphere = scene_root.get_node_or_null("HollowSphere") as HollowSphere
		if _water_sphere == null:
			_water_sphere = scene_root.get_node_or_null("WaterSphere") as WaterSphere


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_bloom_deg = maxf(_bloom_deg - delta * 6.5, 0.0)

	var ads_blend: float = _player.ads_blend if _player != null else 0.0
	var current_spread_deg: float = _compute_spread_deg(ads_blend)
	if _crosshair_hud != null:
		_crosshair_hud.set_ads_and_spread(ads_blend, current_spread_deg)

	if _player != null and _player.is_dead:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Input.is_action_pressed("shoot") and _cooldown <= 0.0:
		var overcharged: bool = _player != null and _player.overcharge_timer > 0.0
		_fire(current_spread_deg, ads_blend, overcharged)
		_cooldown = fire_interval * (0.68 if overcharged else 1.0)


func _compute_spread_deg(ads_blend: float) -> float:
	var move_ratio: float = clampf(_player.horizontal_speed_ratio, 0.0, 1.5) if _player != null else 0.0
	var hip_spread: float = hip_base_spread_deg + move_ratio * hip_move_spread_deg + _bloom_deg
	var ads_spread: float = ads_spread_deg + _bloom_deg * 0.22
	return lerpf(hip_spread, ads_spread, ads_blend)


func _fire(spread_deg: float, ads_blend: float, overcharged: bool = false) -> void:
	if _camera == null:
		return

	if _viewmodel != null:
		_viewmodel.trigger_fire()
	if _crosshair_hud != null:
		_crosshair_hud.pulse_recoil()
	fired.emit()

	if not overcharged:
		_bloom_deg = minf(_bloom_deg + spread_bloom_per_shot_deg * lerpf(1.0, 0.35, ads_blend), max_bloom_deg)

	var shot_damage: float = damage * (1.6 if overcharged else 1.0)

	var origin: Vector3 = _camera.global_position
	var cam_basis: Basis = _camera.global_transform.basis
	var forward: Vector3 = -cam_basis.z.normalized()
	if spread_deg > 0.001:
		var spread_rad: float = deg_to_rad(spread_deg)
		var angle: float = _rng.randf_range(0.0, TAU)
		var radius: float = sqrt(_rng.randf()) * tan(spread_rad)
		var right: Vector3 = cam_basis.x.normalized()
		var up: Vector3 = cam_basis.y.normalized()
		forward = (forward + right * (cos(angle) * radius) + up * (sin(angle) * radius)).normalized()
	var end_pos: Vector3 = origin + forward * max_range

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, end_pos)
	query.collision_mask = 1 | 2 | 8 | 16
	if _player != null:
		query.exclude = [_player.get_rid()]

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var result: Dictionary = space_state.intersect_ray(query)

	var hit_pos: Vector3 = end_pos
	var hit_normal: Vector3 = -forward
	var has_hit: bool = not result.is_empty()
	if has_hit:
		hit_pos = result["position"] as Vector3
		hit_normal = result["normal"] as Vector3

	# Check bullet intersection against the concentric water sphere surface.
	if _hollow_sphere != null and _water_sphere != null:
		var rel_origin: Vector3 = origin - _hollow_sphere.global_position
		var water_r: float = _hollow_sphere.get_water_radius()
		var b: float = rel_origin.dot(forward)
		var c: float = rel_origin.dot(rel_origin) - water_r * water_r
		var disc: float = b * b - c
		if disc >= 0.0:
			var t_water: float = -b + sqrt(disc)
			var solid_dist: float = origin.distance_to(hit_pos)
			if t_water > 0.05 and t_water < solid_dist:
				var w_hit: Vector3 = origin + forward * t_water
				var w_dir: Vector3 = (w_hit - _hollow_sphere.global_position).normalized()
				if _hollow_sphere.is_underwater_at(w_dir, 0.02):
					_water_sphere.spawn_splash(w_hit, -w_dir, 0.55)
					water_hit.emit()

	var muzzle_pos: Vector3 = _viewmodel.get_muzzle_global_position() if _viewmodel != null else origin + forward * 0.5
	_spawn_tracer(muzzle_pos, hit_pos, overcharged)

	if has_hit:
		_spawn_impact_spark(hit_pos, hit_normal)
		var collider: Object = result["collider"] as Object
		if collider != null:
			if collider.has_method("on_hit"):
				collider.call("on_hit", shot_damage, hit_pos, hit_normal)
				hit_target.emit()
				if _crosshair_hud != null:
					_crosshair_hud.flash_hitmarker()
			elif collider is Node:
				var parent: Node = (collider as Node).get_parent()
				if parent != null and parent.has_method("on_hit"):
					parent.call("on_hit", shot_damage, hit_pos, hit_normal)
					hit_target.emit()
					if _crosshair_hud != null:
						_crosshair_hud.flash_hitmarker()


func _spawn_tracer(start_pos: Vector3, end_pos: Vector3, overcharged: bool = false) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var vec: Vector3 = end_pos - start_pos
	var length: float = vec.length()
	if length < 0.05:
		return

	var radius: float = 0.016 if overcharged else 0.012
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.28, 0.95, 1.0, 0.95) if overcharged else Color(1.0, 0.9, 0.45, 0.92)

	var tracer: MeshInstance3D = MeshInstance3D.new()
	tracer.mesh = _tracer_unit_mesh
	tracer.material_override = mat
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var up: Vector3 = vec / length
	var ref_axis: Vector3 = Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var forward: Vector3 = ref_axis.cross(up).normalized()
	var right: Vector3 = up.cross(forward).normalized()
	tracer.transform = Transform3D(Basis(right * radius, up * length, forward * radius), (start_pos + end_pos) * 0.5)

	scene_root.add_child(tracer)

	var tween: Tween = tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.07)
	tween.tween_callback(tracer.queue_free)


func _spawn_impact_spark(hit_pos: Vector3, hit_normal: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.78, 0.25, 0.95)

	var spark: MeshInstance3D = MeshInstance3D.new()
	spark.mesh = _spark_mesh
	spark.material_override = mat
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark.position = hit_pos + hit_normal * 0.05

	scene_root.add_child(spark)

	var tween: Tween = spark.create_tween()
	tween.set_parallel(true)
	tween.tween_property(spark, "scale", Vector3.ONE * 2.1, 0.16)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	tween.set_parallel(false)
	tween.tween_callback(spark.queue_free)
