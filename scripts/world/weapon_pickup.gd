class_name WeaponPickup
extends Area3D

signal claim_requested(pad_id: int, weapon_idx: int)

const WEAPON_SHORT_LABELS: Dictionary = {
	3: "[4] ГРАНАТОМЁТ",
	4: "[5] ВИНТОВКА DMR",
	5: "[6] РЕЛЬСОТРОН",
}

const WEAPON_COLORS: Dictionary = {
	3: Color(0.28, 1.0, 0.72, 1.0),
	4: Color(0.52, 1.0, 0.44, 1.0),
	5: Color(0.88, 0.42, 1.0, 1.0),
}

var pad_id: int = 0
var weapon_idx: int = 3
var is_available: bool = true

static var _shared_ped_mesh: CylinderMesh = null
static var _shared_ped_mat: StandardMaterial3D = null
static var _shared_ring_mesh: TorusMesh = null
static var _shared_beam_mesh: CylinderMesh = null
static var _shared_col_shape: SphereShape3D = null

var _active_visual_root: Node3D = null
var _weapon_pivot: Node3D = null
var _base_ring_mat: StandardMaterial3D = null
var _label: Label3D = null
var _anim_time: float = 0.0
var _pending_claim_cooldown: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	monitorable = false

	if _shared_col_shape == null:
		_shared_col_shape = SphereShape3D.new()
		_shared_col_shape.radius = 1.45

	var col: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.position = Vector3(0.0, 1.0, 0.0)
		add_child(col)
	col.shape = _shared_col_shape

	_build_visuals()
	set_available(is_available, false)


func _build_visuals() -> void:
	var col_val: Color = WEAPON_COLORS.get(weapon_idx, Color(0.32, 0.96, 1.0, 1.0)) as Color

	# Shared static pedestal base plate & geometry across all weapon pads.
	if _shared_ped_mesh == null:
		_shared_ped_mesh = CylinderMesh.new()
		_shared_ped_mesh.top_radius = 0.88
		_shared_ped_mesh.bottom_radius = 1.02
		_shared_ped_mesh.height = 0.14
		_shared_ped_mesh.radial_segments = 14
	if _shared_ped_mat == null:
		_shared_ped_mat = StandardMaterial3D.new()
		_shared_ped_mat.albedo_color = Color(0.14, 0.19, 0.27, 1.0)
		_shared_ped_mat.roughness = 0.48
		_shared_ped_mat.metallic = 0.55
	var ped_mi: MeshInstance3D = MeshInstance3D.new()
	ped_mi.mesh = _shared_ped_mesh
	ped_mi.material_override = _shared_ped_mat
	ped_mi.position = Vector3(0.0, 0.07, 0.0)
	ped_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ped_mi.visibility_range_end = 0.0
	add_child(ped_mi)

	if _shared_ring_mesh == null:
		_shared_ring_mesh = TorusMesh.new()
		_shared_ring_mesh.inner_radius = 0.72
		_shared_ring_mesh.outer_radius = 0.86
		_shared_ring_mesh.rings = 16
		_shared_ring_mesh.ring_segments = 6
	_base_ring_mat = StandardMaterial3D.new()
	_base_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_ring_mat.albedo_color = Color(col_val.r, col_val.g, col_val.b, 0.92)
	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.mesh = _shared_ring_mesh
	ring_mi.material_override = _base_ring_mat
	ring_mi.position = Vector3(0.0, 0.16, 0.0)
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mi.visibility_range_end = 0.0
	add_child(ring_mi)

	_active_visual_root = Node3D.new()
	_active_visual_root.name = "ActiveWeaponVisual"
	add_child(_active_visual_root)

	# Shared tall translucent beacon column visible from afar across day & night arenas.
	if _shared_beam_mesh == null:
		_shared_beam_mesh = CylinderMesh.new()
		_shared_beam_mesh.top_radius = 0.36
		_shared_beam_mesh.bottom_radius = 0.52
		_shared_beam_mesh.height = 6.2
		_shared_beam_mesh.radial_segments = 12
	var beam_mat: StandardMaterial3D = StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(col_val.r, col_val.g, col_val.b, 0.15)
	var beam_mi: MeshInstance3D = MeshInstance3D.new()
	beam_mi.mesh = _shared_beam_mesh
	beam_mi.material_override = beam_mat
	beam_mi.position = Vector3(0.0, 3.15, 0.0)
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam_mi.visibility_range_end = 0.0
	_active_visual_root.add_child(beam_mi)

	# Floating rotating weapon model.
	_weapon_pivot = Node3D.new()
	_weapon_pivot.position = Vector3(0.0, 1.15, 0.0)
	_weapon_pivot.rotation.x = -0.16
	_active_visual_root.add_child(_weapon_pivot)

	var safe_idx: int = clampi(weapon_idx, 0, FPSViewmodel.BLASTER_PATHS.size() - 1)
	var model_path: String = FPSViewmodel.BLASTER_PATHS[safe_idx]
	if ResourceLoader.exists(model_path):
		var packed: PackedScene = load(model_path) as PackedScene
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			if model != null:
				model.scale = Vector3.ONE * 2.35
				_tint_weapon_model(model, col_val)
				_weapon_pivot.add_child(model)

	_label = Label3D.new()
	_label.text = str(WEAPON_SHORT_LABELS.get(weapon_idx, "[%d] ОРУЖИЕ" % (weapon_idx + 1)))
	var font: Font = UIThemeHelper.get_display_font()
	if font != null:
		_label.font = font
	_label.font_size = 36
	_label.outline_size = 10
	_label.pixel_size = 0.0072
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = col_val.lightened(0.22)
	_label.outline_modulate = Color(0.03, 0.06, 0.10, 0.94)
	_label.position = Vector3(0.0, 2.05, 0.0)
	_active_visual_root.add_child(_label)


func _tint_weapon_model(node: Node, glow_col: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					dup.emission = glow_col * 0.45
					dup.emission_energy_multiplier = 0.65
					dup.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, dup)
	for c: Node in node.get_children():
		_tint_weapon_model(c, glow_col)


func set_available(avail: bool, play_burst: bool = false) -> void:
	is_available = avail
	if _active_visual_root != null:
		_active_visual_root.visible = avail
	if _base_ring_mat != null:
		var c: Color = WEAPON_COLORS.get(weapon_idx, Color(0.32, 0.96, 1.0, 1.0)) as Color
		_base_ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.92 if avail else 0.22)
	if play_burst:
		_spawn_burst()


func _process(delta: float) -> void:
	if not is_available or _weapon_pivot == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > 6724.0:
		return
	_anim_time += delta
	_weapon_pivot.position.y = 1.15 + sin(_anim_time * 2.4) * 0.12
	_weapon_pivot.rotation.y += delta * 1.65


func _physics_process(delta: float) -> void:
	if _pending_claim_cooldown > 0.0:
		_pending_claim_cooldown = maxf(_pending_claim_cooldown - delta, 0.0)
	if not is_available or _pending_claim_cooldown > 0.0:
		return
	for body: Node3D in get_overlapping_bodies():
		if not (body is PlayerController):
			continue
		var pc: PlayerController = body as PlayerController
		if pc.is_dead:
			continue
		var ws: WeaponShooter = pc.get_node_or_null("WeaponShooter") as WeaponShooter
		if ws == null or not ws.can_claim_ground_weapon(weapon_idx):
			continue
		_pending_claim_cooldown = 0.40
		claim_requested.emit(pad_id, weapon_idx)
		return


func _spawn_burst() -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var col_val: Color = WEAPON_COLORS.get(weapon_idx, Color(0.32, 0.96, 1.0, 1.0)) as Color
	var ring: MeshInstance3D = MeshInstance3D.new()
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.56
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col_val.r, col_val.g, col_val.b, 0.90)
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene_root.add_child(ring)
	ring.global_transform = Transform3D(global_transform.basis, global_position + global_transform.basis.y.normalized() * 0.65)
	var tw: Tween = ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(3.4, 1.0, 3.4), 0.30)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.set_parallel(false)
	tw.tween_callback(ring.queue_free)
