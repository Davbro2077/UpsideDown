class_name RemotePlayer
extends CharacterBody3D

signal local_hit_reported(victim_peer_id: int, damage: float, is_headshot: bool, hit_pos: Vector3, hit_normal: Vector3, knockback: float)

const HERO_GLB_PATH: String = "res://assets/models/characters/player/scifi_hero.glb"
const STANDING_HEIGHT: float = 2.35
const CAPSULE_RADIUS: float = 0.44
const OUTLINE_SHADER_PATH: String = "res://shaders/enemy_outline.gdshader"
const ALLY_XRAY_SHADER_PATH: String = "res://shaders/ally_xray.gdshader"
const ALLY_OUTLINE_SHADER_PATH: String = "res://shaders/ally_outline.gdshader"
const DISSOLVE_SHADER_PATH: String = "res://shaders/player_dissolve.gdshader"
const DEATH_DISSOLVE_DURATION: float = 0.68
const OUTLINE_ENEMY_COLOR: Color = Color(0.80, 0.22, 0.22, 0.62)
const OUTLINE_SHIELD_COLOR: Color = Color(0.26, 0.74, 0.86, 0.60)
const OUTLINE_HIT_COLOR: Color = Color(0.92, 0.82, 0.70, 0.76)
const ALLY_BLUE_COLOR: Color = Color(0.20, 0.52, 0.84, 1.0)
const ENEMY_TEAM_RED_COLOR: Color = Color(0.80, 0.24, 0.22, 1.0)


class RemoteHeadHitbox extends StaticBody3D:
	var owner_player: RemotePlayer = null

	func on_hit(damage: float, hit_pos: Vector3, hit_normal: Vector3, hs_mult: float = 1.75, knockback: float = 0.0) -> Dictionary:
		if owner_player != null:
			return owner_player.on_hit(damage, hit_pos, hit_normal, hs_mult, knockback, true)
		return {"hit": false, "damage": 0.0, "headshot": false, "killed": false, "is_heavy": false, "id": 0, "peer_id": 0}


var peer_id: int = 0
var display_name: String = "Боец"
var accent_color: Color = Color(0.20, 0.90, 1.0, 1.0)
var team_id: int = 0
var is_ally: bool = false
var is_tdm_mode: bool = false
var max_hp: float = 100.0
var current_hp: float = 100.0
var max_shield: float = 50.0
var current_shield: float = 50.0
var is_dead: bool = false
var spawn_shield_active: bool = false

var _target_pos: Vector3 = Vector3.ZERO
var _target_up: Vector3 = Vector3.UP
var _target_fwd: Vector3 = Vector3.FORWARD
var _target_pitch: float = 0.0
var _target_move_ratio: float = 0.0
var _target_grounded: bool = true
var _target_crouching: bool = false
var _target_slide_blend: float = 0.0
var _target_weapon_idx: int = 0
var _target_grappling: bool = false
var _target_grapple_pt: Vector3 = Vector3.ZERO
var _has_state: bool = false
var _last_net_pos: Vector3 = Vector3.ZERO
var _net_velocity: Vector3 = Vector3.ZERO
var _last_packet_usec: int = 0
var _time_since_packet: float = 0.0

var _hero_root: Node3D = null
var _hero_model: Node3D = null
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _body_col: CollisionShape3D = null
var _head_hitbox: RemoteHeadHitbox = null
var _weapon_attach: BoneAttachment3D = null
var _weapon_mount: Node3D = null
var _mounted_weapon_idx: int = -1
var _accent_mats: Array[StandardMaterial3D] = []
var _surface_mats: Array[Material] = []
var _all_meshes: Array[MeshInstance3D] = []
var _visor_mat: StandardMaterial3D = null
var _shield_shell: MeshInstance3D = null
var _hit_flash_timer: float = 0.0
var _outline_mat: ShaderMaterial = null
var _ally_xray_mat: ShaderMaterial = null
var _ally_outline_mat: ShaderMaterial = null
var _outline_state: int = -1

var _label_root: Node3D = null
var _name_label: Label3D = null
var _hp_bar_bg: MeshInstance3D = null
var _hp_bar_bg_mat: StandardMaterial3D = null
var _hp_bar_fill: MeshInstance3D = null
var _hp_bar_mat: StandardMaterial3D = null
var _shield_bar_fill: MeshInstance3D = null
var _shield_bar_mat: StandardMaterial3D = null

var _grapple_beam: MeshInstance3D = null
var _grapple_core: MeshInstance3D = null
var _grapple_claw: Node3D = null
var _crouch_blend: float = 0.0
var _was_dead: bool = false
var _death_dissolve_active: bool = false
var _death_dissolve_t: float = 0.0
var _dissolve_mat: ShaderMaterial = null


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	_build_hitboxes()
	_build_full_hero_model()
	_build_overhead_ui()
	_build_shield_shell()
	_build_grapple_fx()
	_build_dissolve_material()
	_update_overhead_hp()


func _build_dissolve_material() -> void:
	if not ResourceLoader.exists(DISSOLVE_SHADER_PATH):
		return
	var d_sh: Shader = load(DISSOLVE_SHADER_PATH) as Shader
	if d_sh == null:
		return
	_dissolve_mat = ShaderMaterial.new()
	_dissolve_mat.shader = d_sh
	_dissolve_mat.set_shader_parameter("voxel_density", 15.0)
	_dissolve_mat.set_shader_parameter("vertical_span", 2.05)
	_dissolve_mat.set_shader_parameter("float_drift", 0.26)
	_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)


func setup_identity(p_id: int, p_name: String, color_val: Color) -> void:
	peer_id = p_id
	display_name = p_name
	accent_color = color_val
	_apply_identity_visuals()


func set_team_affiliation(p_team: int, ally_flag: bool, tdm_active: bool) -> void:
	team_id = clampi(p_team, 0, 1)
	is_ally = ally_flag and tdm_active
	is_tdm_mode = tdm_active
	_apply_identity_visuals()
	var desired_pass: Material = _get_ally_pass_mat() if is_ally else _get_outline_mat()
	for smat: Material in _surface_mats:
		if smat != null:
			smat.next_pass = desired_pass
	if _name_label != null:
		_name_label.no_depth_test = is_ally
		_name_label.render_priority = 12 if is_ally else 0
	if _hp_bar_bg_mat != null:
		_hp_bar_bg_mat.no_depth_test = is_ally
		_hp_bar_bg_mat.render_priority = 10 if is_ally else 0
	if _hp_bar_mat != null:
		_hp_bar_mat.no_depth_test = is_ally
		_hp_bar_mat.render_priority = 11 if is_ally else 0
	if _shield_bar_mat != null:
		_shield_bar_mat.no_depth_test = is_ally
		_shield_bar_mat.render_priority = 11 if is_ally else 0
	_update_overhead_hp()
	refresh_highlight_settings()
	_update_outline_color()


func _apply_identity_visuals() -> void:
	var eff_color: Color = accent_color
	if is_tdm_mode:
		eff_color = ALLY_BLUE_COLOR if (is_ally or team_id == 0) else ENEMY_TEAM_RED_COLOR
	if _name_label != null:
		var enemy_lbl_c: Color = eff_color.lightened(0.22)
		_name_label.text = ("[ДРУГ] %s" % display_name) if is_ally else display_name
		_name_label.modulate = Color(0.52, 0.76, 0.94, 0.85) if is_ally else Color(enemy_lbl_c.r, enemy_lbl_c.g, enemy_lbl_c.b, 0.88)
	for amat: StandardMaterial3D in _accent_mats:
		amat.albedo_color = eff_color
		amat.emission = eff_color * 0.38
	if _visor_mat != null:
		_visor_mat.albedo_color = eff_color.lightened(0.28)
		_visor_mat.emission = eff_color * 0.52


func apply_net_state(
	pos: Vector3,
	up_dir: Vector3,
	fwd_dir: Vector3,
	pitch: float,
	move_ratio: float,
	grounded: bool,
	crouching: bool,
	slide_blend: float,
	weapon_idx: int,
	grappling: bool,
	grapple_pt: Vector3,
	dead_flag: bool,
	shield_flag: bool
) -> void:
	var now_usec: int = Time.get_ticks_usec()
	if not _has_state or dead_flag or pos.distance_to(_last_net_pos) > 14.0:
		_net_velocity = Vector3.ZERO
		_last_net_pos = pos
		_time_since_packet = 0.0
	else:
		var dt_pkt: float = float(now_usec - _last_packet_usec) * 0.000001
		if dt_pkt >= 0.008 and dt_pkt <= 0.25:
			var raw_vel: Vector3 = (pos - _last_net_pos) / dt_pkt
			if raw_vel.length() > 34.0:
				raw_vel = raw_vel.normalized() * 34.0
			if move_ratio < 0.05 and grounded and not grappling and raw_vel.length() < 0.8:
				raw_vel = Vector3.ZERO
			_net_velocity = _net_velocity.lerp(raw_vel, 0.65)
		_last_net_pos = pos
		_time_since_packet = 0.0
	_last_packet_usec = now_usec

	_target_pos = pos
	_target_up = up_dir.normalized() if up_dir.length_squared() > 0.0001 else Vector3.UP
	_target_fwd = fwd_dir.normalized() if fwd_dir.length_squared() > 0.0001 else Vector3.FORWARD
	_target_pitch = pitch
	_target_move_ratio = move_ratio
	_target_grounded = grounded
	_target_crouching = crouching
	_target_slide_blend = slide_blend
	_target_weapon_idx = clampi(weapon_idx, 0, FPSViewmodel.BLASTER_PATHS.size() - 1)
	_target_grappling = grappling
	_target_grapple_pt = grapple_pt
	is_dead = dead_flag
	spawn_shield_active = shield_flag

	var first_packet: bool = not _has_state
	if first_packet:
		_has_state = true
		_was_dead = dead_flag
		global_position = _target_pos
		_apply_orientation_immediate(_target_up, _target_fwd)
	elif not dead_flag and global_position.distance_to(_target_pos) > 14.0:
		global_position = _target_pos
		_apply_orientation_immediate(_target_up, _target_fwd)
	if not is_dead:
		_equip_weapon_visual(_target_weapon_idx)
	_check_death_transition()


func set_hp_state(new_hp: float, dead_flag: bool) -> void:
	set_vitals_state(new_hp, current_shield, dead_flag)


func set_vitals_state(new_hp: float, new_shield: float, dead_flag: bool) -> void:
	current_hp = clampf(new_hp, 0.0, max_hp)
	current_shield = clampf(new_shield, 0.0, max_shield)
	is_dead = dead_flag
	_check_death_transition()
	_update_overhead_hp()
	_apply_alive_visuals()


func _check_death_transition() -> void:
	if is_dead and not _was_dead:
		_was_dead = true
		_start_death_dissolve()
	elif not is_dead and _was_dead:
		_was_dead = false
		_stop_death_dissolve_and_restore()
		if _has_state:
			global_position = _target_pos
			_apply_orientation_immediate(_target_up, _target_fwd)
		_equip_weapon_visual(_target_weapon_idx)


func _start_death_dissolve() -> void:
	_death_dissolve_active = true
	_death_dissolve_t = 0.0
	_hit_flash_timer = 0.0
	var fx_col: Color = Color(0.20, 0.78, 1.0, 1.0) if is_ally else Color(1.0, 0.28, 0.22, 1.0)
	if not is_ally and not is_tdm_mode:
		fx_col = accent_color.lightened(0.18)
	if _dissolve_mat != null:
		_dissolve_mat.set_shader_parameter("base_color", accent_color.darkened(0.55))
		_dissolve_mat.set_shader_parameter("edge_color", fx_col)
		_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)
		_set_dissolve_override_recursive(_hero_root, true)
	if _anim_player != null:
		_anim_player.speed_scale = 0.15
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		var scene_root: Node = tree.current_scene if tree != null and tree.current_scene != null else get_parent()
		if scene_root != null:
			var pool: CombatFXPool = CombatFXPool.get_or_create(scene_root)
			if pool != null:
				pool.spawn_player_death_fx(global_position, global_transform.basis.y, fx_col)
			var sfx: SFXManager = scene_root.get_node_or_null("SFXManager") as SFXManager
			if sfx == null and get_parent() != null and get_parent().get_parent() != null:
				sfx = get_parent().get_parent().get_node_or_null("SFXManager") as SFXManager
			if sfx != null:
				sfx.play_remote_death_3d(global_position + global_transform.basis.y * 1.0)


func _stop_death_dissolve_and_restore() -> void:
	_death_dissolve_active = false
	_death_dissolve_t = 0.0
	_set_dissolve_override_recursive(_hero_root, false)
	if _dissolve_mat != null:
		_dissolve_mat.set_shader_parameter("dissolve_amount", 0.0)
	if _hero_root != null:
		_hero_root.position = Vector3.ZERO
		_hero_root.rotation = Vector3.ZERO
	if _anim_player != null:
		_anim_player.speed_scale = 1.0


func _set_dissolve_override_recursive(node: Node, enable: bool) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if enable:
			if not mi.has_meta("orig_mat_ov"):
				mi.set_meta("orig_mat_ov", mi.material_override)
			mi.material_override = _dissolve_mat
		else:
			if mi.has_meta("orig_mat_ov"):
				mi.material_override = mi.get_meta("orig_mat_ov") as Material
	for c: Node in node.get_children():
		_set_dissolve_override_recursive(c, enable)


func get_active_weapon_index() -> int:
	return _target_weapon_idx


func get_muzzle_approx_pos() -> Vector3:
	return global_position + global_transform.basis.y * 1.62 - global_transform.basis.z * 0.65 + global_transform.basis.x * 0.22


func on_hit(
	damage: float,
	hit_pos: Vector3,
	hit_normal: Vector3,
	hs_mult: float = 1.75,
	knockback: float = 0.0,
	forced_headshot: bool = false
) -> Dictionary:
	if is_dead or is_ally:
		return {"hit": false, "damage": 0.0, "headshot": false, "killed": false, "is_heavy": false, "id": peer_id, "peer_id": 0}

	var local_y: float = (hit_pos - global_position).dot(global_transform.basis.y.normalized())
	var head_thresh: float = lerpf(1.70, 1.08, _crouch_blend)
	var is_hs: bool = forced_headshot or (local_y >= head_thresh)
	var final_dmg: float = damage * (hs_mult if is_hs else 1.0)
	if spawn_shield_active:
		final_dmg = 0.0

	_hit_flash_timer = 0.12
	var predicted_kill: bool = (final_dmg > 0.0 and (current_hp + current_shield - final_dmg) <= 0.0)
	local_hit_reported.emit(peer_id, final_dmg, is_hs, hit_pos, hit_normal, knockback)
	return {
		"hit": true,
		"damage": final_dmg,
		"headshot": is_hs,
		"killed": predicted_kill,
		"is_heavy": false,
		"id": peer_id,
		"peer_id": peer_id,
	}


func _process(delta: float) -> void:
	if _has_state and not is_dead:
		_time_since_packet += delta
		var extrap_t: float = minf(_time_since_packet, 0.055)
		var stall_decay: float = clampf(1.0 - (_time_since_packet - 0.055) / 0.08, 0.0, 1.0) if _time_since_packet > 0.055 else 1.0
		var predicted_pos: Vector3 = _target_pos + _net_velocity * (extrap_t * stall_decay)
		if global_position.distance_to(_target_pos) > 14.0:
			global_position = _target_pos
			_apply_orientation_immediate(_target_up, _target_fwd)
		else:
			var pos_t: float = clampf(1.0 - exp(-24.0 * delta), 0.0, 1.0)
			var rot_t: float = clampf(1.0 - exp(-22.0 * delta), 0.0, 1.0)
			global_position = global_position.lerp(predicted_pos, pos_t)
			_apply_orientation_smooth(_target_up, _target_fwd, rot_t)

	if _death_dissolve_active:
		_death_dissolve_t += delta / DEATH_DISSOLVE_DURATION
		if _death_dissolve_t >= 1.0:
			_stop_death_dissolve_and_restore()
		else:
			var p: float = clampf(_death_dissolve_t, 0.0, 1.0)
			var ease_p: float = 1.0 - pow(1.0 - p, 2.0)
			if _dissolve_mat != null:
				_dissolve_mat.set_shader_parameter("dissolve_amount", p)
			if _hero_root != null:
				_hero_root.position = Vector3(0.0, 0.24 * ease_p, 0.12 * ease_p)
				_hero_root.rotation.x = -0.28 * ease_p
	else:
		_crouch_blend = lerpf(_crouch_blend, 1.0 if (_target_crouching or _target_slide_blend > 0.25) else 0.0, clampf(1.0 - exp(-13.0 * delta), 0.0, 1.0))
		_update_hitboxes()
		_update_animation()
		_update_hit_flash(delta)
		_update_outline_color()
	_update_grapple_visual()
	_apply_alive_visuals()


func _apply_alive_visuals() -> void:
	if _hero_root != null:
		_hero_root.visible = (not is_dead) or _death_dissolve_active
	if _label_root != null:
		_label_root.visible = not is_dead
	if _body_col != null:
		_body_col.disabled = is_dead
	if _head_hitbox != null:
		var hcol: CollisionShape3D = _head_hitbox.get_node_or_null("HeadCol") as CollisionShape3D
		if hcol != null:
			hcol.disabled = is_dead
	if _shield_shell != null:
		_shield_shell.visible = (not is_dead) and spawn_shield_active
	if is_dead:
		if _grapple_beam != null:
			_grapple_beam.visible = false
		if _grapple_core != null:
			_grapple_core.visible = false
		if _grapple_claw != null:
			_grapple_claw.visible = false


func _build_hitboxes() -> void:
	_body_col = CollisionShape3D.new()
	_body_col.name = "BodyCol"
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = CAPSULE_RADIUS
	cap.height = 1.78
	_body_col.shape = cap
	_body_col.position = Vector3(0.0, 0.89, 0.0)
	add_child(_body_col)

	_head_hitbox = RemoteHeadHitbox.new()
	_head_hitbox.name = "HeadHitbox"
	_head_hitbox.owner_player = self
	_head_hitbox.collision_layer = 16
	_head_hitbox.collision_mask = 0
	var hcol: CollisionShape3D = CollisionShape3D.new()
	hcol.name = "HeadCol"
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = 0.30
	hcol.shape = sph
	_head_hitbox.position = Vector3(0.0, 2.02, 0.0)
	_head_hitbox.add_child(hcol)
	add_child(_head_hitbox)


func _update_hitboxes() -> void:
	if _body_col != null:
		var cap: CapsuleShape3D = _body_col.shape as CapsuleShape3D
		if cap != null:
			var target_h: float = lerpf(1.78, 1.12, _crouch_blend)
			cap.height = target_h
			_body_col.position.y = target_h * 0.5
	if _head_hitbox != null:
		_head_hitbox.position.y = lerpf(2.02, 1.28, _crouch_blend)


func _build_full_hero_model() -> void:
	_hero_root = Node3D.new()
	_hero_root.name = "RemoteHeroRoot"
	add_child(_hero_root)

	if not ResourceLoader.exists(HERO_GLB_PATH):
		_build_fallback_hero()
		return
	var packed: PackedScene = load(HERO_GLB_PATH) as PackedScene
	if packed == null:
		_build_fallback_hero()
		return
	var model: Node3D = packed.instantiate() as Node3D
	if model == null:
		_build_fallback_hero()
		return

	_hero_model = model
	_hero_root.add_child(model)

	var raw_aabb: AABB = _compute_aabb(model)
	var raw_h: float = maxf(raw_aabb.size.y, 0.5)
	var s: float = STANDING_HEIGHT / raw_h
	model.scale = Vector3.ONE * s
	model.position = Vector3(0.0, -raw_aabb.position.y * s, 0.0)
	model.rotation.y = PI

	var toon_sh: Shader = load(ToonMaterialHelper.TOON_SHADER_PATH) as Shader if ResourceLoader.exists(ToonMaterialHelper.TOON_SHADER_PATH) else null
	var mat_cache: Dictionary = {}
	_configure_full_body_meshes(model, toon_sh, mat_cache)

	_anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player != null:
		for anim_name: String in _anim_player.get_animation_list():
			if anim_name in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump", "Pistol_Idle"]:
				var anim: Animation = _anim_player.get_animation(anim_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
		if _anim_player.has_animation("Idle"):
			_anim_player.play("Idle")
			_current_anim = "Idle"

	# Attach 3D weapon socket directly to right-hand bone (hand_r) so other players see your active blaster.
	var skel: Skeleton3D = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null and skel.find_bone("hand_r") >= 0:
		_weapon_attach = BoneAttachment3D.new()
		_weapon_attach.name = "RightHandWeapon"
		_weapon_attach.bone_name = "hand_r"
		skel.add_child(_weapon_attach)
		_weapon_mount = Node3D.new()
		_weapon_mount.position = Vector3(0.04, 0.05, 0.06)
		_weapon_mount.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		_weapon_attach.add_child(_weapon_mount)

		if skel.find_bone("head") >= 0:
			var head_att: BoneAttachment3D = BoneAttachment3D.new()
			head_att.name = "HeadVisor"
			head_att.bone_name = "head"
			skel.add_child(head_att)
			_visor_mat = StandardMaterial3D.new()
			_visor_mat.albedo_color = accent_color.lightened(0.35)
			_visor_mat.emission_enabled = true
			_visor_mat.emission = accent_color * 0.85
			_visor_mat.emission_energy_multiplier = 1.15
			var v_mesh: BoxMesh = BoxMesh.new()
			v_mesh.size = Vector3(0.19, 0.055, 0.06)
			var visor: MeshInstance3D = MeshInstance3D.new()
			visor.mesh = v_mesh
			visor.material_override = _visor_mat
			visor.position = Vector3(0.0, 0.095, 0.11)
			visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head_att.add_child(visor)
	else:
		_weapon_mount = Node3D.new()
		_weapon_mount.position = Vector3(0.34, 1.38, -0.35)
		_hero_root.add_child(_weapon_mount)

	_equip_weapon_visual(0)


func _get_outline_mat() -> ShaderMaterial:
	if _outline_mat != null:
		return _outline_mat
	if not ResourceLoader.exists(OUTLINE_SHADER_PATH):
		return null
	var sh: Shader = load(OUTLINE_SHADER_PATH) as Shader
	if sh == null:
		return null
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = sh
	_outline_mat.set_shader_parameter("outline_color", OUTLINE_ENEMY_COLOR)
	_outline_state = -1
	refresh_highlight_settings()
	return _outline_mat


func _get_ally_pass_mat() -> ShaderMaterial:
	if _ally_xray_mat != null:
		return _ally_xray_mat
	if ResourceLoader.exists(ALLY_OUTLINE_SHADER_PATH):
		var osh: Shader = load(ALLY_OUTLINE_SHADER_PATH) as Shader
		if osh != null:
			_ally_outline_mat = ShaderMaterial.new()
			_ally_outline_mat.shader = osh
			_ally_outline_mat.render_priority = 9
			_ally_outline_mat.set_shader_parameter("outline_color", Color(0.20, 0.52, 0.84, 0.56))
	if ResourceLoader.exists(ALLY_XRAY_SHADER_PATH):
		var xsh: Shader = load(ALLY_XRAY_SHADER_PATH) as Shader
		if xsh != null:
			_ally_xray_mat = ShaderMaterial.new()
			_ally_xray_mat.shader = xsh
			_ally_xray_mat.render_priority = 8
			_ally_xray_mat.set_shader_parameter("xray_color", ALLY_BLUE_COLOR)
			_ally_xray_mat.next_pass = _ally_outline_mat
			refresh_highlight_settings()
			return _ally_xray_mat
	refresh_highlight_settings()
	return _ally_outline_mat


func refresh_highlight_settings() -> void:
	var gs: Node = get_node_or_null("/root/GameSettings")
	var brt: float = clampf(float(gs.get("user_outline_brightness")), 0.25, 1.60) if gs != null else 1.0
	var thk: float = clampf(float(gs.get("user_outline_thickness")), 0.40, 1.80) if gs != null else 1.0
	if _outline_mat != null:
		_outline_mat.set_shader_parameter("width_min", 0.016 * thk)
		_outline_mat.set_shader_parameter("width_max", 0.19 * thk)
		_outline_mat.set_shader_parameter("distance_k", 0.0029 * thk)
		_outline_state = -1
		_update_outline_color()
	if _ally_outline_mat != null:
		_ally_outline_mat.set_shader_parameter("width_min", 0.017 * thk)
		_ally_outline_mat.set_shader_parameter("width_max", 0.19 * thk)
		_ally_outline_mat.set_shader_parameter("distance_k", 0.0029 * thk)
		_ally_outline_mat.set_shader_parameter("outline_color", Color(0.20, 0.52, 0.84, clampf(0.56 * brt, 0.08, 0.95)))
	if _ally_xray_mat != null:
		_ally_xray_mat.set_shader_parameter("fill_alpha", clampf(0.10 * brt, 0.02, 0.42))
		_ally_xray_mat.set_shader_parameter("rim_alpha", clampf(0.38 * brt, 0.06, 0.90))
	if _name_label != null:
		_name_label.modulate.a = clampf((0.85 if is_ally else 0.88) * clampf(brt, 0.45, 1.15), 0.35, 1.0)


func _update_outline_color() -> void:
	if is_ally:
		return
	if _outline_mat == null:
		return
	# 0 = enemy red, 1 = spawn shield cyan, 2 = hit flash.
	var state: int = 0
	if _hit_flash_timer > 0.0:
		state = 2
	elif spawn_shield_active:
		state = 1
	if state == _outline_state:
		return
	_outline_state = state
	var col: Color = OUTLINE_ENEMY_COLOR
	if state == 1:
		col = OUTLINE_SHIELD_COLOR
	elif state == 2:
		col = OUTLINE_HIT_COLOR
	var gs: Node = get_node_or_null("/root/GameSettings")
	var brt: float = clampf(float(gs.get("user_outline_brightness")), 0.25, 1.60) if gs != null else 1.0
	var rgb_scale: float = lerpf(0.78, 1.22, clampf((brt - 0.25) / 1.35, 0.0, 1.0))
	col = Color(clampf(col.r * rgb_scale, 0.0, 1.0), clampf(col.g * rgb_scale, 0.0, 1.0), clampf(col.b * rgb_scale, 0.0, 1.0), clampf(col.a * brt, 0.08, 0.96))
	_outline_mat.set_shader_parameter("outline_color", col)


func _build_fallback_hero() -> void:
	var bm: CapsuleMesh = CapsuleMesh.new()
	bm.radius = 0.36
	bm.height = STANDING_HEIGHT
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.position.y = STANDING_HEIGHT * 0.5
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = accent_color
	m.next_pass = _get_ally_pass_mat() if is_ally else _get_outline_mat()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_accent_mats.append(m)
	_surface_mats.append(m)
	_all_meshes.append(mi)
	_hero_root.add_child(mi)
	_weapon_mount = Node3D.new()
	_weapon_mount.position = Vector3(0.34, 1.38, -0.35)
	_hero_root.add_child(_weapon_mount)


func _configure_full_body_meshes(node: Node, toon_sh: Shader, cache: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		# FULL 3rd-person visibility for remote players (both lower body AND armored upper torso/head/arms!).
		mi.visible = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_all_meshes.append(mi)
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.get_active_material(s)
				if src_mat == null:
					continue
				var rname: String = src_mat.resource_name.to_lower()
				if rname.contains("accent") or rname.contains("cyan"):
					var amat: StandardMaterial3D = StandardMaterial3D.new()
					amat.albedo_color = accent_color
					amat.emission_enabled = true
					amat.emission = accent_color * 0.65
					amat.emission_energy_multiplier = 1.0
					amat.roughness = 0.35
					_accent_mats.append(amat)
					_surface_mats.append(amat)
					amat.next_pass = _get_ally_pass_mat() if is_ally else _get_outline_mat()
					mi.set_surface_override_material(s, amat)
				elif toon_sh != null:
					var key: String = "rp|%s|%d" % [rname, peer_id]
					var tmat: Material = ToonMaterialHelper.create_toon_material(
						toon_sh,
						src_mat,
						cache,
						key,
						Color.WHITE,
						Color(0.24, 0.36, 0.56, 1.0),
						accent_color.lightened(0.2),
						0.32,
						3.0,
						null,
						0.0,
						false,
						0.0
					)
					if tmat == src_mat:
						# Never mutate shared GLB materials (the local PlayerBody uses them too).
						tmat = src_mat.duplicate() as Material
					_surface_mats.append(tmat)
					tmat.next_pass = _get_ally_pass_mat() if is_ally else _get_outline_mat()
					mi.set_surface_override_material(s, tmat)
				else:
					var dmat: Material = src_mat.duplicate() as Material
					_surface_mats.append(dmat)
					dmat.next_pass = _get_ally_pass_mat() if is_ally else _get_outline_mat()
					mi.set_surface_override_material(s, dmat)
	for c: Node in node.get_children():
		_configure_full_body_meshes(c, toon_sh, cache)


func _equip_weapon_visual(idx: int) -> void:
	if _weapon_mount == null or idx == _mounted_weapon_idx:
		return
	_mounted_weapon_idx = idx
	for c: Node in _weapon_mount.get_children():
		c.queue_free()
	var safe_idx: int = clampi(idx, 0, FPSViewmodel.BLASTER_PATHS.size() - 1)
	var path: String = FPSViewmodel.BLASTER_PATHS[safe_idx]
	if not ResourceLoader.exists(path):
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return
	var gun: Node3D = packed.instantiate() as Node3D
	if gun == null:
		return
	gun.scale = Vector3.ONE * 1.15
	_weapon_mount.add_child(gun)


func _build_overhead_ui() -> void:
	_label_root = Node3D.new()
	_label_root.name = "OverheadUI"
	_label_root.position = Vector3(0.0, 2.52, 0.0)
	add_child(_label_root)

	_name_label = Label3D.new()
	_name_label.text = display_name
	var font: Font = UIThemeHelper.get_display_font()
	if font != null:
		_name_label.font = font
	_name_label.font_size = 38
	_name_label.outline_size = 10
	_name_label.pixel_size = 0.0058
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = false
	_name_label.modulate = accent_color.lightened(0.28)
	_name_label.outline_modulate = Color(0.03, 0.05, 0.09, 0.92)
	_name_label.position = Vector3(0.0, 0.30, 0.0)
	_label_root.add_child(_name_label)

	var bg_mesh: QuadMesh = QuadMesh.new()
	bg_mesh.size = Vector2(1.06, 0.155)
	_hp_bar_bg_mat = StandardMaterial3D.new()
	_hp_bar_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_bg_mat.albedo_color = Color(0.04, 0.07, 0.12, 0.86)
	_hp_bar_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_bg = MeshInstance3D.new()
	_hp_bar_bg.mesh = bg_mesh
	_hp_bar_bg.material_override = _hp_bar_bg_mat
	_hp_bar_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label_root.add_child(_hp_bar_bg)

	var sh_mesh: QuadMesh = QuadMesh.new()
	sh_mesh.size = Vector2(0.98, 0.048)
	_shield_bar_mat = StandardMaterial3D.new()
	_shield_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shield_bar_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_shield_bar_mat.albedo_color = Color(0.22, 0.80, 1.0, 0.98)
	_shield_bar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shield_bar_fill = MeshInstance3D.new()
	_shield_bar_fill.mesh = sh_mesh
	_shield_bar_fill.material_override = _shield_bar_mat
	_shield_bar_fill.position = Vector3(0.0, 0.036, 0.01)
	_shield_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_bg.add_child(_shield_bar_fill)

	var fill_mesh: QuadMesh = QuadMesh.new()
	fill_mesh.size = Vector2(0.98, 0.068)
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_bar_mat.albedo_color = Color(0.24, 0.92, 0.52, 0.98)
	_hp_bar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hp_bar_fill = MeshInstance3D.new()
	_hp_bar_fill.mesh = fill_mesh
	_hp_bar_fill.material_override = _hp_bar_mat
	_hp_bar_fill.position = Vector3(0.0, -0.028, 0.01)
	_hp_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_bg.add_child(_hp_bar_fill)


func _update_overhead_hp() -> void:
	if _shield_bar_fill != null:
		var sh_ratio: float = clampf(current_shield / maxf(max_shield, 1.0), 0.0, 1.0)
		_shield_bar_fill.visible = sh_ratio > 0.005
		if _shield_bar_fill.visible:
			_shield_bar_fill.scale = Vector3(maxf(sh_ratio, 0.001), 1.0, 1.0)
	if _hp_bar_fill == null or _hp_bar_mat == null:
		return
	var ratio: float = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar_fill.scale = Vector3(maxf(ratio, 0.001), 1.0, 1.0)
	if spawn_shield_active:
		_hp_bar_mat.albedo_color = Color(0.32, 0.96, 1.0, 0.98)
	elif is_ally and ratio > 0.55:
		_hp_bar_mat.albedo_color = Color(0.24, 0.62, 0.88, 0.86)
	elif ratio > 0.55:
		_hp_bar_mat.albedo_color = Color(0.24, 0.92, 0.52, 0.98)
	elif ratio > 0.28:
		_hp_bar_mat.albedo_color = Color(1.0, 0.78, 0.22, 0.98)
	else:
		_hp_bar_mat.albedo_color = Color(1.0, 0.28, 0.24, 0.98)


func _build_shield_shell() -> void:
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.78
	sm.height = 2.48
	sm.radial_segments = 14
	sm.rings = 10
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.26, 0.94, 1.0, 0.22)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_shell = MeshInstance3D.new()
	_shield_shell.mesh = sm
	_shield_shell.material_override = mat
	_shield_shell.position = Vector3(0.0, 1.18, 0.0)
	_shield_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_shell.visible = false
	add_child(_shield_shell)


func _build_grapple_fx() -> void:
	var bm: CylinderMesh = CylinderMesh.new()
	bm.top_radius = 0.032
	bm.bottom_radius = 0.032
	bm.height = 1.0
	bm.radial_segments = 6
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.20, 0.92, 1.0, 0.48)
	_grapple_beam = MeshInstance3D.new()
	_grapple_beam.mesh = bm
	_grapple_beam.material_override = mat
	_grapple_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grapple_beam.top_level = true
	_grapple_beam.visible = false
	add_child(_grapple_beam)

	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 1.0
	cm.radial_segments = 6
	var cmat: StandardMaterial3D = StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.86, 0.98, 1.0, 1.0)
	_grapple_core = MeshInstance3D.new()
	_grapple_core.mesh = cm
	_grapple_core.material_override = cmat
	_grapple_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grapple_core.top_level = true
	_grapple_core.visible = false
	add_child(_grapple_core)

	const CLAW_GLB: String = "res://assets/models/blender/grapple_claw.glb"
	if ResourceLoader.exists(CLAW_GLB):
		var cp: PackedScene = load(CLAW_GLB) as PackedScene
		if cp != null:
			_grapple_claw = cp.instantiate() as Node3D
			if _grapple_claw != null:
				_grapple_claw.top_level = true
				_grapple_claw.visible = false
				add_child(_grapple_claw)


func _update_grapple_visual() -> void:
	if _grapple_beam == null:
		return
	if not _target_grappling or is_dead:
		_grapple_beam.visible = false
		if _grapple_core != null:
			_grapple_core.visible = false
		if _grapple_claw != null:
			_grapple_claw.visible = false
		return
	var start_pos: Vector3 = global_position + global_transform.basis.y * 1.55 - global_transform.basis.x * 0.34
	var vec: Vector3 = _target_grapple_pt - start_pos
	var len_v: float = vec.length()
	if len_v < 0.15:
		_grapple_beam.visible = false
		if _grapple_core != null:
			_grapple_core.visible = false
		return
	var up_v: Vector3 = vec / len_v
	var ref_a: Vector3 = Vector3.RIGHT if absf(up_v.dot(Vector3.RIGHT)) < 0.92 else Vector3.FORWARD
	var fwd_v: Vector3 = ref_a.cross(up_v).normalized()
	var right_v: Vector3 = up_v.cross(fwd_v).normalized()
	var xf: Transform3D = Transform3D(Basis(right_v, up_v * len_v, fwd_v), (start_pos + _target_grapple_pt) * 0.5)
	_grapple_beam.visible = true
	_grapple_beam.global_transform = xf
	if _grapple_core != null:
		_grapple_core.visible = true
		_grapple_core.global_transform = xf
	if _grapple_claw != null:
		_grapple_claw.visible = true
		_grapple_claw.global_transform = Transform3D(Basis(right_v, up_v, fwd_v), _target_grapple_pt - up_v * 0.16)


func _update_animation() -> void:
	if _hero_root != null:
		_hero_root.position.y = lerpf(0.0, -0.34, _target_slide_blend)
		_hero_root.rotation.x = lerpf(0.0, -0.45, _target_slide_blend)
	if _anim_player == null:
		return
	var desired: String = "Idle"
	var spd_scale: float = 1.0
	if not _target_grounded:
		desired = "Jump"
	elif _target_slide_blend > 0.15:
		desired = "Crouch_Fwd"
		spd_scale = 0.35
	elif _target_crouching:
		if _target_move_ratio > 0.12:
			desired = "Crouch_Fwd"
			spd_scale = clampf(_target_move_ratio * 1.1, 0.65, 1.55)
		else:
			desired = "Crouch_Idle"
	elif _target_move_ratio > 1.12:
		desired = "Sprint"
		spd_scale = clampf(_target_move_ratio * 0.78, 0.85, 1.45)
	elif _target_move_ratio > 0.58:
		desired = "Jog_Fwd"
		spd_scale = clampf(_target_move_ratio * 0.95, 0.75, 1.40)
	elif _target_move_ratio > 0.10:
		desired = "Walk"
		spd_scale = clampf(_target_move_ratio * 1.35, 0.65, 1.35)
	else:
		desired = "Idle"

	if not _anim_player.has_animation(desired):
		if _anim_player.has_animation("Idle"):
			desired = "Idle"
		else:
			return
	_anim_player.speed_scale = spd_scale
	if _current_anim != desired:
		_current_anim = desired
		_anim_player.play(desired, 0.16)


func _update_hit_flash(delta: float) -> void:
	if _hit_flash_timer <= 0.0:
		return
	_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
	var boost: float = 1.0 + (_hit_flash_timer / 0.12) * 1.8
	for amat: StandardMaterial3D in _accent_mats:
		amat.emission_energy_multiplier = boost
	_update_overhead_hp()


func _apply_orientation_immediate(up_dir: Vector3, fwd_dir: Vector3) -> void:
	var u: Vector3 = up_dir.normalized()
	var f: Vector3 = fwd_dir - u * fwd_dir.dot(u)
	if f.length_squared() < 0.0001:
		f = Vector3.FORWARD if absf(u.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		f = (f - u * f.dot(u)).normalized()
	else:
		f = f.normalized()
	var z_axis: Vector3 = -f
	var x_axis: Vector3 = u.cross(z_axis).normalized()
	global_transform.basis = Basis(x_axis, u, z_axis).orthonormalized()


func _apply_orientation_smooth(up_dir: Vector3, fwd_dir: Vector3, t: float) -> void:
	var u: Vector3 = up_dir.normalized()
	var f: Vector3 = fwd_dir - u * fwd_dir.dot(u)
	if f.length_squared() < 0.0001:
		return
	f = f.normalized()
	var z_axis: Vector3 = -f
	var x_axis: Vector3 = u.cross(z_axis).normalized()
	var tgt_q: Quaternion = Basis(x_axis, u, z_axis).orthonormalized().get_rotation_quaternion()
	var cur_q: Quaternion = global_transform.basis.get_rotation_quaternion()
	global_transform.basis = Basis(cur_q.slerp(tgt_q, t)).orthonormalized()


func _compute_aabb(root: Node3D) -> AABB:
	var list: Array[MeshInstance3D] = []
	_collect_meshes(root, list)
	var has_b: bool = false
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
		var box: AABB = xf * mi.get_aabb()
		if not has_b:
			combined = box
			has_b = true
		else:
			combined = combined.merge(box)
	if not has_b:
		return AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.82, 0.6))
	return combined


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c: Node in node.get_children():
		_collect_meshes(c, out)
