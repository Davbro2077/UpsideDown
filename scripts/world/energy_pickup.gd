class_name EnergyPickup
extends Area3D

signal collected(bonus_points: int)
signal collect_requested(pickup_id: int)

@export var overcharge_duration: float = 8.0
@export var bonus_points: int = 75
@export var lifetime: float = 25.0

var pickup_id: int = 0
var network_controlled: bool = false
var _claim_cooldown: float = 0.0

var _visual_pivot: Node3D = null
var _ring: MeshInstance3D = null
var _base_y: float = 0.0
var _time: float = 0.0
var _collected: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false

	var col: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 1.05
	col.shape = sphere
	add_child(col)

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	add_child(_visual_pivot)

	const ENERGY_GLB: String = "res://assets/models/blender/energy_cell.glb"
	var built_custom: bool = false
	if ResourceLoader.exists(ENERGY_GLB):
		var packed: PackedScene = load(ENERGY_GLB) as PackedScene
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			if model != null:
				_visual_pivot.add_child(model)
				_ring = model.find_child("GyroRing", true, false) as MeshInstance3D
				_disable_shadows(model)
				built_custom = true

	if not built_custom:
		var core_mesh: SphereMesh = SphereMesh.new()
		core_mesh.radius = 0.30
		core_mesh.height = 0.72
		core_mesh.radial_segments = 6
		core_mesh.rings = 3

		var core_mat: StandardMaterial3D = StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.albedo_color = Color(0.28, 0.96, 1.0, 1.0)

		var core: MeshInstance3D = MeshInstance3D.new()
		core.mesh = core_mesh
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_pivot.add_child(core)

		var ring_mesh: TorusMesh = TorusMesh.new()
		ring_mesh.inner_radius = 0.38
		ring_mesh.outer_radius = 0.48
		ring_mesh.rings = 16
		ring_mesh.ring_segments = 8

		var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.albedo_color = Color(1.0, 0.86, 0.30, 1.0)

		_ring = MeshInstance3D.new()
		_ring.mesh = ring_mesh
		_ring.material_override = ring_mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_pivot.add_child(_ring)

	body_entered.connect(_on_body_entered)

	const LOOT_VFX_PATH: String = "res://gearcw_vfx/effects/loot_rare.tscn"
	if ResourceLoader.exists(LOOT_VFX_PATH):
		var l_packed: PackedScene = load(LOOT_VFX_PATH) as PackedScene
		if l_packed != null:
			var aura: Node3D = l_packed.instantiate() as Node3D
			if aura != null:
				if "leave_residue" in aura:
					aura.set("leave_residue", false)
				aura.scale = Vector3.ONE * 0.58
				aura.position = Vector3(0.0, -0.55, 0.0)
				add_child(aura)


func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in node.get_children():
		_disable_shadows(c)


func _process(delta: float) -> void:
	_time += delta
	if _claim_cooldown > 0.0:
		_claim_cooldown = maxf(_claim_cooldown - delta, 0.0)
	if not network_controlled and _time >= lifetime and not _collected:
		queue_free()
		return

	if _visual_pivot != null:
		_visual_pivot.position.y = _base_y + sin(_time * 3.1) * 0.16
		_visual_pivot.rotation.y += delta * 2.2
	if _ring != null:
		_ring.rotation.x += delta * 2.8
		_ring.rotation.z += delta * 1.4


func _physics_process(_delta: float) -> void:
	if _collected or _claim_cooldown > 0.0:
		return
	for body: Node3D in get_overlapping_bodies():
		if body is PlayerController and not (body as PlayerController).is_dead:
			_on_body_entered(body)
			return


func _on_body_entered(body: Node3D) -> void:
	if _collected:
		return
	if body is PlayerController:
		var pc: PlayerController = body as PlayerController
		if pc.is_dead:
			return
		if network_controlled:
			if _claim_cooldown <= 0.0:
				_claim_cooldown = 0.40
				collect_requested.emit(pickup_id)
			return
		_collected = true
		pc.activate_overcharge(overcharge_duration)
		collected.emit(bonus_points)
		_spawn_collect_burst()
		queue_free()


func consume_visual_and_free(play_burst: bool = true) -> void:
	if _collected:
		return
	_collected = true
	if play_burst:
		_spawn_collect_burst()
	queue_free()


func _spawn_collect_burst() -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	const HEAL_VFX_PATH: String = "res://gearcw_vfx/effects/heal.tscn"
	if ResourceLoader.exists(HEAL_VFX_PATH):
		var h_packed: PackedScene = load(HEAL_VFX_PATH) as PackedScene
		if h_packed != null:
			var fx: Node3D = h_packed.instantiate() as Node3D
			if fx != null:
				if "leave_residue" in fx:
					fx.set("leave_residue", false)
				scene_root.add_child(fx)
				fx.global_position = global_position - global_transform.basis.y.normalized() * 0.55
				fx.global_transform.basis = global_transform.basis
				fx.scale = Vector3.ONE * 0.72

	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.35
	mesh.height = 0.70
	mesh.radial_segments = 10
	mesh.rings = 6

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.32, 0.96, 1.0, 0.85)

	var burst: MeshInstance3D = MeshInstance3D.new()
	burst.mesh = mesh
	burst.material_override = mat
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(burst)
	burst.global_position = global_position

	var up_dir: Vector3 = global_transform.basis.y.normalized()
	var tween: Tween = burst.create_tween()
	tween.set_parallel(true)
	tween.tween_property(burst, "scale", Vector3.ONE * 3.4, 0.28)
	tween.tween_property(burst, "global_position", global_position + up_dir * 1.4, 0.28)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.28)
	tween.set_parallel(false)
	tween.tween_callback(burst.queue_free)
