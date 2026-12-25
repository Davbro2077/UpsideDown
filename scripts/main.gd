extends Node3D

@onready var _target_spawner: TargetSpawner = $TargetSpawner
@onready var _shooter_props: ShooterPropSpawner = $ShooterPropSpawner
@onready var _zombie_spawner: ZombieSpawner = $ZombieSpawner
@onready var _geyser_spawner: GravityGeyserSpawner = $GravityGeyserSpawner
@onready var _water_sphere: WaterSphere = $WaterSphere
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


func _process(_delta: float) -> void:
	if _hitstop_end_usec > 0 and Time.get_ticks_usec() >= _hitstop_end_usec:
		_hitstop_end_usec = 0
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _trigger_hitstop(duration_sec: float = 0.028) -> void:
	if get_tree().paused:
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
		if _hud != null:
			_target_spawner.score_changed.connect(_hud.set_score)
			_hud.set_score(_target_spawner.get_score(), _target_spawner.get_destroyed_count(), _target_spawner.get_combo())
		if _sfx != null:
			_target_spawner.target_destroyed_sfx.connect(_sfx.play_target_destroy)

	if _player != null:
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
			_player.player_died.connect(_on_player_died)
			_hud.set_health(_player.current_hp, _player.max_hp)

	if _weapon_shooter != null:
		_weapon_shooter.heavy_kill_hitstop.connect(_trigger_hitstop)
		_weapon_shooter.headshot_scored.connect(func(killed: bool, is_brute: bool) -> void:
			if _sfx != null:
				_sfx.play_headshot()
			if killed and is_brute:
				_trigger_hitstop(0.032)
		)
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

	if _zombie_spawner != null:
		if _hud != null:
			_zombie_spawner.counts_changed.connect(_hud.set_zombie_stats)
			_hud.set_zombie_stats(_zombie_spawner.get_active_count(), _zombie_spawner.max_active_zombies, _zombie_spawner.get_killed_total())
		if _sfx != null:
			_zombie_spawner.zombie_attack_sfx.connect(_sfx.play_zombie_attack)
			_zombie_spawner.zombie_killed.connect(func(_pts: int, _pos: Vector3, _up: Vector3, _is_brute: bool) -> void: _sfx.play_zombie_death())
			_zombie_spawner.pickup_collected.connect(func(_pts: int) -> void: _sfx.play_pickup())
		if _target_spawner != null:
			_zombie_spawner.zombie_killed.connect(func(pts: int, _pos: Vector3, _up: Vector3, _is_brute: bool) -> void:
				_target_spawner.add_bonus_score(pts * _target_spawner.get_combo())
			)
			_zombie_spawner.pickup_collected.connect(_target_spawner.add_bonus_score)

	if _viewmodel != null and _hud != null:
		var init_idx: int = _viewmodel.get_current_blaster_index()
		_hud.set_weapon_index(init_idx, FPSViewmodel.BLASTER_PATHS.size(), WeaponShooter.get_weapon_name(init_idx))

	if _geyser_spawner != null and _sfx != null:
		_geyser_spawner.geyser_launched.connect(_sfx.play_geyser_launch)

	if _hud != null:
		_hud.bind_radar_sources(_player, _zombie_spawner, _geyser_spawner, _shooter_props)
		_hud.stop_pressed.connect(_toggle_pause)
		_hud.resume_pressed.connect(_resume_game)
		_hud.restart_pressed.connect(_restart_round)
		_hud.main_menu_pressed.connect(_go_to_main_menu)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE or ke.keycode == KEY_P:
				if _player == null or not _player.is_dead:
					_toggle_pause()
			elif ke.keycode == KEY_TAB:
				if not get_tree().paused and (_player == null or not _player.is_dead):
					Input.mouse_mode = (
						Input.MOUSE_MODE_VISIBLE
						if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
						else Input.MOUSE_MODE_CAPTURED
					)
			elif ke.keycode == KEY_R and not get_tree().paused:
				if ke.ctrl_pressed:
					_restart_round()
				elif _weapon_shooter != null:
					_weapon_shooter.try_active_vent()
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
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _hud != null:
			_hud.set_paused_overlay(true)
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
	_clear_hitstop()
	get_tree().paused = false
	if _sfx != null:
		_sfx.play_ui_click()
	if _hud != null:
		_hud.set_paused_overlay(false)
		_hud.hide_game_over()
	if _player != null:
		_player.reset_vitality()
	if _weapon_shooter != null:
		_weapon_shooter.reset_state()
	if _target_spawner != null:
		_target_spawner.reset_round()
	if _shooter_props != null:
		_shooter_props.reset_props()
	if _zombie_spawner != null:
		_zombie_spawner.reset_zombies()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _go_to_main_menu() -> void:
	_clear_hitstop()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _sfx != null:
		_sfx.play_ui_click()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _on_player_died() -> void:
	_clear_hitstop()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _hud != null:
		var score_val: int = _target_spawner.get_score() if _target_spawner != null else 0
		var killed_val: int = _zombie_spawner.get_killed_total() if _zombie_spawner != null else 0
		_hud.show_game_over(score_val, killed_val)


func _apply_graphics_mode() -> void:
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.ssil_enabled = _high_gi_enabled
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
		_grass_scatter.set_density_scale(1.0 if _high_gi_enabled else 0.52)
	if _cel_outline_quad != null:
		_cel_outline_quad.visible = _high_gi_enabled
	Muzzlux.quality = Muzzlux.Quality.HIGH if _high_gi_enabled else Muzzlux.Quality.LOW
	if _hud != null:
		_hud.set_graphics_mode("Высокое GI" if _high_gi_enabled else "Производительность")
