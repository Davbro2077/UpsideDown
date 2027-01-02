class_name SFXManager
extends Node

const MIX_RATE: int = 22050
const POOL_SIZE: int = 10
const POOL_3D_SIZE: int = 12
const RETRIGGER_2D_MIN_MSEC: int = 16
const RETRIGGER_3D_MIN_MSEC: int = 22

var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _pool_3d_root: Node3D = null
var _players_3d: Array[AudioStreamPlayer3D] = []
var _next_3d_idx: int = 0
var _last_2d_play_msec: Dictionary = {}
var _recent_3d_shots: Array[Dictionary] = []
var _recent_3d_cursor: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _sfx_shoot: AudioStreamWAV = null
var _sfx_hit: AudioStreamWAV = null
var _sfx_destroy: AudioStreamWAV = null
var _sfx_jump: AudioStreamWAV = null
var _sfx_step: AudioStreamWAV = null
var _sfx_aim: AudioStreamWAV = null
var _sfx_crate_break: AudioStreamWAV = null
var _sfx_explosion: AudioStreamWAV = null
var _sfx_pickup: AudioStreamWAV = null
var _sfx_water_step: AudioStreamWAV = null
var _sfx_water_splash: AudioStreamWAV = null
var _sfx_ui_click: AudioStreamWAV = null
var _sfx_player_hurt: AudioStreamWAV = null
var _sfx_elim_confirm: AudioStreamWAV = null
var _sfx_respawn: AudioStreamWAV = null
var _sfx_shotgun: AudioStreamWAV = null
var _sfx_grenade_launch: AudioStreamWAV = null
var _sfx_dmr: AudioStreamWAV = null
var _sfx_railgun: AudioStreamWAV = null
var _sfx_headshot: AudioStreamWAV = null
var _sfx_reload_start: AudioStreamWAV = null
var _sfx_reload_finish: AudioStreamWAV = null
var _sfx_dry_fire: AudioStreamWAV = null
var _sfx_slide: AudioStreamWAV = null
var _sfx_geyser: AudioStreamWAV = null
var _sfx_slam: AudioStreamWAV = null
var _sfx_grapple: AudioStreamWAV = null
var _sfx_mantle: AudioStreamWAV = null
var _sfx_shield_break: AudioStreamWAV = null
var _sfx_shield_recharge: AudioStreamWAV = null
var _sfx_player_dissolve: AudioStreamWAV = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.max_polyphony = 1
		add_child(p)
		_players.append(p)

	_pool_3d_root = Node3D.new()
	_pool_3d_root.name = "SFX3DPool"
	_pool_3d_root.top_level = true
	add_child(_pool_3d_root)
	for i: int in range(POOL_3D_SIZE):
		var p3d: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		p3d.name = "SFX3D_%d" % i
		p3d.max_polyphony = 1
		p3d.unit_size = 18.0
		p3d.max_distance = 135.0
		p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_pool_3d_root.add_child(p3d)
		_players_3d.append(p3d)

	for _r: int in range(4):
		_recent_3d_shots.append({"weapon": -1, "pos": Vector3.ZERO, "msec": -1000})

	_sfx_shoot = _build_shoot_wav()
	_sfx_hit = _build_hit_wav()
	_sfx_destroy = _build_destroy_wav()
	_sfx_jump = _build_jump_wav()
	_sfx_step = _build_step_wav()
	_sfx_aim = _build_aim_wav()
	_sfx_crate_break = _build_crate_break_wav()
	_sfx_explosion = _build_explosion_wav()
	_sfx_pickup = _build_pickup_wav()
	_sfx_water_step = _build_water_wav(0.095, 0.34, 620.0)
	_sfx_water_splash = _build_water_wav(0.19, 0.24, 380.0)
	_sfx_ui_click = _build_ui_click_wav()
	_sfx_player_hurt = _build_player_hurt_wav()
	_sfx_elim_confirm = _build_elim_confirm_wav()
	_sfx_respawn = _build_respawn_wav()
	_sfx_shotgun = _build_shotgun_wav()
	_sfx_grenade_launch = _build_grenade_launch_wav()
	_sfx_dmr = _build_dmr_wav()
	_sfx_railgun = _build_railgun_wav()
	_sfx_headshot = _build_headshot_wav()
	_sfx_reload_start = _build_reload_start_wav()
	_sfx_reload_finish = _build_reload_finish_wav()
	_sfx_dry_fire = _build_dry_fire_wav()
	_sfx_slide = _build_slide_wav()
	_sfx_geyser = _build_geyser_wav()
	_sfx_slam = _build_slam_wav()
	_sfx_grapple = _build_grapple_wav()
	_sfx_mantle = _build_mantle_wav()
	_sfx_shield_break = _build_shield_break_wav()
	_sfx_shield_recharge = _build_shield_recharge_wav()
	_sfx_player_dissolve = _build_player_dissolve_wav()


func play_shoot() -> void:
	_play(_sfx_shoot, -7.0, _rng.randf_range(0.93, 1.07))


func play_weapon_shoot(weapon_idx: int) -> void:
	match weapon_idx:
		1:
			_play(_sfx_shoot, -8.5, _rng.randf_range(1.28, 1.40))
		2:
			_play(_sfx_shotgun, -4.0, _rng.randf_range(0.92, 1.04))
		3:
			_play(_sfx_grenade_launch, -5.5, _rng.randf_range(0.95, 1.05))
		4:
			_play(_sfx_dmr, -5.0, _rng.randf_range(0.94, 1.04))
		5:
			_play(_sfx_railgun, -3.0, _rng.randf_range(0.96, 1.04))
		_:
			_play(_sfx_shoot, -7.0, _rng.randf_range(0.96, 1.05))


func play_headshot() -> void:
	_play(_sfx_headshot, -4.5, _rng.randf_range(0.98, 1.04))


func play_reload_start() -> void:
	_play(_sfx_reload_start, -5.5, _rng.randf_range(0.95, 1.05))


func play_reload_finish() -> void:
	_play(_sfx_reload_finish, -5.0, _rng.randf_range(0.96, 1.04))


func play_dry_fire() -> void:
	_play(_sfx_dry_fire, -7.5, _rng.randf_range(0.95, 1.08))


func play_slide() -> void:
	_play(_sfx_slide, -9.5, _rng.randf_range(0.92, 1.08))


func play_geyser_launch() -> void:
	_play(_sfx_geyser, -4.5, _rng.randf_range(0.96, 1.05))


func play_gravity_slam() -> void:
	_play(_sfx_slam, -2.5, _rng.randf_range(0.94, 1.04))


func play_grapple() -> void:
	_play(_sfx_grapple, -6.5, _rng.randf_range(0.96, 1.06))


func play_mantle() -> void:
	_play(_sfx_mantle, -6.0, _rng.randf_range(0.95, 1.05))


func play_hit() -> void:
	_play(_sfx_hit, -5.0, _rng.randf_range(0.96, 1.08))


func play_target_destroy() -> void:
	_play(_sfx_destroy, -4.5, _rng.randf_range(0.95, 1.05))


func play_jump() -> void:
	_play(_sfx_jump, -9.0, _rng.randf_range(0.96, 1.05))


func play_step() -> void:
	_play(_sfx_step, -14.0, _rng.randf_range(0.88, 1.14))


func play_land() -> void:
	_play(_sfx_step, -8.5, _rng.randf_range(0.66, 0.78))


func play_aim(entering: bool) -> void:
	var pitch: float = _rng.randf_range(1.12, 1.24) if entering else _rng.randf_range(0.78, 0.88)
	_play(_sfx_aim, -12.0, pitch)


func play_crate_break() -> void:
	_play(_sfx_crate_break, -5.5, _rng.randf_range(0.92, 1.08))


func play_explosion() -> void:
	_play(_sfx_explosion, -2.5, _rng.randf_range(0.90, 1.06))


func play_pickup() -> void:
	_play(_sfx_pickup, -6.5, _rng.randf_range(0.98, 1.06))


func play_water_step() -> void:
	_play(_sfx_water_step, -11.0, _rng.randf_range(0.88, 1.18))


func play_water_splash() -> void:
	_play(_sfx_water_splash, -6.5, _rng.randf_range(0.85, 1.12))


func play_ui_click() -> void:
	_play(_sfx_ui_click, -9.0, _rng.randf_range(0.96, 1.05))


func play_player_hurt() -> void:
	_play(_sfx_player_hurt, -4.5, _rng.randf_range(0.90, 1.08))


func play_elim_confirm() -> void:
	_play(_sfx_elim_confirm, -4.0, _rng.randf_range(0.98, 1.05))


func play_respawn() -> void:
	_play(_sfx_respawn, -6.0, 1.0)


func play_shield_break() -> void:
	_play(_sfx_shield_break, -3.5, _rng.randf_range(0.95, 1.05))


func play_shield_recharge() -> void:
	_play(_sfx_shield_recharge, -8.5, _rng.randf_range(0.98, 1.04))


func play_player_dissolve() -> void:
	_play(_sfx_player_dissolve, -4.0, _rng.randf_range(0.95, 1.05))


func play_remote_death_3d(world_pos: Vector3) -> void:
	if _sfx_player_dissolve == null or _players_3d.is_empty():
		return
	var chosen: AudioStreamPlayer3D = null
	for p: AudioStreamPlayer3D in _players_3d:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _players_3d[_next_3d_idx]
		_next_3d_idx = (_next_3d_idx + 1) % _players_3d.size()
	chosen.global_position = world_pos
	chosen.stream = _sfx_player_dissolve
	chosen.volume_db = -1.5
	chosen.pitch_scale = _rng.randf_range(0.94, 1.08)
	chosen.play()


func get_active_3d_voice_count() -> int:
	var active: int = 0
	for p3d: AudioStreamPlayer3D in _players_3d:
		if p3d.playing:
			active += 1
	return active


func play_remote_shot_3d(_parent: Node, world_pos: Vector3, weapon_idx: int) -> void:
	if _players_3d.is_empty():
		return
	var now_msec: int = Time.get_ticks_msec()
	for rec: Dictionary in _recent_3d_shots:
		if int(rec["weapon"]) == weapon_idx and (now_msec - int(rec["msec"])) < RETRIGGER_3D_MIN_MSEC:
			if world_pos.distance_squared_to(rec["pos"] as Vector3) < 1.44:
				return
	var stream: AudioStreamWAV = _sfx_shoot
	var pitch: float = _rng.randf_range(0.94, 1.06)
	var vol_db: float = -2.0
	match weapon_idx:
		1:
			stream = _sfx_shoot
			pitch = _rng.randf_range(1.26, 1.40)
			vol_db = -3.5
		2:
			stream = _sfx_shotgun
			vol_db = 0.0
		3:
			stream = _sfx_grenade_launch
			vol_db = -1.5
		4:
			stream = _sfx_dmr
			vol_db = -0.5
		5:
			stream = _sfx_railgun
			vol_db = 1.5
		_:
			stream = _sfx_shoot
	if stream == null:
		return

	var slot: Dictionary = _recent_3d_shots[_recent_3d_cursor]
	_recent_3d_cursor = (_recent_3d_cursor + 1) % _recent_3d_shots.size()
	slot["weapon"] = weapon_idx
	slot["pos"] = world_pos
	slot["msec"] = now_msec

	var chosen: AudioStreamPlayer3D = null
	for p: AudioStreamPlayer3D in _players_3d:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _players_3d[_next_3d_idx]
		_next_3d_idx = (_next_3d_idx + 1) % _players_3d.size()

	chosen.global_position = world_pos
	chosen.stream = stream
	chosen.volume_db = vol_db
	chosen.pitch_scale = pitch
	chosen.play()


func _play(stream: AudioStreamWAV, volume_db: float, pitch_scale: float) -> void:
	if stream == null or _players.is_empty():
		return
	var sid: int = stream.get_instance_id()
	var now_msec: int = Time.get_ticks_msec()
	if (now_msec - int(_last_2d_play_msec.get(sid, -1000))) < RETRIGGER_2D_MIN_MSEC:
		return
	_last_2d_play_msec[sid] = now_msec

	var chosen: AudioStreamPlayer = null
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _players[_next_player_idx]
		_next_player_idx = (_next_player_idx + 1) % _players.size()

	chosen.stream = stream
	chosen.volume_db = volume_db
	chosen.pitch_scale = pitch_scale
	chosen.play()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, v)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _build_shoot_wav() -> AudioStreamWAV:
	var duration: float = 0.13
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(960.0, 170.0, pow(t, 0.55))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.8)
		var tone: float = sin(phase) * 0.68
		var click: float = _rng.randf_range(-1.0, 1.0) * 0.45 * pow(maxf(1.0 - t * 6.0, 0.0), 2.0)
		samples[i] = clampf((tone + click) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_hit_wav() -> AudioStreamWAV:
	var duration: float = 0.06
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 2.2)
		var tone: float = sin(TAU * 1380.0 * secs) * 0.72 + sin(TAU * 2070.0 * secs) * 0.25
		samples[i] = clampf(tone * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_destroy_wav() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.45)
		var chord: float = (sin(TAU * 520.0 * secs) + sin(TAU * 780.0 * secs) * 0.7) * 0.42
		var pop: float = _rng.randf_range(-1.0, 1.0) * 0.45 * pow(maxf(1.0 - t * 4.5, 0.0), 2.0)
		samples[i] = clampf((chord + pop) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_jump_wav() -> AudioStreamWAV:
	var duration: float = 0.11
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(190.0, 440.0, t)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = sin(t * PI) * (1.0 - t * 0.3)
		samples[i] = clampf(sin(phase) * 0.6 * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_step_wav() -> AudioStreamWAV:
	var duration: float = 0.065
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(t * PI) * pow(1.0 - t, 1.2)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		# Simple low-pass smoothing for a soft grass footstep rustle.
		prev = lerpf(prev, raw, 0.22)
		samples[i] = clampf(prev * 1.45 * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_aim_wav() -> AudioStreamWAV:
	var duration: float = 0.045
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 2.4) * clampf(t * 18.0, 0.0, 1.0)
		var tick: float = sin(TAU * 1650.0 * secs) * 0.35 * pow(maxf(1.0 - t * 3.5, 0.0), 2.0)
		var click: float = _rng.randf_range(-1.0, 1.0) * 0.45 * pow(maxf(1.0 - t * 8.0, 0.0), 2.0)
		samples[i] = clampf((tick + click) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_crate_break_wav() -> AudioStreamWAV:
	var duration: float = 0.14
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.7)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.45)
		var snap: float = sin(TAU * 260.0 * secs * (1.0 - t * 0.45)) * 0.45 * pow(maxf(1.0 - t * 3.0, 0.0), 1.8)
		samples[i] = clampf((prev * 0.85 + snap) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_explosion_wav() -> AudioStreamWAV:
	var duration: float = 0.42
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(160.0, 38.0, pow(t, 0.45))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.35) * clampf(t * 24.0, 0.0, 1.0)
		var boom: float = sin(phase) * 0.72
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.20)
		samples[i] = clampf((boom + prev * 1.15) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_pickup_wav() -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = 520.0
		if t > 0.66:
			freq = 1040.0
		elif t > 0.33:
			freq = 780.0
		phase += TAU * freq / float(MIX_RATE)
		var env: float = sin(t * PI) * (1.0 - t * 0.2)
		samples[i] = clampf(sin(phase) * 0.68 * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_water_wav(duration: float, smooth_k: float, bubble_freq: float) -> AudioStreamWAV:
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	var prev2: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = sin(t * PI) * pow(1.0 - t, 1.15)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, smooth_k)
		prev2 = lerpf(prev2, prev, smooth_k * 0.65)
		var band: float = (prev - prev2 * 0.65) * 1.9
		var bubble: float = sin(TAU * (bubble_freq + t * 340.0) * secs) * 0.14 * sin(t * PI * 3.0)
		samples[i] = clampf((band + bubble) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_ui_click_wav() -> AudioStreamWAV:
	var duration: float = 0.04
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 2.8) * clampf(t * 25.0, 0.0, 1.0)
		var tone: float = sin(TAU * 1120.0 * secs) * 0.55 + sin(TAU * 1680.0 * secs) * 0.35
		samples[i] = clampf(tone * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_player_hurt_wav() -> AudioStreamWAV:
	var duration: float = 0.16
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(150.0, 52.0, pow(t, 0.6))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.55) * clampf(t * 28.0, 0.0, 1.0)
		var thud: float = sin(phase) * 0.72 + sin(phase * 1.41) * 0.25
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.35)
		samples[i] = clampf((thud + prev * 0.55) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_elim_confirm_wav() -> AudioStreamWAV:
	var duration: float = 0.24
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var p1: float = 0.0
	var p2: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq1: float = 660.0 if t < 0.36 else 990.0
		var freq2: float = 990.0 if t < 0.36 else 1320.0
		p1 += TAU * freq1 / float(MIX_RATE)
		p2 += TAU * freq2 / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.5) * clampf(t * 60.0, 0.0, 1.0)
		samples[i] = clampf((sin(p1) * 0.55 + sin(p2) * 0.38) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_respawn_wav() -> AudioStreamWAV:
	var duration: float = 0.30
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(240.0, 740.0, pow(t, 0.65))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = sin(t * PI) * pow(1.0 - t, 0.55)
		samples[i] = clampf((sin(phase) * 0.58 + sin(phase * 1.5) * 0.24) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_shotgun_wav() -> AudioStreamWAV:
	var duration: float = 0.20
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(240.0, 58.0, pow(t, 0.5))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.55) * clampf(t * 40.0, 0.0, 1.0)
		var punch: float = sin(phase) * 0.78
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.52)
		samples[i] = clampf((punch + prev * 0.92) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_grenade_launch_wav() -> AudioStreamWAV:
	var duration: float = 0.17
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(310.0, 95.0, pow(t, 0.55))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.7) * clampf(t * 32.0, 0.0, 1.0)
		var thump: float = sin(phase) * 0.85
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.25)
		samples[i] = clampf((thump + prev * 0.42) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_dmr_wav() -> AudioStreamWAV:
	var duration: float = 0.15
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(1400.0, 210.0, pow(t, 0.42))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.65) * clampf(t * 48.0, 0.0, 1.0)
		var snap: float = sin(phase) * 0.72 + sin(phase * 1.5) * 0.22
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.55)
		samples[i] = clampf((snap + prev * 0.55 * pow(maxf(1.0 - t * 4.5, 0.0), 2.0)) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_railgun_wav() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var p1: float = 0.0
	var p2: float = 0.0
	var p_sub: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		p1 += TAU * lerpf(880.0, 180.0, pow(t, 0.5)) / float(MIX_RATE)
		p2 += TAU * lerpf(1760.0, 320.0, pow(t, 0.45)) / float(MIX_RATE)
		p_sub += TAU * lerpf(110.0, 42.0, pow(t, 0.6)) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.35) * clampf(t * 60.0, 0.0, 1.0)
		var chord: float = sin(p1) * 0.46 + sin(p2) * 0.28 + sin(p_sub) * 0.48
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.40)
		samples[i] = clampf((chord + prev * 0.42 * pow(maxf(1.0 - t * 3.0, 0.0), 1.8)) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_headshot_wav() -> AudioStreamWAV:
	var duration: float = 0.14
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	for i: int in range(count):
		var t: float = float(i) / float(count)
		var secs: float = float(i) / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.9) * clampf(t * 50.0, 0.0, 1.0)
		var ring: float = sin(TAU * 1760.0 * secs) * 0.58 + sin(TAU * 2640.0 * secs) * 0.42
		samples[i] = clampf(ring * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_reload_start_wav() -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(780.0, 340.0, pow(t, 0.7))
		phase += TAU * freq / float(MIX_RATE)
		var click_env: float = exp(-t * 36.0)
		var slide_env: float = sin(t * PI) * pow(1.0 - t, 0.6)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		var click: float = (raw - prev) * 0.75 * click_env
		prev = lerpf(prev, raw, 0.35)
		var servo: float = (sin(phase) * 0.42 + prev * 0.25) * slide_env
		samples[i] = clampf(click + servo, -1.0, 1.0)
	return _make_wav(samples)


func _build_reload_finish_wav() -> AudioStreamWAV:
	var duration: float = 0.20
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(620.0, 1240.0, clampf((t - 0.25) * 1.4, 0.0, 1.0))
		phase += TAU * freq / float(MIX_RATE)
		var lock_env: float = exp(-pow((t - 0.12) * 18.0, 2.0))
		var chirp_env: float = pow(maxf(t - 0.22, 0.0), 0.35) * pow(1.0 - t, 1.1)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.42)
		var thump: float = (sin(TAU * 180.0 * (float(i) / float(MIX_RATE))) * 0.65 + prev * 0.45) * lock_env
		var chirp: float = (sin(phase) * 0.48 + sin(phase * 1.5) * 0.18) * chirp_env
		samples[i] = clampf(thump + chirp, -1.0, 1.0)
	return _make_wav(samples)


func _build_dry_fire_wav() -> AudioStreamWAV:
	var duration: float = 0.065
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = exp(-t * 28.0) * clampf(t * 90.0, 0.0, 1.0)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		var snap: float = (raw - prev) * 0.72 + sin(TAU * 1450.0 * (float(i) / float(MIX_RATE))) * 0.38
		prev = lerpf(prev, raw, 0.45)
		samples[i] = clampf(snap * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_slide_wav() -> AudioStreamWAV:
	var duration: float = 0.26
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	var prev2: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var env: float = sin(t * PI) * pow(1.0 - t, 0.65)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.32)
		prev2 = lerpf(prev2, prev, 0.14)
		var band: float = (prev - prev2 * 0.72) * 1.9
		samples[i] = clampf(band * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_geyser_wav() -> AudioStreamWAV:
	var duration: float = 0.34
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(160.0, 720.0, pow(t, 0.72))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = sin(t * PI) * clampf(t * 20.0, 0.0, 1.0)
		var tone: float = sin(phase) * 0.56 + sin(phase * 1.5) * 0.24
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.24)
		samples[i] = clampf((tone + prev * 0.65) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_slam_wav() -> AudioStreamWAV:
	var duration: float = 0.38
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(190.0, 34.0, pow(t, 0.40))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.45) * clampf(t * 50.0, 0.0, 1.0)
		var sub: float = sin(phase) * 0.85
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.28)
		samples[i] = clampf((sub + prev * 0.95) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_grapple_wav() -> AudioStreamWAV:
	var duration: float = 0.14
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(620.0, 1480.0, t)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.55) * clampf(t * 45.0, 0.0, 1.0)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		var zip_noise: float = (raw - prev) * 0.42
		prev = lerpf(prev, raw, 0.40)
		samples[i] = clampf((sin(phase) * 0.56 + zip_noise) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_mantle_wav() -> AudioStreamWAV:
	var duration: float = 0.30
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		# Phase 1: glove thud grabbing roof edge; Phase 2: muffled exo pull-up rustle.
		var grab_env: float = exp(-pow((t - 0.10) * 24.0, 2.0))
		var pull_env: float = sin(clampf((t - 0.18) / 0.78, 0.0, 1.0) * PI) * 0.65
		var thud: float = sin(TAU * lerpf(185.0, 92.0, t) * (float(i) / float(MIX_RATE))) * 0.72 * grab_env
		var raw: float = _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.28)
		samples[i] = clampf(thud + prev * (0.45 * grab_env + 0.58 * pull_env), -1.0, 1.0)
	return _make_wav(samples)


func _build_shield_break_wav() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(1180.0, 190.0, pow(t, 0.65))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.45) * clampf(t * 90.0, 0.0, 1.0)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		var crackle: float = (raw - prev) * 0.65
		prev = lerpf(prev, raw, 0.45)
		samples[i] = clampf((sin(phase) * 0.58 + crackle) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_shield_recharge_wav() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase_r: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(420.0, 960.0, t * t)
		phase_r += TAU * freq / float(MIX_RATE)
		var env: float = sin(t * PI) * 0.62
		samples[i] = clampf((sin(phase_r) * 0.72 + sin(phase_r * 1.5) * 0.24) * env, -1.0, 1.0)
	return _make_wav(samples)


func _build_player_dissolve_wav() -> AudioStreamWAV:
	var duration: float = 0.46
	var count: int = int(duration * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var prev: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var quant_t: float = floorf(t * 22.0) / 22.0
		var freq: float = lerpf(780.0, 165.0, pow(quant_t, 0.72))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - t, 1.35) * clampf(t * 65.0, 0.0, 1.0)
		var grain: float = 0.65 + 0.35 * sin(TAU * 28.0 * t * duration)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		var sparkle: float = (raw - prev) * 0.38
		prev = lerpf(prev, raw, 0.52)
		var tone: float = sin(phase) * 0.44 + sin(phase * 2.02) * 0.16
		var sig: float = (tone * grain + sparkle) * env * 0.58
		samples[i] = clampf(sig, -1.0, 1.0)
	return _make_wav(samples)
