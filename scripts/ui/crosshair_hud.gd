class_name CrosshairHUD
extends CanvasLayer

signal stop_pressed
signal resume_pressed
signal restart_pressed
signal main_menu_pressed
signal switch_team_pressed
signal new_match_pressed

@export var base_gap: float = 5.0
@export var recoil_gap_boost: float = 8.0
@export var line_length: float = 8.0
@export var line_thickness: float = 2.0

const OVERCHARGE_MAX_SEC: float = 8.0
const HP_BAR_WIDTH: float = 236.0
const GRAPPLE_MAX_COOLDOWN: float = 3.5

const HUD_CARD_BG_TOP: Color = Color(0.04, 0.08, 0.12, 0.84)
const HUD_CARD_BG_BOT: Color = Color(0.02, 0.04, 0.07, 0.90)
const HUD_CARD_BORDER: Color = Color(0.26, 0.88, 0.62, 0.56)
const HUD_CARD_ACCENT: Color = Color(0.28, 0.96, 0.68, 0.95)
const HUD_BAR_GREEN: Color = Color(0.22, 0.88, 0.48, 0.98)

const SCORE_BLUE_MAIN: Color = Color(0.20, 0.66, 1.0, 1.0)
const SCORE_BLUE_TEXT: Color = Color(0.36, 0.78, 1.0, 1.0)
const SCORE_RED_MAIN: Color = Color(1.0, 0.26, 0.24, 1.0)
const SCORE_RED_TEXT: Color = Color(1.0, 0.38, 0.34, 1.0)

var _current_gap: float = 5.0
var _target_gap: float = 5.0
var _last_drawn_gap: float = -1.0
var _last_drawn_ads: float = -1.0
var _last_drawn_w_idx: int = -1
var _last_drawn_grapple: bool = false
var _last_scope_visible: bool = false
var _ads_blend: float = 0.0
var _overcharge_glow: float = 0.0
var _damage_flash: float = 0.0
var _shield_break_flash: float = 0.0
var _hp_ratio: float = 1.0
var _hp_lag_ratio: float = 1.0
var _shield_ratio: float = 1.0
var _shield_lag_ratio: float = 1.0
var _last_hp_label_val: int = -999
var _last_shield_label_val: int = -999
var _last_hp_bar_px: float = -1.0
var _last_hp_lag_px: float = -1.0
var _last_shield_bar_px: float = -1.0
var _last_shield_lag_px: float = -1.0
var _gfx_mode_label: String = "Высокое GI"
var _hitmarker_timer: float = 0.0
var _hitmarker_is_crit: bool = false
var _hitmarker_is_kill: bool = false
var _ammo_cur: int = 24
var _ammo_max: int = 24
var _all_ammo_counts: Array[int] = [24, 36, 8, 4, 10, 4]
var _is_reloading: bool = false
var _reload_progress: float = 0.0
var _reload_rem_sec: float = 0.0
var _slot_ammo_empty: Array[bool] = [false, false, false, false, false, false]
var _slot_unlocked: Array[bool] = [true, true, true, false, false, false]
var _pickup_toast_panel: PanelContainer = null
var _pickup_toast_icon_rect: TextureRect = null
var _pickup_toast_lbl: Label = null
var _pickup_toast_timer: float = 0.0
var _score_val: int = 0
var _targets_val: int = 0
var _combo_val: int = 1
var _solo_kills_val: int = 0
var _solo_deaths_val: int = 0
var _mode_summary_text: String = ""
var _charge_ratio: float = 0.0
var _pulse_time: float = 0.0
var _scope_kick_pos: Vector2 = Vector2.ZERO
var _scope_kick_vel: Vector2 = Vector2.ZERO
var _scope_flare: float = 0.0
var _rng_hud: RandomNumberGenerator = RandomNumberGenerator.new()
var _fps_timer: float = 0.0
var _last_ammo_label_val: int = -999
var _last_ammo_color_state: int = -1
var _weapon_index: int = 0
var _weapon_total: int = 6

var _ui_root: Control = null
var _vignette_mat: ShaderMaterial = null
var _crosshair_root: Control = null
var _crosshair_accent: Control = null
var _sniper_scope: Control = null
var _dot_bg: ColorRect = null
var _dot: ColorRect = null
var _line_bgs: Array[ColorRect] = []
var _line_top: ColorRect = null
var _line_bottom: ColorRect = null
var _line_left: ColorRect = null
var _line_right: ColorRect = null
var _crit_marks: Array[ColorRect] = []

var _reload_root: Control = null
var _reload_fill: ColorRect = null
var _charge_fill: ColorRect = null
var _reload_hint_label: Label = null

var _stop_btn: Button = null
var _top_score_panel: PanelContainer = null
var _top_score_mat: ShaderMaterial = null
var _top_left_bar: ColorRect = null
var _top_right_bar: ColorRect = null
var _top_left_icon: TextureRect = null
var _top_right_icon: TextureRect = null
var _top_left_dot: ColorRect = null
var _top_right_dot: ColorRect = null
var _top_left_val_lbl: Label = null
var _top_right_val_lbl: Label = null
var _top_center_icon: TextureRect = null
var _top_center_lbl: Label = null
var _top_combo_pill: PanelContainer = null
var _top_combo_lbl: Label = null

var _telemetry_panel: PanelContainer = null
var _fps_dot: ColorRect = null
var _fps_label: Label = null

var _weapon_panel: PanelContainer = null
var _weapon_card_mat: ShaderMaterial = null
var _weapon_icon_rect: TextureRect = null
var _weapon_ammo_label: Label = null
var _weapon_ammo_inf_lbl: Label = null
var _weapon_ammo_fill: ColorRect = null

var _overcharge_panel: PanelContainer = null
var _overcharge_mat: ShaderMaterial = null
var _overcharge_label: Label = null
var _overcharge_fill: ColorRect = null

var _hp_panel: PanelContainer = null
var _hp_card_mat: ShaderMaterial = null
var _hp_val_label: Label = null
var _hp_lag_bar: ColorRect = null
var _hp_fill_bar: ColorRect = null

var _shield_panel: PanelContainer = null
var _shield_card_mat: ShaderMaterial = null
var _shield_val_label: Label = null
var _shield_lag_bar: ColorRect = null
var _shield_fill_bar: ColorRect = null

var _radar: SphericalRadar = null
var _grapple_panel: PanelContainer = null
var _grapple_mat: ShaderMaterial = null
var _grapple_label: Label = null
var _grapple_cd_fill: ColorRect = null
var _player_ref: PlayerController = null

var _pause_overlay: ColorRect = null
var _pause_main_card: PanelContainer = null
var _pause_controls_card: PanelContainer = null
var _pause_settings_panel: SettingsPanel = null
var _pause_restart_btn: Button = null
var _pause_switch_team_btn: Button = null
var _pause_ip_label: Label = null
var _gameover_overlay: ColorRect = null
var _gameover_stats: Label = null
var _victory_overlay: ColorRect = null
var _victory_card_mat: ShaderMaterial = null
var _victory_title: Label = null
var _victory_sub: Label = null
var _victory_timer_lbl: Label = null
var _victory_new_match_btn: Button = null
var _respawn_overlay: PanelContainer = null
var _respawn_title: Label = null
var _respawn_sub: Label = null
var _killfeed_vbox: VBoxContainer = null
var _killfeed_entries: Array[Dictionary] = []
var _scoreboard_card: PanelContainer = null
var _scoreboard_list: VBoxContainer = null
var _scoreboard_hdr_info: Label = null
var _shield_badge_panel: PanelContainer = null
var _shield_badge_label: Label = null
var _last_sb_roster: Dictionary = {}
var _last_sb_server: String = ""


class _CrosshairAccent extends Control:
	var hud: CrosshairHUD = null

	func _draw() -> void:
		if hud == null:
			return
		var grappling: bool = hud._player_ref != null and is_instance_valid(hud._player_ref) and hud._player_ref.is_grappling()
		var alpha: float = lerpf(0.72, 0.0, clampf(hud._ads_blend * 1.4, 0.0, 1.0))
		if grappling:
			alpha *= 0.22
		if alpha <= 0.02:
			return
		var w_idx: int = hud._weapon_index
		var col: Color = Color(0.88, 0.96, 1.0, alpha * 0.85)
		var g: float = hud._current_gap
		if w_idx == 2:
			# Shotgun pellet ring arcs (tighter to match +30% accuracy buff)
			var rad: float = maxf(g + 5.5, 12.0)
			for q: int in range(4):
				var a0: float = float(q) * PI * 0.5 + 0.36
				var a1: float = float(q + 1) * PI * 0.5 - 0.36
				draw_arc(Vector2.ZERO, rad, a0, a1, 10, Color(0.0, 0.0, 0.0, alpha * 0.45), 2.8, true)
				draw_arc(Vector2.ZERO, rad, a0, a1, 10, Color(1.0, 0.72, 0.28, alpha * 0.85), 1.4, true)
		elif w_idx == 3:
			# Grenade ballistic elevation ticks
			for i: int in range(1, 4):
				var y_off: float = 12.0 + float(i) * 8.0
				var half_w: float = 11.0 - float(i) * 2.0
				draw_line(Vector2(-half_w, y_off), Vector2(half_w, y_off), Color(0.0, 0.0, 0.0, alpha * 0.45), 2.6)
				draw_line(Vector2(-half_w, y_off), Vector2(half_w, y_off), Color(0.32, 1.0, 0.72, alpha * 0.85), 1.2)
		elif w_idx == 4 or w_idx == 5:
			# DMR / Railgun precision rangefinder brackets
			var b_col: Color = Color(0.55, 1.0, 0.45, alpha * 0.78) if w_idx == 4 else Color(0.88, 0.48, 1.0, alpha * 0.84)
			var bx: float = 18.0 + g * 0.5
			draw_polyline(PackedVector2Array([Vector2(-bx + 4.0, -9.0), Vector2(-bx, -9.0), Vector2(-bx, 9.0), Vector2(-bx + 4.0, 9.0)]), b_col, 1.3, true)
			draw_polyline(PackedVector2Array([Vector2(bx - 4.0, -9.0), Vector2(bx, -9.0), Vector2(bx, 9.0), Vector2(bx - 4.0, 9.0)]), b_col, 1.3, true)
		else:
			# Subtle sci-fi corner ticks for Carbine / SMG
			var r_dot: float = maxf(g + 12.0, 18.0)
			draw_circle(Vector2(-r_dot, 0.0), 1.2, col)
			draw_circle(Vector2(r_dot, 0.0), 1.2, col)


class _SniperScopeOverlay extends Control:
	var hud: CrosshairHUD = null

	func _draw() -> void:
		if hud == null:
			return
		var a: float = hud._get_sniper_scope_alpha()
		if a <= 0.01:
			return
		var vp: Vector2 = size
		var c: Vector2 = vp * 0.5
		var rad: float = minf(vp.x, vp.y) * 0.38 * (1.0 - clampf(hud._scope_flare, 0.0, 1.2) * 0.042)
		var ring_c: Vector2 = c + hud._scope_kick_pos * 0.65
		var ret_c: Vector2 = c + hud._scope_kick_pos * 0.18
		var gap_in: float = 7.0 + hud._scope_flare * 13.0
		var is_rail: bool = (hud._weapon_index == 5)
		var pri: Color = Color(0.88, 0.46, 1.0, a * 0.92) if is_rail else Color(0.42, 1.0, 0.62, a * 0.92)
		var dim_line: Color = Color(0.0, 0.0, 0.0, a * 0.55)

		# Subtle darkened outer bezel + crisp main optic ring (kicks on shot for eye-relief punch).
		var bezel_alpha: float = clampf(a * (0.34 + hud._scope_flare * 0.22), 0.0, 0.85)
		draw_arc(ring_c, rad + 42.0, 0.0, TAU, 72, Color(0.01, 0.03, 0.06, bezel_alpha), 84.0, true)
		draw_arc(ring_c, rad, 0.0, TAU, 72, dim_line, 2.6, true)
		draw_arc(ring_c, rad, 0.0, TAU, 72, Color(pri.r, pri.g, pri.b, a * 0.58), 1.3, true)

		# Precision stadia hairlines (open center window flares on shot).
		var outer: float = rad * 0.88
		var lines: Array[Array] = [
			[ret_c + Vector2(-outer, 0.0), ret_c + Vector2(-gap_in, 0.0)],
			[ret_c + Vector2(gap_in, 0.0), ret_c + Vector2(outer, 0.0)],
			[ret_c + Vector2(0.0, gap_in), ret_c + Vector2(0.0, outer)],
			[ret_c + Vector2(0.0, -rad * 0.45), ret_c + Vector2(0.0, -(gap_in + 7.0))],
		]
		for ln: Array in lines:
			var p0: Vector2 = ln[0] as Vector2
			var p1: Vector2 = ln[1] as Vector2
			draw_line(p0, p1, dim_line, 2.2, true)
			draw_line(p0, p1, pri, 1.1, true)

		# Rangefinder mil-ticks along left, right, and bottom stadia.
		for step: int in range(1, 5):
			var d: float = float(step) * 28.0 + hud._scope_flare * 6.0
			var half_tick: float = 6.5 if (step % 2 == 0) else 4.0
			draw_line(ret_c + Vector2(-d, -half_tick), ret_c + Vector2(-d, half_tick), dim_line, 2.0, true)
			draw_line(ret_c + Vector2(-d, -half_tick), ret_c + Vector2(-d, half_tick), pri, 1.0, true)
			draw_line(ret_c + Vector2(d, -half_tick), ret_c + Vector2(d, half_tick), dim_line, 2.0, true)
			draw_line(ret_c + Vector2(d, -half_tick), ret_c + Vector2(d, half_tick), pri, 1.0, true)
			draw_line(ret_c + Vector2(-half_tick, d), ret_c + Vector2(half_tick, d), dim_line, 2.0, true)
			draw_line(ret_c + Vector2(-half_tick, d), ret_c + Vector2(half_tick, d), pri, 1.0, true)

		# Crisp center dot.
		draw_circle(ret_c, 2.2, dim_line)
		draw_circle(ret_c, 1.3, Color(1.0, 0.98, 1.0, a * 0.95))

		# Dual symmetric Railgun charge arcs inside scope.
		if is_rail and hud._charge_ratio > 0.01:
			var span: float = (PI * 0.76) * clampf(hud._charge_ratio, 0.0, 1.0)
			var half_span: float = span * 0.5
			var arc_col: Color = Color(0.92, 0.52, 1.0, a * 0.96)
			draw_arc(ret_c, 38.0 + hud._scope_flare * 8.0, PI - half_span, PI + half_span, 20, arc_col, 2.6, true)
			draw_arc(ret_c, 38.0 + hud._scope_flare * 8.0, -half_span, half_span, 20, arc_col, 2.6, true)

		# Compact magnification telemetry label.
		var font: Font = UIThemeHelper.get_display_font()
		if font == null:
			font = ThemeDB.fallback_font
		var zoom_txt: String = "4.8× RAIL" if is_rail else "4.0× DMR"
		draw_string(font, ret_c + Vector2(36.0, -24.0), zoom_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.0, 0.0, 0.0, a * 0.7))
		draw_string(font, ret_c + Vector2(35.0, -25.0), zoom_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pri)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng_hud.randomize()
	_current_gap = base_gap
	_target_gap = base_gap
	_build_ui()


func _process(delta: float) -> void:
	_pulse_time += delta
	_current_gap = lerpf(_current_gap, _target_gap, clampf(delta * 14.0, 0.0, 1.0))
	var spring_acc: Vector2 = -_scope_kick_pos * 165.0 - _scope_kick_vel * 16.5
	_scope_kick_vel += spring_acc * delta
	_scope_kick_pos += _scope_kick_vel * delta
	if _scope_kick_pos.length() > 24.0:
		_scope_kick_pos = _scope_kick_pos.normalized() * 24.0
	_scope_flare = lerpf(_scope_flare, 0.0, clampf(delta * 9.5, 0.0, 1.0))

	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
	_apply_crosshair_visuals()
	var grap_now: bool = _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_grappling()
	if absf(_current_gap - _last_drawn_gap) > 0.04 or absf(_ads_blend - _last_drawn_ads) > 0.005 or _weapon_index != _last_drawn_w_idx or grap_now != _last_drawn_grapple:
		_last_drawn_gap = _current_gap
		_last_drawn_ads = _ads_blend
		_last_drawn_w_idx = _weapon_index
		_last_drawn_grapple = grap_now
		_update_crosshair_rects()
		if _crosshair_accent != null:
			_crosshair_accent.queue_redraw()
	if _sniper_scope != null:
		var scope_vis: bool = _get_sniper_scope_alpha() > 0.005
		if scope_vis or _last_scope_visible:
			_sniper_scope.queue_redraw()
		_last_scope_visible = scope_vis
	_update_reload_bar()

	if _damage_flash > 0.0:
		_damage_flash = maxf(_damage_flash - delta * 2.4, 0.0)
	if _shield_break_flash > 0.0:
		_shield_break_flash = maxf(_shield_break_flash - delta * 2.1, 0.0)

	var critical_pulse: float = 0.0
	if _hp_ratio < 0.25 and _hp_ratio > 0.0:
		critical_pulse = (0.5 + 0.5 * sin(_pulse_time * 7.5)) * 0.45

	if _vignette_mat != null:
		var scope_a: float = _get_sniper_scope_alpha()
		_vignette_mat.set_shader_parameter("vignette_intensity", clampf(lerpf(lerpf(0.17, 0.31, _ads_blend), 0.56, scope_a) + scope_a * _scope_flare * 0.20, 0.0, 0.85))
		_vignette_mat.set_shader_parameter("overcharge_glow", maxf(_overcharge_glow, _shield_break_flash * 0.72))
		_vignette_mat.set_shader_parameter("damage_flash", maxf(_damage_flash, critical_pulse))

	# Smooth trailing HP & Shield bars (dirty-checked inside helpers).
	_hp_lag_ratio = lerpf(_hp_lag_ratio, _hp_ratio, clampf(delta * 3.8, 0.0, 1.0))
	_shield_lag_ratio = lerpf(_shield_lag_ratio, _shield_ratio, clampf(delta * 4.5, 0.0, 1.0))
	_update_hp_bars()
	_update_shield_bars()
	_update_weapon_card_visuals()
	_update_grapple_badge()
	_update_killfeed(delta)
	if _shield_badge_panel != null and _player_ref != null and is_instance_valid(_player_ref):
		var sh_rem: float = _player_ref.spawn_shield_timer
		_shield_badge_panel.visible = sh_rem > 0.05 and not _player_ref.is_dead
		if _shield_badge_panel.visible and _shield_badge_label != null:
			_shield_badge_label.text = "%.1f" % sh_rem

	if _overcharge_mat != null and _overcharge_panel != null and _overcharge_panel.visible:
		var glow_p: float = 0.72 + 0.28 * sin(_pulse_time * 8.0)
		_overcharge_mat.set_shader_parameter("accent_color", Color(0.35, 0.96, 1.0, glow_p))

	if _fps_label != null:
		_fps_timer -= delta
		if _fps_timer <= 0.0:
			_fps_timer = 0.25
			var fps: int = Engine.get_frames_per_second()
			var ms: float = 1000.0 / maxf(float(fps), 1.0)
			var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			_fps_label.text = "%d FPS  │  %.1f ms  │  DC %d" % [fps, ms, dc]
			if _fps_dot != null:
				if fps >= 90:
					_fps_dot.color = Color(0.28, 0.96, 0.56, 0.98)
				elif fps >= 50:
					_fps_dot.color = Color(1.0, 0.78, 0.24, 0.98)
				else:
					_fps_dot.color = Color(1.0, 0.30, 0.24, 0.98)

	if _pickup_toast_timer > 0.0 and _pickup_toast_panel != null:
		_pickup_toast_timer = maxf(_pickup_toast_timer - delta, 0.0)
		_pickup_toast_panel.modulate.a = clampf(_pickup_toast_timer / 0.5, 0.0, 1.0)
		if _pickup_toast_timer <= 0.0:
			_pickup_toast_panel.visible = false


func set_ads_and_spread(ads_blend: float, spread_deg: float) -> void:
	_ads_blend = clampf(ads_blend, 0.0, 1.0)
	_target_gap = base_gap + maxf(spread_deg, 0.0) * 3.8


func pulse_recoil(strength: float = 1.0) -> void:
	var kick_s: float = clampf(strength, 0.4, 2.5)
	_current_gap = minf(_current_gap + recoil_gap_boost * clampf(strength, 0.5, 2.4) * lerpf(1.0, 0.25, _ads_blend), base_gap + recoil_gap_boost * 2.8)
	_scope_kick_vel += Vector2(_rng_hud.randf_range(-36.0, 36.0), -105.0) * kick_s
	_scope_kick_pos.y = clampf(_scope_kick_pos.y - 3.2 * kick_s, -20.0, 10.0)
	_scope_flare = clampf(_scope_flare + 0.26 * kick_s, 0.0, 0.65)
	_update_crosshair_rects()


func flash_hitmarker(is_crit: bool = false, is_kill: bool = false) -> void:
	_hitmarker_timer = 0.18 if (is_crit or is_kill) else 0.12
	_hitmarker_is_crit = is_crit
	_hitmarker_is_kill = is_kill
	_apply_crosshair_visuals()


func set_ammo_and_reload(
	cur_ammo: int,
	max_ammo: int,
	reloading: bool,
	reload_prog: float,
	reload_rem: float,
	charge: float,
	all_ammo: Array[int] = []
) -> void:
	_ammo_cur = maxi(cur_ammo, 0)
	_ammo_max = maxi(max_ammo, 1)
	_is_reloading = reloading
	_reload_progress = clampf(reload_prog, 0.0, 1.0)
	_reload_rem_sec = maxf(reload_rem, 0.0)
	_charge_ratio = clampf(charge, 0.0, 1.0)
	for i: int in range(mini(all_ammo.size(), _slot_ammo_empty.size())):
		_all_ammo_counts[i] = maxi(all_ammo[i], 0)
		_slot_ammo_empty[i] = all_ammo[i] <= 0
	if _weapon_ammo_label != null:
		if _ammo_cur != _last_ammo_label_val:
			_last_ammo_label_val = _ammo_cur
			_weapon_ammo_label.text = "%d" % _ammo_cur
		var ratio: float = float(_ammo_cur) / float(_ammo_max)
		var color_state: int = 3
		if _ammo_cur <= 0:
			color_state = 0
		elif _is_reloading:
			color_state = 1
		elif ratio <= 0.25:
			color_state = 2
		if color_state != _last_ammo_color_state:
			_last_ammo_color_state = color_state
			match color_state:
				0:
					_weapon_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.26, 1.0))
				1:
					_weapon_ammo_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 1.0))
				2:
					_weapon_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.24, 1.0))
				_:
					_weapon_ammo_label.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))
	if _weapon_ammo_fill != null:
		var bar_ratio: float = _reload_progress if _is_reloading else clampf(float(_ammo_cur) / float(_ammo_max), 0.0, 1.0)
		_weapon_ammo_fill.size.x = 276.0 * bar_ratio
		if _ammo_cur <= 0:
			_weapon_ammo_fill.color = Color(1.0, 0.28, 0.24, 0.96)
		elif _is_reloading:
			_weapon_ammo_fill.color = Color(0.36, 0.96, 1.0, 0.96)
		elif bar_ratio <= 0.25:
			_weapon_ammo_fill.color = Color(1.0, 0.76, 0.22, 0.96)
		else:
			_weapon_ammo_fill.color = HUD_BAR_GREEN
	_update_weapon_card_visuals()


func flash_damage() -> void:
	_damage_flash = 0.92


func flash_shield_break() -> void:
	_shield_break_flash = 0.95


func set_health(current: float, maximum: float) -> void:
	_hp_ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	var hp_int: int = int(ceilf(maxf(current, 0.0)))
	if _hp_val_label != null and hp_int != _last_hp_label_val:
		_last_hp_label_val = hp_int
		_hp_val_label.text = "%d" % hp_int
	_update_hp_bars()


func set_shield(current: float, maximum: float) -> void:
	_shield_ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	var sh_int: int = int(ceilf(maxf(current, 0.0)))
	if _shield_val_label != null and sh_int != _last_shield_label_val:
		_last_shield_label_val = sh_int
		_shield_val_label.text = "%d" % sh_int
	_update_shield_bars()


func set_score(score: int, destroyed_count: int, combo: int = 1) -> void:
	_score_val = score
	_targets_val = destroyed_count
	_combo_val = maxi(combo, 1)
	var nm_node: Node = get_node_or_null("/root/NetworkManager")
	var online: bool = nm_node != null and bool(nm_node.call("is_online"))
	if not online:
		set_top_score_display(false, 0, _score_val, _targets_val, 0, SCORE_BLUE_MAIN, SCORE_RED_MAIN)


func set_match_stats(mode_text: String, kills: int, deaths: int, _custom_kd_text: String = "") -> void:
	_mode_summary_text = mode_text
	_solo_kills_val = kills
	_solo_deaths_val = deaths


func set_top_score_display(
	is_online_match: bool,
	game_mode: int,
	left_val: int,
	right_val: int,
	limit_val: int,
	_left_col: Color,
	_right_col: Color
) -> void:
	if _top_score_panel == null:
		return
	var lim_f: float = maxf(float(limit_val), 1.0)
	if _top_left_val_lbl != null:
		_top_left_val_lbl.text = "%d" % left_val
		_top_left_val_lbl.add_theme_color_override("font_color", SCORE_BLUE_TEXT)
	if _top_right_val_lbl != null:
		_top_right_val_lbl.text = "%d" % right_val
		_top_right_val_lbl.add_theme_color_override("font_color", SCORE_RED_TEXT)
	if _top_left_dot != null:
		_top_left_dot.color = SCORE_BLUE_MAIN
	if _top_right_dot != null:
		_top_right_dot.color = SCORE_RED_MAIN
	if _top_left_bar != null:
		var lf: float = clampf(float(left_val) / lim_f, 0.0, 1.0) if (is_online_match and limit_val > 0) else 0.0
		_top_left_bar.visible = is_online_match and limit_val > 0
		_top_left_bar.anchor_left = 1.0 - lf
		_top_left_bar.anchor_right = 1.0
		_top_left_bar.offset_left = 0.0
		_top_left_bar.offset_right = 0.0
		_top_left_bar.color = SCORE_BLUE_MAIN
	if _top_right_bar != null:
		var rf: float = clampf(float(right_val) / lim_f, 0.0, 1.0) if (is_online_match and limit_val > 0) else 0.0
		_top_right_bar.visible = is_online_match and limit_val > 0
		_top_right_bar.anchor_left = 0.0
		_top_right_bar.anchor_right = rf
		_top_right_bar.offset_left = 0.0
		_top_right_bar.offset_right = 0.0
		_top_right_bar.color = SCORE_RED_MAIN
	if _top_left_icon != null and _top_right_icon != null and _top_center_icon != null and _top_center_lbl != null:
		# Keep top score strictly two-color: Blue (left: you / your team) vs Red (right: enemies / other team)
		_top_left_icon.visible = false
		_top_right_icon.visible = false
		if not is_online_match:
			_top_center_icon.texture = load("res://assets/ui/weapons/hollow_planet_emblem.png") as Texture2D
			_top_center_lbl.visible = false
			if _top_combo_pill != null:
				_top_combo_pill.visible = _combo_val > 1
			if _top_combo_lbl != null:
				_top_combo_lbl.text = "×%d" % _combo_val
		elif game_mode == 1:
			_top_center_icon.texture = load("res://assets/ui/icons/icon_crown_trophy.png") as Texture2D
			_top_center_lbl.text = "%d" % limit_val
			_top_center_lbl.visible = true
			if _top_combo_pill != null:
				_top_combo_pill.visible = false
		else:
			_top_center_icon.texture = load("res://assets/ui/icons/icon_duel_blades.png") as Texture2D
			_top_center_lbl.text = "%d" % limit_val
			_top_center_lbl.visible = true
			if _top_combo_pill != null:
				_top_combo_pill.visible = false
	if _top_score_mat != null:
		_top_score_mat.set_shader_parameter("border_color", HUD_CARD_BORDER)
		_top_score_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)


func add_killfeed_entry(killer_name: String, victim_name: String, _weapon_name: String, is_headshot: bool, weapon_idx: int = -1) -> void:
	if _killfeed_vbox == null:
		return
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.08, 0.12, 0.80)
	sb.border_color = Color(1.0, 0.82, 0.24, 0.78) if is_headshot else Color(0.26, 0.88, 0.62, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kl: Label = Label.new()
	kl.text = killer_name
	kl.add_theme_font_size_override("font_size", 12)
	kl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 0.98))
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(kl)
	if weapon_idx >= 0 and weapon_idx < WeaponShooter.WEAPON_SPECS.size():
		row.add_child(UIThemeHelper.make_icon_rect("%sblaster_icon_%d.png" % [UIThemeHelper.WEAPONS_DIR, weapon_idx], Vector2(44.0, 20.0)))
	if is_headshot:
		row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_score_star.png", Vector2(14.0, 14.0)))
	row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_elim_skull.png", Vector2(14.0, 14.0)))
	var vl: Label = Label.new()
	vl.text = victim_name
	vl.add_theme_font_size_override("font_size", 12)
	vl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.66, 0.96))
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(vl)
	card.add_child(row)
	_killfeed_vbox.add_child(card)
	_killfeed_entries.append({"node": card, "ttl": 5.5})
	while _killfeed_entries.size() > 4:
		var oldest: Dictionary = _killfeed_entries.pop_front() as Dictionary
		var onode: Node = oldest.get("node") as Node
		if is_instance_valid(onode):
			onode.queue_free()


func _update_killfeed(delta: float) -> void:
	for i: int in range(_killfeed_entries.size() - 1, -1, -1):
		var rec: Dictionary = _killfeed_entries[i]
		var ttl: float = float(rec["ttl"]) - delta
		rec["ttl"] = ttl
		var nd: Control = rec["node"] as Control
		if not is_instance_valid(nd):
			_killfeed_entries.remove_at(i)
		elif ttl <= 0.0:
			nd.queue_free()
			_killfeed_entries.remove_at(i)
		elif ttl < 1.0:
			nd.modulate.a = clampf(ttl, 0.0, 1.0)


func show_respawn_banner(killer_name: String, weapon_name: String, seconds_left: float) -> void:
	if _respawn_overlay == null:
		return
	_respawn_overlay.visible = true
	if _respawn_title != null:
		_respawn_title.text = "ВАС УСТРАНИЛ: %s" % killer_name.to_upper()
	if _respawn_sub != null:
		_respawn_sub.text = "%s  •  Возрождение в укрытии через %.1f с" % [weapon_name, maxf(seconds_left, 0.0)]
	if _crosshair_root != null:
		_crosshair_root.visible = false


func hide_respawn_banner() -> void:
	if _respawn_overlay != null:
		_respawn_overlay.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = (_pause_overlay == null or not _pause_overlay.visible)


func set_scoreboard_visible(visible_state: bool, roster: Dictionary = {}, server_info: String = "") -> void:
	if _scoreboard_card == null:
		return
	_last_sb_roster = roster
	_last_sb_server = server_info
	_scoreboard_card.visible = visible_state
	if not visible_state:
		return
	var nm_node: Node = get_node_or_null("/root/NetworkManager")
	var is_net: bool = nm_node != null and bool(nm_node.call("is_online"))
	var my_pid: int = int(nm_node.call("get_local_peer_id")) if nm_node != null else 1
	var game_mode: int = int(nm_node.call("get_active_game_mode")) if nm_node != null else 0
	var lim: int = int(nm_node.get("score_limit")) if nm_node != null else 40
	var is_tdm_sb: bool = is_net and (game_mode == 1)
	if _scoreboard_hdr_info != null:
		if not is_net:
			_scoreboard_hdr_info.text = "ТРЕНИРОВКА (СОЛО) • ОЧКИ: %d • МИШЕНИ: %d" % [_score_val, _targets_val]
		elif is_tdm_sb and nm_node != null:
			var tk: Array = nm_node.get("team_kills") as Array
			var bk: int = int(tk[0]) if tk.size() > 0 else 0
			var rk: int = int(tk[1]) if tk.size() > 1 else 0
			_scoreboard_hdr_info.text = "КОМАНДНЫЙ БОЙ (ДО %d) • СИНИЕ %d : %d КРАСНЫЕ • %s" % [lim, bk, rk, server_info]
		else:
			_scoreboard_hdr_info.text = "БОЙ НАСМЕРТЬ • КАЖДЫЙ ЗА СЕБЯ (ДО %d) • %s" % [lim, server_info]
	if _scoreboard_list == null:
		return
	for c: Node in _scoreboard_list.get_children():
		c.queue_free()
	var rows: Array[Dictionary] = []
	var my_team: int = int(nm_node.call("get_player_team", my_pid)) if nm_node != null else 0
	for pid_var: Variant in roster.keys():
		var rec: Dictionary = roster[pid_var] as Dictionary
		rows.append({
			"id": int(pid_var),
			"name": str(rec.get("name", "Боец")),
			"kills": int(rec.get("kills", 0)),
			"deaths": int(rec.get("deaths", 0)),
			"color_idx": int(rec.get("color_idx", 0)),
			"team": clampi(int(rec.get("team", 0)), 0, 1),
			"dead": bool(rec.get("dead", false)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if is_tdm_sb and int(a["team"]) != int(b["team"]):
			return int(a["team"]) < int(b["team"])
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)
	for r_item: Dictionary in rows:
		var r_pid: int = int(r_item["id"])
		var r_team: int = int(r_item["team"])
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var sw: ColorRect = ColorRect.new()
		sw.custom_minimum_size = Vector2(10.0, 16.0)
		if is_tdm_sb:
			sw.color = SCORE_BLUE_MAIN if r_team == 0 else SCORE_RED_MAIN
		else:
			sw.color = (nm_node.call("get_player_color", int(r_item["color_idx"])) as Color) if nm_node != null else Color(0.2, 0.9, 1.0)
		h.add_child(sw)
		var n_lbl: Label = Label.new()
		var me_tag: String = " (ВЫ)" if r_pid == my_pid else ""
		var ally_tag: String = " (ДРУГ)" if (is_tdm_sb and r_pid != my_pid and r_team == my_team) else ""
		var team_prefix: String = ("[СИНИЕ] " if r_team == 0 else "[КРАСНЫЕ] ") if is_tdm_sb else ""
		n_lbl.text = "%s%s%s%s" % [team_prefix, str(r_item["name"]), me_tag, ally_tag]
		n_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n_lbl.add_theme_font_size_override("font_size", 14)
		var name_col: Color = Color(0.95, 0.98, 1.0, 0.98)
		if is_tdm_sb:
			name_col = Color(0.55, 0.85, 1.0, 1.0) if r_team == 0 else Color(1.0, 0.66, 0.62, 1.0)
		n_lbl.add_theme_color_override("font_color", name_col)
		h.add_child(n_lbl)
		var k_lbl: Label = Label.new()
		k_lbl.text = ("%d" % int(r_item["kills"])) if (is_tdm_sb or not is_net) else ("%d/%d" % [int(r_item["kills"]), lim])
		k_lbl.custom_minimum_size = Vector2(56.0, 0.0)
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k_lbl.add_theme_font_size_override("font_size", 14)
		k_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.34, 1.0))
		h.add_child(k_lbl)
		var d_lbl: Label = Label.new()
		d_lbl.text = "%d" % int(r_item["deaths"])
		d_lbl.custom_minimum_size = Vector2(56.0, 0.0)
		d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d_lbl.add_theme_font_size_override("font_size", 14)
		d_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.50, 0.96))
		h.add_child(d_lbl)
		var s_lbl: Label = Label.new()
		s_lbl.text = "ВОЗР." if bool(r_item["dead"]) else "В БОЮ"
		s_lbl.custom_minimum_size = Vector2(64.0, 0.0)
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s_lbl.add_theme_font_size_override("font_size", 12)
		s_lbl.add_theme_color_override("font_color", Color(1.0, 0.58, 0.30, 0.9) if bool(r_item["dead"]) else Color(0.32, 0.96, 0.62, 0.95))
		h.add_child(s_lbl)
		_scoreboard_list.add_child(h)


func set_weapon_index(index: int, total: int, _weapon_name: String = "") -> void:
	_weapon_index = clampi(index, 0, maxi(total - 1, 0))
	_weapon_total = maxi(total, 1)
	if _weapon_icon_rect != null:
		_weapon_icon_rect.texture = UIThemeHelper.load_weapon_icon(_weapon_index)
	_update_center_dot_size()
	_update_weapon_card_visuals()


func set_unlocked_weapons(unlocked: Array[bool]) -> void:
	for i: int in range(mini(unlocked.size(), _slot_unlocked.size())):
		_slot_unlocked[i] = unlocked[i]


func show_pickup_toast(msg: String, col: Color = Color(0.45, 1.0, 0.80, 1.0), weapon_idx: int = -1) -> void:
	if _pickup_toast_panel == null or _pickup_toast_lbl == null:
		return
	var is_locked_msg: bool = msg.begins_with("НАЙДИТЕ")
	if _pickup_toast_icon_rect != null:
		if weapon_idx >= 0 and weapon_idx < WeaponShooter.WEAPON_SPECS.size():
			_pickup_toast_icon_rect.visible = true
			_pickup_toast_icon_rect.texture = UIThemeHelper.load_weapon_icon(weapon_idx)
			_pickup_toast_icon_rect.modulate = Color(0.6, 0.6, 0.6, 0.55) if is_locked_msg else Color.WHITE
			_pickup_toast_lbl.text = ("× [%d]" if is_locked_msg else "+ [%d]") % (weapon_idx + 1)
		else:
			_pickup_toast_icon_rect.visible = false
			_pickup_toast_lbl.text = msg
	else:
		_pickup_toast_lbl.text = msg
	_pickup_toast_lbl.add_theme_color_override("font_color", col)
	_pickup_toast_panel.modulate.a = 1.0
	_pickup_toast_panel.visible = true
	_pickup_toast_timer = 2.1


func set_overcharge(remaining: float) -> void:
	if _overcharge_panel == null or _overcharge_label == null:
		return
	if remaining > 0.01:
		_overcharge_panel.visible = true
		_overcharge_label.text = "%.1f" % remaining
		if _overcharge_fill != null:
			_overcharge_fill.size.x = 56.0 * clampf(remaining / OVERCHARGE_MAX_SEC, 0.0, 1.0)
		_overcharge_glow = clampf(remaining / 2.0, 0.35, 1.0)
	else:
		_overcharge_panel.visible = false
		_overcharge_glow = 0.0


func set_graphics_mode(label_text: String) -> void:
	_gfx_mode_label = label_text


func bind_radar_sources(
	p: PlayerController,
	bs: BuildingSpawner,
	rp_root: Node,
	gs: GravityGeyserSpawner,
	sp: ShooterPropSpawner
) -> void:
	_player_ref = p
	if _radar != null:
		_radar.player = p
		_radar.building_spawner = bs
		_radar.remote_players_root = rp_root
		_radar.geyser_spawner = gs
		_radar.shooter_props = sp


func set_paused_overlay(visible_state: bool) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = visible_state
	if visible_state:
		var nm_p: Node = get_node_or_null("/root/NetworkManager")
		var is_net_p: bool = nm_p != null and bool(nm_p.call("is_online"))
		var is_host_p: bool = nm_p != null and bool(nm_p.call("is_host"))
		if _pause_restart_btn != null:
			_pause_restart_btn.visible = not is_net_p
		if _pause_switch_team_btn != null:
			_pause_switch_team_btn.visible = is_net_p and int(nm_p.call("get_active_game_mode")) == 1
		if _pause_ip_label != null:
			if is_host_p:
				var ips: PackedStringArray = nm_p.call("get_local_ips") as PackedStringArray
				_pause_ip_label.text = "IP для друга: %s:%d" % [ips[0], int(nm_p.get("active_port"))]
				_pause_ip_label.visible = true
			elif is_net_p:
				_pause_ip_label.text = "Сервер: %s:%d" % [str(nm_p.get("connected_ip")), int(nm_p.get("active_port"))]
				_pause_ip_label.visible = true
			else:
				_pause_ip_label.visible = false
		if _pause_main_card != null:
			_pause_main_card.visible = true
		if _pause_controls_card != null:
			_pause_controls_card.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = not visible_state and (_gameover_overlay == null or not _gameover_overlay.visible) and (_respawn_overlay == null or not _respawn_overlay.visible) and (_victory_overlay == null or not _victory_overlay.visible)


func show_match_victory(title_txt: String, sub_txt: String, winner_team: int, seconds_left: float, is_host_flag: bool) -> void:
	if _victory_overlay == null:
		return
	if _respawn_overlay != null:
		_respawn_overlay.visible = false
	if _pause_overlay != null:
		_pause_overlay.visible = false
	var accent: Color = Color(1.0, 0.86, 0.28, 1.0)
	if winner_team == 0:
		accent = Color(0.24, 0.68, 1.0, 1.0)
	elif winner_team == 1:
		accent = Color(1.0, 0.30, 0.26, 1.0)
	if _victory_card_mat != null:
		_victory_card_mat.set_shader_parameter("border_color", accent)
		_victory_card_mat.set_shader_parameter("accent_color", accent)
	if _victory_title != null:
		_victory_title.text = title_txt
		_victory_title.add_theme_color_override("font_color", accent.lightened(0.2))
	if _victory_sub != null:
		_victory_sub.text = sub_txt
	if _victory_timer_lbl != null:
		_victory_timer_lbl.text = "Автозапуск нового раунда через %.1f с" % maxf(seconds_left, 0.0)
	if _victory_new_match_btn != null:
		_victory_new_match_btn.visible = is_host_flag
	_victory_overlay.visible = true
	if _crosshair_root != null:
		_crosshair_root.visible = false


func update_match_victory_timer(seconds_left: float) -> void:
	if _victory_timer_lbl != null and _victory_overlay != null and _victory_overlay.visible:
		_victory_timer_lbl.text = "Автозапуск нового раунда через %.1f с" % maxf(seconds_left, 0.0)


func hide_match_victory() -> void:
	if _victory_overlay != null:
		_victory_overlay.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = (_pause_overlay == null or not _pause_overlay.visible) and (_respawn_overlay == null or not _respawn_overlay.visible)


func is_match_victory_visible() -> bool:
	return _victory_overlay != null and _victory_overlay.visible


func show_game_over(final_score: int, eliminations: int) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _gameover_stats != null:
		_gameover_stats.text = "СЧЁТ: %d   •   ФРАГОВ: %d" % [final_score, eliminations]
	if _gameover_overlay != null:
		_gameover_overlay.visible = true
	if _crosshair_root != null:
		_crosshair_root.visible = false


func hide_game_over() -> void:
	if _gameover_overlay != null:
		_gameover_overlay.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = true


func get_hud_bounds_report() -> Dictionary:
	var blocks: Dictionary = {}
	if _top_score_panel != null and _top_score_panel.visible:
		blocks["top_score_panel"] = _top_score_panel.get_global_rect()
	if _telemetry_panel != null and _telemetry_panel.visible:
		blocks["telemetry_panel"] = _telemetry_panel.get_global_rect()
	if _weapon_panel != null and _weapon_panel.visible:
		blocks["weapon_panel"] = _weapon_panel.get_global_rect()
	if _shield_panel != null and _shield_panel.visible:
		blocks["shield_panel"] = _shield_panel.get_global_rect()
	if _hp_panel != null and _hp_panel.visible:
		blocks["hp_panel"] = _hp_panel.get_global_rect()
	if _radar != null and _radar.visible:
		blocks["radar"] = _radar.get_global_rect()
	if _grapple_panel != null and _grapple_panel.visible:
		blocks["grapple_panel"] = _grapple_panel.get_global_rect()
	if _overcharge_panel != null and _overcharge_panel.visible:
		blocks["overcharge_panel"] = _overcharge_panel.get_global_rect()
	if _shield_badge_panel != null and _shield_badge_panel.visible:
		blocks["shield_badge_panel"] = _shield_badge_panel.get_global_rect()
	return blocks


func _get_sniper_scope_alpha() -> float:
	if _weapon_index != 4 and _weapon_index != 5:
		return 0.0
	if _crosshair_root == null or not _crosshair_root.visible:
		return 0.0
	if _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_grappling():
		return 0.0
	if _is_reloading:
		return 0.0
	return clampf((_ads_blend - 0.68) / 0.22, 0.0, 1.0)


func _build_ui() -> void:
	var disp_font: Font = UIThemeHelper.get_display_font()
	var bold_font: Font = UIThemeHelper.get_bold_font()

	_ui_root = Control.new()
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = UIThemeHelper.build_theme()
	add_child(_ui_root)

	# Fullscreen vignette / damage / overcharge shader overlay
	var vig_rect: ColorRect = ColorRect.new()
	vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_shader: Shader = load("res://shaders/post_vignette.gdshader") as Shader
	if vig_shader != null:
		_vignette_mat = ShaderMaterial.new()
		_vignette_mat.shader = vig_shader
		vig_rect.material = _vignette_mat
	_ui_root.add_child(vig_rect)

	# Center precision crosshair + weapon-specific reticle overlay
	_build_crosshair(disp_font)

	# Top-Left: Pause button intentionally removed (Esc / P is intuitive).
	_stop_btn = null

	# Top-Center: Visual Mode Scoreboard Bar (HP-bar emerald card + strictly Blue vs Red score!)
	var ts_card: Dictionary = UIThemeHelper.create_scifi_card(
		HUD_CARD_BG_TOP,
		HUD_CARD_BG_BOT,
		HUD_CARD_BORDER,
		HUD_CARD_ACCENT,
		12.0,
		14,
		14,
		6,
		6
	)
	_top_score_panel = ts_card["panel"] as PanelContainer
	_top_score_mat = ts_card["mat"] as ShaderMaterial
	_top_score_panel.anchor_left = 0.5
	_top_score_panel.anchor_right = 0.5
	_top_score_panel.anchor_top = 0.0
	_top_score_panel.anchor_bottom = 0.0
	_top_score_panel.offset_left = -182.0
	_top_score_panel.offset_right = 182.0
	_top_score_panel.offset_top = 10.0
	_top_score_panel.offset_bottom = 58.0
	_top_score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_top_score_panel)

	var ts_row: HBoxContainer = HBoxContainer.new()
	ts_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ts_row.add_theme_constant_override("separation", 10)
	ts_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(ts_card["margin"] as MarginContainer).add_child(ts_row)

	# Left Wing (You / Your Team)
	var left_wing: VBoxContainer = VBoxContainer.new()
	left_wing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_wing.alignment = BoxContainer.ALIGNMENT_CENTER
	left_wing.add_theme_constant_override("separation", 3)
	left_wing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ts_row.add_child(left_wing)

	var lw_top: HBoxContainer = HBoxContainer.new()
	lw_top.alignment = BoxContainer.ALIGNMENT_END
	lw_top.add_theme_constant_override("separation", 6)
	lw_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_wing.add_child(lw_top)

	_top_combo_pill = PanelContainer.new()
	var tcb_sb: StyleBoxFlat = StyleBoxFlat.new()
	tcb_sb.bg_color = Color(0.95, 0.68, 0.12, 0.28)
	tcb_sb.border_color = Color(1.0, 0.84, 0.28, 0.92)
	tcb_sb.set_border_width_all(1)
	tcb_sb.set_corner_radius_all(3)
	tcb_sb.content_margin_left = 5.0
	tcb_sb.content_margin_right = 5.0
	tcb_sb.content_margin_top = 0.0
	tcb_sb.content_margin_bottom = 0.0
	_top_combo_pill.add_theme_stylebox_override("panel", tcb_sb)
	_top_combo_pill.visible = false
	_top_combo_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_combo_lbl = Label.new()
	_top_combo_lbl.text = "×2"
	if disp_font != null:
		_top_combo_lbl.add_theme_font_override("font", disp_font)
	_top_combo_lbl.add_theme_font_size_override("font_size", 11)
	_top_combo_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36, 1.0))
	_top_combo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_combo_pill.add_child(_top_combo_lbl)
	lw_top.add_child(_top_combo_pill)

	_top_left_icon = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_score_star.png", Vector2(20.0, 20.0))
	_top_left_icon.visible = false
	lw_top.add_child(_top_left_icon)

	_top_left_dot = ColorRect.new()
	_top_left_dot.custom_minimum_size = Vector2(6.0, 14.0)
	_top_left_dot.color = SCORE_BLUE_MAIN
	_top_left_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_left_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lw_top.add_child(_top_left_dot)

	_top_left_val_lbl = Label.new()
	_top_left_val_lbl.text = "0"
	if disp_font != null:
		_top_left_val_lbl.add_theme_font_override("font", disp_font)
	_top_left_val_lbl.add_theme_font_size_override("font_size", 24)
	_top_left_val_lbl.add_theme_color_override("font_color", SCORE_BLUE_TEXT)
	_top_left_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lw_top.add_child(_top_left_val_lbl)

	var lw_track: ColorRect = ColorRect.new()
	lw_track.custom_minimum_size = Vector2(112.0, 4.0)
	lw_track.color = Color(0.08, 0.10, 0.14, 0.85)
	lw_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_wing.add_child(lw_track)
	_top_left_bar = ColorRect.new()
	_top_left_bar.anchor_left = 1.0
	_top_left_bar.anchor_right = 1.0
	_top_left_bar.anchor_top = 0.0
	_top_left_bar.anchor_bottom = 1.0
	_top_left_bar.offset_left = 0.0
	_top_left_bar.offset_right = 0.0
	_top_left_bar.offset_top = 0.0
	_top_left_bar.offset_bottom = 0.0
	_top_left_bar.color = SCORE_BLUE_MAIN
	_top_left_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lw_track.add_child(_top_left_bar)

	# Center Goal Emblem
	var center_box: VBoxContainer = VBoxContainer.new()
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.add_theme_constant_override("separation", 0)
	center_box.custom_minimum_size = Vector2(46.0, 0.0)
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ts_row.add_child(center_box)

	_top_center_icon = UIThemeHelper.make_icon_rect("res://assets/ui/weapons/hollow_planet_emblem.png", Vector2(22.0, 22.0))
	_top_center_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_box.add_child(_top_center_icon)

	_top_center_lbl = Label.new()
	_top_center_lbl.text = "40"
	_top_center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_top_center_lbl.add_theme_font_override("font", disp_font)
	_top_center_lbl.add_theme_font_size_override("font_size", 11)
	_top_center_lbl.add_theme_color_override("font_color", Color(0.86, 0.96, 0.92, 0.92))
	_top_center_lbl.visible = false
	_top_center_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_box.add_child(_top_center_lbl)

	# Right Wing (Rivals / Enemy Team / Solo Targets)
	var right_wing: VBoxContainer = VBoxContainer.new()
	right_wing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_wing.alignment = BoxContainer.ALIGNMENT_CENTER
	right_wing.add_theme_constant_override("separation", 3)
	right_wing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ts_row.add_child(right_wing)

	var rw_top: HBoxContainer = HBoxContainer.new()
	rw_top.alignment = BoxContainer.ALIGNMENT_BEGIN
	rw_top.add_theme_constant_override("separation", 6)
	rw_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_wing.add_child(rw_top)

	_top_right_val_lbl = Label.new()
	_top_right_val_lbl.text = "0"
	if disp_font != null:
		_top_right_val_lbl.add_theme_font_override("font", disp_font)
	_top_right_val_lbl.add_theme_font_size_override("font_size", 24)
	_top_right_val_lbl.add_theme_color_override("font_color", SCORE_RED_TEXT)
	_top_right_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rw_top.add_child(_top_right_val_lbl)

	_top_right_dot = ColorRect.new()
	_top_right_dot.custom_minimum_size = Vector2(6.0, 14.0)
	_top_right_dot.color = SCORE_RED_MAIN
	_top_right_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_right_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rw_top.add_child(_top_right_dot)

	_top_right_icon = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_target_reticle.png", Vector2(20.0, 20.0))
	_top_right_icon.visible = false
	rw_top.add_child(_top_right_icon)

	var rw_track: ColorRect = ColorRect.new()
	rw_track.custom_minimum_size = Vector2(112.0, 4.0)
	rw_track.color = Color(0.08, 0.10, 0.14, 0.85)
	rw_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_wing.add_child(rw_track)
	_top_right_bar = ColorRect.new()
	_top_right_bar.anchor_left = 0.0
	_top_right_bar.anchor_right = 0.0
	_top_right_bar.anchor_top = 0.0
	_top_right_bar.anchor_bottom = 1.0
	_top_right_bar.offset_left = 0.0
	_top_right_bar.offset_right = 0.0
	_top_right_bar.offset_top = 0.0
	_top_right_bar.offset_bottom = 0.0
	_top_right_bar.color = SCORE_RED_MAIN
	_top_right_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rw_track.add_child(_top_right_bar)

	# Far Top-Right: Compact pinned FPS / ms / DC telemetry pill
	_telemetry_panel = PanelContainer.new()
	var tel_sb: StyleBoxFlat = StyleBoxFlat.new()
	tel_sb.bg_color = Color(0.03, 0.06, 0.09, 0.72)
	tel_sb.border_color = Color(0.26, 0.88, 0.62, 0.38)
	tel_sb.set_border_width_all(1)
	tel_sb.set_corner_radius_all(4)
	tel_sb.content_margin_left = 8.0
	tel_sb.content_margin_right = 8.0
	tel_sb.content_margin_top = 3.0
	tel_sb.content_margin_bottom = 3.0
	_telemetry_panel.add_theme_stylebox_override("panel", tel_sb)
	_telemetry_panel.anchor_left = 1.0
	_telemetry_panel.anchor_right = 1.0
	_telemetry_panel.anchor_top = 0.0
	_telemetry_panel.anchor_bottom = 0.0
	_telemetry_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_telemetry_panel.offset_right = -10.0
	_telemetry_panel.offset_top = 8.0
	_telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_telemetry_panel)

	var tel_row: HBoxContainer = HBoxContainer.new()
	tel_row.add_theme_constant_override("separation", 6)
	tel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tel_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_panel.add_child(tel_row)

	_fps_dot = ColorRect.new()
	_fps_dot.custom_minimum_size = Vector2(7.0, 7.0)
	_fps_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fps_dot.color = Color(0.28, 0.96, 0.56, 0.98)
	_fps_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_row.add_child(_fps_dot)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS  │  16.7 ms  │  DC 0"
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", Color(0.84, 0.92, 0.88, 0.88))
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_row.add_child(_fps_label)

	# Bottom-Left (ABOVE Health): Original 3D Weapon Icon + LARGE Ammo Count (HP-bar emerald card!)
	var wp_card: Dictionary = UIThemeHelper.create_scifi_card(
		HUD_CARD_BG_TOP,
		HUD_CARD_BG_BOT,
		HUD_CARD_BORDER,
		HUD_CARD_ACCENT,
		12.0,
		12,
		14,
		6,
		6
	)
	_weapon_panel = wp_card["panel"] as PanelContainer
	_weapon_card_mat = wp_card["mat"] as ShaderMaterial
	_weapon_panel.anchor_left = 0.0
	_weapon_panel.anchor_top = 1.0
	_weapon_panel.anchor_right = 0.0
	_weapon_panel.anchor_bottom = 1.0
	_weapon_panel.offset_left = 20.0
	_weapon_panel.offset_right = 324.0
	_weapon_panel.offset_top = -212.0
	_weapon_panel.offset_bottom = -142.0
	_ui_root.add_child(_weapon_panel)

	var wp_vbox: VBoxContainer = VBoxContainer.new()
	wp_vbox.add_theme_constant_override("separation", 3)
	wp_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(wp_card["margin"] as MarginContainer).add_child(wp_vbox)

	var wp_row: HBoxContainer = HBoxContainer.new()
	wp_row.add_theme_constant_override("separation", 10)
	wp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_vbox.add_child(wp_row)

	var w_frame: PanelContainer = PanelContainer.new()
	var w_sb: StyleBoxFlat = StyleBoxFlat.new()
	w_sb.bg_color = Color(0.02, 0.05, 0.08, 0.65)
	w_sb.border_color = Color(0.26, 0.88, 0.62, 0.28)
	w_sb.set_border_width_all(1)
	w_sb.set_corner_radius_all(6)
	w_sb.content_margin_left = 4.0
	w_sb.content_margin_right = 4.0
	w_sb.content_margin_top = 2.0
	w_sb.content_margin_bottom = 2.0
	w_frame.add_theme_stylebox_override("panel", w_sb)
	w_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_icon_rect = UIThemeHelper.make_icon_rect("res://assets/ui/weapons/blaster_icon_0.png", Vector2(116.0, 50.0))
	w_frame.add_child(_weapon_icon_rect)
	wp_row.add_child(w_frame)

	var wp_sp: Control = Control.new()
	wp_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wp_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_row.add_child(wp_sp)

	var ammo_icon: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_ammo_mag.png", Vector2(24.0, 24.0))
	ammo_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wp_row.add_child(ammo_icon)

	_weapon_ammo_label = Label.new()
	_weapon_ammo_label.text = "24"
	if disp_font != null:
		_weapon_ammo_label.add_theme_font_override("font", disp_font)
	_weapon_ammo_label.add_theme_font_size_override("font_size", 34)
	_weapon_ammo_label.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 1.0))
	_weapon_ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_row.add_child(_weapon_ammo_label)

	_weapon_ammo_inf_lbl = Label.new()
	_weapon_ammo_inf_lbl.text = "∞"
	if bold_font != null:
		_weapon_ammo_inf_lbl.add_theme_font_override("font", bold_font)
	_weapon_ammo_inf_lbl.add_theme_font_size_override("font_size", 18)
	_weapon_ammo_inf_lbl.add_theme_color_override("font_color", Color(0.72, 0.86, 0.96, 0.72))
	_weapon_ammo_inf_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_weapon_ammo_inf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_row.add_child(_weapon_ammo_inf_lbl)

	var wp_track: ColorRect = ColorRect.new()
	wp_track.custom_minimum_size = Vector2(276.0, 3.0)
	wp_track.color = Color(0.08, 0.12, 0.18, 0.88)
	wp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_vbox.add_child(wp_track)

	_weapon_ammo_fill = ColorRect.new()
	_weapon_ammo_fill.size = Vector2(276.0, 3.0)
	_weapon_ammo_fill.color = HUD_BAR_GREEN
	_weapon_ammo_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wp_track.add_child(_weapon_ammo_fill)

	# Bottom-Left (ABOVE Health): 50-Unit Energy Shield Bar (5 armor-cell segments, cyan energy fill)
	var sh_bar_card: Dictionary = UIThemeHelper.create_scifi_card(
		HUD_CARD_BG_TOP,
		HUD_CARD_BG_BOT,
		HUD_CARD_BORDER,
		HUD_CARD_ACCENT,
		10.0,
		12,
		14,
		6,
		6
	)
	_shield_panel = sh_bar_card["panel"] as PanelContainer
	_shield_card_mat = sh_bar_card["mat"] as ShaderMaterial
	_shield_panel.anchor_left = 0.0
	_shield_panel.anchor_top = 1.0
	_shield_panel.anchor_right = 0.0
	_shield_panel.anchor_bottom = 1.0
	_shield_panel.offset_left = 20.0
	_shield_panel.offset_right = 324.0
	_shield_panel.offset_top = -134.0
	_shield_panel.offset_bottom = -82.0
	_ui_root.add_child(_shield_panel)

	var sh_bar_hbox: HBoxContainer = HBoxContainer.new()
	sh_bar_hbox.add_theme_constant_override("separation", 10)
	sh_bar_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sh_bar_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(sh_bar_card["margin"] as MarginContainer).add_child(sh_bar_hbox)

	var sh_bar_icon: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_spawn_shield.png", Vector2(30.0, 30.0))
	sh_bar_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_bar_hbox.add_child(sh_bar_icon)

	var sh_track: ColorRect = ColorRect.new()
	sh_track.custom_minimum_size = Vector2(180.0, 12.0)
	sh_track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh_track.color = Color(0.06, 0.11, 0.18, 0.95)
	sh_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_bar_hbox.add_child(sh_track)

	_shield_lag_bar = ColorRect.new()
	_shield_lag_bar.size = Vector2(180.0, 12.0)
	_shield_lag_bar.color = Color(0.76, 0.96, 1.0, 0.85)
	_shield_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_track.add_child(_shield_lag_bar)

	_shield_fill_bar = ColorRect.new()
	_shield_fill_bar.size = Vector2(180.0, 12.0)
	_shield_fill_bar.color = Color(0.20, 0.78, 1.0, 0.98)
	_shield_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_track.add_child(_shield_fill_bar)

	for sseg: int in range(1, 5):
		var stick: ColorRect = ColorRect.new()
		stick.position = Vector2(180.0 * float(sseg) * 0.2 - 1.0, 0.0)
		stick.size = Vector2(2.0, 12.0)
		stick.color = Color(0.02, 0.05, 0.09, 0.78)
		stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh_track.add_child(stick)

	_shield_val_label = Label.new()
	_shield_val_label.text = "50"
	_shield_val_label.custom_minimum_size = Vector2(46.0, 0.0)
	_shield_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if disp_font != null:
		_shield_val_label.add_theme_font_override("font", disp_font)
	_shield_val_label.add_theme_font_size_override("font_size", 22)
	_shield_val_label.add_theme_color_override("font_color", Color(0.68, 0.94, 1.0, 1.0))
	_shield_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_bar_hbox.add_child(_shield_val_label)

	# Bottom-Left: Armored Vitality Module (icon + segmented bar + large HP number, NO words!)
	var hp_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.08, 0.12, 0.84),
		Color(0.02, 0.04, 0.07, 0.90),
		Color(0.24, 0.88, 0.62, 0.56),
		Color(0.28, 0.96, 0.68, 0.95),
		12.0,
		12,
		14,
		8,
		8
	)
	_hp_panel = hp_card["panel"] as PanelContainer
	_hp_card_mat = hp_card["mat"] as ShaderMaterial
	_hp_panel.anchor_left = 0.0
	_hp_panel.anchor_top = 1.0
	_hp_panel.anchor_right = 0.0
	_hp_panel.anchor_bottom = 1.0
	_hp_panel.offset_left = 20.0
	_hp_panel.offset_right = 324.0
	_hp_panel.offset_top = -74.0
	_hp_panel.offset_bottom = -16.0
	_ui_root.add_child(_hp_panel)

	var hp_hbox: HBoxContainer = HBoxContainer.new()
	hp_hbox.add_theme_constant_override("separation", 10)
	hp_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(hp_card["margin"] as MarginContainer).add_child(hp_hbox)

	var shield_icon: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_vital_heart.png", Vector2(36.0, 36.0))
	shield_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_hbox.add_child(shield_icon)

	var track: ColorRect = ColorRect.new()
	track.custom_minimum_size = Vector2(180.0, 14.0)
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.color = Color(0.08, 0.12, 0.16, 0.95)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hbox.add_child(track)

	_hp_lag_bar = ColorRect.new()
	_hp_lag_bar.size = Vector2(180.0, 14.0)
	_hp_lag_bar.color = Color(1.0, 0.86, 0.44, 0.88)
	_hp_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_lag_bar)

	_hp_fill_bar = ColorRect.new()
	_hp_fill_bar.size = Vector2(180.0, 14.0)
	_hp_fill_bar.color = Color(0.22, 0.88, 0.48, 0.98)
	_hp_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_fill_bar)

	for seg: int in range(1, 10):
		var tick: ColorRect = ColorRect.new()
		tick.position = Vector2(180.0 * float(seg) * 0.1 - 0.5, 0.0)
		tick.size = Vector2(1.5, 14.0)
		tick.color = Color(0.02, 0.05, 0.08, 0.65)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(tick)

	_hp_val_label = Label.new()
	_hp_val_label.text = "100"
	_hp_val_label.custom_minimum_size = Vector2(46.0, 0.0)
	_hp_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if disp_font != null:
		_hp_val_label.add_theme_font_override("font", disp_font)
	_hp_val_label.add_theme_font_size_override("font_size", 24)
	_hp_val_label.add_theme_color_override("font_color", Color(0.96, 1.0, 0.98, 1.0))
	_hp_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hbox.add_child(_hp_val_label)

	# Compact Icon-Only Buff Badges next to HP card (Overcharge & Spawn Shield)
	var oc_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.03, 0.14, 0.22, 0.88),
		Color(0.02, 0.08, 0.14, 0.92),
		Color(0.32, 0.96, 1.0, 0.82),
		Color(1.0, 0.88, 0.30, 0.96),
		8.0,
		10,
		10,
		5,
		5
	)
	_overcharge_panel = oc_card["panel"] as PanelContainer
	_overcharge_mat = oc_card["mat"] as ShaderMaterial
	_overcharge_panel.anchor_left = 0.0
	_overcharge_panel.anchor_top = 1.0
	_overcharge_panel.anchor_right = 0.0
	_overcharge_panel.anchor_bottom = 1.0
	_overcharge_panel.offset_left = 334.0
	_overcharge_panel.offset_right = 416.0
	_overcharge_panel.offset_top = -62.0
	_overcharge_panel.offset_bottom = -16.0
	_overcharge_panel.visible = false
	_ui_root.add_child(_overcharge_panel)

	var oc_vbox: VBoxContainer = VBoxContainer.new()
	oc_vbox.add_theme_constant_override("separation", 3)
	oc_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	oc_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(oc_card["margin"] as MarginContainer).add_child(oc_vbox)

	var oc_row: HBoxContainer = HBoxContainer.new()
	oc_row.add_theme_constant_override("separation", 5)
	oc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	oc_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_overcharge_bolt.png", Vector2(20.0, 20.0)))
	_overcharge_label = Label.new()
	_overcharge_label.text = "0.0"
	if disp_font != null:
		_overcharge_label.add_theme_font_override("font", disp_font)
	_overcharge_label.add_theme_font_size_override("font_size", 15)
	_overcharge_label.add_theme_color_override("font_color", Color(0.45, 0.98, 1.0, 1.0))
	_overcharge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_row.add_child(_overcharge_label)
	oc_vbox.add_child(oc_row)

	var oc_track: ColorRect = ColorRect.new()
	oc_track.custom_minimum_size = Vector2(56.0, 3.0)
	oc_track.color = Color(0.06, 0.14, 0.22, 0.85)
	oc_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_vbox.add_child(oc_track)
	_overcharge_fill = ColorRect.new()
	_overcharge_fill.size = Vector2(56.0, 3.0)
	_overcharge_fill.color = Color(0.32, 0.96, 1.0, 0.98)
	_overcharge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_track.add_child(_overcharge_fill)

	var sh_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.12, 0.20, 0.88),
		Color(0.02, 0.07, 0.14, 0.92),
		Color(0.34, 0.82, 1.0, 0.78),
		Color(0.45, 0.92, 1.0, 0.96),
		8.0,
		10,
		10,
		5,
		5
	)
	_shield_badge_panel = sh_card["panel"] as PanelContainer
	_shield_badge_panel.anchor_left = 0.0
	_shield_badge_panel.anchor_top = 1.0
	_shield_badge_panel.anchor_right = 0.0
	_shield_badge_panel.anchor_bottom = 1.0
	_shield_badge_panel.offset_left = 334.0
	_shield_badge_panel.offset_right = 408.0
	_shield_badge_panel.offset_top = -114.0
	_shield_badge_panel.offset_bottom = -74.0
	_shield_badge_panel.visible = false
	_ui_root.add_child(_shield_badge_panel)
	var sh_row: HBoxContainer = HBoxContainer.new()
	sh_row.add_theme_constant_override("separation", 5)
	sh_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sh_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_spawn_shield.png", Vector2(20.0, 20.0)))
	_shield_badge_label = Label.new()
	_shield_badge_label.text = "2.0"
	if disp_font != null:
		_shield_badge_label.add_theme_font_override("font", disp_font)
	_shield_badge_label.add_theme_font_size_override("font_size", 15)
	_shield_badge_label.add_theme_color_override("font_color", Color(0.56, 0.92, 1.0, 1.0))
	_shield_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh_row.add_child(_shield_badge_label)
	(sh_card["margin"] as MarginContainer).add_child(sh_row)

	# Bottom-Right: Warm Graphite-Amber Spherical Radar + Minimal Icon Grapple Module
	_radar = SphericalRadar.new()
	_radar.name = "SphericalRadar"
	_radar.anchor_left = 1.0
	_radar.anchor_top = 1.0
	_radar.anchor_right = 1.0
	_radar.anchor_bottom = 1.0
	_radar.offset_left = -160.0
	_radar.offset_right = -24.0
	_radar.offset_top = -194.0
	_radar.offset_bottom = -58.0
	_ui_root.add_child(_radar)

	var gr_card: Dictionary = UIThemeHelper.create_scifi_card(
		HUD_CARD_BG_TOP,
		HUD_CARD_BG_BOT,
		HUD_CARD_BORDER,
		HUD_CARD_ACCENT,
		9.0,
		10,
		10,
		4,
		5
	)
	_grapple_panel = gr_card["panel"] as PanelContainer
	_grapple_mat = gr_card["mat"] as ShaderMaterial
	_grapple_panel.anchor_left = 1.0
	_grapple_panel.anchor_top = 1.0
	_grapple_panel.anchor_right = 1.0
	_grapple_panel.anchor_bottom = 1.0
	_grapple_panel.offset_left = -164.0
	_grapple_panel.offset_right = -20.0
	_grapple_panel.offset_top = -50.0
	_grapple_panel.offset_bottom = -14.0
	_ui_root.add_child(_grapple_panel)

	var gr_vbox: VBoxContainer = VBoxContainer.new()
	gr_vbox.add_theme_constant_override("separation", 3)
	gr_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(gr_card["margin"] as MarginContainer).add_child(gr_vbox)

	var gr_row: HBoxContainer = HBoxContainer.new()
	gr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gr_row.add_theme_constant_override("separation", 6)
	gr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_row.add_child(UIThemeHelper.make_keycap_icon("q_white.png", 16.0))
	gr_row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/weapons/grapple_claw_icon.png", Vector2(18.0, 18.0)))

	_grapple_label = Label.new()
	_grapple_label.text = ""
	if disp_font != null:
		_grapple_label.add_theme_font_override("font", disp_font)
	_grapple_label.add_theme_font_size_override("font_size", 12)
	_grapple_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34, 0.98))
	_grapple_label.visible = false
	_grapple_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_row.add_child(_grapple_label)
	gr_vbox.add_child(gr_row)

	var gr_track: ColorRect = ColorRect.new()
	gr_track.custom_minimum_size = Vector2(120.0, 3.0)
	gr_track.color = Color(0.10, 0.10, 0.12, 0.90)
	gr_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_vbox.add_child(gr_track)

	_grapple_cd_fill = ColorRect.new()
	_grapple_cd_fill.size = Vector2(120.0, 3.0)
	_grapple_cd_fill.color = HUD_BAR_GREEN
	_grapple_cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_track.add_child(_grapple_cd_fill)

	# Top-Left Killfeed stack directly at top corner (no Pause button above it!)
	_killfeed_vbox = VBoxContainer.new()
	_killfeed_vbox.anchor_left = 0.0
	_killfeed_vbox.anchor_top = 0.0
	_killfeed_vbox.offset_left = 18.0
	_killfeed_vbox.offset_top = 14.0
	_killfeed_vbox.offset_right = 340.0
	_killfeed_vbox.offset_bottom = 170.0
	_killfeed_vbox.add_theme_constant_override("separation", 4)
	_killfeed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_killfeed_vbox)

	# Bottom-center non-blocking pickup / locked-weapon visual toast
	_pickup_toast_panel = PanelContainer.new()
	var toast_sb: StyleBoxFlat = StyleBoxFlat.new()
	toast_sb.bg_color = Color(0.04, 0.08, 0.12, 0.84)
	toast_sb.border_color = HUD_CARD_BORDER
	toast_sb.set_border_width_all(1)
	toast_sb.set_corner_radius_all(6)
	toast_sb.content_margin_left = 12.0
	toast_sb.content_margin_right = 12.0
	toast_sb.content_margin_top = 4.0
	toast_sb.content_margin_bottom = 4.0
	_pickup_toast_panel.add_theme_stylebox_override("panel", toast_sb)
	_pickup_toast_panel.anchor_left = 0.5
	_pickup_toast_panel.anchor_top = 1.0
	_pickup_toast_panel.anchor_right = 0.5
	_pickup_toast_panel.anchor_bottom = 1.0
	_pickup_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pickup_toast_panel.offset_top = -126.0
	_pickup_toast_panel.offset_bottom = -88.0
	_pickup_toast_panel.visible = false
	_pickup_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_pickup_toast_panel)
	var toast_row: HBoxContainer = HBoxContainer.new()
	toast_row.add_theme_constant_override("separation", 8)
	toast_row.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickup_toast_panel.add_child(toast_row)
	_pickup_toast_icon_rect = UIThemeHelper.make_icon_rect("res://assets/ui/weapons/blaster_icon_3.png", Vector2(56.0, 24.0))
	toast_row.add_child(_pickup_toast_icon_rect)
	_pickup_toast_lbl = Label.new()
	if disp_font != null:
		_pickup_toast_lbl.add_theme_font_override("font", disp_font)
	_pickup_toast_lbl.add_theme_font_size_override("font_size", 15)
	_pickup_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_row.add_child(_pickup_toast_lbl)

	# Non-pausing PvP Respawn Banner
	var r_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.11, 0.04, 0.06, 0.90),
		Color(0.05, 0.02, 0.04, 0.94),
		Color(1.0, 0.36, 0.28, 0.80),
		Color(1.0, 0.82, 0.28, 0.96),
		16.0, 24, 24, 16, 16
	)
	_respawn_overlay = r_card["panel"] as PanelContainer
	_respawn_overlay.anchor_left = 0.5
	_respawn_overlay.anchor_top = 0.5
	_respawn_overlay.anchor_right = 0.5
	_respawn_overlay.anchor_bottom = 0.5
	_respawn_overlay.offset_left = -250.0
	_respawn_overlay.offset_right = 250.0
	_respawn_overlay.offset_top = -54.0
	_respawn_overlay.offset_bottom = 54.0
	_respawn_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_respawn_overlay.visible = false
	_ui_root.add_child(_respawn_overlay)
	var r_vbox: VBoxContainer = VBoxContainer.new()
	r_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r_vbox.add_theme_constant_override("separation", 6)
	(r_card["margin"] as MarginContainer).add_child(r_vbox)
	_respawn_title = Label.new()
	_respawn_title.text = "ВАС УСТРАНИЛ: БОЕЦ"
	_respawn_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_respawn_title.add_theme_font_override("font", disp_font)
	_respawn_title.add_theme_font_size_override("font_size", 22)
	_respawn_title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.34, 1.0))
	r_vbox.add_child(_respawn_title)
	_respawn_sub = Label.new()
	_respawn_sub.text = "Возрождение в укрытии через 3.0 с"
	_respawn_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_respawn_sub.add_theme_font_size_override("font_size", 14)
	_respawn_sub.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62, 0.96))
	r_vbox.add_child(_respawn_sub)

	# Hold-Tab Clean Classic Scoreboard Overlay (no weapon list!)
	var sb_card: Dictionary = UIThemeHelper.create_scifi_card(
		HUD_CARD_BG_TOP,
		HUD_CARD_BG_BOT,
		HUD_CARD_BORDER,
		HUD_CARD_ACCENT,
		18.0, 22, 22, 16, 16
	)
	_scoreboard_card = sb_card["panel"] as PanelContainer
	_scoreboard_card.anchor_left = 0.5
	_scoreboard_card.anchor_top = 0.5
	_scoreboard_card.anchor_right = 0.5
	_scoreboard_card.anchor_bottom = 0.5
	_scoreboard_card.offset_left = -260.0
	_scoreboard_card.offset_right = 260.0
	_scoreboard_card.offset_top = -155.0
	_scoreboard_card.offset_bottom = 155.0
	_scoreboard_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_card.visible = false
	_ui_root.add_child(_scoreboard_card)
	var sb_vbox: VBoxContainer = VBoxContainer.new()
	sb_vbox.add_theme_constant_override("separation", 8)
	(sb_card["margin"] as MarginContainer).add_child(sb_vbox)
	var sb_title: Label = Label.new()
	sb_title.text = "ТАБЛИЦА БОЙЦОВ"
	sb_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		sb_title.add_theme_font_override("font", disp_font)
	sb_title.add_theme_font_size_override("font_size", 20)
	sb_title.add_theme_color_override("font_color", Color(0.88, 0.98, 0.94, 1.0))
	sb_vbox.add_child(sb_title)
	_scoreboard_hdr_info = Label.new()
	_scoreboard_hdr_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scoreboard_hdr_info.add_theme_font_size_override("font_size", 11)
	_scoreboard_hdr_info.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78, 0.90))
	sb_vbox.add_child(_scoreboard_hdr_info)
	var col_hdr: HBoxContainer = HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 12)
	var h_nm: Label = Label.new(); h_nm.text = "БОЕЦ"; h_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h_nm.add_theme_font_size_override("font_size", 11); h_nm.add_theme_color_override("font_color", Color(0.7, 0.88, 0.82, 0.78))
	var h_k: Label = Label.new(); h_k.text = "ФРАГИ"; h_k.custom_minimum_size = Vector2(56.0, 0.0); h_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_k.add_theme_font_size_override("font_size", 11); h_k.add_theme_color_override("font_color", Color(0.7, 0.88, 0.82, 0.78))
	var h_d: Label = Label.new(); h_d.text = "СМЕРТИ"; h_d.custom_minimum_size = Vector2(56.0, 0.0); h_d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_d.add_theme_font_size_override("font_size", 11); h_d.add_theme_color_override("font_color", Color(0.7, 0.88, 0.82, 0.78))
	var h_s: Label = Label.new(); h_s.text = "СТАТУС"; h_s.custom_minimum_size = Vector2(64.0, 0.0); h_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h_s.add_theme_font_size_override("font_size", 11); h_s.add_theme_color_override("font_color", Color(0.7, 0.88, 0.82, 0.78))
	col_hdr.add_child(h_nm); col_hdr.add_child(h_k); col_hdr.add_child(h_d); col_hdr.add_child(h_s)
	sb_vbox.add_child(col_hdr)
	sb_vbox.add_child(HSeparator.new())
	_scoreboard_list = VBoxContainer.new()
	_scoreboard_list.add_theme_constant_override("separation", 6)
	sb_vbox.add_child(_scoreboard_list)

	# Pause ("ИГРА ОСТАНОВЛЕНА") & Game Over ("ВЫ ПОГИБЛИ") overlays
	_pause_overlay = _build_pause_overlay()
	_pause_overlay.visible = false
	_ui_root.add_child(_pause_overlay)

	_gameover_overlay = _build_gameover_overlay()
	_gameover_overlay.visible = false
	_ui_root.add_child(_gameover_overlay)

	_victory_overlay = _build_victory_overlay()
	_victory_overlay.visible = false
	_ui_root.add_child(_victory_overlay)


func _build_crosshair(disp_font: Font) -> void:
	var scope_overlay: _SniperScopeOverlay = _SniperScopeOverlay.new()
	scope_overlay.hud = self
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(scope_overlay)
	_sniper_scope = scope_overlay

	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_crosshair_root)

	var acc: _CrosshairAccent = _CrosshairAccent.new()
	acc.hud = self
	acc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(acc)
	_crosshair_accent = acc

	# Dark contrast outlines behind crosshair dot & ticks (readable against the bright sun)
	_dot_bg = ColorRect.new()
	_dot_bg.color = Color(0.0, 0.0, 0.0, 0.55)
	_dot_bg.size = Vector2(4.0, 4.0)
	_dot_bg.position = Vector2(-2.0, -2.0)
	_dot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_dot_bg)

	_line_bgs.clear()
	for sz: Vector2 in [
		Vector2(line_thickness + 2.0, line_length + 2.0),
		Vector2(line_thickness + 2.0, line_length + 2.0),
		Vector2(line_length + 2.0, line_thickness + 2.0),
		Vector2(line_length + 2.0, line_thickness + 2.0),
	]:
		var bg_r: ColorRect = _make_rect(sz)
		bg_r.color = Color(0.0, 0.0, 0.0, 0.55)
		_line_bgs.append(bg_r)

	_dot = ColorRect.new()
	_dot.color = Color(1.0, 1.0, 1.0, 0.94)
	_dot.size = Vector2(2.0, 2.0)
	_dot.position = Vector2(-1.0, -1.0)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_dot)

	_line_top = _make_rect(Vector2(line_thickness, line_length))
	_line_bottom = _make_rect(Vector2(line_thickness, line_length))
	_line_left = _make_rect(Vector2(line_length, line_thickness))
	_line_right = _make_rect(Vector2(line_length, line_thickness))
	_update_center_dot_size()
	_update_crosshair_rects()

	# Diagonal dual-hitmarker ticks for headshots and kills.
	var crit_angles: Array[float] = [deg_to_rad(45.0), deg_to_rad(135.0), deg_to_rad(225.0), deg_to_rad(315.0)]
	for ang: float in crit_angles:
		var mark: ColorRect = ColorRect.new()
		mark.size = Vector2(11.0, 2.6)
		mark.pivot_offset = Vector2(0.0, 1.3)
		var dir_v: Vector2 = Vector2(cos(ang), sin(ang))
		mark.position = dir_v * 6.5 - Vector2(0.0, 1.3)
		mark.rotation = ang
		mark.color = Color(1.0, 0.85, 0.2, 0.0)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(mark)
		_crit_marks.append(mark)

	# Framed under-reticle reload & railgun charge indicator (auto-hides when full/idle).
	_reload_root = Control.new()
	_reload_root.position = Vector2(-50.0, 30.0)
	_reload_root.size = Vector2(100.0, 28.0)
	_reload_root.visible = false
	_reload_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_reload_root)

	var charge_bg: ColorRect = ColorRect.new()
	charge_bg.position = Vector2(0.0, -5.0)
	charge_bg.size = Vector2(100.0, 3.5)
	charge_bg.color = Color(0.04, 0.08, 0.14, 0.65)
	charge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_root.add_child(charge_bg)

	_charge_fill = ColorRect.new()
	_charge_fill.position = Vector2(0.0, -5.0)
	_charge_fill.size = Vector2(0.0, 3.5)
	_charge_fill.color = Color(0.88, 0.45, 1.0, 0.98)
	_charge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_root.add_child(_charge_fill)

	var reload_frame: ColorRect = ColorRect.new()
	reload_frame.position = Vector2(-1.0, -1.0)
	reload_frame.size = Vector2(102.0, 9.0)
	reload_frame.color = Color(0.32, 0.88, 0.98, 0.48)
	reload_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_root.add_child(reload_frame)

	var reload_bg: ColorRect = ColorRect.new()
	reload_bg.size = Vector2(100.0, 7.0)
	reload_bg.color = Color(0.04, 0.08, 0.13, 0.86)
	reload_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_root.add_child(reload_bg)

	_reload_fill = ColorRect.new()
	_reload_fill.size = Vector2(0.0, 7.0)
	_reload_fill.color = Color(0.28, 0.92, 0.96, 0.96)
	_reload_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reload_bg.add_child(_reload_fill)

	_reload_hint_label = Label.new()
	_reload_hint_label.position = Vector2(-26.0, 9.0)
	_reload_hint_label.size = Vector2(152.0, 18.0)
	_reload_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_reload_hint_label.add_theme_font_override("font", disp_font)
	_reload_hint_label.add_theme_font_size_override("font_size", 10)
	_reload_hint_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_reload_hint_label.add_theme_constant_override("shadow_offset_x", 1)
	_reload_hint_label.add_theme_constant_override("shadow_offset_y", 1)
	_reload_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_root.add_child(_reload_hint_label)


func _build_pause_overlay() -> ColorRect:
	var disp_font: Font = UIThemeHelper.get_display_font()
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.08, 0.66)

	var p_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.05, 0.10, 0.17, 0.94),
		Color(0.02, 0.05, 0.10, 0.96),
		Color(0.32, 0.88, 0.96, 0.64),
		Color(0.38, 0.96, 1.0, 0.98),
		20.0,
		28,
		28,
		26,
		26
	)
	var card: PanelContainer = p_card["panel"] as PanelContainer
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -212.0
	card.offset_right = 212.0
	card.offset_top = -194.0
	card.offset_bottom = 194.0
	dim.add_child(card)
	_pause_main_card = card

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	(p_card["margin"] as MarginContainer).add_child(vbox)

	var title: Label = Label.new()
	title.text = "ИГРА ОСТАНОВЛЕНА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		title.add_theme_font_override("font", disp_font)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.64))
	vbox.add_child(title)

	var sub_sep: HSeparator = HSeparator.new()
	vbox.add_child(sub_sep)

	var resume_btn: Button = UIThemeHelper.make_scifi_button(
		"ПРОДОЛЖИТЬ",
		Vector2(300.0, 48.0),
		17,
		Color(0.08, 0.42, 0.34, 0.94),
		Color(0.12, 0.58, 0.46, 1.0),
		Color(0.32, 0.94, 0.72, 0.78),
		Color(0.45, 1.0, 0.80, 1.0)
	)
	resume_btn.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(resume_btn)

	var controls_btn: Button = UIThemeHelper.make_scifi_button(
		"НАСТРОЙКИ И УПРАВЛЕНИЕ",
		Vector2(300.0, 46.0),
		15,
		Color(0.08, 0.16, 0.28, 0.94),
		Color(0.14, 0.26, 0.42, 1.0),
		Color(0.98, 0.78, 0.34, 0.68),
		Color(1.0, 0.86, 0.38, 1.0)
	)
	controls_btn.pressed.connect(func() -> void:
		if _pause_main_card != null:
			_pause_main_card.visible = false
		if _pause_controls_card != null:
			_pause_controls_card.visible = true
		if _pause_settings_panel != null:
			_pause_settings_panel.refresh_from_settings()
	)
	vbox.add_child(controls_btn)

	var restart_btn: Button = UIThemeHelper.make_scifi_button(
		"НАЧАТЬ ЗАНОВО (F5)",
		Vector2(300.0, 46.0),
		16,
		Color(0.08, 0.18, 0.30, 0.94),
		Color(0.13, 0.28, 0.44, 1.0),
		Color(0.32, 0.84, 0.96, 0.68),
		Color(0.42, 0.96, 1.0, 1.0)
	)
	restart_btn.pressed.connect(func() -> void: restart_pressed.emit())
	_pause_restart_btn = restart_btn
	vbox.add_child(restart_btn)

	var switch_btn: Button = UIThemeHelper.make_scifi_button(
		"СМЕНИТЬ КОМАНДУ (СИНИЕ ⇄ КРАСНЫЕ)",
		Vector2(300.0, 42.0),
		12,
		Color(0.08, 0.22, 0.42, 0.94),
		Color(0.14, 0.34, 0.62, 1.0),
		Color(0.28, 0.72, 1.0, 0.78),
		Color(0.55, 0.88, 1.0, 1.0)
	)
	switch_btn.pressed.connect(func() -> void: switch_team_pressed.emit())
	switch_btn.visible = false
	_pause_switch_team_btn = switch_btn
	vbox.add_child(switch_btn)

	_pause_ip_label = Label.new()
	_pause_ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_ip_label.add_theme_font_size_override("font_size", 12)
	_pause_ip_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 0.95))
	_pause_ip_label.visible = false
	vbox.add_child(_pause_ip_label)

	var menu_btn: Button = UIThemeHelper.make_scifi_button(
		"В ГЛАВНОЕ МЕНЮ",
		Vector2(300.0, 46.0),
		17,
		Color(0.24, 0.09, 0.12, 0.94),
		Color(0.38, 0.14, 0.18, 1.0),
		Color(0.96, 0.42, 0.36, 0.65),
		Color(1.0, 0.52, 0.42, 1.0)
	)
	menu_btn.pressed.connect(func() -> void: main_menu_pressed.emit())
	vbox.add_child(menu_btn)

	# Switchable centered controls reference card (replaces pause card cleanly without overlapping).
	var c_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.05, 0.10, 0.17, 0.95),
		Color(0.02, 0.05, 0.10, 0.97),
		Color(0.98, 0.78, 0.34, 0.62),
		Color(1.0, 0.86, 0.38, 0.98),
		20.0,
		26,
		26,
		22,
		22
	)
	var ctrl_card: PanelContainer = c_card["panel"] as PanelContainer
	ctrl_card.mouse_filter = Control.MOUSE_FILTER_STOP
	ctrl_card.anchor_left = 0.5
	ctrl_card.anchor_top = 0.5
	ctrl_card.anchor_right = 0.5
	ctrl_card.anchor_bottom = 0.5
	ctrl_card.offset_left = -280.0
	ctrl_card.offset_right = 280.0
	ctrl_card.offset_top = -270.0
	ctrl_card.offset_bottom = 270.0
	ctrl_card.visible = false
	dim.add_child(ctrl_card)
	_pause_controls_card = ctrl_card

	var ctrl_vbox: VBoxContainer = VBoxContainer.new()
	ctrl_vbox.add_theme_constant_override("separation", 10)
	(c_card["margin"] as MarginContainer).add_child(ctrl_vbox)

	var ctrl_title: Label = Label.new()
	ctrl_title.text = "НАСТРОЙКИ И УПРАВЛЕНИЕ"
	ctrl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		ctrl_title.add_theme_font_override("font", disp_font)
	ctrl_title.add_theme_font_size_override("font_size", 20)
	ctrl_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	ctrl_vbox.add_child(ctrl_title)

	var ctrl_sep: HSeparator = HSeparator.new()
	ctrl_vbox.add_child(ctrl_sep)

	_pause_settings_panel = SettingsPanel.new()
	ctrl_vbox.add_child(_pause_settings_panel)

	var back_btn: Button = UIThemeHelper.make_scifi_button(
		"НАЗАД",
		Vector2(240.0, 42.0),
		16,
		Color(0.08, 0.18, 0.30, 0.94),
		Color(0.14, 0.28, 0.44, 1.0),
		Color(0.32, 0.84, 0.96, 0.65),
		Color(0.45, 0.96, 1.0, 1.0)
	)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_btn.pressed.connect(func() -> void:
		if _pause_controls_card != null:
			_pause_controls_card.visible = false
		if _pause_main_card != null:
			_pause_main_card.visible = true
	)
	ctrl_vbox.add_child(back_btn)

	return dim


func _build_gameover_overlay() -> ColorRect:
	var disp_font: Font = UIThemeHelper.get_display_font()
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.14, 0.02, 0.03, 0.72)

	var g_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.11, 0.04, 0.06, 0.95),
		Color(0.06, 0.02, 0.03, 0.97),
		Color(0.98, 0.32, 0.26, 0.78),
		Color(1.0, 0.48, 0.30, 1.0),
		20.0,
		28,
		28,
		26,
		26
	)
	var card: PanelContainer = g_card["panel"] as PanelContainer
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -225.0
	card.offset_right = 225.0
	card.offset_top = -170.0
	card.offset_bottom = 170.0
	dim.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	(g_card["margin"] as MarginContainer).add_child(vbox)

	var skull_top: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_elim_skull.png", Vector2(46.0, 46.0))
	skull_top.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(skull_top)

	var title: Label = Label.new()
	title.text = "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		title.add_theme_font_override("font", disp_font)
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.30))
	vbox.add_child(title)

	_gameover_stats = Label.new()
	_gameover_stats.text = "СЧЁТ: 0   •   ФРАГОВ: 0"
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_gameover_stats.add_theme_font_override("font", disp_font)
	_gameover_stats.add_theme_font_size_override("font_size", 16)
	_gameover_stats.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	vbox.add_child(_gameover_stats)

	var replay_btn: Button = UIThemeHelper.make_scifi_button(
		"СЫГРАТЬ СНОВА",
		Vector2(300.0, 48.0),
		18,
		Color(0.08, 0.42, 0.34, 0.94),
		Color(0.12, 0.58, 0.46, 1.0),
		Color(0.32, 0.94, 0.72, 0.78),
		Color(0.45, 1.0, 0.80, 1.0)
	)
	replay_btn.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(replay_btn)

	var menu_btn: Button = UIThemeHelper.make_scifi_button(
		"В ГЛАВНОЕ МЕНЮ",
		Vector2(300.0, 46.0),
		17,
		Color(0.24, 0.09, 0.12, 0.94),
		Color(0.38, 0.14, 0.18, 1.0),
		Color(0.96, 0.42, 0.36, 0.65),
		Color(1.0, 0.52, 0.42, 1.0)
	)
	menu_btn.pressed.connect(func() -> void: main_menu_pressed.emit())
	vbox.add_child(menu_btn)

	return dim


func _build_victory_overlay() -> ColorRect:
	var disp_font: Font = UIThemeHelper.get_display_font()
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.05, 0.10, 0.70)

	var v_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.18, 0.95),
		Color(0.02, 0.05, 0.10, 0.97),
		Color(1.0, 0.86, 0.28, 0.86),
		Color(1.0, 0.86, 0.28, 1.0),
		22.0, 30, 30, 26, 26
	)
	_victory_card_mat = v_card["mat"] as ShaderMaterial
	var card: PanelContainer = v_card["panel"] as PanelContainer
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -280.0
	card.offset_right = 280.0
	card.offset_top = -176.0
	card.offset_bottom = 176.0
	dim.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	(v_card["margin"] as MarginContainer).add_child(vbox)

	var star_top: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_score_star.png", Vector2(46.0, 46.0))
	star_top.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(star_top)

	_victory_title = Label.new()
	_victory_title.text = "ПОБЕДА!"
	_victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_victory_title.add_theme_font_override("font", disp_font)
	_victory_title.add_theme_font_size_override("font_size", 28)
	_victory_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42, 1.0))
	vbox.add_child(_victory_title)

	_victory_sub = Label.new()
	_victory_sub.text = "СЧЁТ: 40"
	_victory_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_sub.add_theme_font_size_override("font_size", 16)
	_victory_sub.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.96))
	vbox.add_child(_victory_sub)

	_victory_timer_lbl = Label.new()
	_victory_timer_lbl.text = "Автозапуск нового раунда через 8.0 с"
	_victory_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_timer_lbl.add_theme_font_size_override("font_size", 13)
	_victory_timer_lbl.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0, 0.88))
	vbox.add_child(_victory_timer_lbl)

	_victory_new_match_btn = UIThemeHelper.make_scifi_button(
		"НОВЫЙ МАТЧ СЕЙЧАС",
		Vector2(300.0, 46.0),
		16,
		Color(0.08, 0.42, 0.34, 0.95),
		Color(0.12, 0.58, 0.46, 1.0),
		Color(0.32, 0.96, 0.74, 0.82),
		Color(0.48, 1.0, 0.82, 1.0)
	)
	_victory_new_match_btn.pressed.connect(func() -> void: new_match_pressed.emit())
	vbox.add_child(_victory_new_match_btn)

	var menu_btn: Button = UIThemeHelper.make_scifi_button(
		"В ГЛАВНОЕ МЕНЮ",
		Vector2(300.0, 42.0),
		16,
		Color(0.24, 0.09, 0.12, 0.94),
		Color(0.38, 0.14, 0.18, 1.0),
		Color(0.96, 0.42, 0.36, 0.65),
		Color(1.0, 0.52, 0.42, 1.0)
	)
	menu_btn.pressed.connect(func() -> void: main_menu_pressed.emit())
	vbox.add_child(menu_btn)

	return dim


func _get_active_weapon_accent() -> Color:
	if _weapon_index >= 0 and _weapon_index < WeaponShooter.WEAPON_SPECS.size():
		return WeaponShooter.WEAPON_SPECS[_weapon_index].get("color", Color(0.36, 0.94, 1.0, 1.0)) as Color
	return Color(0.36, 0.94, 1.0, 1.0)


func _update_weapon_card_visuals() -> void:
	var is_empty: bool = (_ammo_cur <= 0)
	if _weapon_icon_rect != null:
		_weapon_icon_rect.modulate = Color(1.0, 0.55, 0.52, 0.92) if is_empty else Color.WHITE
	if _weapon_card_mat != null:
		if is_empty:
			var blink: float = 0.70 + 0.30 * sin(_pulse_time * 9.0)
			_weapon_card_mat.set_shader_parameter("border_color", Color(0.98, 0.28, 0.22, 0.65 + 0.30 * blink))
			_weapon_card_mat.set_shader_parameter("accent_color", Color(1.0, 0.32, 0.26, 1.0))
		else:
			_weapon_card_mat.set_shader_parameter("border_color", HUD_CARD_BORDER)
			_weapon_card_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)


func _update_grapple_badge() -> void:
	if _grapple_label == null or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var full_w: float = 120.0
	if _player_ref.is_grappling():
		_grapple_label.visible = false
		if _grapple_cd_fill != null:
			_grapple_cd_fill.size.x = full_w
			_grapple_cd_fill.color = HUD_CARD_ACCENT
		if _grapple_mat != null:
			_grapple_mat.set_shader_parameter("border_color", HUD_CARD_BORDER)
			_grapple_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)
	else:
		var rem: float = _player_ref.get_grapple_cooldown_remaining()
		if rem > 0.05:
			_grapple_label.visible = true
			_grapple_label.text = "%.1f" % rem
			_grapple_label.add_theme_color_override("font_color", Color(0.76, 0.96, 0.86, 0.92))
			if _grapple_cd_fill != null:
				_grapple_cd_fill.size.x = full_w * clampf(1.0 - rem / GRAPPLE_MAX_COOLDOWN, 0.0, 1.0)
				_grapple_cd_fill.color = Color(0.98, 0.72, 0.24, 0.88)
			if _grapple_mat != null:
				_grapple_mat.set_shader_parameter("border_color", Color(0.18, 0.58, 0.44, 0.48))
				_grapple_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)
		else:
			_grapple_label.visible = false
			if _grapple_cd_fill != null:
				_grapple_cd_fill.size.x = full_w
				_grapple_cd_fill.color = HUD_BAR_GREEN
			if _grapple_mat != null:
				_grapple_mat.set_shader_parameter("border_color", HUD_CARD_BORDER)
				_grapple_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)


func _update_hp_bars() -> void:
	if _hp_lag_bar != null:
		var lag_px: float = 180.0 * _hp_lag_ratio
		if absf(lag_px - _last_hp_lag_px) > 0.1:
			_last_hp_lag_px = lag_px
			_hp_lag_bar.size.x = lag_px
	if _hp_fill_bar != null:
		var fill_px: float = 180.0 * _hp_ratio
		if absf(fill_px - _last_hp_bar_px) > 0.1:
			_last_hp_bar_px = fill_px
			_hp_fill_bar.size.x = fill_px
		if _hp_ratio > 0.55:
			_hp_fill_bar.color = Color(0.22, 0.88, 0.48, 0.98)
			if _hp_card_mat != null:
				_hp_card_mat.set_shader_parameter("border_color", Color(0.26, 0.88, 0.62, 0.56))
				_hp_card_mat.set_shader_parameter("accent_color", Color(0.28, 0.96, 0.68, 0.95))
		elif _hp_ratio > 0.25:
			_hp_fill_bar.color = Color(0.98, 0.74, 0.18, 0.98)
			if _hp_card_mat != null:
				_hp_card_mat.set_shader_parameter("border_color", Color(0.98, 0.76, 0.24, 0.72))
				_hp_card_mat.set_shader_parameter("accent_color", Color(1.0, 0.86, 0.30, 0.98))
		else:
			var blink: float = 0.70 + 0.30 * sin(_pulse_time * 9.0)
			_hp_fill_bar.color = Color(0.98 * blink, 0.22, 0.20, 0.98)
			if _hp_card_mat != null:
				_hp_card_mat.set_shader_parameter("border_color", Color(0.98, 0.28, 0.22, 0.65 + 0.30 * blink))
				_hp_card_mat.set_shader_parameter("accent_color", Color(1.0, 0.32, 0.26, 1.0))


func _update_shield_bars() -> void:
	if _shield_lag_bar != null:
		var lag_px: float = 180.0 * _shield_lag_ratio
		if absf(lag_px - _last_shield_lag_px) > 0.1:
			_last_shield_lag_px = lag_px
			_shield_lag_bar.size.x = lag_px
	if _shield_fill_bar != null:
		var fill_px: float = 180.0 * _shield_ratio
		if absf(fill_px - _last_shield_bar_px) > 0.1:
			_last_shield_bar_px = fill_px
			_shield_fill_bar.size.x = fill_px
		if _shield_ratio <= 0.005:
			_shield_fill_bar.color = Color(0.20, 0.45, 0.65, 0.35)
			if _shield_card_mat != null:
				_shield_card_mat.set_shader_parameter("border_color", Color(0.32, 0.56, 0.78, 0.42))
				_shield_card_mat.set_shader_parameter("accent_color", Color(0.40, 0.76, 1.0, 0.45))
		elif _shield_ratio < 0.30:
			var sh_pulse: float = 0.76 + 0.24 * sin(_pulse_time * 10.0)
			_shield_fill_bar.color = Color(0.28, 0.84, 1.0, 0.96 * sh_pulse)
			if _shield_card_mat != null:
				_shield_card_mat.set_shader_parameter("border_color", Color(0.32, 0.86, 1.0, 0.70))
				_shield_card_mat.set_shader_parameter("accent_color", Color(0.46, 0.94, 1.0, 0.98))
		else:
			_shield_fill_bar.color = Color(0.20, 0.78, 1.0, 0.98)
			if _shield_card_mat != null:
				_shield_card_mat.set_shader_parameter("border_color", HUD_CARD_BORDER)
				_shield_card_mat.set_shader_parameter("accent_color", HUD_CARD_ACCENT)


func _apply_crosshair_visuals() -> void:
	var is_hit: bool = _hitmarker_timer > 0.0
	var grappling: bool = _player_ref != null and is_instance_valid(_player_ref) and _player_ref.is_grappling()
	var line_alpha: float = 0.96 if is_hit else lerpf(0.92, 0.0, clampf(_ads_blend * 1.35, 0.0, 1.0))
	var dot_alpha: float = 0.96 if is_hit else lerpf(0.94, 0.0, clampf(_ads_blend * 1.35, 0.0, 1.0))
	var base_rgb: Color = Color(1.0, 0.35, 0.2) if is_hit else Color(1.0, 1.0, 1.0)
	var dot_rgb: Color = base_rgb
	if grappling and not is_hit:
		line_alpha *= 0.22
		dot_rgb = Color(0.36, 0.96, 1.0)
		dot_alpha = 0.85
	if is_hit and _hitmarker_is_crit:
		base_rgb = Color(1.0, 0.84, 0.16)
		dot_rgb = base_rgb
	elif is_hit and _hitmarker_is_kill:
		base_rgb = Color(1.0, 0.24, 0.18)
		dot_rgb = base_rgb
	var line_col: Color = Color(base_rgb.r, base_rgb.g, base_rgb.b, line_alpha)
	var bg_col: Color = Color(0.0, 0.0, 0.0, line_alpha * 0.56)
	if _dot != null:
		_dot.color = Color(dot_rgb.r, dot_rgb.g, dot_rgb.b, dot_alpha)
	if _dot_bg != null:
		_dot_bg.color = Color(0.0, 0.0, 0.0, dot_alpha * 0.56)
	if _line_top != null:
		_line_top.color = line_col
		_line_bottom.color = line_col
		_line_left.color = line_col
		_line_right.color = line_col
	for bgr: ColorRect in _line_bgs:
		bgr.color = bg_col
	var crit_alpha: float = clampf(_hitmarker_timer / 0.18, 0.0, 1.0) if (is_hit and (_hitmarker_is_crit or _hitmarker_is_kill)) else 0.0
	var crit_rgb: Color = Color(1.0, 0.84, 0.16, crit_alpha) if _hitmarker_is_crit else Color(1.0, 0.26, 0.20, crit_alpha)
	for mark: ColorRect in _crit_marks:
		mark.color = crit_rgb


func _update_reload_bar() -> void:
	if _reload_root == null or _reload_fill == null:
		return
	var ammo_ratio: float = float(_ammo_cur) / float(maxi(_ammo_max, 1))
	var low_ammo: bool = _ammo_max >= 4 and _ammo_cur > 0 and ammo_ratio <= 0.25
	var show_bar: bool = _is_reloading or _ammo_cur <= 0 or _charge_ratio > 0.02 or low_ammo
	_reload_root.visible = show_bar
	if not show_bar:
		return

	if _is_reloading:
		_reload_fill.size.x = 100.0 * _reload_progress
		_reload_fill.color = Color(0.28, 0.96, 1.0, 0.96).lerp(Color(1.0, 0.88, 0.30, 0.98), _reload_progress)
	elif _ammo_cur <= 0:
		var blink: float = 0.62 + 0.38 * sin(_pulse_time * 14.0)
		_reload_fill.size.x = 100.0
		_reload_fill.color = Color(1.0 * blink, 0.22, 0.18, 0.98)
	elif low_ammo:
		_reload_fill.size.x = 100.0 * ammo_ratio
		_reload_fill.color = Color(1.0, 0.78, 0.22, 0.96)
	else:
		_reload_fill.size.x = 0.0

	if _charge_fill != null:
		_charge_fill.visible = _charge_ratio > 0.02
		_charge_fill.size.x = 100.0 * _charge_ratio

	if _reload_hint_label != null:
		if _is_reloading:
			_reload_hint_label.text = "R  %.1f" % _reload_rem_sec
			_reload_hint_label.add_theme_color_override("font_color", Color(0.38, 0.96, 1.0, 0.98))
		elif _ammo_cur <= 0:
			_reload_hint_label.text = "[R]"
			_reload_hint_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 0.98))
		elif low_ammo:
			_reload_hint_label.text = "[R]"
			_reload_hint_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24, 0.98))
		else:
			_reload_hint_label.text = ""


func _make_rect(rect_size: Vector2) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = Color(1.0, 1.0, 1.0, 0.92)
	r.size = rect_size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(r)
	return r


func _update_center_dot_size() -> void:
	var is_sniper: bool = (_weapon_index >= 4)
	var dot_sz: float = 2.0 if is_sniper else 1.0
	var bg_sz: float = 4.0 if is_sniper else 2.0
	if _dot != null:
		_dot.size = Vector2(dot_sz, dot_sz)
		_dot.position = Vector2(-dot_sz * 0.5, -dot_sz * 0.5)
	if _dot_bg != null:
		_dot_bg.size = Vector2(bg_sz, bg_sz)
		_dot_bg.position = Vector2(-bg_sz * 0.5, -bg_sz * 0.5)


func _update_crosshair_rects() -> void:
	if _line_top == null:
		return
	var half_t: float = line_thickness * 0.5
	_line_top.position = Vector2(-half_t, -_current_gap - line_length)
	_line_bottom.position = Vector2(-half_t, _current_gap)
	_line_left.position = Vector2(-_current_gap - line_length, -half_t)
	_line_right.position = Vector2(_current_gap, -half_t)
	if _line_bgs.size() == 4:
		_line_bgs[0].position = _line_top.position - Vector2(1.0, 1.0)
		_line_bgs[1].position = _line_bottom.position - Vector2(1.0, 1.0)
		_line_bgs[2].position = _line_left.position - Vector2(1.0, 1.0)
		_line_bgs[3].position = _line_right.position - Vector2(1.0, 1.0)
