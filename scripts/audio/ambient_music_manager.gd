extends Node

const BUS_NAME: String = "Music"
const BED_RATE: int = 16000
const PAD_RATE: int = 16000
const NOTE_RATE: int = 22050
const BED_DURATION: float = 6.0
const PAD_DURATION: float = 8.2
const PAD_INTERVAL: float = 6.2
const NOTE_DURATION: float = 2.2
const SHIMMER_DURATION: float = 4.2

# Driving 128 BPM Arena Synthwave / Electro-Breakbeat Gameplay Grid (sample-locked at 24000 Hz).
const GP_RATE: int = 24000
const GP_BPM: float = 128.0
const GP_BAR_FRAMES: int = 45000       # 1.875 s (4 beats at 128 BPM)
const GP_TWO_BAR_FRAMES: int = 90000   # 3.75 s (8 beats)
const GP_FOUR_BAR_FRAMES: int = 180000 # 7.50 s (16 beats)
const GP_BEAT_SEC: float = 0.46875
const GP_STEP16_SEC: float = 0.1171875

# Solar Overdrive (Day): Dm -> Bb -> F -> C
const GP_DAY_BASS: Array[float] = [73.42, 58.27, 87.31, 65.41]
const GP_DAY_ARP: Array = [
	[146.83, 174.61, 220.00, 293.66],
	[116.54, 146.83, 174.61, 220.00],
	[174.61, 220.00, 261.63, 349.23],
	[130.81, 196.00, 261.63, 329.63],
]
const GP_DAY_LEAD: Array = [
	[293.66, 349.23, 440.00, 392.00],
	[349.23, 329.63, 293.66, 261.63],
	[349.23, 440.00, 523.25, 440.00],
	[392.00, 329.63, 293.66, 261.63],
]

# Lunar Cyber-Drive (Night): Dm -> Gm -> Bb -> A
const GP_NIGHT_BASS: Array[float] = [73.42, 49.00, 58.27, 55.00]
const GP_NIGHT_ARP: Array = [
	[146.83, 174.61, 220.00, 261.63],
	[146.83, 196.00, 233.08, 293.66],
	[116.54, 174.61, 220.00, 261.63],
	[110.00, 164.81, 220.00, 277.18],
]
const GP_NIGHT_LEAD: Array = [
	[293.66, 440.00, 392.00, 349.23],
	[233.08, 293.66, 349.23, 392.00],
	[349.23, 293.66, 261.63, 293.66],
	[329.63, 277.18, 220.00, 277.18],
]

const DAY_CHORDS: Array = [
	[87.31, 130.81, 220.00, 329.63, 392.00],  # Fmaj9
	[130.81, 196.00, 246.94, 293.66, 329.63], # Cmaj9
	[146.83, 220.00, 261.63, 329.63, 349.23], # Dm9
	[116.54, 174.61, 220.00, 293.66, 349.23], # Bbmaj7
]

const NIGHT_CHORDS: Array = [
	[73.42, 110.00, 174.61, 261.63, 329.63],  # Dm9
	[116.54, 174.61, 220.00, 261.63, 293.66], # Bbmaj9
	[87.31, 130.81, 220.00, 329.63],          # Fmaj7
	[110.00, 164.81, 196.00, 261.63, 329.63], # Am7add11
]

const SCALE_NOTES: Array[float] = [
	146.83, 174.61, 196.00, 220.00, 261.63,
	293.66, 349.23, 392.00, 440.00, 523.25,
]

const DAY_MOTIFS: Array = [
	[1, 3, 4, 6],
	[4, 5, 3],
	[3, 4, 7, 6],
	[1, 4, 3],
	[6, 5, 4, 3],
	[2, 4, 5],
]

const NIGHT_MOTIFS: Array = [
	[0, 3, 5, 4],
	[3, 4, 1, 0],
	[5, 4, 3],
	[0, 1, 3, 4],
	[4, 3, 1],
	[3, 7, 6, 4],
]

var _music_bus_idx: int = -1
var _lpf_effect: AudioEffectLowPassFilter = null
var _reverb_effect: AudioEffectReverb = null

var _bed_day_player: AudioStreamPlayer = null
var _bed_night_player: AudioStreamPlayer = null
var _pad_players: Array[AudioStreamPlayer] = []
var _note_players: Array[AudioStreamPlayer] = []
var _shimmer_player: AudioStreamPlayer = null

var _gp_drums_player: AudioStreamPlayer = null
var _gp_bass_arp_player: AudioStreamPlayer = null
var _gp_lead_player: AudioStreamPlayer = null
var _gp_drums_stream: AudioStreamWAV = null
var _gp_bass_cache: Dictionary = {}
var _gp_lead_cache: Dictionary = {}
var _gp_loaded_night: int = -1
var _in_gameplay: bool = false
var _gameplay_blend: float = 0.0
var _gp_section_timer: float = 0.0
var _gp_section_idx: int = 0
var _gp_lead_db: float = -16.5

var _bed_day_stream: AudioStreamWAV = null
var _bed_night_stream: AudioStreamWAV = null
var _bed_day_seam: float = 0.0
var _bed_night_seam: float = 0.0
var _chord_cache: Dictionary = {}
var _note_streams: Array[AudioStreamWAV] = []
var _shimmer_day_stream: AudioStreamWAV = null
var _shimmer_night_stream: AudioStreamWAV = null

var _is_night_target: bool = false
var _night_blend: float = 0.0
var _map_poll_timer: float = 0.0
var _pad_timer: float = 0.4
var _pad_idx: int = 0
var _active_pad_slot: int = 0
var _motif_timer: float = 2.6
var _motif_notes: Array = []
var _motif_pos: int = 0
var _note_slot: int = 0
var _shimmer_timer: float = 9.5
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_music_bus()
	_create_players()
	_build_beds()
	_build_notes()
	_build_shimmers()

	var start_map: int = _query_active_map()
	_is_night_target = (start_map == 1)
	_night_blend = 1.0 if _is_night_target else 0.0

	_bed_day_player.stream = _bed_day_stream
	_bed_night_player.stream = _bed_night_stream
	_apply_bed_volumes()
	_bed_day_player.play()
	_bed_night_player.play()

	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.call("apply_audio")

	# Start first gentle chord right away so the atmosphere is alive from the first second.
	_trigger_next_chord()
	_pad_timer = PAD_INTERVAL


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.25)

	_map_poll_timer -= dt
	if _map_poll_timer <= 0.0:
		_map_poll_timer = 0.35
		_is_night_target = (_query_active_map() == 1)

	var target_blend: float = 1.0 if _is_night_target else 0.0
	_night_blend = lerpf(_night_blend, target_blend, clampf(dt * 0.85, 0.0, 1.0))

	var gp_target: float = 1.0 if _in_gameplay else 0.0
	_gameplay_blend = lerpf(_gameplay_blend, gp_target, clampf(dt * 1.8, 0.0, 1.0))
	_apply_bed_volumes()

	if _in_gameplay and _gp_loaded_night != (1 if _is_night_target else 0):
		_sync_gameplay_streams(true)

	# Fade active menu pads/notes cleanly when crossing into gameplay drive.
	if _gameplay_blend > 0.05:
		var menu_att: float = lerpf(0.0, -28.0, _gameplay_blend)
		for pp: AudioStreamPlayer in _pad_players:
			if pp.playing:
				pp.volume_db = -14.5 + menu_att

	# Drive gameplay stems & dynamic 4-bar section arrangement.
	if _gp_drums_player != null and _gp_bass_arp_player != null and _gp_lead_player != null:
		if _gameplay_blend > 0.01:
			if not _gp_drums_player.playing:
				_sync_gameplay_streams(true)
			_gp_section_timer += dt
			if _gp_section_timer >= 7.50:
				_gp_section_timer -= 7.50
				_gp_section_idx = (_gp_section_idx + 1) % 4
			var lead_target_db: float = -16.5
			match _gp_section_idx:
				1:
					lead_target_db = -13.2
				2:
					lead_target_db = -23.0
				3:
					lead_target_db = -13.0
			_gp_lead_db = lerpf(_gp_lead_db, lead_target_db, clampf(dt * 2.4, 0.0, 1.0))
			_gp_drums_player.volume_db = lerpf(-38.0, -11.5, _gameplay_blend)
			_gp_bass_arp_player.volume_db = lerpf(-38.0, -12.0, _gameplay_blend)
			_gp_lead_player.volume_db = lerpf(-38.0, _gp_lead_db, _gameplay_blend)
		elif _gp_drums_player.playing:
			_gp_drums_player.stop()
			_gp_bass_arp_player.stop()
			_gp_lead_player.stop()

	if _lpf_effect != null:
		var paused_now: bool = (get_tree() != null and get_tree().paused)
		var target_cutoff: float = 1350.0 if paused_now else (
			(3450.0 if _is_night_target else 3800.0) if _in_gameplay else (2150.0 if _is_night_target else 2500.0)
		)
		_lpf_effect.cutoff_hz = lerpf(_lpf_effect.cutoff_hz, target_cutoff, clampf(dt * 3.0, 0.0, 1.0))

	if _reverb_effect != null:
		var target_wet: float = 0.16 if _in_gameplay else 0.40
		var target_dry: float = 0.90 if _in_gameplay else 0.72
		_reverb_effect.wet = lerpf(_reverb_effect.wet, target_wet, clampf(dt * 2.5, 0.0, 1.0))
		_reverb_effect.dry = lerpf(_reverb_effect.dry, target_dry, clampf(dt * 2.5, 0.0, 1.0))

	if _gameplay_blend < 0.35:
		_pad_timer -= dt
		if _pad_timer <= 0.0:
			_trigger_next_chord()
			_pad_timer = PAD_INTERVAL

		_motif_timer -= dt
		if _motif_timer <= 0.0:
			_step_motif()

		_shimmer_timer -= dt
		if _shimmer_timer <= 0.0:
			_trigger_shimmer()
			_shimmer_timer = _rng.randf_range(14.0, 20.0)


func set_map_mood(map_index: int) -> void:
	var new_night: bool = (clampi(map_index, 0, 1) == 1)
	if new_night != _is_night_target:
		_is_night_target = new_night
		_motif_notes.clear()
		_motif_pos = 0
		_pad_timer = minf(_pad_timer, 1.2)
		if _in_gameplay:
			_sync_gameplay_streams(true)


func set_gameplay_active(active: bool) -> void:
	_in_gameplay = active
	if active:
		_gp_section_timer = 0.0
		_gp_section_idx = 0
		_gp_lead_db = -16.5
		_sync_gameplay_streams(false)


func is_gameplay_track_active() -> bool:
	return _in_gameplay and _gp_drums_player != null and _gp_drums_player.playing


func get_gameplay_stem_peaks() -> Dictionary:
	_ensure_gameplay_streams(_is_night_target)
	return {
		"drums": _wav_peak_stereo(_gp_drums_stream),
		"bass_day": _wav_peak_stereo(_get_gp_bass_stream(false)),
		"bass_night": _wav_peak_stereo(_get_gp_bass_stream(true)),
		"lead_day": _wav_peak_stereo(_get_gp_lead_stream(false)),
		"lead_night": _wav_peak_stereo(_get_gp_lead_stream(true)),
		"drums_frames": _gp_drums_stream.loop_end if _gp_drums_stream != null else 0,
		"bass_frames": (_gp_bass_cache.get(false) as AudioStreamWAV).loop_end if _gp_bass_cache.has(false) else 0,
		"lead_frames": (_gp_lead_cache.get(false) as AudioStreamWAV).loop_end if _gp_lead_cache.has(false) else 0,
	}


func get_current_map_mood() -> int:
	return 1 if _is_night_target else 0


func is_playing_ambient() -> bool:
	return _bed_day_player != null and _bed_night_player != null and (_bed_day_player.playing or _bed_night_player.playing)


func get_music_bus_index() -> int:
	return _music_bus_idx


func get_bed_seam_delta(is_night: bool) -> float:
	return _bed_night_seam if is_night else _bed_day_seam


func _query_active_map() -> int:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("get_active_map_index"):
		return clampi(int(nm.call("get_active_map_index")), 0, 1)
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		return clampi(int(gs.get("selected_map_index")), 0, 1)
	return 0


func _setup_music_bus() -> void:
	_music_bus_idx = AudioServer.get_bus_index(BUS_NAME)
	if _music_bus_idx < 0:
		AudioServer.add_bus()
		_music_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_music_bus_idx, BUS_NAME)
		AudioServer.set_bus_send(_music_bus_idx, "Master")

	var eff_count: int = AudioServer.get_bus_effect_count(_music_bus_idx)
	for i: int in range(eff_count):
		var ex: AudioEffect = AudioServer.get_bus_effect(_music_bus_idx, i)
		if ex is AudioEffectLowPassFilter:
			_lpf_effect = ex as AudioEffectLowPassFilter
		elif ex is AudioEffectReverb:
			_reverb_effect = ex as AudioEffectReverb

	if eff_count == 0:
		_lpf_effect = AudioEffectLowPassFilter.new()
		_lpf_effect.cutoff_hz = 2500.0
		_lpf_effect.resonance = 0.24
		_lpf_effect.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(_music_bus_idx, _lpf_effect)

		var chorus: AudioEffectChorus = AudioEffectChorus.new()
		chorus.voice_count = 2
		chorus.dry = 0.86
		chorus.wet = 0.26
		chorus.set_voice_rate_hz(0, 0.32)
		chorus.set_voice_depth_ms(0, 2.1)
		chorus.set_voice_rate_hz(1, 0.48)
		chorus.set_voice_depth_ms(1, 2.7)
		AudioServer.add_bus_effect(_music_bus_idx, chorus)

		_reverb_effect = AudioEffectReverb.new()
		_reverb_effect.room_size = 0.84
		_reverb_effect.damping = 0.74
		_reverb_effect.spread = 0.92
		_reverb_effect.hipass = 0.16
		_reverb_effect.wet = 0.40
		_reverb_effect.dry = 0.72
		AudioServer.add_bus_effect(_music_bus_idx, _reverb_effect)


func _create_players() -> void:
	_bed_day_player = _make_player("BedDay")
	_bed_night_player = _make_player("BedNight")
	for i: int in range(2):
		_pad_players.append(_make_player("Pad_%d" % i))
	for i: int in range(4):
		_note_players.append(_make_player("Note_%d" % i))
	_shimmer_player = _make_player("Shimmer")
	_gp_drums_player = _make_player("GP_Drums")
	_gp_bass_arp_player = _make_player("GP_BassArp")
	_gp_lead_player = _make_player("GP_Lead")


func _make_player(p_name: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.name = p_name
	p.bus = BUS_NAME
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	return p


func _apply_bed_volumes() -> void:
	var bed_scale: float = clampf(1.0 - _gameplay_blend * 0.88, 0.12, 1.0)
	var day_w: float = clampf(1.0 - _night_blend, 0.0, 1.0) * bed_scale
	var night_w: float = clampf(_night_blend, 0.0, 1.0) * bed_scale
	_bed_day_player.volume_db = -60.0 if day_w < 0.01 else lerpf(-34.0, -18.5, day_w)
	_bed_night_player.volume_db = -60.0 if night_w < 0.01 else lerpf(-34.0, -18.5, night_w)


func _build_beds() -> void:
	var day_res: Dictionary = _synth_bed([524.0 / BED_DURATION, 785.0 / BED_DURATION, 1320.0 / BED_DURATION], 380.0, 1101)
	_bed_day_stream = day_res["stream"] as AudioStreamWAV
	_bed_day_seam = float(day_res["seam"])

	var night_res: Dictionary = _synth_bed([440.0 / BED_DURATION, 660.0 / BED_DURATION, 1048.0 / BED_DURATION], 300.0, 2207)
	_bed_night_stream = night_res["stream"] as AudioStreamWAV
	_bed_night_seam = float(night_res["seam"])


func _synth_bed(freqs: Array[float], noise_cutoff_hz: float, seed_val: int) -> Dictionary:
	var n_frames: int = int(BED_DURATION * float(BED_RATE))
	var xf_frames: int = int(BED_RATE)
	var total_frames: int = n_frames + xf_frames

	var lr_raw: PackedFloat32Array = PackedFloat32Array()
	var rr_raw: PackedFloat32Array = PackedFloat32Array()
	lr_raw.resize(total_frames)
	rr_raw.resize(total_frames)

	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = seed_val
	var alpha: float = clampf(TAU * noise_cutoff_hz / float(BED_RATE), 0.02, 0.45)
	var l1: float = 0.0
	var l2: float = 0.0
	var r1: float = 0.0
	var r2: float = 0.0
	var inv_rate: float = 1.0 / float(BED_RATE)

	for i: int in range(total_frames):
		var t: float = float(i) * inv_rate
		l1 += (local_rng.randf_range(-1.0, 1.0) - l1) * alpha
		l2 += (l1 - l2) * alpha
		r1 += (local_rng.randf_range(-1.0, 1.0) - r1) * alpha
		r2 += (r1 - r2) * alpha

		var breeze_l: float = l2 * 0.24
		var breeze_r: float = r2 * 0.24
		var lfo: float = 0.78 + 0.22 * cos(TAU * t / BED_DURATION)
		var drone_l: float = 0.0
		var drone_r: float = 0.0
		for fi: int in range(freqs.size()):
			var f: float = freqs[fi]
			var w: float = 0.20 if fi == 0 else (0.14 if fi == 1 else 0.08)
			drone_l += sin(TAU * f * t + float(fi) * 0.41) * w
			drone_r += sin(TAU * f * t + float(fi) * 0.41 + 0.35) * w
		lr_raw[i] = drone_l * lfo + breeze_l
		rr_raw[i] = drone_r * lfo + breeze_r

	# Cosine-crossfade the tail (n_frames..n_frames+xf_frames) into the head (0..xf_frames) for a zero-click loop.
	var data: PackedByteArray = PackedByteArray()
	data.resize(n_frames * 4)
	var first_l: float = 0.0
	var first_r: float = 0.0
	var last_l: float = 0.0
	var last_r: float = 0.0
	var prev_last_l: float = 0.0
	var prev_last_r: float = 0.0
	for i: int in range(n_frames):
		var sl: float = lr_raw[i]
		var sr: float = rr_raw[i]
		if i < xf_frames:
			var frac: float = float(i) / float(xf_frames)
			var w_head: float = 0.5 - 0.5 * cos(PI * frac)
			var w_tail: float = 1.0 - w_head
			sl = lr_raw[i] * w_head + lr_raw[n_frames + i] * w_tail
			sr = rr_raw[i] * w_head + rr_raw[n_frames + i] * w_tail
		sl = clampf(sl, -0.82, 0.82)
		sr = clampf(sr, -0.82, 0.82)
		if i == 0:
			first_l = sl
			first_r = sr
		elif i == n_frames - 2:
			prev_last_l = sl
			prev_last_r = sr
		elif i == n_frames - 1:
			last_l = sl
			last_r = sr
		data.encode_s16(i * 4, int(sl * 32767.0))
		data.encode_s16(i * 4 + 2, int(sr * 32767.0))

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = BED_RATE
	wav.stereo = true
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n_frames
	# Measure true slope discontinuity across the loop boundary (0.0 = mathematically seamless wave).
	var seam_l: float = absf((first_l - last_l) - (last_l - prev_last_l))
	var seam_r: float = absf((first_r - last_r) - (last_r - prev_last_r))
	var seam: float = maxf(seam_l, seam_r)
	return {"stream": wav, "seam": seam}


func _get_chord_stream(is_night: bool, idx: int) -> AudioStreamWAV:
	var key: String = "%s_%d" % ["n" if is_night else "d", idx]
	if _chord_cache.has(key):
		return _chord_cache[key] as AudioStreamWAV

	var chords: Array = NIGHT_CHORDS if is_night else DAY_CHORDS
	var freqs: Array = chords[idx % chords.size()] as Array
	var n_frames: int = int(PAD_DURATION * float(PAD_RATE))
	var fade_in: float = 2.2
	var fade_out: float = 3.0
	var data: PackedByteArray = PackedByteArray()
	data.resize(n_frames * 4)
	var inv_rate: float = 1.0 / float(PAD_RATE)
	var inv_n: float = 0.72 / float(maxi(freqs.size(), 1))

	for i: int in range(n_frames):
		var t: float = float(i) * inv_rate
		var env: float = 1.0
		if t < fade_in:
			env = 0.5 - 0.5 * cos(PI * t / fade_in)
		elif t > PAD_DURATION - fade_out:
			var u: float = clampf((t - (PAD_DURATION - fade_out)) / fade_out, 0.0, 1.0)
			env = 0.5 + 0.5 * cos(PI * u)
		var sl: float = 0.0
		var sr: float = 0.0
		for fi: int in range(freqs.size()):
			var f: float = float(freqs[fi])
			var p_l: float = TAU * (f - 0.32) * t + float(fi) * 0.73
			var p_r: float = TAU * (f + 0.32) * t + float(fi) * 1.19
			sl += sin(p_l) + 0.22 * sin(p_l * 2.0) + 0.06 * sin(p_l * 3.0)
			sr += sin(p_r) + 0.22 * sin(p_r * 2.0) + 0.06 * sin(p_r * 3.0)
		sl = clampf(sl * inv_n * env, -0.82, 0.82)
		sr = clampf(sr * inv_n * env, -0.82, 0.82)
		data.encode_s16(i * 4, int(sl * 32767.0))
		data.encode_s16(i * 4 + 2, int(sr * 32767.0))

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = PAD_RATE
	wav.stereo = true
	wav.data = data
	_chord_cache[key] = wav
	return wav


func _build_notes() -> void:
	_note_streams.clear()
	var n_frames: int = int(NOTE_DURATION * float(NOTE_RATE))
	var attack_s: float = 0.022
	var tail_s: float = 0.25
	var inv_rate: float = 1.0 / float(NOTE_RATE)

	for freq: float in SCALE_NOTES:
		var data: PackedByteArray = PackedByteArray()
		data.resize(n_frames * 2)
		for i: int in range(n_frames):
			var t: float = float(i) * inv_rate
			var atk: float = 1.0
			if t < attack_s:
				atk = 0.5 - 0.5 * cos(PI * t / attack_s)
			var tail: float = 1.0
			if t > NOTE_DURATION - tail_s:
				var u: float = clampf((t - (NOTE_DURATION - tail_s)) / tail_s, 0.0, 1.0)
				tail = 0.5 + 0.5 * cos(PI * u)
			var body: float = sin(TAU * freq * t) * exp(-t * 1.45)
			body += 0.24 * sin(TAU * freq * 2.0 * t) * exp(-t * 4.8)
			body += 0.05 * sin(TAU * freq * 3.0 * t) * exp(-t * 9.5)
			var s: float = clampf(body * atk * tail * 0.62, -0.82, 0.82)
			data.encode_s16(i * 2, int(s * 32767.0))

		var wav: AudioStreamWAV = AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = NOTE_RATE
		wav.stereo = false
		wav.data = data
		_note_streams.append(wav)


func _build_shimmers() -> void:
	_shimmer_day_stream = _synth_shimmer(261.63, 392.00)
	_shimmer_night_stream = _synth_shimmer(220.00, 329.63)


func _synth_shimmer(f1: float, f2: float) -> AudioStreamWAV:
	var n_frames: int = int(SHIMMER_DURATION * float(PAD_RATE))
	var data: PackedByteArray = PackedByteArray()
	data.resize(n_frames * 4)
	var inv_rate: float = 1.0 / float(PAD_RATE)
	for i: int in range(n_frames):
		var t: float = float(i) * inv_rate
		var env: float = 0.5 - 0.5 * cos(TAU * t / SHIMMER_DURATION)
		var sl: float = (sin(TAU * (f1 - 0.2) * t) + 0.72 * sin(TAU * (f2 + 0.25) * t)) * 0.28 * env
		var sr: float = (sin(TAU * (f1 + 0.2) * t) + 0.72 * sin(TAU * (f2 - 0.25) * t)) * 0.28 * env
		data.encode_s16(i * 4, int(clampf(sl, -0.82, 0.82) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(sr, -0.82, 0.82) * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = PAD_RATE
	wav.stereo = true
	wav.data = data
	return wav


func _trigger_next_chord() -> void:
	if _pad_players.is_empty():
		return
	var stream: AudioStreamWAV = _get_chord_stream(_is_night_target, _pad_idx)
	_pad_idx = (_pad_idx + 1) % 4
	var p: AudioStreamPlayer = _pad_players[_active_pad_slot]
	_active_pad_slot = (_active_pad_slot + 1) % _pad_players.size()
	p.stream = stream
	p.volume_db = -14.5
	p.play()


func _step_motif() -> void:
	if _note_streams.is_empty() or _note_players.is_empty():
		_motif_timer = 4.0
		return
	if _motif_pos >= _motif_notes.size():
		var bank: Array = NIGHT_MOTIFS if _is_night_target else DAY_MOTIFS
		_motif_notes = bank[_rng.randi_range(0, bank.size() - 1)] as Array
		_motif_pos = 0
		_motif_timer = _rng.randf_range(4.0, 6.8)
		return
	var note_idx: int = clampi(int(_motif_notes[_motif_pos]), 0, _note_streams.size() - 1)
	_motif_pos += 1
	var p: AudioStreamPlayer = _note_players[_note_slot]
	_note_slot = (_note_slot + 1) % _note_players.size()
	p.stream = _note_streams[note_idx]
	var top_trim: float = -3.0 if note_idx == _note_streams.size() - 1 else 0.0
	p.volume_db = _rng.randf_range(-19.0, -16.0) + top_trim
	p.pitch_scale = _rng.randf_range(0.996, 1.004)
	p.play()
	if _motif_pos >= _motif_notes.size():
		_motif_timer = _rng.randf_range(4.0, 6.8)
	else:
		_motif_timer = _rng.randf_range(0.68, 1.22)


func _trigger_shimmer() -> void:
	if _shimmer_player == null:
		return
	_shimmer_player.stream = _shimmer_night_stream if _is_night_target else _shimmer_day_stream
	_shimmer_player.volume_db = -21.5
	_shimmer_player.play()


func _sync_gameplay_streams(force_restart: bool) -> void:
	var night_flag: int = 1 if _is_night_target else 0
	_ensure_gameplay_streams(_is_night_target)
	if _gp_drums_player == null or _gp_bass_arp_player == null or _gp_lead_player == null:
		return
	var need_restart: bool = force_restart or (_gp_loaded_night != night_flag) or (not _gp_drums_player.playing)
	if not need_restart:
		return
	_gp_loaded_night = night_flag
	_gp_drums_player.stream = _gp_drums_stream
	_gp_bass_arp_player.stream = _get_gp_bass_stream(_is_night_target)
	_gp_lead_player.stream = _get_gp_lead_stream(_is_night_target)
	var init_db: float = lerpf(-38.0, -12.0, _gameplay_blend)
	_gp_drums_player.volume_db = init_db
	_gp_bass_arp_player.volume_db = init_db
	_gp_lead_player.volume_db = lerpf(-38.0, _gp_lead_db, _gameplay_blend)
	_gp_drums_player.play(0.0)
	_gp_bass_arp_player.play(0.0)
	_gp_lead_player.play(0.0)


func _ensure_gameplay_streams(is_night: bool) -> void:
	if _gp_drums_stream == null:
		_gp_drums_stream = _synth_gp_drums()
	_get_gp_bass_stream(is_night)
	_get_gp_lead_stream(is_night)


func _synth_gp_drums() -> AudioStreamWAV:
	var n: int = GP_TWO_BAR_FRAMES
	var buf_l: PackedFloat32Array = PackedFloat32Array()
	var buf_r: PackedFloat32Array = PackedFloat32Array()
	buf_l.resize(n)
	buf_r.resize(n)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 12801
	var inv_r: float = 1.0 / float(GP_RATE)

	# Kick on every beat (0,4,8,12,16,20,24,28) + syncopated drive kicks (14, 30).
	var kick_steps: Array = [[0, 1.0], [4, 0.96], [8, 1.0], [12, 0.96], [14, 0.56], [16, 1.0], [20, 0.96], [24, 1.0], [28, 0.96], [30, 0.68]]
	for kd: Array in kick_steps:
		var start_i: int = int(round(float(kd[0]) * float(GP_RATE) * GP_STEP16_SEC))
		var vel: float = float(kd[1])
		var len_i: int = int(0.30 * float(GP_RATE))
		var phase: float = 0.0
		for j: int in range(len_i):
			var u: float = float(j) * inv_r
			var freq: float = 47.0 + 95.0 * exp(-u * 26.0)
			phase += TAU * freq * inv_r
			var atk: float = minf(u / 0.003, 1.0)
			var env: float = exp(-u * 10.5) * atk
			var body: float = sin(phase) * 0.78 + sin(TAU * 190.0 * u) * exp(-u * 14.0) * 0.22
			var s: float = body * env * vel * 0.78
			var idx: int = (start_i + j) % n
			buf_l[idx] += s
			buf_r[idx] += s

	# Warm electronic snare on backbeats (4, 12, 20, 28) + fill ghost snare (31).
	var snare_steps: Array = [[4, 0.92], [12, 0.92], [20, 0.92], [28, 0.95], [31, 0.38]]
	for sd: Array in snare_steps:
		var start_i: int = int(round(float(sd[0]) * float(GP_RATE) * GP_STEP16_SEC))
		var vel: float = float(sd[1])
		var len_i: int = int(0.22 * float(GP_RATE))
		var lp: float = 0.0
		var hp_ref: float = 0.0
		for j: int in range(len_i):
			var u: float = float(j) * inv_r
			var n_raw: float = local_rng.randf_range(-1.0, 1.0)
			lp += (n_raw - lp) * 0.48
			hp_ref += (lp - hp_ref) * 0.14
			var band: float = lp - hp_ref
			var atk: float = minf(u / 0.0025, 1.0)
			var f_body: float = 135.0 + 60.0 * exp(-u * 28.0)
			var tone: float = sin(TAU * f_body * u) * exp(-u * 19.0) * 0.42
			var snap: float = band * exp(-u * 15.0) * 0.95
			var s: float = (tone + snap) * atk * vel * 0.56
			var idx: int = (start_i + j) % n
			buf_l[idx] += s * 0.98
			buf_r[idx] += s * 1.02

	# Grooving 16th-note brushed hats with off-beat open hat shimmer & stereo width.
	var hat_vels: Array[float] = [0.32, 0.18, 0.56, 0.22]
	for st: int in range(32):
		var start_i: int = int(round(float(st) * float(GP_RATE) * GP_STEP16_SEC))
		var vel: float = hat_vels[st % 4]
		var is_off: bool = (st % 4 == 2)
		var decay_k: float = 16.0 if is_off else 42.0
		var len_i: int = int((0.18 if is_off else 0.07) * float(GP_RATE))
		var lp_h: float = 0.0
		var hp_h: float = 0.0
		var pan_l: float = 0.85 if (st % 2 == 0) else 1.15
		var pan_r: float = 1.15 if (st % 2 == 0) else 0.85
		for j: int in range(len_i):
			var u: float = float(j) * inv_r
			var nr: float = local_rng.randf_range(-1.0, 1.0)
			lp_h += (nr - lp_h) * 0.68
			hp_h += (lp_h - hp_h) * 0.36
			var sh: float = (lp_h - hp_h) * exp(-u * decay_k) * minf(u / 0.002, 1.0) * vel * 0.34
			var idx: int = (start_i + j) % n
			buf_l[idx] += sh * pan_l
			buf_r[idx] += sh * pan_r

	return _pack_stereo_loop(buf_l, buf_r, GP_RATE, n)


func _get_gp_bass_stream(is_night: bool) -> AudioStreamWAV:
	if _gp_bass_cache.has(is_night):
		return _gp_bass_cache[is_night] as AudioStreamWAV
	var n: int = GP_FOUR_BAR_FRAMES
	var buf_l: PackedFloat32Array = PackedFloat32Array()
	var buf_r: PackedFloat32Array = PackedFloat32Array()
	buf_l.resize(n)
	buf_r.resize(n)
	var bass_roots: Array[float] = GP_NIGHT_BASS if is_night else GP_DAY_BASS
	var arps: Array = GP_NIGHT_ARP if is_night else GP_DAY_ARP
	var inv_r: float = 1.0 / float(GP_RATE)
	var oct_pat: Array[float] = [1.0, 1.0, 2.0, 1.0]

	var bass_phase: float = 0.0
	var arp_phase_l: float = 0.0
	var arp_phase_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * inv_r
		var bar: int = clampi(i / GP_BAR_FRAMES, 0, 3)
		var beat_u: float = fmod(t, GP_BEAT_SEC)
		var step_f: float = t / GP_STEP16_SEC
		var step_i: int = int(floor(step_f))
		var step_u: float = (step_f - float(step_i)) * GP_STEP16_SEC

		# Sidechain pump locked strictly to quarter-note kick drum.
		var sidechain: float = 1.0 - 0.76 * exp(-beat_u * 10.5)
		var step_env: float = minf(step_u / 0.004, 1.0) * minf((GP_STEP16_SEC - step_u) / 0.004, 1.0)
		var filt: float = exp(-step_u * 16.0)

		# Rolling 16th-note octave darksynth bass.
		var bf: float = bass_roots[bar] * oct_pat[step_i % 4]
		bass_phase += TAU * bf * inv_r
		var bass_s: float = (sin(bass_phase) + 0.45 * sin(bass_phase * 2.0) * filt + 0.22 * sin(bass_phase * 3.0) * filt * filt)
		bass_s *= step_env * sidechain * 0.40

		# Stereo ping-pong 16th-note synth arpeggiator.
		var chord_arp: Array = arps[bar] as Array
		var af: float = float(chord_arp[(step_i + bar) % chord_arp.size()])
		if step_i % 4 == 3:
			af *= 2.0
		arp_phase_l += TAU * (af - 0.40) * inv_r
		arp_phase_r += TAU * (af + 0.40) * inv_r
		var arp_env: float = exp(-step_u * 18.0) * minf(step_u / 0.003, 1.0) * sidechain
		var pan_t: float = 0.5 + 0.36 * sin(float(step_i) * 1.15)
		var arp_l: float = (sin(arp_phase_l) + 0.30 * sin(arp_phase_l * 2.0)) * arp_env * (1.0 - pan_t) * 0.36
		var arp_r: float = (sin(arp_phase_r) + 0.30 * sin(arp_phase_r * 2.0)) * arp_env * pan_t * 0.36

		buf_l[i] = bass_s + arp_l
		buf_r[i] = bass_s + arp_r

	var wav: AudioStreamWAV = _pack_stereo_loop(buf_l, buf_r, GP_RATE, n)
	_gp_bass_cache[is_night] = wav
	return wav


func _get_gp_lead_stream(is_night: bool) -> AudioStreamWAV:
	if _gp_lead_cache.has(is_night):
		return _gp_lead_cache[is_night] as AudioStreamWAV
	var n: int = GP_FOUR_BAR_FRAMES
	var buf_l: PackedFloat32Array = PackedFloat32Array()
	var buf_r: PackedFloat32Array = PackedFloat32Array()
	buf_l.resize(n)
	buf_r.resize(n)
	var leads: Array = GP_NIGHT_LEAD if is_night else GP_DAY_LEAD
	var inv_r: float = 1.0 / float(GP_RATE)
	var note_len: float = GP_BEAT_SEC

	var ph_l: float = 0.0
	var ph_r: float = 0.0
	for i: int in range(n):
		var t: float = float(i) * inv_r
		var bar: int = clampi(i / GP_BAR_FRAMES, 0, 3)
		var beat_in_bar: int = clampi(int(floor(fmod(t, GP_BEAT_SEC * 4.0) / note_len)), 0, 3)
		var note_u: float = fmod(t, note_len)
		var freq: float = float((leads[bar] as Array)[beat_in_bar])
		var vib: float = 1.0 + 0.004 * sin(TAU * 5.2 * t)
		ph_l += TAU * (freq * vib - 0.45) * inv_r
		ph_r += TAU * (freq * vib + 0.45) * inv_r
		var atk: float = 0.5 - 0.5 * cos(PI * minf(note_u / 0.018, 1.0))
		var rel: float = 1.0
		if note_u > note_len - 0.08:
			var u: float = clampf((note_u - (note_len - 0.08)) / 0.08, 0.0, 1.0)
			rel = 0.5 + 0.5 * cos(PI * u)
		var sidechain: float = 1.0 - 0.52 * exp(-note_u * 9.5)
		var env: float = atk * rel * sidechain * exp(-note_u * 1.15) * 0.44
		buf_l[i] = (sin(ph_l) + 0.24 * sin(ph_l * 2.0)) * env
		buf_r[i] = (sin(ph_r) + 0.24 * sin(ph_r * 2.0)) * env

	var wav: AudioStreamWAV = _pack_stereo_loop(buf_l, buf_r, GP_RATE, n)
	_gp_lead_cache[is_night] = wav
	return wav


func _pack_stereo_loop(buf_l: PackedFloat32Array, buf_r: PackedFloat32Array, mix_rate: int, n_frames: int) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(n_frames * 4)
	for i: int in range(n_frames):
		var sl: float = clampf(buf_l[i], -0.86, 0.86)
		var sr: float = clampf(buf_r[i], -0.86, 0.86)
		data.encode_s16(i * 4, int(sl * 32767.0))
		data.encode_s16(i * 4 + 2, int(sr * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = true
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n_frames
	return wav


func _wav_peak_stereo(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.is_empty():
		return 0.0
	var pk: float = 0.0
	var d: PackedByteArray = wav.data
	for i: int in range(0, d.size() - 1, 2):
		var v: float = absf(float(d.decode_s16(i)) / 32767.0)
		if v > pk:
			pk = v
	return pk
