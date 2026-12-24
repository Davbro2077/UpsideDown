extends Node3D

@onready var _target_spawner: TargetSpawner = $TargetSpawner
@onready var _shooter_props: ShooterPropSpawner = $ShooterPropSpawner
@onready var _water_sphere: WaterSphere = $WaterSphere
@onready var _sfx: SFXManager = $SFXManager
@onready var _player: PlayerController = $Player
@onready var _weapon_shooter: WeaponShooter = $Player/WeaponShooter
@onready var _viewmodel: FPSViewmodel = $Player/CameraPivot/Camera3D/ViewmodelMount/FPSViewmodel
@onready var _hud: CrosshairHUD = $Player/CrosshairHUD


func _ready() -> void:
	if _target_spawner != null:
		if _hud != null:
			_target_spawner.score_changed.connect(_hud.set_score)
			_hud.set_score(_target_spawner.get_score(), _target_spawner.get_destroyed_count(), _target_spawner.get_combo())
		if _sfx != null:
			_target_spawner.target_destroyed_sfx.connect(_sfx.play_target_destroy)

	if _player != null and _sfx != null:
		_player.jumped.connect(_sfx.play_jump)
		_player.stepped.connect(_sfx.play_step)
		_player.landed.connect(func(_impact: float) -> void: _sfx.play_land())
		_player.aim_toggled.connect(_sfx.play_aim)
		_player.water_stepped.connect(_sfx.play_water_step)

	if _player != null and _water_sphere != null:
		_player.water_splashed.connect(_water_sphere.spawn_splash)

	if _weapon_shooter != null and _sfx != null:
		_weapon_shooter.water_hit.connect(_sfx.play_water_step)

	if _player != null and _hud != null:
		_player.overcharge_changed.connect(_hud.set_overcharge)

	if _shooter_props != null:
		if _sfx != null:
			_shooter_props.crate_broken_sfx.connect(_sfx.play_crate_break)
			_shooter_props.barrel_exploded_sfx.connect(_sfx.play_explosion)
			_shooter_props.pickup_collected.connect(func(_pts: int) -> void: _sfx.play_pickup())
		if _target_spawner != null:
			_shooter_props.pickup_collected.connect(_target_spawner.add_bonus_score)

	if _weapon_shooter != null and _sfx != null:
		_weapon_shooter.fired.connect(_sfx.play_shoot)
		_weapon_shooter.hit_target.connect(_sfx.play_hit)

	if _viewmodel != null and _hud != null:
		_viewmodel.blaster_changed.connect(_hud.set_weapon_index)
		_hud.set_weapon_index(_viewmodel.get_current_blaster_index(), FPSViewmodel.BLASTER_PATHS.size())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_R:
			if _shooter_props != null:
				_shooter_props.reset_props()
