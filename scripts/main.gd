extends Node3D

const STATE_SYNC_INTERVAL: float = 0.033
const RESPAWN_DURATION: float = 3.0
const MATCH_VICTORY_DURATION: float = 8.0
const HP_REGEN_DELAY_SEC: float = 5.0
const HP_REGEN_RATE: float = 12.0
const SHIELD_REGEN_DELAY_SEC: float = 3.0
const SHIELD_BROKEN_DELAY_SEC: float = 5.2
const SHIELD_REGEN_RATE: float = 28.0
const HP_REGEN_SYNC_INTERVAL: float = 0.05
const MAX_PLAYER_HP: float = 100.0
const MAX_PLAYER_SHIELD: float = 50.0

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
@onready var _sun_light: OmniLight3D = get_node_or_null("CentralSun/SunLight") as OmniLight3D
@onready var _prop_scatter: PropScatter = get_node_or_null("PropScatter") as PropScatter
@onready var _central_sun: CentralSun = get_node_or_null("CentralSun") as CentralSun
@onready var _lamp_spawner: LampSpawner = get_node_or_null("LampSpawner") as LampSpawner

var _high_gi_enabled: bool = true
var _env_duplicated: bool = false
var _cel_outline_quad: MeshInstance3D = null
var _combat_fx_pool: CombatFXPool = null
var _hitstop_end_usec: int = 0
var _sync_accum: float = 0.0
var _remote_players: Dictionary = {}
var _respawn_timer: float = 0.0
var _solo_gameover_delay: float = -1.0
var _match_victory_timer: float = 0.0
var _last_killer_name: String = ""
var _last_killer_weapon: String = ""
var _scoreboard_open: bool = false
var _peer_shield_until: Dictionary = {}
var _peer_regen_delay: Dictionary = {}
var _peer_shield_regen_delay: Dictionary = {}
var _peer_regen_sync_accum: Dictionary = {}
var _peer_hp_seq: Dictionary = {}
var _client_last_hp_seq: Dictionary = {}


func _process(delta: float) -> void:
	if _hitstop_end_usec > 0 and Time.get_ticks_usec() >= _hitstop_end_usec:
		_hitstop_end_usec = 0
		Engine.time_scale = 1.0

	if _match_victory_timer > 0.0:
		_match_victory_timer = maxf(_match_victory_timer - delta, 0.0)
		if _hud != null:
			_hud.update_match_victory_timer(_match_victory_timer)
		if _match_victory_timer <= 0.0 and NetworkManager.is_host():
			_host_start_new_match()

	if _respawn_timer > 0.0 and not NetworkManager.match_over:
		_respawn_timer = maxf(_respawn_timer - delta, 0.0)
		if _hud != null:
			_hud.show_respawn_banner(_last_killer_name, _last_killer_weapon, _respawn_timer)
		if _respawn_timer <= 0.0:
			_complete_respawn()

	if _solo_gameover_delay > 0.0:
		_solo_gameover_delay = maxf(_solo_gameover_delay - delta, 0.0)
		if _solo_gameover_delay <= 0.0:
			_solo_gameover_delay = -1.0
			if _player != null and _player.is_dead and not NetworkManager.is_online():
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				if _hud != null:
					var score_val: int = _target_spawner.get_score() if _target_spawner != null else 0
					_hud.show_game_over(score_val, 0)

	if NetworkManager.is_online():
		if NetworkManager.is_host() and not NetworkManager.match_over:
			_host_tick_hp_regeneration(delta)
		_sync_accum += delta
		if _sync_accum >= STATE_SYNC_INTERVAL:
			_sync_accum = 0.0
			_send_local_player_state()

	# Keep Tab scoreboard/arsenal overlay responsive in BOTH Solo and online matches.
	if _hud != null and not get_tree().paused:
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
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_signal("settings_changed") and gs.is_connected("settings_changed", _apply_graphics_mode):
		gs.disconnect("settings_changed", _apply_graphics_mode)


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

	_combat_fx_pool = CombatFXPool.get_or_create(self)
	var prewarm_cam: Camera3D = null
	if _player != null:
		var player_cam: Camera3D = _player.get_node_or_null("CameraPivot/Camera3D") as Camera3D
		prewarm_cam = player_cam
		if player_cam != null:
			_cel_outline_quad = StylizedPostFX.attach_outline(player_cam)

	var gs: Node = get_node_or_null("/root/GameSettings")
	var am_main: Node = get_node_or_null("/root/AmbientMusic")
	if am_main != null:
		am_main.call("set_map_mood", NetworkManager.get_active_map_index())
		am_main.call("set_gameplay_active", true)
	if gs != null:
		_high_gi_enabled = bool(gs.get("high_gi_enabled"))
		if gs.has_signal("settings_changed") and not gs.is_connected("settings_changed", _apply_graphics_mode):
			gs.connect("settings_changed", _apply_graphics_mode)
	_apply_graphics_mode()
	_apply_map_atmosphere(NetworkManager.get_active_map_index() == 1)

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
			_player.mantle_started.connect(_sfx.play_mantle)
		if _water_sphere != null:
			_player.water_splashed.connect(_water_sphere.spawn_splash)
		if _hud != null:
			_player.overcharge_changed.connect(_hud.set_overcharge)
			_player.health_changed.connect(_hud.set_health)
			_player.shield_changed.connect(_hud.set_shield)
			_player.shield_broken.connect(func() -> void:
				_hud.flash_shield_break()
				if _sfx != null:
					_sfx.play_shield_break()
			)
			_player.shield_recharged.connect(func() -> void:
				if _sfx != null:
					_sfx.play_shield_recharge()
			)
			_player.player_damaged.connect(func(_amt: float) -> void:
				_hud.flash_damage()
				if _sfx != null:
					_sfx.play_player_hurt()
			)
			_player.player_died.connect(_on_local_player_died)
			_hud.set_health(_player.current_hp, _player.max_hp)
			_hud.set_shield(_player.current_shield, _player.max_shield)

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
			_weapon_shooter.reload_started.connect(func(_w: int, _d: float) -> void: _sfx.play_reload_start())
			_weapon_shooter.reload_finished.connect(func(_w: int) -> void: _sfx.play_reload_finish())
			_weapon_shooter.dry_fire_triggered.connect(_sfx.play_dry_fire)

	if _shooter_props != null:
		if _sfx != null:
			_shooter_props.crate_broken_sfx.connect(_sfx.play_crate_break)
			_shooter_props.barrel_exploded_sfx.connect(func() -> void:
				_sfx.play_explosion()
				if _player != null:
					_player.add_camera_shake(0.32)
			)
			_shooter_props.pickup_collected.connect(func(_pts: int) -> void: _sfx.play_pickup())
			_shooter_props.weapon_picked_up.connect(func(w_idx: int) -> void:
				if _weapon_shooter != null:
					_weapon_shooter.grant_ground_weapon(w_idx, true)
				_sfx.play_pickup()
			)
		_shooter_props.authoritative_barrel_exploded.connect(_on_authoritative_barrel_exploded)
		_shooter_props.authoritative_energy_collected.connect(_on_authoritative_energy_collected)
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
		_hud.switch_team_pressed.connect(func() -> void: NetworkManager.request_switch_team())
		_hud.new_match_pressed.connect(_on_new_match_requested)

	NetworkManager.roster_updated.connect(_on_roster_updated)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.server_closed_msg.connect(_on_server_closed)
	_sync_remote_player_nodes()
	_refresh_match_hud()
	if _combat_fx_pool != null and prewarm_cam != null:
		_combat_fx_pool.call_deferred("prewarm_shaders", prewarm_cam, _weapon_shooter, _water_sphere)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_P:
				if _player == null or not _player.is_dead or NetworkManager.is_online():
					_toggle_pause()
			elif ke.keycode == KEY_R and not get_tree().paused:
				# KEY_R strictly reloads the active weapon magazine — NEVER restarts rounds!
				if _weapon_shooter != null:
					_weapon_shooter.try_reload()
			elif ke.keycode == KEY_F5 and not get_tree().paused:
				# Round restart moved to F5 and completely disabled in online PvP matches.
				if not NetworkManager.is_online():
					_restart_round()
			elif ke.keycode == KEY_F3:
				var gs: Node = get_node_or_null("/root/GameSettings")
				if gs != null:
					var cur_p: int = int(gs.get("graphics_preset"))
					gs.call("apply_preset", 0 if cur_p != 0 else 2)
				else:
					_high_gi_enabled = not _high_gi_enabled
					_apply_graphics_mode()
	_apply_map_atmosphere(NetworkManager.get_active_map_index() == 1)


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
	_solo_gameover_delay = -1.0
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
	_solo_gameover_delay = -1.0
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
	if _combat_fx_pool != null:
		_combat_fx_pool.reset_all_active_fx()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _go_to_main_menu() -> void:
	_clear_hitstop()
	_solo_gameover_delay = -1.0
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
	if _sfx != null:
		_sfx.play_player_dissolve()
	if NetworkManager.is_online():
		_respawn_timer = RESPAWN_DURATION
		if _hud != null:
			_hud.show_respawn_banner(_last_killer_name if _last_killer_name != "" else "ПРОТИВНИК", _last_killer_weapon, _respawn_timer)
	else:
		_solo_gameover_delay = 0.62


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
		var lim: int = NetworkManager.score_limit
		if NetworkManager.get_active_game_mode() == NetworkManager.GameMode.TDM:
			var my_team: int = NetworkManager.get_player_team(my_id)
			var enemy_team: int = 1 - my_team
			var t_name: String = NetworkManager.get_team_name(my_team)
			var b_k: int = int(NetworkManager.team_kills[0]) if NetworkManager.team_kills.size() > 0 else 0
			var r_k: int = int(NetworkManager.team_kills[1]) if NetworkManager.team_kills.size() > 1 else 0
			var my_team_k: int = b_k if my_team == 0 else r_k
			var enemy_team_k: int = r_k if my_team == 0 else b_k
			var my_team_col: Color = Color(0.20, 0.66, 1.0, 1.0)
			var enemy_team_col: Color = Color(1.0, 0.26, 0.24, 1.0)
			_hud.set_top_score_display(true, NetworkManager.GameMode.TDM, my_team_k, enemy_team_k, lim, my_team_col, enemy_team_col)
			_hud.set_match_stats(
				"TDM (ДО %d) • СИНИЕ %d : %d КРАСНЫЕ" % [lim, b_k, r_k],
				my_kills,
				my_deaths,
				"%s • ФРАГИ: %d • СМЕРТИ: %d" % [t_name, my_kills, my_deaths]
			)
		else:
			var rival_k: int = NetworkManager.get_best_rival_kills(my_id)
			_hud.set_top_score_display(true, NetworkManager.GameMode.FFA, my_kills, rival_k, lim, Color(0.20, 0.66, 1.0, 1.0), Color(1.0, 0.26, 0.24, 1.0))
			_hud.set_match_stats(
				"FFA (ДО %d) • ВЫ %d : %d СОП." % [lim, my_kills, rival_k],
				my_kills,
				my_deaths,
				"ВЫ: %d/%d • СМЕРТИ: %d" % [my_kills, lim, my_deaths]
			)
	else:
		var solo_tag: String = "ЛУННАЯ НОЧЬ" if NetworkManager.get_active_map_index() == 1 else "СОЛНЕЧНАЯ"
		var solo_score: int = _target_spawner.get_score() if _target_spawner != null else 0
		var solo_targets: int = _target_spawner.get_destroyed_count() if _target_spawner != null else 0
		_hud.set_top_score_display(false, 0, solo_score, solo_targets, 0, Color(0.20, 0.66, 1.0, 1.0), Color(1.0, 0.26, 0.24, 1.0))
		_hud.set_match_stats("%s (F5 СБРОС)" % solo_tag, my_kills, my_deaths)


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
	_peer_regen_delay.erase(peer_id)
	_peer_shield_regen_delay.erase(peer_id)
	_peer_regen_sync_accum.erase(peer_id)
	_peer_hp_seq.erase(peer_id)
	_client_last_hp_seq.erase(peer_id)
	_refresh_match_hud()


func _sync_remote_player_nodes() -> void:
	if _remote_players_root == null or not NetworkManager.is_online():
		return
	var my_id: int = NetworkManager.get_local_peer_id()
	if NetworkManager.players.has(my_id) and _player != null:
		var my_rec: Dictionary = NetworkManager.players[my_id] as Dictionary
		if not bool(my_rec.get("dead", false)):
			_player.set_authoritative_vitals(float(my_rec.get("hp", MAX_PLAYER_HP)), float(my_rec.get("shield", MAX_PLAYER_SHIELD)))
	var is_tdm: bool = (NetworkManager.get_active_game_mode() == NetworkManager.GameMode.TDM)
	for pid_var: Variant in NetworkManager.players.keys():
		var pid: int = int(pid_var)
		if pid == my_id:
			continue
		var rec: Dictionary = NetworkManager.players[pid_var] as Dictionary
		var p_name: String = str(rec.get("name", "Боец #%d" % pid))
		var p_col: Color = NetworkManager.get_player_color(int(rec.get("color_idx", 0)))
		var p_team: int = NetworkManager.get_player_team(pid)
		var ally_flag: bool = NetworkManager.are_teammates(my_id, pid)
		if not _remote_players.has(pid):
			var rp: RemotePlayer = RemotePlayer.new()
			rp.name = "RemotePlayer_%d" % pid
			_remote_players_root.add_child(rp)
			rp.setup_identity(pid, p_name, p_col)
			rp.set_team_affiliation(p_team, ally_flag, is_tdm)
			rp.set_vitals_state(float(rec.get("hp", MAX_PLAYER_HP)), float(rec.get("shield", MAX_PLAYER_SHIELD)), bool(rec.get("dead", false)))
			_remote_players[pid] = rp
		else:
			var existing: RemotePlayer = _remote_players[pid] as RemotePlayer
			if is_instance_valid(existing):
				existing.setup_identity(pid, p_name, p_col)
				existing.set_team_affiliation(p_team, ally_flag, is_tdm)
				existing.set_vitals_state(float(rec.get("hp", MAX_PLAYER_HP)), float(rec.get("shield", MAX_PLAYER_SHIELD)), bool(rec.get("dead", false)))


func _send_local_player_state() -> void:
	if _player == null or not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if multiplayer.get_peers().is_empty():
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
		var is_tdm_r: bool = (NetworkManager.get_active_game_mode() == NetworkManager.GameMode.TDM)
		rp_new.set_team_affiliation(NetworkManager.get_player_team(sender_id), NetworkManager.are_teammates(NetworkManager.get_local_peer_id(), sender_id), is_tdm_r)
		_remote_players[sender_id] = rp_new
	var rp: RemotePlayer = _remote_players[sender_id] as RemotePlayer
	if is_instance_valid(rp):
		rp.apply_net_state(pos, up_dir, fwd_dir, pitch, move_ratio, grounded, crouching, slide_blend, weapon_idx, grappling, grapple_pt, dead_flag, shield_flag)


func _on_local_shot_visual(weapon_idx: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, is_rail: bool) -> void:
	if not NetworkManager.is_online() or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if multiplayer.get_peers().is_empty():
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
	if multiplayer.get_peers().is_empty():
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
	if multiplayer.get_peers().is_empty():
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
	_host_process_pvp_damage(attacker_id, victim_peer_id, clampf(damage, 0.0, 400.0), is_headshot, weapon_idx, knockback_vec, attacker_pos)


func _host_process_pvp_damage(
	attacker_id: int,
	victim_id: int,
	damage: float,
	is_headshot: bool,
	weapon_idx: int,
	knockback_vec: Vector3,
	attacker_pos: Vector3
) -> void:
	if NetworkManager.match_over:
		return
	if NetworkManager.are_teammates(attacker_id, victim_id):
		return
	if not NetworkManager.players.has(victim_id):
		return
	var v_rec: Dictionary = NetworkManager.players[victim_id] as Dictionary
	if bool(v_rec.get("dead", false)):
		return
	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	if float(_peer_shield_until.get(victim_id, 0.0)) > now_sec:
		return

	var prev_sh: float = float(v_rec.get("shield", MAX_PLAYER_SHIELD))
	var absorbed: float = minf(prev_sh, damage)
	var new_shield: float = maxf(0.0, prev_sh - absorbed)
	var hp_dmg: float = maxf(0.0, damage - absorbed)
	var new_hp: float = maxf(0.0, float(v_rec.get("hp", MAX_PLAYER_HP)) - hp_dmg)
	var killed: bool = new_hp <= 0.0
	v_rec["hp"] = new_hp
	v_rec["shield"] = new_shield
	v_rec["dead"] = killed
	NetworkManager.players[victim_id] = v_rec
	if damage > 0.0:
		if prev_sh > 0.0 and new_shield <= 0.0:
			_peer_shield_regen_delay[victim_id] = SHIELD_BROKEN_DELAY_SEC
		elif absorbed > 0.0:
			_peer_shield_regen_delay[victim_id] = maxf(float(_peer_shield_regen_delay.get(victim_id, 0.0)), SHIELD_REGEN_DELAY_SEC)
		if hp_dmg > 0.0:
			_peer_regen_delay[victim_id] = HP_REGEN_DELAY_SEC
		_peer_regen_sync_accum[victim_id] = 0.0
	var seq: int = _next_hp_seq(victim_id)

	if victim_id == 1:
		_apply_damage_locally(new_hp, damage, attacker_pos, knockback_vec, attacker_id, weapon_idx, is_headshot, new_shield)
	elif multiplayer.multiplayer_peer != null and multiplayer.get_peers().has(victim_id):
		_rpc_apply_damage_to_victim.rpc_id(victim_id, new_hp, damage, attacker_pos, knockback_vec, attacker_id, weapon_idx, is_headshot, seq, new_shield)

	_update_peer_hp_visual(victim_id, new_hp, killed, seq, new_shield)
	_rpc_update_peer_hp.rpc(victim_id, new_hp, killed, seq, new_shield)

	if killed:
		v_rec["deaths"] = int(v_rec.get("deaths", 0)) + 1
		NetworkManager.players[victim_id] = v_rec
		var a_kills_after: int = 0
		if attacker_id != victim_id and NetworkManager.players.has(attacker_id):
			var a_rec: Dictionary = NetworkManager.players[attacker_id] as Dictionary
			a_kills_after = int(a_rec.get("kills", 0)) + 1
			a_rec["kills"] = a_kills_after
			NetworkManager.players[attacker_id] = a_rec
			if NetworkManager.get_active_game_mode() == NetworkManager.GameMode.TDM:
				var a_team: int = NetworkManager.get_player_team(attacker_id)
				NetworkManager.team_kills[a_team] = int(NetworkManager.team_kills[a_team]) + 1
		_announce_kill_local(attacker_id, victim_id, weapon_idx, is_headshot)
		_rpc_announce_kill.rpc(attacker_id, victim_id, weapon_idx, is_headshot)
		NetworkManager.broadcast_roster_from_host()

		if attacker_id != victim_id:
			if NetworkManager.get_active_game_mode() == NetworkManager.GameMode.TDM:
				var atk_team: int = NetworkManager.get_player_team(attacker_id)
				if int(NetworkManager.team_kills[atk_team]) >= NetworkManager.score_limit:
					_host_declare_match_victory(atk_team, attacker_id)
			elif a_kills_after >= NetworkManager.score_limit:
				_host_declare_match_victory(-1, attacker_id)


func _host_declare_match_victory(winner_team: int, top_peer_id: int) -> void:
	if NetworkManager.match_over:
		return
	var win_title: String = ""
	var win_sub: String = ""
	if winner_team == NetworkManager.Team.BLUE:
		win_title = "ПОБЕДА КОМАНДЫ СИНИХ!"
		win_sub = "СИНИЕ %d : %d КРАСНЫЕ (ЛИМИТ %d)" % [int(NetworkManager.team_kills[0]), int(NetworkManager.team_kills[1]), NetworkManager.score_limit]
	elif winner_team == NetworkManager.Team.RED:
		win_title = "ПОБЕДА КОМАНДЫ КРАСНЫХ!"
		win_sub = "КРАСНЫЕ %d : %d СИНИЕ (ЛИМИТ %d)" % [int(NetworkManager.team_kills[1]), int(NetworkManager.team_kills[0]), NetworkManager.score_limit]
	else:
		var winner_name: String = NetworkManager.get_player_name(top_peer_id)
		win_title = "ПОБЕДИТЕЛЬ: %s!" % winner_name.to_upper()
		win_sub = "БОЙ НАСМЕРТЬ • %d ФРАГОВ (ЛИМИТ %d)" % [NetworkManager.get_leader_kills(), NetworkManager.score_limit]

	NetworkManager.match_over = true
	NetworkManager.match_winner_title = win_title
	NetworkManager.match_winner_sub = win_sub
	NetworkManager.match_winner_team = winner_team
	_apply_match_victory_local(win_title, win_sub, winner_team)
	if NetworkManager.is_host() and multiplayer.multiplayer_peer != null:
		_rpc_announce_match_victory.rpc(win_title, win_sub, winner_team, NetworkManager.team_kills)


@rpc("authority", "call_remote", "reliable")
func _rpc_announce_match_victory(win_title: String, win_sub: String, win_team: int, t_kills: Array) -> void:
	if t_kills.size() >= 2:
		NetworkManager.team_kills = [int(t_kills[0]), int(t_kills[1])]
	NetworkManager.match_over = true
	NetworkManager.match_winner_title = win_title
	NetworkManager.match_winner_sub = win_sub
	NetworkManager.match_winner_team = win_team
	_apply_match_victory_local(win_title, win_sub, win_team)


func _apply_match_victory_local(win_title: String, win_sub: String, win_team: int) -> void:
	_respawn_timer = 0.0
	_match_victory_timer = MATCH_VICTORY_DURATION
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud != null:
		_hud.hide_respawn_banner()
		_hud.show_match_victory(win_title, win_sub, win_team, _match_victory_timer, NetworkManager.is_host())
	_refresh_match_hud()


func _on_new_match_requested() -> void:
	if NetworkManager.is_host():
		_host_start_new_match()


func _host_start_new_match() -> void:
	_match_victory_timer = 0.0
	NetworkManager.reset_match_scores()
	_peer_regen_delay.clear()
	_peer_shield_regen_delay.clear()
	_peer_regen_sync_accum.clear()
	_peer_hp_seq.clear()
	_client_last_hp_seq.clear()
	for pid_var: Variant in NetworkManager.players.keys():
		var pid: int = int(pid_var)
		_peer_shield_until[pid] = float(Time.get_ticks_msec()) * 0.001 + 2.5
	_apply_match_reset_local()
	if NetworkManager.is_host():
		NetworkManager.broadcast_roster_from_host()
		if multiplayer.multiplayer_peer != null:
			_rpc_reset_match_client.rpc()


@rpc("authority", "call_remote", "reliable")
func _rpc_reset_match_client() -> void:
	NetworkManager.reset_match_scores()
	_apply_match_reset_local()


func _apply_match_reset_local() -> void:
	_match_victory_timer = 0.0
	_respawn_timer = 0.0
	_peer_regen_delay.clear()
	_peer_shield_regen_delay.clear()
	_peer_regen_sync_accum.clear()
	_peer_hp_seq.clear()
	_client_last_hp_seq.clear()
	if _hud != null:
		_hud.hide_match_victory()
		_hud.hide_respawn_banner()
	if _player != null:
		var avoid: Array[Vector3] = []
		var xf: Transform3D = _building_spawner.pick_spawn_transform(avoid, NetworkManager.get_local_peer_id() * 41) if _building_spawner != null else Transform3D(Basis.IDENTITY, Vector3(0.0, -58.0, 0.0))
		_player.teleport_to_spawn(xf, 2.5)
	if _weapon_shooter != null:
		_weapon_shooter.reset_state()
	if _shooter_props != null:
		_shooter_props.reset_props()
	_sync_remote_player_nodes()
	_refresh_match_hud()
	if not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _next_hp_seq(peer_id: int) -> int:
	var nxt: int = int(_peer_hp_seq.get(peer_id, 0)) + 1
	_peer_hp_seq[peer_id] = nxt
	return nxt


func _host_tick_hp_regeneration(delta: float) -> void:
	for pid_var: Variant in NetworkManager.players:
		var pid: int = int(pid_var)
		var rec: Dictionary = NetworkManager.players[pid_var] as Dictionary
		if bool(rec.get("dead", false)):
			continue
		var cur_hp: float = float(rec.get("hp", MAX_PLAYER_HP))
		var cur_sh: float = float(rec.get("shield", MAX_PLAYER_SHIELD))
		var new_hp: float = cur_hp
		var new_sh: float = cur_sh
		var changed: bool = false

		var sh_delay_rem: float = float(_peer_shield_regen_delay.get(pid, 0.0))
		if sh_delay_rem > 0.0:
			_peer_shield_regen_delay[pid] = maxf(sh_delay_rem - delta, 0.0)
		elif cur_sh < MAX_PLAYER_SHIELD:
			new_sh = minf(MAX_PLAYER_SHIELD, cur_sh + SHIELD_REGEN_RATE * delta)
			rec["shield"] = new_sh
			changed = true

		var delay_rem: float = float(_peer_regen_delay.get(pid, 0.0))
		if delay_rem > 0.0:
			_peer_regen_delay[pid] = maxf(delay_rem - delta, 0.0)
		elif cur_hp < MAX_PLAYER_HP:
			new_hp = minf(MAX_PLAYER_HP, cur_hp + HP_REGEN_RATE * delta)
			rec["hp"] = new_hp
			changed = true

		if not changed:
			continue
		NetworkManager.players[pid] = rec
		var seq: int = _next_hp_seq(pid)
		_update_peer_hp_visual(pid, new_hp, false, seq, new_sh)
		if (new_hp >= MAX_PLAYER_HP and cur_hp < MAX_PLAYER_HP) or (new_sh >= MAX_PLAYER_SHIELD and cur_sh < MAX_PLAYER_SHIELD):
			_peer_regen_sync_accum[pid] = 0.0
			if multiplayer.multiplayer_peer != null:
				_rpc_update_peer_hp.rpc(pid, new_hp, false, seq, new_sh)
		else:
			var acc: float = float(_peer_regen_sync_accum.get(pid, 0.0)) + delta
			if acc >= HP_REGEN_SYNC_INTERVAL:
				acc = 0.0
				if multiplayer.multiplayer_peer != null:
					_rpc_sync_peer_hp.rpc(pid, new_hp, seq, new_sh)
			_peer_regen_sync_accum[pid] = acc


func _on_authoritative_energy_collected(collector_peer_id: int, _heal_amount: float) -> void:
	if not NetworkManager.is_online() or not NetworkManager.is_host():
		return
	if not NetworkManager.players.has(collector_peer_id):
		return
	var rec: Dictionary = NetworkManager.players[collector_peer_id] as Dictionary
	if bool(rec.get("dead", false)):
		return
	var new_hp: float = clampf(float(rec.get("hp", MAX_PLAYER_HP)) + 25.0, 0.0, MAX_PLAYER_HP)
	var new_sh: float = clampf(float(rec.get("shield", MAX_PLAYER_SHIELD)) + 50.0, 0.0, MAX_PLAYER_SHIELD)
	rec["hp"] = new_hp
	rec["shield"] = new_sh
	_peer_shield_regen_delay[collector_peer_id] = 0.0
	NetworkManager.players[collector_peer_id] = rec
	var seq: int = _next_hp_seq(collector_peer_id)
	_update_peer_hp_visual(collector_peer_id, new_hp, false, seq, new_sh)
	if multiplayer.multiplayer_peer != null:
		_rpc_update_peer_hp.rpc(collector_peer_id, new_hp, false, seq, new_sh)


@rpc("authority", "call_remote", "reliable")
func _rpc_apply_damage_to_victim(new_hp: float, dmg: float, attacker_pos: Vector3, kb_vec: Vector3, attacker_id: int, weapon_idx: int, is_hs: bool, seq: int = 0, new_shield: float = -1.0) -> void:
	if seq > 0:
		var my_id: int = NetworkManager.get_local_peer_id()
		_client_last_hp_seq[my_id] = maxi(seq, int(_client_last_hp_seq.get(my_id, 0)))
	_apply_damage_locally(new_hp, dmg, attacker_pos, kb_vec, attacker_id, weapon_idx, is_hs, new_shield)


func _apply_damage_locally(new_hp: float, dmg: float, attacker_pos: Vector3, kb_vec: Vector3, attacker_id: int, weapon_idx: int, _is_hs: bool, new_shield: float = -1.0) -> void:
	if new_hp <= 0.0:
		_last_killer_name = NetworkManager.get_player_name(attacker_id)
		_last_killer_weapon = WeaponShooter.get_weapon_name(weapon_idx)
	if _player != null:
		_player.apply_network_damage(new_hp, dmg, attacker_pos, kb_vec, new_shield)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_peer_hp(target_id: int, new_hp: float, seq: int, new_shield: float = -1.0) -> void:
	if seq < int(_client_last_hp_seq.get(target_id, 0)):
		return
	_update_peer_hp_visual(target_id, new_hp, false, seq, new_shield)


@rpc("authority", "call_remote", "reliable")
func _rpc_update_peer_hp(target_id: int, new_hp: float, dead_flag: bool, seq: int = 0, new_shield: float = -1.0) -> void:
	if seq > 0 and seq < int(_client_last_hp_seq.get(target_id, 0)):
		return
	_update_peer_hp_visual(target_id, new_hp, dead_flag, seq, new_shield)


func _update_peer_hp_visual(target_id: int, new_hp: float, dead_flag: bool, seq: int = 0, new_shield: float = -1.0) -> void:
	if seq > 0:
		_client_last_hp_seq[target_id] = maxi(seq, int(_client_last_hp_seq.get(target_id, 0)))
	var resolved_sh: float = new_shield
	if NetworkManager.players.has(target_id):
		var rec: Dictionary = NetworkManager.players[target_id] as Dictionary
		rec["hp"] = new_hp
		if resolved_sh >= 0.0:
			rec["shield"] = resolved_sh
		else:
			resolved_sh = float(rec.get("shield", MAX_PLAYER_SHIELD))
		rec["dead"] = dead_flag
		NetworkManager.players[target_id] = rec
	elif resolved_sh < 0.0:
		resolved_sh = MAX_PLAYER_SHIELD
	if _remote_players.has(target_id):
		var rp: RemotePlayer = _remote_players[target_id] as RemotePlayer
		if is_instance_valid(rp):
			rp.set_vitals_state(new_hp, resolved_sh, dead_flag)
	if target_id == NetworkManager.get_local_peer_id() and _player != null and not dead_flag:
		_player.set_authoritative_vitals(new_hp, resolved_sh)


@rpc("authority", "call_remote", "reliable")
func _rpc_announce_kill(attacker_id: int, victim_id: int, weapon_idx: int, is_hs: bool) -> void:
	_announce_kill_local(attacker_id, victim_id, weapon_idx, is_hs)


func _announce_kill_local(attacker_id: int, victim_id: int, weapon_idx: int, is_hs: bool) -> void:
	var k_name: String = NetworkManager.get_player_name(attacker_id)
	var v_name: String = NetworkManager.get_player_name(victim_id)
	var w_name: String = WeaponShooter.get_weapon_name(weapon_idx)
	if _hud != null:
		_hud.add_killfeed_entry(k_name, v_name, w_name, is_hs, weapon_idx)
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
	rec["hp"] = MAX_PLAYER_HP
	rec["shield"] = MAX_PLAYER_SHIELD
	rec["dead"] = false
	NetworkManager.players[peer_id] = rec
	_peer_shield_until[peer_id] = float(Time.get_ticks_msec()) * 0.001 + 2.0
	_peer_regen_delay[peer_id] = 0.0
	_peer_shield_regen_delay[peer_id] = 0.0
	_peer_regen_sync_accum[peer_id] = 0.0
	var seq: int = _next_hp_seq(peer_id)
	_update_peer_hp_visual(peer_id, MAX_PLAYER_HP, false, seq, MAX_PLAYER_SHIELD)
	_rpc_update_peer_hp.rpc(peer_id, MAX_PLAYER_HP, false, seq, MAX_PLAYER_SHIELD)
	NetworkManager.broadcast_roster_from_host()


func _on_authoritative_barrel_exploded(origin: Vector3, up_dir: Vector3, blast_radius: float, attacker_id: int) -> void:
	if not NetworkManager.is_online() or not NetworkManager.is_host():
		return
	var eff_attacker: int = attacker_id if attacker_id > 0 else 1
	if _player != null and not _player.is_dead:
		var d_self: float = _player.global_position.distance_to(origin)
		if d_self <= blast_radius:
			var falloff_s: float = lerpf(1.0, 0.30, clampf(d_self / maxf(blast_radius, 0.1), 0.0, 1.0))
			var push_s: Vector3 = ((_player.global_position - origin).normalized() + up_dir * 0.65).normalized() * (12.0 * falloff_s)
			var dmg_s: float = (38.0 if eff_attacker == 1 else 82.0) * falloff_s
			_host_process_pvp_damage(eff_attacker, 1, dmg_s, false, 3, push_s, origin)
	for pid_var: Variant in _remote_players.keys():
		var pid: int = int(pid_var)
		if pid == 1:
			continue
		var rp: RemotePlayer = _remote_players[pid_var] as RemotePlayer
		if rp == null or not is_instance_valid(rp) or rp.is_dead:
			continue
		var d_rp: float = rp.global_position.distance_to(origin)
		if d_rp <= blast_radius:
			var falloff_r: float = lerpf(1.0, 0.30, clampf(d_rp / maxf(blast_radius, 0.1), 0.0, 1.0))
			var push_r: Vector3 = ((rp.global_position - origin).normalized() + up_dir * 0.65).normalized() * (12.5 * falloff_r)
			var dmg_r: float = (38.0 if eff_attacker == pid else 82.0) * falloff_r
			_host_process_pvp_damage(eff_attacker, pid, dmg_r, false, 3, push_r, origin)


func _apply_map_atmosphere(is_night: bool) -> void:
	if _world_env != null and _world_env.environment != null:
		if not _env_duplicated:
			_world_env.environment = _world_env.environment.duplicate() as Environment
			_env_duplicated = true
		var env: Environment = _world_env.environment
		if is_night:
			env.background_color = Color(0.04, 0.07, 0.14, 1.0)
			env.ambient_light_color = Color(0.16, 0.23, 0.36, 1.0)
			env.ambient_light_energy = 0.23
			env.fog_light_color = Color(0.06, 0.10, 0.19, 1.0)
			env.fog_density = 0.15
		else:
			env.background_color = Color(0.40, 0.70, 0.90, 1.0)
			env.ambient_light_color = Color(0.54, 0.67, 0.72, 1.0)
			env.ambient_light_energy = 0.68
			env.fog_light_color = Color(0.70, 0.84, 0.90, 1.0)
			env.fog_density = 0.18
		var gs_env: Node = get_node_or_null("/root/GameSettings")
		if gs_env != null:
			gs_env.call("apply_color_adjustments_to_env", env, is_night)
		else:
			env.tonemap_exposure = 0.81 if is_night else 0.80
			env.adjustment_brightness = 0.88
			env.adjustment_contrast = 0.91 if is_night else 0.90
			env.adjustment_saturation = 0.93
	if _central_sun != null:
		_central_sun.set_night_mode(is_night)
	if _sky_clouds != null:
		_sky_clouds.set_night_mode(is_night)
	if _water_sphere != null:
		_water_sphere.set_night_mode(is_night)
	if _lamp_spawner != null:
		_lamp_spawner.set_night_mode(is_night)


func _apply_graphics_mode() -> void:
	var gs: Node = get_node_or_null("/root/GameSettings")
	var shadow_q: int = int(gs.get("shadow_quality")) if gs != null else (3 if _high_gi_enabled else 0)
	var ssao_on: bool = bool(gs.get("ssao_enabled")) if gs != null else _high_gi_enabled
	var rays_on: bool = bool(gs.get("rays_enabled")) if gs != null else _high_gi_enabled
	var outline_on: bool = bool(gs.get("outline_enabled")) if gs != null else _high_gi_enabled
	var cloud_sh_on: bool = bool(gs.get("cloud_shadows_enabled")) if gs != null else _high_gi_enabled
	var grass_density: float = float(gs.call("get_grass_density")) if gs != null else (1.0 if _high_gi_enabled else 0.55)
	var view_dist: float = float(gs.call("get_view_distance_scale")) if gs != null else 1.0
	var preset_val: int = int(gs.get("graphics_preset")) if gs != null else (2 if _high_gi_enabled else 0)
	var is_fp: bool = bool(gs.call("is_forward_plus_active")) if (gs != null and gs.has_method("is_forward_plus_active")) else (RenderingServer.get_current_rendering_method() == "forward_plus")
	var low_power: bool = bool(gs.call("is_low_power_preset")) if (gs != null and gs.has_method("is_low_power_preset")) else (preset_val == 0 or preset_val == 3)
	_high_gi_enabled = (preset_val == 2)

	if _sun_light != null:
		_sun_light.shadow_enabled = (shadow_q > 0)
		if shadow_q >= 3:
			_sun_light.shadow_blur = 1.65
		elif shadow_q == 2:
			_sun_light.shadow_blur = 1.10
		else:
			_sun_light.shadow_blur = 0.70
	if _central_sun != null:
		_central_sun.set_shadows_enabled(shadow_q > 0)
	if _world_env != null and _world_env.environment != null:
		if not _env_duplicated:
			_world_env.environment = _world_env.environment.duplicate() as Environment
			_env_duplicated = true
		# SSIL stays off by default for 2x higher 1080p FPS; SSAO + bounce lights preserve depth & warmth.
		_world_env.environment.ssil_enabled = false
		_world_env.environment.ssao_enabled = ssao_on
		_world_env.environment.glow_enabled = not low_power
		if gs != null:
			gs.call("apply_color_adjustments_to_env", _world_env.environment, NetworkManager.get_active_map_index() == 1)
	for rp_var: Variant in _remote_players.values():
		var rp: RemotePlayer = rp_var as RemotePlayer
		if rp != null and is_instance_valid(rp):
			rp.refresh_highlight_settings()
	if _god_rays != null:
		_god_rays.visible = rays_on
	if _ambient_particles != null:
		_ambient_particles.visible = rays_on
	if _wind_streams != null:
		_wind_streams.emitting = rays_on
	if _sky_clouds != null:
		_sky_clouds.set_shadows_enabled(cloud_sh_on and shadow_q > 0)
	if _grass_scatter != null:
		_grass_scatter.set_density_scale(grass_density)
		_grass_scatter.set_view_distance_scale(view_dist)
	if _prop_scatter != null:
		_prop_scatter.set_view_distance_scale(view_dist)
	if _cel_outline_quad != null:
		_cel_outline_quad.visible = outline_on and is_fp
	if _water_sphere != null:
		_water_sphere.set_low_power_mode(low_power or not is_fp)
	if _lamp_spawner != null:
		_lamp_spawner.set_low_power_mode(low_power)
	if _viewmodel != null:
		_viewmodel.set_low_power_mode(low_power)
	Muzzlux.quality = Muzzlux.Quality.HIGH if preset_val == 2 else Muzzlux.Quality.LOW
	if _hud != null:
		var lbl: String = str(gs.call("get_summary_label")) if gs != null else ("Высокое" if _high_gi_enabled else "Макс. FPS")
		_hud.set_graphics_mode(lbl)
