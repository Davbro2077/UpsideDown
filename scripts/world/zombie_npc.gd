class_name ZombieNPC
extends CharacterBody3D

enum Archetype {
	SHAMBLER,
	RUNNER,
	BRUTE,
}

signal died(zombie: ZombieNPC, points: int, world_pos: Vector3, up_dir: Vector3, is_brute: bool)
signal attacked_player

const ZOMBIE_MODEL_PATH: String = "res://assets/models/characters/kenney_graveyard/character-zombie.glb"
const SKELETON_MODEL_PATH: String = "res://assets/models/characters/kenney_graveyard/character-skeleton.glb"

var archetype: int = Archetype.SHAMBLER
var hollow_sphere: HollowSphere = null
var water_sphere: WaterSphere = null
var player: PlayerController = null
var resource_pool: Dictionary = {}

var max_hp: float = 75.0
var move_speed: float = 5.4
var attack_damage: float = 14.0
var attack_range: float = 2.15
var points: int = 150
var zombie_height: float = 2.15

var _hp: float = 75.0
var _dead: bool = false
var _attack_cooldown: float = 0.0
var _attack_anim: float = 0.0
var _hit_flash_timer: float = 0.0
var _walk_phase: float = 0.0
var _gravity: float = 22.0
var _align_speed: float = 16.0
var _stuck_timer: float = 0.0
var _last_check_pos: Vector3 = Vector3.ZERO
var _sidestep_timer: float = 0.0
var _sidestep_sign: float = 1.0
var _water_ripple_timer: float = 0.0
var _sense_timer: float = 0.0
var _cached_steer_dir: Vector3 = Vector3.ZERO
var _cached_should_hop: bool = false
var _cached_underwater: bool = false
var _flinch_amount: float = 0.0
var _head_yaw_cur: float = 0.0
var _anim_skip: int = 0

var _visual_root: Node3D = null
var _torso: Node3D = null
var _head: Node3D = null
var _arm_left: Node3D = null
var _arm_right: Node3D = null
var _leg_left: Node3D = null
var _leg_right: Node3D = null
var _arm_base_rot_l: Vector3 = Vector3.ZERO
var _arm_base_rot_r: Vector3 = Vector3.ZERO
var _leg_base_rot_l: Vector3 = Vector3.ZERO
var _leg_base_rot_r: Vector3 = Vector3.ZERO
var _torso_base_rot: Vector3 = Vector3.ZERO

var _body_meshes: Array[MeshInstance3D] = []
var _flash_mat: StandardMaterial3D = null
var _hp_bar_root: Node3D = null
var _hp_bar_fill: MeshInstance3D = null
var _growl_player: AudioStreamPlayer3D = null
var _growl_timer: float = 3.5
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	collision_layer = 16
	collision_mask = 23
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	_rng.randomize()
	_walk_phase = _rng.randf_range(0.0, TAU)
	_sense_timer = _rng.randf_range(0.0, 0.10)
	_sidestep_sign = 1.0 if _rng.randf() < 0.5 else -1.0

	_configure_archetype()
	_hp = max_hp
	_build_collider()
	_build_visual()
	_build_contact_shadow()
	_build_hp_bar()
	_build_growl_audio()
	_last_check_pos = global_position

	# Emerge smoothly from ground.
	if _visual_root != null:
		_visual_root.scale = Vector3(0.05, 0.05, 0.05)
		var tw: Tween = create_tween()
		tw.tween_property(_visual_root, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _configure_archetype() -> void:
	match archetype:
		Archetype.RUNNER:
			zombie_height = 1.98
			max_hp = 50.0
			move_speed = 8.2
			attack_damage = 10.0
			attack_range = 2.05
			points = 200
		Archetype.BRUTE:
			zombie_height = 2.60
			max_hp = 175.0
			move_speed = 3.9
			attack_damage = 24.0
			attack_range = 2.55
			points = 350
		_:
			zombie_height = 2.15
			max_hp = 75.0
			move_speed = 5.4
			attack_damage = 14.0
			attack_range = 2.15
			points = 150


func _build_collider() -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = null
	if resource_pool.has("capsules"):
		var caps: Dictionary = resource_pool["capsules"] as Dictionary
		if caps.has(archetype):
			cap = caps[archetype] as CapsuleShape3D
	if cap == null:
		cap = CapsuleShape3D.new()
		cap.radius = 0.54 if archetype == Archetype.BRUTE else 0.42
		cap.height = zombie_height
	col.shape = cap
	col.position = Vector3(0.0, zombie_height * 0.5, 0.0)
	add_child(col)


func _build_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var model_path: String = SKELETON_MODEL_PATH if archetype == Archetype.RUNNER else ZOMBIE_MODEL_PATH
	if not ResourceLoader.exists(model_path):
		model_path = ZOMBIE_MODEL_PATH

	var eye_col: Color = Color(0.32, 1.0, 0.28)
	var body_tint: Color = Color(0.86, 0.96, 0.80)
	if archetype == Archetype.RUNNER:
		eye_col = Color(1.0, 0.68, 0.16)
		body_tint = Color(1.0, 0.92, 0.78)
	elif archetype == Archetype.BRUTE:
		eye_col = Color(1.0, 0.20, 0.14)
		body_tint = Color(0.84, 0.56, 0.54)

	if resource_pool.has("flash_mat"):
		_flash_mat = resource_pool["flash_mat"] as StandardMaterial3D
	else:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1.0, 0.45, 0.38)

	var built_from_glb: bool = false
	var packed: PackedScene = null
	if resource_pool.has("packed"):
		var pm: Dictionary = resource_pool["packed"] as Dictionary
		if pm.has(model_path):
			packed = pm[model_path] as PackedScene
	if packed == null and ResourceLoader.exists(model_path):
		packed = load(model_path) as PackedScene

	if packed != null:
		var model: Node3D = packed.instantiate() as Node3D
		if model != null:
			_visual_root.add_child(model)
			_setup_glb_materials(model, body_tint)
			var raw_aabb: AABB
			if resource_pool.has("aabb") and (resource_pool["aabb"] as Dictionary).has(model_path):
				raw_aabb = (resource_pool["aabb"] as Dictionary)[model_path] as AABB
			else:
				raw_aabb = _compute_model_aabb(model)
			var raw_h: float = maxf(raw_aabb.size.y, 0.1)
			var s: float = zombie_height / raw_h
			var width_mul: float = 1.24 if archetype == Archetype.BRUTE else (0.94 if archetype == Archetype.RUNNER else 1.0)
			model.scale = Vector3(s * width_mul, s, s * width_mul)
			# Kenney characters face +Z; rotate PI around Y so they face -Z (forward).
			model.rotation.y = PI
			model.position = Vector3(0.0, -raw_aabb.position.y * s, 0.0)

			_torso = model.find_child("torso", true, false) as Node3D
			_head = model.find_child("head", true, false) as Node3D
			_arm_left = model.find_child("arm-left", true, false) as Node3D
			_arm_right = model.find_child("arm-right", true, false) as Node3D
			_leg_left = model.find_child("leg-left", true, false) as Node3D
			_leg_right = model.find_child("leg-right", true, false) as Node3D

			if _torso != null:
				_torso_base_rot = _torso.rotation
			if _arm_left != null:
				_arm_base_rot_l = _arm_left.rotation
			if _arm_right != null:
				_arm_base_rot_r = _arm_right.rotation
			if _leg_left != null:
				_leg_base_rot_l = _leg_left.rotation
			if _leg_right != null:
				_leg_base_rot_r = _leg_right.rotation

			if _head != null:
				_attach_glowing_eyes(_head, eye_col, Vector3(0.0, 0.105, 0.095), 0.022, 0.036)
			if archetype == Archetype.BRUTE:
				_attach_brute_armor()
			built_from_glb = true

	if not built_from_glb:
		_build_fallback_rig(body_tint, eye_col)


func _build_fallback_rig(body_tint: Color, eye_col: Color) -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = body_tint * Color(0.45, 0.56, 0.36)
	mat.roughness = 0.85

	var body_bm: BoxMesh = BoxMesh.new()
	body_bm.size = Vector3(0.55, zombie_height * 0.42, 0.32)
	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = body_bm
	body_mi.set_surface_override_material(0, mat)
	body_mi.position = Vector3(0.0, zombie_height * 0.58, 0.0)
	_visual_root.add_child(body_mi)
	_body_meshes.append(body_mi)
	_torso = body_mi

	var head_bm: BoxMesh = BoxMesh.new()
	head_bm.size = Vector3(0.38, 0.38, 0.38)
	var head_mi: MeshInstance3D = MeshInstance3D.new()
	head_mi.mesh = head_bm
	head_mi.set_surface_override_material(0, mat)
	head_mi.position = Vector3(0.0, zombie_height * 0.86, -0.05)
	_visual_root.add_child(head_mi)
	_body_meshes.append(head_mi)
	_head = head_mi
	_attach_glowing_eyes(head_mi, eye_col, Vector3(0.0, 0.04, -0.20), 0.045, 0.09)


func _attach_glowing_eyes(head_node: Node3D, col: Color, center_pos: Vector3, eye_radius: float, half_sep: float) -> void:
	var emat: StandardMaterial3D = null
	if resource_pool.has("eye_mats"):
		var em_map: Dictionary = resource_pool["eye_mats"] as Dictionary
		if em_map.has(archetype):
			emat = em_map[archetype] as StandardMaterial3D
	if emat == null:
		emat = StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.albedo_color = col

	var sm: SphereMesh = null
	if resource_pool.has("eye_mesh"):
		sm = resource_pool["eye_mesh"] as SphereMesh
	if sm == null:
		sm = SphereMesh.new()
		sm.radius = eye_radius
		sm.height = eye_radius * 2.0
		sm.radial_segments = 6
		sm.rings = 4

	for side: float in [-1.0, 1.0]:
		var eye: MeshInstance3D = MeshInstance3D.new()
		eye.mesh = sm
		eye.material_override = emat
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.position = center_pos + Vector3(side * half_sep, 0.0, 0.0)
		head_node.add_child(eye)


func _attach_brute_armor() -> void:
	var armor_packed: PackedScene = resource_pool["brute_armor_packed"] as PackedScene if resource_pool.has("brute_armor_packed") else null
	if armor_packed == null and ResourceLoader.exists("res://assets/models/blender/brute_armor.glb"):
		armor_packed = load("res://assets/models/blender/brute_armor.glb") as PackedScene
	if armor_packed != null:
		var kit: Node3D = armor_packed.instantiate() as Node3D
		if kit != null:
			var pl_node: Node3D = kit.find_child("PauldronLeft", true, false) as Node3D
			var pr_node: Node3D = kit.find_child("PauldronRight", true, false) as Node3D
			var frame_node: Node3D = kit.find_child("ChestCoreFrame", true, false) as Node3D
			var core_node: Node3D = kit.find_child("ChestCore", true, false) as Node3D
			if pl_node != null and _arm_left != null:
				pl_node.owner = null
				pl_node.get_parent().remove_child(pl_node)
				pl_node.position = Vector3(0.025, 0.02, 0.0)
				_arm_left.add_child(pl_node)
			if pr_node != null and _arm_right != null:
				pr_node.owner = null
				pr_node.get_parent().remove_child(pr_node)
				pr_node.position = Vector3(-0.025, 0.02, 0.0)
				_arm_right.add_child(pr_node)
			if frame_node != null and _torso != null:
				frame_node.owner = null
				frame_node.get_parent().remove_child(frame_node)
				frame_node.position = Vector3(0.0, 0.11, 0.092)
				_torso.add_child(frame_node)
			if core_node != null and _torso != null:
				core_node.owner = null
				core_node.get_parent().remove_child(core_node)
				core_node.position = Vector3(0.0, 0.11, 0.096)
				core_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_torso.add_child(core_node)
			kit.free()
			return

	var armor_mat: StandardMaterial3D = StandardMaterial3D.new()
	armor_mat.albedo_color = Color(0.18, 0.13, 0.14)
	armor_mat.roughness = 0.55
	armor_mat.metallic = 0.35

	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = Color(1.0, 0.22, 0.14)

	var pauldron_mesh: BoxMesh = BoxMesh.new()
	pauldron_mesh.size = Vector3(0.11, 0.075, 0.13)

	if _arm_left != null:
		var pl: MeshInstance3D = MeshInstance3D.new()
		pl.mesh = pauldron_mesh
		pl.material_override = armor_mat
		pl.position = Vector3(0.02, 0.015, 0.0)
		pl.rotation = Vector3(0.0, 0.0, -0.22)
		_arm_left.add_child(pl)
	if _arm_right != null:
		var pr: MeshInstance3D = MeshInstance3D.new()
		pr.mesh = pauldron_mesh
		pr.material_override = armor_mat
		pr.position = Vector3(-0.02, 0.015, 0.0)
		pr.rotation = Vector3(0.0, 0.0, 0.22)
		_arm_right.add_child(pr)
	if _torso != null:
		var core_mesh: SphereMesh = SphereMesh.new()
		core_mesh.radius = 0.042
		core_mesh.height = 0.084
		core_mesh.radial_segments = 8
		core_mesh.rings = 4
		var core: MeshInstance3D = MeshInstance3D.new()
		core.mesh = core_mesh
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core.position = Vector3(0.0, 0.11, 0.095)
		_torso.add_child(core)


func _build_contact_shadow() -> void:
	var s_mesh: QuadMesh = resource_pool["shadow_mesh"] as QuadMesh if resource_pool.has("shadow_mesh") else null
	var s_mat: Material = resource_pool["shadow_mat"] as Material if resource_pool.has("shadow_mat") else null
	if s_mesh == null or s_mat == null:
		return
	var decal: MeshInstance3D = MeshInstance3D.new()
	decal.name = "ContactShadow"
	decal.mesh = s_mesh
	decal.material_override = s_mat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.position = Vector3(0.0, 0.045, 0.0)
	decal.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	var s: float = 1.28 if archetype == Archetype.BRUTE else (0.92 if archetype == Archetype.RUNNER else 1.0)
	decal.scale = Vector3(s, s, 1.0)
	add_child(decal)


func _build_hp_bar() -> void:
	_hp_bar_root = Node3D.new()
	_hp_bar_root.name = "HPBar"
	_hp_bar_root.position = Vector3(0.0, zombie_height + 0.38, 0.0)
	_hp_bar_root.visible = false
	add_child(_hp_bar_root)

	var bg_mesh: QuadMesh = resource_pool["hp_bg_mesh"] as QuadMesh if resource_pool.has("hp_bg_mesh") else null
	var bg_mat: StandardMaterial3D = resource_pool["hp_bg_mat"] as StandardMaterial3D if resource_pool.has("hp_bg_mat") else null
	if bg_mesh == null:
		bg_mesh = QuadMesh.new()
		bg_mesh.size = Vector2(0.92, 0.11)
	if bg_mat == null:
		bg_mat = StandardMaterial3D.new()
		bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		bg_mat.albedo_color = Color(0.06, 0.08, 0.10, 0.82)
		bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var bg: MeshInstance3D = MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = bg_mat
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_root.add_child(bg)

	var fill_mesh: QuadMesh = resource_pool["hp_fill_mesh"] as QuadMesh if resource_pool.has("hp_fill_mesh") else null
	var fill_mat: StandardMaterial3D = resource_pool["hp_fill_mat"] as StandardMaterial3D if resource_pool.has("hp_fill_mat") else null
	if fill_mesh == null:
		fill_mesh = QuadMesh.new()
		fill_mesh.size = Vector2(0.86, 0.065)
	if fill_mat == null:
		fill_mat = StandardMaterial3D.new()
		fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fill_mat.albedo_color = Color(0.95, 0.28, 0.20, 0.96)
	_hp_bar_fill = MeshInstance3D.new()
	_hp_bar_fill.mesh = fill_mesh
	_hp_bar_fill.material_override = fill_mat
	_hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	_hp_bar_root.add_child(_hp_bar_fill)


func _build_growl_audio() -> void:
	if not resource_pool.has("growl_stream"):
		return
	var stream: AudioStreamWAV = resource_pool["growl_stream"] as AudioStreamWAV
	if stream == null:
		return
	_growl_player = AudioStreamPlayer3D.new()
	_growl_player.stream = stream
	_growl_player.unit_size = 9.0
	_growl_player.max_distance = 38.0
	_growl_player.volume_db = -8.0
	_growl_player.pitch_scale = 0.76 if archetype == Archetype.BRUTE else (1.22 if archetype == Archetype.RUNNER else 0.98)
	add_child(_growl_player)
	_growl_timer = _rng.randf_range(1.5, 5.0)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _attack_anim > 0.0:
		_attack_anim = maxf(_attack_anim - delta * 3.8, 0.0)
	if _sidestep_timer > 0.0:
		_sidestep_timer = maxf(_sidestep_timer - delta, 0.0)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
		if _hit_flash_timer <= 0.0:
			_restore_colors()
	if _flinch_amount > 0.0:
		_flinch_amount = maxf(_flinch_amount - delta * 7.5, 0.0)

	var center: Vector3 = hollow_sphere.global_position if hollow_sphere != null else Vector3.ZERO
	var offset: Vector3 = global_position - center
	var target_up: Vector3 = -offset.normalized() if offset.length_squared() > 0.01 else Vector3.UP
	up_direction = target_up
	_align_basis_smooth(target_up, delta)

	var vert_speed: float = velocity.dot(target_up)
	var horiz_vel: Vector3 = velocity - target_up * vert_speed

	var radial_dir: Vector3 = offset.normalized() if offset.length_squared() > 0.0001 else Vector3.DOWN
	var desired_dir: Vector3 = Vector3.ZERO
	var dist_to_player: float = global_position.distance_to(player.global_position) if (player != null and not player.is_dead) else 999.0
	if _growl_player != null and dist_to_player < 34.0:
		_growl_timer -= delta
		if _growl_timer <= 0.0:
			_growl_timer = _rng.randf_range(3.8, 6.5)
			if not _growl_player.playing:
				_growl_player.play()
	_sense_timer -= delta
	var run_sense: bool = _sense_timer <= 0.0
	if run_sense:
		_sense_timer = 0.10
		_cached_underwater = hollow_sphere != null and hollow_sphere.is_underwater_at(radial_dir, 0.04)

	var speed_mult: float = 0.75 if _cached_underwater else 1.0
	if _cached_underwater and hollow_sphere != null and dist_to_player < 42.0:
		_water_ripple_timer -= delta
		if _water_ripple_timer <= 0.0 and water_sphere != null:
			_water_ripple_timer = 0.55
			water_sphere.spawn_splash(center + radial_dir * hollow_sphere.get_water_radius(), target_up, 0.30)

	if player != null and not player.is_dead:
		var raw_to_player: Vector3 = player.global_position - global_position
		dist_to_player = raw_to_player.length()
		var tangent: Vector3 = raw_to_player - target_up * raw_to_player.dot(target_up)
		if tangent.length_squared() < 0.01:
			tangent = -global_transform.basis.z
		desired_dir = tangent.normalized()

		# Time-sliced whisker obstacle avoidance & ledge check (10 Hz per zombie).
		if run_sense:
			_cached_steer_dir = _steer_around_obstacles(desired_dir, target_up)
			_cached_should_hop = _should_hop_ledge(_cached_steer_dir, target_up)
		desired_dir = _cached_steer_dir if _cached_steer_dir.length_squared() > 0.01 else desired_dir

		# Periodic stuck check -> sidestep + hop.
		_stuck_timer += delta
		if _stuck_timer >= 0.85:
			var moved: float = (global_position - _last_check_pos).length()
			_last_check_pos = global_position
			_stuck_timer = 0.0
			if moved < 0.30 and dist_to_player > 2.6:
				_sidestep_timer = 0.55
				_sidestep_sign = -_sidestep_sign
				if is_on_floor():
					vert_speed = 8.6

		if _sidestep_timer > 0.0:
			var side_raw: Vector3 = desired_dir.cross(target_up)
			if side_raw.length_squared() > 0.0001:
				var side_axis: Vector3 = side_raw.normalized()
				var steered: Vector3 = desired_dir + side_axis * (_sidestep_sign * 0.95)
				if steered.length_squared() > 0.0001:
					desired_dir = steered.normalized()

		if is_on_floor() and _cached_should_hop:
			vert_speed = 8.8
			_cached_should_hop = false

		# Rotate smoothly around target_up to face movement direction (-Z forward).
		var cur_fwd_raw: Vector3 = -global_transform.basis.z
		cur_fwd_raw -= target_up * cur_fwd_raw.dot(target_up)
		if cur_fwd_raw.length_squared() > 0.001 and desired_dir.length_squared() > 0.001:
			var cur_fwd: Vector3 = cur_fwd_raw.normalized()
			var turn_angle: float = cur_fwd.signed_angle_to(desired_dir, target_up)
			rotate_object_local(Vector3.UP, clampf(turn_angle, -delta * 5.2, delta * 5.2))

		# Melee attack when within reach.
		if dist_to_player <= attack_range and _attack_cooldown <= 0.0:
			_attack_cooldown = 1.15
			_attack_anim = 1.0
			attacked_player.emit()
			player.take_damage(attack_damage, global_position)

	horiz_vel = horiz_vel.lerp(desired_dir * (move_speed * speed_mult), clampf(delta * 6.5, 0.0, 1.0))

	if is_on_floor() and vert_speed < 0.0:
		vert_speed = -0.8
	else:
		vert_speed -= _gravity * delta
	vert_speed = clampf(vert_speed, -38.0, 34.0)

	velocity = horiz_vel + target_up * vert_speed
	move_and_slide()

	if dist_to_player > 55.0:
		_anim_skip = (_anim_skip + 1) % 3
		if _anim_skip != 0:
			return
		_animate_limbs(delta * 3.0, horiz_vel.length() / maxf(move_speed, 0.1))
	else:
		_animate_limbs(delta, horiz_vel.length() / maxf(move_speed, 0.1))


func on_hit(
	damage: float,
	hit_pos: Vector3,
	hit_normal: Vector3,
	headshot_mult: float = 2.0,
	knockback_force: float = 4.5
) -> Dictionary:
	if _dead:
		return {
			"damage": 0.0,
			"headshot": false,
			"killed": false,
			"is_brute": archetype == Archetype.BRUTE,
		}

	# Headshot check (upper 27% of body).
	var local_hit_y: float = (hit_pos - global_position).dot(up_direction)
	var is_headshot: bool = local_hit_y >= zombie_height * 0.73
	var final_dmg: float = damage * (headshot_mult if is_headshot else 1.0)
	_hp -= final_dmg

	# Hit knockback + brief flash + flinch snap.
	var safe_n: Vector3 = hit_normal.normalized() if hit_normal.length_squared() > 0.0001 else Vector3.UP
	velocity += (-safe_n * knockback_force) + (up_direction * clampf(knockback_force * 0.28, 0.8, 4.2))
	_flinch_amount = 1.4 if is_headshot else 1.0
	_apply_hit_flash()

	if _hp_bar_root != null and _hp_bar_fill != null:
		_hp_bar_root.visible = true
		var ratio: float = clampf(_hp / maxf(max_hp, 1.0), 0.0, 1.0)
		_hp_bar_fill.scale.x = maxf(ratio, 0.001)
		_hp_bar_fill.position.x = -(1.0 - ratio) * 0.43

	if is_headshot:
		_spawn_burst(hit_pos, Color(1.0, 0.30, 0.18, 0.95), 5, 1.8)
		_spawn_combat_vfx(hit_pos, 0.72)

	if _hp <= 0.0:
		_dead = true
		collision_layer = 0
		collision_mask = 0
		if _hp_bar_root != null:
			_hp_bar_root.visible = false
		var death_pos: Vector3 = global_position + up_direction * (zombie_height * 0.5)
		_spawn_burst(death_pos, Color(0.32, 0.85, 0.24, 0.95) if archetype != Archetype.BRUTE else Color(0.95, 0.25, 0.18, 0.95), 9, 3.4)
		_spawn_combat_vfx(death_pos, 1.15 if archetype == Archetype.BRUTE else 0.88)
		died.emit(self, points, global_position, up_direction, archetype == Archetype.BRUTE)
		if _visual_root != null:
			var collapse: Tween = create_tween()
			collapse.set_parallel(true)
			collapse.tween_property(_visual_root, "rotation:x", -1.45, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			collapse.tween_property(_visual_root, "position:y", 0.14, 0.28)
			collapse.tween_property(_visual_root, "scale", Vector3.ONE * 0.05, 0.34)
			collapse.set_parallel(false)
			collapse.tween_callback(queue_free)
		else:
			queue_free()

	return {
		"damage": final_dmg,
		"headshot": is_headshot,
		"killed": _dead,
		"is_brute": archetype == Archetype.BRUTE,
	}


func _animate_limbs(delta: float, speed_ratio: float) -> void:
	var sr: float = clampf(speed_ratio, 0.15, 1.35)
	var rate: float = 5.4 if archetype == Archetype.SHAMBLER else (9.6 if archetype == Archetype.RUNNER else 4.1)
	_walk_phase += delta * rate * clampf(speed_ratio, 0.25, 1.4)
	var base_swing: float = sin(_walk_phase) * 0.54 * sr
	var swipe: float = sin(_attack_anim * PI) * 0.95
	var flinch_kick: float = _flinch_amount * 0.36

	if _visual_root != null and not _dead:
		var bounce_amp: float = 0.06 if archetype == Archetype.RUNNER else (0.045 if archetype == Archetype.BRUTE else 0.032)
		_visual_root.position.y = absf(sin(_walk_phase)) * bounce_amp * sr

	if archetype == Archetype.RUNNER:
		if _leg_left != null:
			_leg_left.rotation.x = _leg_base_rot_l.x + base_swing * 1.25
		if _leg_right != null:
			_leg_right.rotation.x = _leg_base_rot_r.x - base_swing * 1.25
		if _arm_left != null:
			_arm_left.rotation.x = _arm_base_rot_l.x - 0.78 - base_swing * 1.15 - swipe
		if _arm_right != null:
			_arm_right.rotation.x = _arm_base_rot_r.x - 0.78 + base_swing * 1.15 - swipe * 1.15
		if _torso != null:
			_torso.rotation.x = _torso_base_rot.x + 0.30 + swipe * 0.20 - flinch_kick
			_torso.rotation.z = _torso_base_rot.z + sin(_walk_phase) * 0.06 * sr
	elif archetype == Archetype.BRUTE:
		if _leg_left != null:
			_leg_left.rotation.x = _leg_base_rot_l.x + base_swing * 0.85
		if _leg_right != null:
			_leg_right.rotation.x = _leg_base_rot_r.x - base_swing * 0.85
		var slam: float = swipe * 1.45
		if _arm_left != null:
			_arm_left.rotation.x = _arm_base_rot_l.x - 1.18 + sin(_walk_phase * 0.7) * 0.12 - slam
		if _arm_right != null:
			_arm_right.rotation.x = _arm_base_rot_r.x - 1.18 - sin(_walk_phase * 0.7) * 0.12 - slam
		if _torso != null:
			_torso.rotation.x = _torso_base_rot.x + 0.14 + swipe * 0.28 - flinch_kick * 0.65
			_torso.rotation.z = _torso_base_rot.z + sin(_walk_phase) * 0.11 * sr
	else:
		# Shambler: asymmetric limping gait with reaching claws.
		if _leg_left != null:
			_leg_left.rotation.x = _leg_base_rot_l.x + base_swing * 1.18
		if _leg_right != null:
			_leg_right.rotation.x = _leg_base_rot_r.x - base_swing * 0.72
		if _arm_left != null:
			_arm_left.rotation.x = _arm_base_rot_l.x - 1.32 + sin(_walk_phase * 0.8) * 0.22 - swipe
		if _arm_right != null:
			_arm_right.rotation.x = _arm_base_rot_r.x - 1.24 - cos(_walk_phase * 0.75) * 0.24 - swipe * 1.15
		if _torso != null:
			_torso.rotation.x = _torso_base_rot.x + 0.14 + swipe * 0.18 - flinch_kick
			_torso.rotation.z = _torso_base_rot.z + sin(_walk_phase) * 0.10 * sr

	if _head != null:
		var target_yaw: float = 0.0
		if player != null and not player.is_dead:
			var to_p: Vector3 = player.global_position - global_position
			if to_p.length_squared() < 576.0:
				var tangent_p_raw: Vector3 = to_p - up_direction * to_p.dot(up_direction)
				var fwd_raw: Vector3 = -global_transform.basis.z
				fwd_raw -= up_direction * fwd_raw.dot(up_direction)
				if tangent_p_raw.length_squared() > 0.01 and fwd_raw.length_squared() > 0.01:
					var tangent_p: Vector3 = tangent_p_raw.normalized()
					var fwd: Vector3 = fwd_raw.normalized()
					target_yaw = clampf(fwd.signed_angle_to(tangent_p, up_direction), -0.55, 0.55)
		_head_yaw_cur = lerpf(_head_yaw_cur, target_yaw, clampf(delta * 6.0, 0.0, 1.0))
		_head.rotation.y = _head_yaw_cur
		_head.rotation.x = -_flinch_amount * 0.32
		_head.rotation.z = sin(_walk_phase * 0.5) * 0.09


func _steer_around_obstacles(desired_dir: Vector3, up_dir: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var chest: Vector3 = global_position + up_dir * 0.95
	var center_ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(chest, chest + desired_dir * 1.8)
	center_ray.collision_mask = 1 | 2
	center_ray.exclude = [get_rid()]
	if space.intersect_ray(center_ray).is_empty():
		return desired_dir

	var left_dir: Vector3 = desired_dir.rotated(up_dir, deg_to_rad(38.0)).normalized()
	var right_dir: Vector3 = desired_dir.rotated(up_dir, deg_to_rad(-38.0)).normalized()
	var lq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(chest, chest + left_dir * 1.9)
	lq.collision_mask = 1 | 2
	lq.exclude = [get_rid()]
	var rq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(chest, chest + right_dir * 1.9)
	rq.collision_mask = 1 | 2
	rq.exclude = [get_rid()]

	var l_hit: bool = not space.intersect_ray(lq).is_empty()
	var r_hit: bool = not space.intersect_ray(rq).is_empty()
	if not l_hit and r_hit:
		return left_dir
	if not r_hit and l_hit:
		return right_dir
	return left_dir if _sidestep_sign > 0.0 else right_dir


func _should_hop_ledge(move_dir: Vector3, up_dir: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var shin_from: Vector3 = global_position + up_dir * 0.45
	var shin_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(shin_from, shin_from + move_dir * 1.25)
	shin_q.collision_mask = 1 | 2
	shin_q.exclude = [get_rid()]
	if space.intersect_ray(shin_q).is_empty():
		return false

	var head_from: Vector3 = global_position + up_dir * (zombie_height * 0.80)
	var head_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(head_from, head_from + move_dir * 1.35)
	head_q.collision_mask = 1 | 2
	head_q.exclude = [get_rid()]
	return space.intersect_ray(head_q).is_empty()


func _setup_glb_materials(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		_body_meshes.append(mi)
		if mi.mesh != null:
			var mat_cache: Dictionary = resource_pool["mat_cache"] as Dictionary if resource_pool.has("mat_cache") else {}
			var toon_sh: Shader = resource_pool["toon_shader"] as Shader if resource_pool.has("toon_shader") else null
			var rim_col: Color = (
				Color(1.0, 0.28, 0.22, 1.0) if archetype == Archetype.BRUTE
				else (Color(1.0, 0.72, 0.22, 1.0) if archetype == Archetype.RUNNER else Color(0.38, 1.0, 0.42, 1.0))
			)
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				var key: String = "ztoon|%d|%s" % [archetype, src_mat.resource_name if src_mat != null else "default"]
				var shared_mat: Material
				if mat_cache.has(key):
					shared_mat = mat_cache[key] as Material
				else:
					shared_mat = ToonMaterialHelper.create_toon_material(
						toon_sh,
						src_mat,
						mat_cache,
						key,
						tint,
						Color(0.20, 0.28, 0.42, 1.0),
						rim_col,
						0.36,
						3.0,
						null,
						0.38,
						true,
						0.09
					)
					if shared_mat == src_mat:
						var dup: StandardMaterial3D
						if src_mat is BaseMaterial3D:
							dup = (src_mat as BaseMaterial3D).duplicate() as StandardMaterial3D
						else:
							dup = StandardMaterial3D.new()
						dup.metallic = 0.0
						dup.roughness = 0.85
						dup.albedo_color = dup.albedo_color * tint
						shared_mat = dup
						if resource_pool.has("mat_cache"):
							mat_cache[key] = shared_mat
				mi.set_surface_override_material(s, shared_mat)
	for child: Node in node.get_children():
		_setup_glb_materials(child, tint)


func _spawn_combat_vfx(world_pos: Vector3, scale_mul: float = 0.85) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var packed: PackedScene = resource_pool["hit_vfx_packed"] as PackedScene if resource_pool.has("hit_vfx_packed") else null
	if packed == null:
		return
	var fx: Node3D = packed.instantiate() as Node3D
	if fx == null:
		return
	if "leave_residue" in fx:
		fx.set("leave_residue", false)
	scene_root.add_child(fx)
	fx.global_position = world_pos - up_direction * (0.9 * scale_mul)
	fx.scale = Vector3.ONE * scale_mul


func _apply_hit_flash() -> void:
	_hit_flash_timer = 0.09
	if _flash_mat == null:
		return
	for mi: MeshInstance3D in _body_meshes:
		if is_instance_valid(mi):
			mi.material_override = _flash_mat


func _restore_colors() -> void:
	for mi: MeshInstance3D in _body_meshes:
		if is_instance_valid(mi):
			mi.material_override = null


func _spawn_burst(origin: Vector3, color_val: Color, count: int, spread_dist: float) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	var mat: StandardMaterial3D = null
	var burst_key: String = "%s" % color_val.to_html(true)
	if resource_pool.has("burst_mats"):
		var b_mats: Dictionary = resource_pool["burst_mats"] as Dictionary
		if b_mats.has(burst_key):
			mat = b_mats[burst_key] as StandardMaterial3D
		else:
			mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = color_val
			b_mats[burst_key] = mat
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = color_val

	var mesh: BoxMesh = resource_pool["shard_mesh"] as BoxMesh if resource_pool.has("shard_mesh") else null
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = Vector3.ONE * 0.22

	for _i: int in range(count):
		var shard: MeshInstance3D = MeshInstance3D.new()
		shard.mesh = mesh
		shard.material_override = mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene_root.add_child(shard)
		shard.global_position = origin

		var dir_raw: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		var dir: Vector3 = dir_raw.normalized() if dir_raw.length_squared() > 0.0001 else Vector3.UP
		var target_pos: Vector3 = origin + dir * _rng.randf_range(0.9, spread_dist)
		var target_rot: Vector3 = Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))

		var tw: Tween = shard.create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", target_pos, 0.42)
		tw.tween_property(shard, "rotation", target_rot, 0.42)
		tw.tween_property(shard, "scale", Vector3.ONE * 0.06, 0.42)
		tw.set_parallel(false)
		tw.tween_callback(shard.queue_free)


func _align_basis_smooth(target_up: Vector3, delta: float) -> void:
	var cur_up_raw: Vector3 = global_transform.basis.y
	if cur_up_raw.length_squared() < 0.000001 or target_up.length_squared() < 0.000001:
		return
	var current_up: Vector3 = cur_up_raw.normalized()
	var tgt_up: Vector3 = target_up.normalized()
	var dot_val: float = current_up.dot(tgt_up)
	var align_quat: Quaternion
	if dot_val < -0.999:
		var flip_axis: Vector3 = Vector3.RIGHT if absf(current_up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		align_quat = Quaternion(current_up.cross(flip_axis).normalized(), PI)
	else:
		align_quat = Quaternion(current_up, tgt_up)
	var target_basis: Basis = (Basis(align_quat) * global_transform.basis).orthonormalized()
	var current_quat: Quaternion = global_transform.basis.get_rotation_quaternion()
	var target_quat: Quaternion = target_basis.get_rotation_quaternion()
	var t: float = clampf(_align_speed * delta, 0.0, 1.0)
	var new_basis: Basis = Basis(current_quat.slerp(target_quat, t)).orthonormalized()
	if new_basis.is_finite():
		global_transform.basis = new_basis


func _compute_model_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_meshes(root, list)
	var has_bounds: bool = false
	var combined: AABB = AABB()
	for mi: MeshInstance3D in list:
		if mi.mesh == null:
			continue
		var rel: Transform3D = _rel_transform(root, mi)
		var local_box: AABB = rel * mi.get_aabb()
		if not has_bounds:
			combined = local_box
			has_bounds = true
		else:
			combined = combined.merge(local_box)
	if not has_bounds:
		return AABB(Vector3(-0.25, 0.0, -0.25), Vector3(0.5, 0.7, 0.5))
	return combined


func _collect_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out_list)


func _rel_transform(ancestor: Node3D, descendant: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = descendant
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
