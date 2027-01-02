class_name SphereTarget
extends AnimatableBody3D

signal target_destroyed(points: int, target_node: SphereTarget)

@export var max_hp: float = 50.0
@export var points: int = 100
@export var is_small: bool = false
@export var is_moving: bool = false
@export var move_radius: float = 5.5
@export var move_speed: float = 1.15
@export var spin_speed: float = 1.4
@export var bob_amp: float = 0.22

var hollow_sphere: HollowSphere = null
var base_dir: Vector3 = Vector3.DOWN

var _hp: float = 50.0
var _visual_pivot: Node3D = null
var _thruster_ring: Node3D = null
var _col_shape: CollisionShape3D = null
var _time: float = 0.0
var _base_visual_y: float = 0.0
var _destroyed: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _base_position: Vector3 = Vector3.ZERO
var _move_axis: Vector3 = Vector3.RIGHT

static var _target_mesh_cache: Dictionary = {}
static var _hit_shape_small: SphereShape3D = null
static var _hit_shape_large: SphereShape3D = null
static var _stand_shape: CylinderShape3D = null
static var _shard_mesh_small: BoxMesh = null
static var _shard_mesh_large: BoxMesh = null


static func _get_merged_glb_mesh(glb_path: String, uniform_scale: float) -> ArrayMesh:
	var cache_key: String = "%s|%.3f" % [glb_path, uniform_scale]
	if _target_mesh_cache.has(cache_key):
		return _target_mesh_cache[cache_key] as ArrayMesh
	if not ResourceLoader.exists(glb_path):
		return null
	var packed: PackedScene = load(glb_path) as PackedScene
	if packed == null:
		return null
	var temp: Node3D = packed.instantiate() as Node3D
	if temp == null:
		return null

	var meshes: Array[MeshInstance3D] = []
	var stack: Array[Node] = [temp]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			meshes.append(cur as MeshInstance3D)
		for ch: Node in cur.get_children():
			stack.append(ch)

	var batches: Dictionary = {}
	var scale_xf: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * uniform_scale), Vector3.ZERO)
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var rel: Transform3D = Transform3D.IDENTITY
		var node_cur: Node = mi
		while node_cur != null and node_cur != temp:
			if node_cur is Node3D:
				rel = (node_cur as Node3D).transform * rel
			node_cur = node_cur.get_parent()
		var full_xf: Transform3D = scale_xf * rel
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			var m_key: int = mat.get_instance_id() if mat != null else 0
			if not batches.has(m_key):
				var st_new: SurfaceTool = SurfaceTool.new()
				st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
				batches[m_key] = {"st": st_new, "mat": mat}
			(batches[m_key]["st"] as SurfaceTool).append_from(mi.mesh, s, full_xf)

	var merged: ArrayMesh = ArrayMesh.new()
	for mk_v: Variant in batches.keys():
		var rec: Dictionary = batches[mk_v] as Dictionary
		var s_idx: int = merged.get_surface_count()
		(rec["st"] as SurfaceTool).commit(merged)
		var m_out: Material = rec["mat"] as Material
		if m_out != null and s_idx < merged.get_surface_count():
			if m_out is BaseMaterial3D:
				var m_dup: BaseMaterial3D = (m_out as BaseMaterial3D).duplicate() as BaseMaterial3D
				m_dup.cull_mode = BaseMaterial3D.CULL_DISABLED
				m_out = m_dup
			merged.surface_set_material(s_idx, m_out)

	temp.free()
	if merged.get_surface_count() == 0:
		return null
	_target_mesh_cache[cache_key] = merged
	return merged


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 8
	collision_mask = 0
	_rng.randomize()
	_hp = max_hp
	_time = _rng.randf_range(0.0, TAU)
	_base_position = position
	_move_axis = (global_transform.basis.x if _rng.randf() < 0.5 else global_transform.basis.z).normalized()

	_visual_pivot = get_node_or_null("VisualPivot") as Node3D
	if _visual_pivot == null:
		_visual_pivot = Node3D.new()
		_visual_pivot.name = "VisualPivot"
		add_child(_visual_pivot)

	var model_path: String = (
		"res://assets/models/weapons/kenney_blaster/target-small.glb"
		if is_small
		else "res://assets/models/weapons/kenney_blaster/target-large.glb"
	)
	var s: float = 5.75 if is_small else 4.85
	var merged_target: ArrayMesh = _get_merged_glb_mesh(model_path, s)
	if merged_target != null:
		var t_mi: MeshInstance3D = MeshInstance3D.new()
		t_mi.name = "TargetMesh"
		t_mi.mesh = merged_target
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		t_mi.visibility_range_end = 0.0
		_visual_pivot.add_child(t_mi)
	else:
		var fallback_mesh: SphereMesh = SphereMesh.new()
		fallback_mesh.radius = 0.75 if is_small else 1.05
		fallback_mesh.height = fallback_mesh.radius * 2.0
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		fallback_mat.albedo_color = Color(0.95, 0.3, 0.2)
		var fallback: MeshInstance3D = MeshInstance3D.new()
		fallback.mesh = fallback_mesh
		fallback.material_override = fallback_mat
		fallback.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fallback.visibility_range_end = 0.0
		_visual_pivot.add_child(fallback)

	_col_shape = CollisionShape3D.new()
	if is_small:
		if _hit_shape_small == null:
			_hit_shape_small = SphereShape3D.new()
			_hit_shape_small.radius = 0.62
		_col_shape.shape = _hit_shape_small
	else:
		if _hit_shape_large == null:
			_hit_shape_large = SphereShape3D.new()
			_hit_shape_large.radius = 0.86
		_col_shape.shape = _hit_shape_large
	add_child(_col_shape)

	if is_moving:
		# Custom Blender hover-drone thruster pod merged into a single cached mesh.
		const DRONE_GLB: String = "res://assets/models/blender/hover_drone_pod.glb"
		var drone_mesh: ArrayMesh = _get_merged_glb_mesh(DRONE_GLB, 1.0)
		if drone_mesh != null:
			var d_mi: MeshInstance3D = MeshInstance3D.new()
			d_mi.name = "DronePodMesh"
			d_mi.mesh = drone_mesh
			d_mi.position = Vector3(0.0, -0.76, 0.0)
			d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			d_mi.visibility_range_end = 0.0
			add_child(d_mi)
			_thruster_ring = d_mi
		else:
			var pod_mat: StandardMaterial3D = StandardMaterial3D.new()
			pod_mat.albedo_color = Color(0.18, 0.22, 0.28)
			pod_mat.roughness = 0.50
			pod_mat.metallic = 0.45

			var pod_mesh: CylinderMesh = CylinderMesh.new()
			pod_mesh.top_radius = 0.34
			pod_mesh.bottom_radius = 0.18
			pod_mesh.height = 0.28
			pod_mesh.radial_segments = 10
			var pod: MeshInstance3D = MeshInstance3D.new()
			pod.mesh = pod_mesh
			pod.material_override = pod_mat
			pod.position = Vector3(0.0, -0.74, 0.0)
			pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pod.visibility_range_end = 0.0
			add_child(pod)

			var ring_mesh: TorusMesh = TorusMesh.new()
			ring_mesh.inner_radius = 0.32
			ring_mesh.outer_radius = 0.42
			ring_mesh.rings = 16
			ring_mesh.ring_segments = 8
			var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
			ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ring_mat.albedo_color = Color(0.24, 0.94, 1.0)
			var ring: MeshInstance3D = MeshInstance3D.new()
			ring.mesh = ring_mesh
			ring.material_override = ring_mat
			ring.position = Vector3(0.0, -0.76, 0.0)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.visibility_range_end = 0.0
			add_child(ring)
			_thruster_ring = ring

			var core_mesh: SphereMesh = SphereMesh.new()
			core_mesh.radius = 0.14
			core_mesh.height = 0.28
			core_mesh.radial_segments = 8
			core_mesh.rings = 4
			var core_mat: StandardMaterial3D = StandardMaterial3D.new()
			core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			core_mat.albedo_color = Color(1.0, 0.72, 0.24, 0.88)
			var core: MeshInstance3D = MeshInstance3D.new()
			core.mesh = core_mesh
			core.material_override = core_mat
			core.position = Vector3(0.0, -0.92, 0.0)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.visibility_range_end = 0.0
			add_child(core)
	else:
		# Custom Blender anchored pedestal merged into a single cached mesh.
		const PED_GLB: String = "res://assets/models/blender/target_pedestal.glb"
		var ped_mesh: ArrayMesh = _get_merged_glb_mesh(PED_GLB, 1.0)
		if ped_mesh != null:
			var p_mi: MeshInstance3D = MeshInstance3D.new()
			p_mi.name = "PedestalMesh"
			p_mi.mesh = ped_mesh
			p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			p_mi.visibility_range_end = 0.0
			add_child(p_mi)
		else:
			var post_mat: StandardMaterial3D = StandardMaterial3D.new()
			post_mat.albedo_color = Color(0.24, 0.27, 0.32)
			post_mat.roughness = 0.62
			post_mat.metallic = 0.35

			var pole_mesh: CylinderMesh = CylinderMesh.new()
			pole_mesh.top_radius = 0.055
			pole_mesh.bottom_radius = 0.095
			pole_mesh.height = 2.30
			pole_mesh.radial_segments = 8
			var pole: MeshInstance3D = MeshInstance3D.new()
			pole.mesh = pole_mesh
			pole.material_override = post_mat
			pole.position = Vector3(0.0, -1.15, 0.0)
			pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pole.visibility_range_end = 0.0
			add_child(pole)

			var base_mesh: CylinderMesh = CylinderMesh.new()
			base_mesh.top_radius = 0.44
			base_mesh.bottom_radius = 0.54
			base_mesh.height = 0.34
			base_mesh.radial_segments = 10
			var base_plate: MeshInstance3D = MeshInstance3D.new()
			base_plate.mesh = base_mesh
			base_plate.material_override = post_mat
			base_plate.position = Vector3(0.0, -2.02, 0.0)
			base_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			base_plate.visibility_range_end = 0.0
			add_child(base_plate)

		var stand_col: CollisionShape3D = CollisionShape3D.new()
		if _stand_shape == null:
			_stand_shape = CylinderShape3D.new()
			_stand_shape.radius = 0.12
			_stand_shape.height = 2.1
		stand_col.shape = _stand_shape
		stand_col.position = Vector3(0.0, -1.05, 0.0)
		add_child(stand_col)


func _physics_process(delta: float) -> void:
	if not is_moving:
		return
	_time += delta
	if hollow_sphere != null:
		var ang_off: float = sin(_time * move_speed) * (move_radius / maxf(hollow_sphere.sphere_radius, 10.0))
		var patrol_dir: Vector3 = (base_dir + _move_axis * ang_off).normalized()
		var up_dir: Vector3 = -patrol_dir
		var is_water: bool = hollow_sphere.is_underwater_at(patrol_dir, 0.0)
		var anchor_pos: Vector3 = (patrol_dir * hollow_sphere.get_water_radius()) if is_water else hollow_sphere.get_surface_point_at(patrol_dir)
		global_position = anchor_pos + up_dir * 2.95
		var bank: float = cos(_time * move_speed) * 0.14
		if _visual_pivot != null:
			_visual_pivot.rotation.z = bank
	else:
		global_position = _base_position + _move_axis * sin(_time * move_speed) * move_radius


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and global_position.distance_squared_to(cam.global_position) > 82.0 * 82.0:
		return
	if not is_moving:
		_time += delta
	elif _thruster_ring != null:
		_thruster_ring.rotation.y += delta * 4.2
		_thruster_ring.rotation.z = sin(_time * 2.8) * 0.16
	var bob_y: float = _base_visual_y + sin(_time * 2.4) * bob_amp
	if _visual_pivot != null:
		_visual_pivot.rotation.y += spin_speed * delta
		_visual_pivot.position.y = bob_y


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

	var shard_mesh: BoxMesh
	if is_small:
		if _shard_mesh_small == null:
			_shard_mesh_small = BoxMesh.new()
			_shard_mesh_small.size = Vector3.ONE * 0.24
		shard_mesh = _shard_mesh_small
	else:
		if _shard_mesh_large == null:
			_shard_mesh_large = BoxMesh.new()
			_shard_mesh_large.size = Vector3.ONE * 0.32
		shard_mesh = _shard_mesh_large

	for _i: int in range(6):
		var shard: MeshInstance3D = MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = shard_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.add_child(shard)
		shard.global_position = origin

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
