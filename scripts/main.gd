extends Node3D

const STATE_SYNC_INTERVAL: float = 0.033
const RESPAWN_DURATION: float = 3.0

@onready var _target_spawner: TargetSpawner = $TargetSpawner
@onready var _shooter_props: ShooterPropSpawner = $ShooterPropSpawner
@onready var _building_spawner: BuildingSpawner = $BuildingSpawner
@onready var _geyser_spawner: GravityGeyserSpawner = $GravityGeyserSpawner
@onready var _water_sphere: WaterSphere = $WaterSphere
@onready var _remote_players_root: Node3D = $RemotePlayers
@onready var _sfx: SFXManager = $SFXManager
@onready var _player: PlayerController = $Player
@onready var _weapon_shooter: WeaponShooter = $Player/WeaponShooter
@onready var _viewmodel: FPSViewmodel = $Player/CameraPivot/Camera3D/ViewmodelMount/FPSViewmodel
@onready var _hud: CrosshairHUD = $Player/CrosshairHUD
@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _god_rays: Node3D = $CentralSun/GodRays
@onready var _ambient_particles: GPUParticles3D = $CentralSun/AmbientParticles
@onready var _wind_streams: GPUParticles3D = $WindStreams
@onready var _sky_clouds: SkyClouds = $SkyClouds
@onready var _grass_scatter: GrassScatter = $GrassScatter

var _high_gi_enabled: bool = true
var _cel_outline_quad: MeshInstance3D = null
var _hitstop_end_usec: int = 0
var _sync_accum: float = 0.0
var _remote_players: Dictionary = {}
var _respawn_timer: float = 0.0
var _last_killer_name: String = ""
var _last_killer_weapon: String = ""
var _scoreboard_open: bool = false
var _peer_shield_until: Dictionary = {}


func _process(delta: float) -> void:
	if _hitstop_end_usec > 0 and Time.get_ticks_usec() >= _hitstop_end_usec:
		_hitstop_end_usec = 0
		Engine.time_scale = 1.0

	if _respawn_timer > 0.0:
		_respawn_timer = maxf(_respawn_timer - delta, 0.0)
		if _hud != null:
			_hud.show_respawn_banner(_last_killer_name, _last_killer_weapon, _respawn_timer)
		if _respawn_timer <= 0.0:
			_complete_respawn()

	if NetworkManager.is_online():
		_sync_accum += delta
		if _sync_accum >= STATE_SYNC_INTERVAL:
			_sync_accum = 0.0
			_send_local_player_state()

	# Keep Tab scoreboard responsive in online matches without breaking Esc pause.
	if _hud != null and NetworkManager.is_online() and not get_tree().paused:
		var want_sb: bool = Input.is_key_pressed(KEY_TAB)
		if want_sb != _scoreboard_open:
			_scoreboard_open = want_sb
			_hud.set_scoreboard_visible(want_sb, NetworkManager.players, _build_server_label())


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if NetworkManager.roster_updated.is_connected(_on_roster_updated):
		NetworkManager.roster_updated.disconnect(_on_roster_updated)
	if NetworkManager.peer_left.is_connected(_on_peer_left):
		NetworkManager.peer_left.disconnect(_on_peer_left)
	if NetworkManager.server_closed_msg.is_connected(_on_server_closed):
		NetworkManager.server_closed_msg.disconnect(_on_server_closed)


func _trigger_hitstop(duration_sec: float = 0.028) -> void:
	if NetworkManager.is_online() or get_tree().paused:
		return
	Engine.time_scale = 0.14
	_hitstop_end_usec = Time.get_ticks_usec() + int(duration_sec * 1000000.0)


func _clear_hitstop() -> void:
	_hitstop_end_usec = 0
	Engine.time_scale = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	for child: Node in get_children():
		if child != _hud and child != _sfx:
			child.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _hud != null:
		_hud.process_mode = Node.PROCESS_MODE_ALWAYS
	if _sfx != null:
		_sfx.process_mode = Node.PROCESS_MODE_ALWAYS

	if _player != null:
		var player_cam: Camera3D = _player.get_node_or_null("CameraPivot/Camera3D") as Camera3D
		if player_cam != null:
			_cel_outline_quad = StylizedPostFX.attach_outline(player_cam)

	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		_high_gi_enabled = bool(gs.get("high_gi_enabled"))
	_apply_graphics_mode()

	if _target_spawner != null:
		if NetworkManager.is_online():
			_target_spawner.visible = false
			for tc: Node in _target_spawner.get_children():
				tc.queue_free()
		if _hud != null:
			_target_spawner.score_changed.connect(_hud.set_score)
			_hud.set_score(_target_spawner.get_score(), _target_spawner.get_destroyed_count(), _target_spawner.get_combo())
		if _sfx != null:
			_target_spawner.target_destroyed_sfx.connect(_sfx.play_target_destroy)

	if _player != null:
		if _building_spawner != null:
			var seed_offset: int = NetworkManager.get_local_peer_id() * 37
			var init_xf: Transform3D = _building_spawner.pick_spawn_transform([], seed_offset)
			_player.call_deferred("teleport_to_spawn", init_xf, 2.0 if NetworkManager.is_online() else 0.0)
		if _weapon_shooter != null:
			_player.gravity_slam_landed.connect(func(pos: Vector3, up_d: Vector3, _int: float) -> void:
				_weapon_shooter.trigger_gravity_slam(pos, up_d)
				if _sfx != null:
					_sfx.play_gravity_slam()
			)
		if _sfx != null:
			_player.jumped.connect(_sfx.play_jump)
			_player.stepped.connect(_sfx.play_step)
			_player.landed.connect(func(_impact: float) -> void: _sfx.play_land())
			_player.aim_toggled.connect(_sfx.play_aim)
			_player.water_stepped.connect(_sfx.play_water_step)
			_player.slide_started.connect(_sfx.play_slide)
			_player.grapple_fired.connect(func(_pt: Vector3) -> void: _sfx.play_grapple())
		if _water_sphere != null:
			_player.water_splashed.connect(_water_sphere.spawn_splash)
		if _hud != null:
			_player.overcharge_changed.connect(_hud.set_overcharge)
			_player.health_changed.connect(_hud.set_health)
			_player.player_damaged.connect(func(_amt: float) -> void:
				_hud.flash_damage()
				if _sfx != null:
					_sfx.play_player_hurt()
			)
			_player.player_died.connect(_on_local_player_died)
			_hud.set_health(_player.current_hp, _player.max_hp)

	if _weapon_shooter != null:
		_weapon_shooter.heavy_kill_hitstop.connect(_trigger_hitstop)
		_weapon_shooter.headshot_scored.connect(func(killed: bool, is_heavy: bool) -> void:
			if _sfx != null:
				_sfx.play_headshot()
			if killed and is_heavy:
				_trigger_hitstop(0.032)
		)
		_weapon_shooter.shot_visual_emitted.connect(_on_local_shot_visual)
		_weapon_shooter.grenade_fired_net.connect(_on_local_grenade_fired)
		_weapon_shooter.slam_triggered_net.connect(_on_local_slam_triggered)
		_weapon_shooter.remote_player_hit.connect(_on_local_remote_player_hit)
		if _sfx != null:
			_weapon_shooter.weapon_fired.connect(_sfx.play_weapon_shoot)
			_weapon_shooter.hit_target.connect(_sfx.play_hit)
			_weapon_shooter.water_hit.connect(_sfx.play_water_step)
			_weapon_shooter.heat_vented.connect(_sfx.play_vent)
			_weapon_shooter.overheated_triggered.connect(_sfx.play_overheat)

	if _shooter_props != null:
		if _sfx != null:
			_shooter_props.crate_broken_sfx.connect(_sfx.play_crate_break)
			_shooter_props.barrel_exploded_sfx.connect(func() -> void:
				_sfx.play_explosion()
				if _player != null:
					_player.add_camera_shake(0.32)
			)
			_shooter_props.pickup_collected.connect(func(_pts: int) -> void: _sfx.play_pickup())
		if _target_spawner != null:
			_shooter_props.pickup_collected.connect(_target_spawner.add_bonus_score)

	if _viewmodel != null and _hud != null:
		var init_idx: int = _viewmodel.get_current_blaster_index()
		_hud.set_weapon_index(init_idx, FPSViewmodel.BLASTER_PATHS.size(), WeaponShooter.get_weapon_name(init_idx))

	if _geyser_spawner != null and _sfx != null:
		_geyser_spawner.geyser_launched.connect(_sfx.play_geyser_launch)

	if _hud != null:
		_hud.bind_radar_sources(_player, _building_spawner, _remote_players_root, _geyser_spawner, _shooter_props)
		_hud.stop_pressed.connect(_toggle_pause)
		_hud.resume_pressed.connect(_resume_game)
		_hud.restart_pressed.connect(_restart_round)
		_hud.main_menu_pressed.connect(_go_to_main_menu)

	NetworkManager.roster_updated.connect(_on_roster_updated)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.server_closed_msg.connect(_on_server_closed)
	_sync_remote_player_nodes()
	_refresh_match_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_P:
				if _player == null or not _player.is_dead or NetworkManager.is_online():
					_toggle_pause()
			elif ke.keycode == KEY_R and not get_tree().paused:
				# KEY_R strictly vents active weapon heat — NEVER restarts rounds!
				if _weapon_shooter != null:
					_weapon_shooter.try_active_vent()
			elif ke.keycode == KEY_F5 and not get_tree().paused:
				# Round restart moved to F5 and completely disabled in online PvP matches.
				if not NetworkManager.is_online():
					_restart_round()
			elif ke.keycode == KEY_F3:
				_high_gi_enabled = not _high_gi_enabled
				var gs: Node = get_node_or_null("/root/GameSettings")
				if gs != null:
					gs.set("high_gi_enabled", _high_gi_enabled)
				_apply_graphics_mode()


func _toggle_pause() -> void:
	_clear_hitstop()
	if get_tree().paused:
		_resume_game()
	else:
		# Keep network simulation alive when online pause overlay is opened.
		if not NetworkManager.is_online():
			get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _hud != null:
			_hud.set_paused_overlay(true)
			_hud.set_scoreboard_visible(false)
		if _sfx != null:
			_sfx.play_ui_click()


func _resume_game() -> void:
	_clear_hitstop()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _hud != null:
		_hud.set_paused_overlay(false)
	if _sfx != null:
		_sfx.play_ui_click()


func _restart_round() -> void:
	if NetworkManager.is_online():
		return
	_clear_hitstop()
	get_tree().paused = false
	if _sfx != null:
		_sfx.play_ui_click()
	if _hud != null:
		_hud.set_paused_overlay(false)
		_hud.hide_game_over()
	if _player != null:
		if _building_spawner != null:
			_player.teleport_to_spawn(_building_spawner.pick_spawn_transform([]), 0.0)
		else:
			_player.reset_vitality()
	if _weapon_shooter != null:
		_weapon_shooter.reset_state()
	if _target_spawner != null:
		_target_spawner.reset_round()
	if _shooter_props != null:
		_shooter_props.reset_props()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _go_to_main_menu() -> void:
	_clear_hitstop()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _sfx != null:
		_sfx.play_ui_click()
	NetworkManager.leave_game()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _on_server_closed(_reason: String) -> void:
	_go_to_main_menu()


func _on_local_player_died() -> void:
	_clear_hitstop()
	if NetworkManager.is_online():
		_respawn_timer = RESPAWN_DURATION
		if _hud != null:
			_hud.show_respawn_banner(_last_killer_name if _last_killer_name != "" else "ПРОТИВНИК", _last_killer_weapon, _respawn_timer)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _hud != null:
			var score_val: int = _target_spawner.get_score() if _target_spawner != null else 0
			_hud.show_game_over(score_val, 0)


func _complete_respawn() -> void:
	if _player == null:
		return
	var avoid: Array[Vector3] = []
	for rp_var: Variant in _remote_players.values():
		var rp: RemotePlayer = rp_var as RemotePlayer
		if is_instance_valid(rp) and not rp.is_dead:
			avoid.append(rp.global_position)
	var xf: Transform3D = _building_spawner.pick_spawn_transform(avoid) if _building_spawner != null else Transform3D(Basis.IDENTITY, Vector3(0.0, -58.0, 0.0))
	_player.teleport_to_spawn(xf, 2.0)
	if _weapon_shooter != null:
		_weapon_shooter.reset_state()
	if _hud != null:
		_hud.hide_respawn_banner()
	if _sfx != null:
		_sfx.play_respawn()
	if NetworkManager.is_online():
		if NetworkManager.is_host():
			_host_mark_respawned(1)
		else:
			_rpc_request_respawn.rpc_id(1)


func _build_server_label() -> String:
	if NetworkManager.is_host():
		var ips: PackedStringArray = NetworkManager.get_local_ips()
		return "ХОСТ • IP для друга: %s:%d" % [ips[0], NetworkManager.active_port]
	elif NetworkManager.is_online():
		return "Сервер: %s:%d" % [NetworkManager.connected_ip, NetworkManager.active_port]
	return "Тренировка (Соло)"


func _refresh_match_hud() -> void:
	if _hud == null:
		return
	var my_id: int = NetworkManager.get_local_peer_id()
	var my_kills: int = 0
	var my_deaths: int = 0
	if NetworkManager.players.has(my_id):
		var rec: Dictionary = NetworkManager.players[my_id] as Dictionary
		my_kills = int(rec.get("kills", 0))
		my_deaths = int(rec.get("deaths", 0))
	if NetworkManager.is_online():
		var role: String = "ХОСТ :%d" % NetworkManager.active_port if NetworkManager.is_host() else "СЕТЬ"
		_hud.set_match_stats("%s  •  ИГРОКОВ: %d" % [role, NetworkManager.players.size()], my_kills, my_deaths)
	else:
		_hud.set_match_stats("РЕЖИМ: СОЛО (F5 СБРОС)", my_kills, my_deaths)


func _on_roster_updated() -> void:
	_sync_remote_player_nodes()
	_refresh_match_hud()
	if _hud != null and _scoreboard_open:
		_hud.set_scoreboard_visible(true, NetworkManager.players, _build_server_label())


func _on_peer_left(peer_id: int) -> void:
	if _remote_players.has(peer_id):
		var rp: RemotePlayer = _remote_players[peer_id] as RemotePlayer
		if is_instance_valid(rp):
			rp.queue_free()
		_remote_players.erase(peer_id)
	_peer_shield_until.erase(peer_id)
	_refresh_match_hud()


func _sync_remote_player_nodes() -> void:
	if _remote_players_root == null or not NetworkManager.is_online():
		return
	var my_id: int = NetworkManager.get_local_peer_id()
	for pid_var: Variant in NetworkManager.players.keys():
		var pid: int = int(pid_var)
		if pid == my_id:
			continue
		var rec: Dictionary = NetworkManager.players[pid_var] as Dictionary
		var p_name: String = str(rec.get("name", "Боец #%d" % pid))
		var p_col: Color = NetworkManager.get_player_color(int(rec.get("color_idx", 0)))
		if not _remote_players.has(pid):
			var rp: RemotePlayer = RemotePlayer.new()
			rp.name = "RemotePlayer_%d" % pid
			_remote_players_root.add_child(rp)
			rp.setup_identity(pid, p_name, p_col)
			rp.set_hp_state(float(rec.get("hp", 100.0)), bool(rec.get("dead", false)))
			_remote_players[pid] = rp
		else:
			var existing: RemotePlayer = _remote_players[pid] as RemotePlayer
			if is_instance_valid(existing):
				existing.setup_identity(pid, p_name, p_col)
				existing.set_hp_state(float(rec.get("hp", 100.0)), bool(rec.get("dead", false)))


func _send_local_player_state() -> void:
	if _player == null or not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var w_idx: int = _viewmodel.get_current_blaster_index() if _viewmodel != null else 0
	var fwd: Vector3 = -_player.global_transform.basis.z.normalized()
	_rpc_sync_player_state.rpc(
		_player.global_position,
		_player.up_direction,
		fwd,
		_player.get_pitch(),
		_player.horizontal_speed_ratio,
		_player.is_grounded,
		_player.is_crouching,
		_player.slide_blend,
		w_idx,
		_player.is_grappling(),
		_player.get_grapple_point(),
		_player.is_dead,
		_player.has_spawn_shield()
	)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_player_state(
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
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0 or sender_id == NetworkManager.get_local_peer_id():
		return
	if not _remote_players.has(sender_id):
		if _remote_players_root == null:
			return
		var rp_new: RemotePlayer = RemotePlayer.new()
		rp_new.name = "RemotePlayer_%d" % sender_id
		_remote_players_root.add_child(rp_new)
		rp_new.setup_identity(sender_id, NetworkManager.get_player_name(sender_id), NetworkManager.get_player_color(sender_id % NetworkManager.PLAYER_COLORS.size()))
		_remote_players[sender_id] = rp_new
	var rp: RemotePlayer = _remote_players[sender_id] as RemotePlayer
	if is_instance_valid(rp):
		rp.apply_net_state(pos, up_dir, fwd_dir, pitch, move_ratio, grounded, crouching, slide_blend, weapon_idx, grappling, grapple_pt, dead_flag, shield_flag)


func _on_local_shot_visual(weapon_idx: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, is_rail: bool) -> void:
	if not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_rpc_remote_shot_fx.rpc(weapon_idx, muzzle_pos, hit_pos, hit_normal, is_rail)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_remote_shot_fx(weapon_idx: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, is_rail: bool) -> void:
	if _weapon_shooter != null:
		_weapon_shooter.spawn_remote_tracer_fx(weapon_idx, muzzle_pos, hit_pos, hit_normal, is_rail)
	if _sfx != null:
		_sfx.play_remote_shot_3d(self, muzzle_pos, weapon_idx)


func _on_local_grenade_fired(start_pos: Vector3, launch_vel: Vector3) -> void:
	if not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_rpc_remote_grenade_fx.rpc(start_pos, launch_vel)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_remote_grenade_fx(start_pos: Vector3, launch_vel: Vector3) -> void:
	if _weapon_shooter != null:
		_weapon_shooter.spawn_remote_grenade_fx(start_pos, launch_vel)
	if _sfx != null:
		_sfx.play_remote_shot_3d(self, start_pos, 3)


func _on_local_slam_triggered(origin: Vector3, up_dir: Vector3) -> void:
	if not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_rpc_remote_slam_fx.rpc(origin, up_dir)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_remote_slam_fx(origin: Vector3, up_dir: Vector3) -> void:
	if _weapon_shooter != null:
		_weapon_shooter.spawn_remote_slam_fx(origin, up_dir)


func _on_local_remote_player_hit(victim_peer_id: int, damage: float, is_headshot: bool, weapon_idx: int, knockback_vec: Vector3, attacker_pos: Vector3) -> void:
	if not NetworkManager.is_online() or damage <= 0.0:
		return
	var my_id: int = NetworkManager.get_local_peer_id()
	if NetworkManager.is_host():
		_host_process_pvp_damage(my_id, victim_peer_id, damage, is_headshot, weapon_idx, knockback_vec, attacker_pos)
	else:
		_rpc_request_pvp_damage.rpc_id(1, victim_peer_id, damage, is_headshot, weapon_idx, knockback_vec, attacker_pos)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_pvp_damage(victim_peer_id: int, damage: float, is_headshot: bool, weapon_idx: int, knockback_vec: Vector3, attacker_pos: Vector3) -> void:
	if not NetworkManager.is_host():
		return
	var attacker_id: int = multiplayer.get_remote_sender_id()
	if attacker_id <= 0:
		return
	_host_process_pvp_damage(attacker_id, victim_peer_id, clampf(damage, 0.0, 145.0), is_headshot, weapon_idx, knockback_vec, attacker_pos)


func _host_process_pvp_damage(
	attacker_id: int,
	victim_id: int,
	damage: float,
	is_headshot: bool,
	weapon_idx: int,
	knockback_vec: Vector3,
	attacker_pos: Vector3
) -> void:
	if not NetworkManager.players.has(victim_id):
		return
	var v_rec: Dictionary = NetworkManager.players[victim_id] as Dictionary
	if bool(v_rec.get("dead", false)):
		return
	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	if float(_peer_shield_until.get(victim_id, 0.0)) > now_sec:
		return

	var new_hp: float = maxf(0.0, float(v_rec.get("hp", 100.0)) - damage)
	var killed: bool = new_hp <= 0.0
	v_rec["hp"] = new_hp
	v_rec["dead"] = killed
	NetworkManager.players[victim_id] = v_rec

	if victim_id == 1:
		_apply_damage_locally(new_hp, damage, attacker_pos, knockback_vec, attacker_id, weapon_idx, is_headshot)
	else:
		_rpc_apply_damage_to_victim.rpc_id(victim_id, new_hp, damage, attacker_pos, knockback_vec, attacker_id, weapon_idx, is_headshot)

	_update_peer_hp_visual(victim_id, new_hp, killed)
	_rpc_update_peer_hp.rpc(victim_id, new_hp, killed)

	if killed:
		v_rec["deaths"] = int(v_rec.get("deaths", 0)) + 1
		NetworkManager.players[victim_id] = v_rec
		if attacker_id != victim_id and NetworkManager.players.has(attacker_id):
			var a_rec: Dictionary = NetworkManager.players[attacker_id] as Dictionary
			a_rec["kills"] = int(a_rec.get("kills", 0)) + 1
			NetworkManager.players[attacker_id] = a_rec
		_announce_kill_local(attacker_id, victim_id, weapon_idx, is_headshot)
		_rpc_announce_kill.rpc(attacker_id, victim_id, weapon_idx, is_headshot)
		NetworkManager.broadcast_roster_from_host()


@rpc("authority", "call_remote", "reliable")
func _rpc_apply_damage_to_victim(new_hp: float, dmg: float, attacker_pos: Vector3, kb_vec: Vector3, attacker_id: int, weapon_idx: int, is_hs: bool) -> void:
	_apply_damage_locally(new_hp, dmg, attacker_pos, kb_vec, attacker_id, weapon_idx, is_hs)


func _apply_damage_locally(new_hp: float, dmg: float, attacker_pos: Vector3, kb_vec: Vector3, attacker_id: int, weapon_idx: int, _is_hs: bool) -> void:
	if new_hp <= 0.0:
		_last_killer_name = NetworkManager.get_player_name(attacker_id)
		_last_killer_weapon = WeaponShooter.get_weapon_name(weapon_idx)
	if _player != null:
		_player.apply_network_damage(new_hp, dmg, attacker_pos, kb_vec)


@rpc("authority", "call_remote", "reliable")
func _rpc_update_peer_hp(target_id: int, new_hp: float, dead_flag: bool) -> void:
	_update_peer_hp_visual(target_id, new_hp, dead_flag)


func _update_peer_hp_visual(target_id: int, new_hp: float, dead_flag: bool) -> void:
	if _remote_players.has(target_id):
		var rp: RemotePlayer = _remote_players[target_id] as RemotePlayer
		if is_instance_valid(rp):
			rp.set_hp_state(new_hp, dead_flag)


@rpc("authority", "call_remote", "reliable")
func _rpc_announce_kill(attacker_id: int, victim_id: int, weapon_idx: int, is_hs: bool) -> void:
	_announce_kill_local(attacker_id, victim_id, weapon_idx, is_hs)


func _announce_kill_local(attacker_id: int, victim_id: int, weapon_idx: int, is_hs: bool) -> void:
	var k_name: String = NetworkManager.get_player_name(attacker_id)
	var v_name: String = NetworkManager.get_player_name(victim_id)
	var w_name: String = WeaponShooter.get_weapon_name(weapon_idx)
	if _hud != null:
		_hud.add_killfeed_entry(k_name, v_name, w_name, is_hs)
	if attacker_id == NetworkManager.get_local_peer_id() and victim_id != attacker_id:
		if _sfx != null:
			_sfx.play_elim_confirm()
		if _target_spawner != null:
			_target_spawner.add_bonus_score(100)
		if _hud != null:
			_hud.flash_hitmarker(true, true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_respawn() -> void:
	if not NetworkManager.is_host():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_host_mark_respawned(sender_id)


func _host_mark_respawned(peer_id: int) -> void:
	if not NetworkManager.players.has(peer_id):
		return
	var rec: Dictionary = NetworkManager.players[peer_id] as Dictionary
	rec["hp"] = 100.0
	rec["dead"] = false
	NetworkManager.players[peer_id] = rec
	_peer_shield_until[peer_id] = float(Time.get_ticks_msec()) * 0.001 + 2.0
	_update_peer_hp_visual(peer_id, 100.0, false)
	_rpc_update_peer_hp.rpc(peer_id, 100.0, false)
	NetworkManager.broadcast_roster_from_host()


func _apply_graphics_mode() -> void:
	if _world_env != null and _world_env.environment != null:
		# SSIL stays off by default for 2x higher 1080p FPS; SSAO + bounce lights preserve depth & warmth.
		_world_env.environment.ssil_enabled = false
		_world_env.environment.ssao_enabled = _high_gi_enabled
	if _god_rays != null:
		_god_rays.visible = _high_gi_enabled
	if _ambient_particles != null:
		_ambient_particles.visible = _high_gi_enabled
	if _wind_streams != null:
		_wind_streams.emitting = _high_gi_enabled
	if _sky_clouds != null:
		_sky_clouds.set_shadows_enabled(_high_gi_enabled)
	if _grass_scatter != null:
		_grass_scatter.set_density_scale(1.0 if _high_gi_enabled else 0.55)
	if _cel_outline_quad != null:
		_cel_outline_quad.visible = _high_gi_enabled
	Muzzlux.quality = Muzzlux.Quality.HIGH if _high_gi_enabled else Muzzlux.Quality.LOW
	if _hud != null:
		_hud.set_graphics_mode("Высокое" if _high_gi_enabled else "Макс. FPS")
