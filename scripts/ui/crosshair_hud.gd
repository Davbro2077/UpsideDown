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

var _current_gap: float = 5.0
var _target_gap: float = 5.0
var _ads_blend: float = 0.0
var _overcharge_glow: float = 0.0
var _damage_flash: float = 0.0
var _hp_ratio: float = 1.0
var _hp_lag_ratio: float = 1.0
var _gfx_mode_label: String = "Высокое GI"
var _hitmarker_timer: float = 0.0
var _hitmarker_is_crit: bool = false
var _hitmarker_is_kill: bool = false
var _ammo_cur: int = 24
var _ammo_max: int = 24
var _is_reloading: bool = false
var _reload_progress: float = 0.0
var _reload_rem_sec: float = 0.0
var _slot_ammo_empty: Array[bool] = [false, false, false, false, false, false]
var _slot_unlocked: Array[bool] = [true, true, true, false, false, false]
var _pickup_toast_lbl: Label = null
var _pickup_toast_timer: float = 0.0
var _charge_ratio: float = 0.0
var _pulse_time: float = 0.0
var _scope_kick_pos: Vector2 = Vector2.ZERO
var _scope_kick_vel: Vector2 = Vector2.ZERO
var _scope_flare: float = 0.0
var _rng_hud: RandomNumberGenerator = RandomNumberGenerator.new()
var _fps_timer: float = 0.0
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
var _stats_panel: PanelContainer = null
var _stats_card_mat: ShaderMaterial = null
var _score_val_label: Label = null
var _targets_val_label: Label = null
var _combo_pill: PanelContainer = null
var _combo_label: Label = null
var _mode_val_label: Label = null
var _kd_val_label: Label = null
var _weapon_icon_rect: TextureRect = null
var _weapon_name_label: Label = null
var _weapon_ammo_label: Label = null
var _weapon_slot_pills: Array[PanelContainer] = []
var _weapon_slot_labels: Array[Label] = []
var _fps_label: Label = null

var _overcharge_panel: PanelContainer = null
var _overcharge_mat: ShaderMaterial = null
var _overcharge_label: Label = null
var _overcharge_fill: ColorRect = null

var _hp_panel: PanelContainer = null
var _hp_card_mat: ShaderMaterial = null
var _hp_val_label: Label = null
var _hp_lag_bar: ColorRect = null
var _hp_fill_bar: ColorRect = null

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
var _shield_badge_label: Label = null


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
			# Shotgun pellet ring arcs
			var rad: float = maxf(g + 8.0, 15.0)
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
		var ring_c: Vector2 = c + hud._scope_kick_pos
		var ret_c: Vector2 = c + hud._scope_kick_pos * 0.58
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
	if _scope_kick_pos.length() > 48.0:
		_scope_kick_pos = _scope_kick_pos.normalized() * 48.0
	_scope_flare = lerpf(_scope_flare, 0.0, clampf(delta * 9.5, 0.0, 1.0))
	_update_crosshair_rects()

	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
	_apply_crosshair_visuals()
	if _crosshair_accent != null:
		_crosshair_accent.queue_redraw()
	if _sniper_scope != null:
		_sniper_scope.queue_redraw()
	_update_reload_bar()

	if _damage_flash > 0.0:
		_damage_flash = maxf(_damage_flash - delta * 2.4, 0.0)

	var critical_pulse: float = 0.0
	if _hp_ratio < 0.25 and _hp_ratio > 0.0:
		critical_pulse = (0.5 + 0.5 * sin(_pulse_time * 7.5)) * 0.45

	if _vignette_mat != null:
		var scope_a: float = _get_sniper_scope_alpha()
		_vignette_mat.set_shader_parameter("vignette_intensity", clampf(lerpf(lerpf(0.17, 0.31, _ads_blend), 0.56, scope_a) + scope_a * _scope_flare * 0.20, 0.0, 0.85))
		_vignette_mat.set_shader_parameter("overcharge_glow", _overcharge_glow)
		_vignette_mat.set_shader_parameter("damage_flash", maxf(_damage_flash, critical_pulse))

	# Smooth trailing HP bar animation & dynamic card rim color.
	_hp_lag_ratio = lerpf(_hp_lag_ratio, _hp_ratio, clampf(delta * 3.8, 0.0, 1.0))
	_update_hp_bars()
	_update_grapple_badge()
	_update_killfeed(delta)
	if _shield_badge_label != null and _player_ref != null and is_instance_valid(_player_ref):
		var sh_rem: float = _player_ref.spawn_shield_timer
		_shield_badge_label.visible = sh_rem > 0.05 and not _player_ref.is_dead
		if _shield_badge_label.visible:
			_shield_badge_label.text = "ЩИТ ВОЗРОЖДЕНИЯ: %.1f С" % sh_rem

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
			_fps_label.text = "%d FPS  •  %.1f мс  •  DC %d  •  %s" % [fps, ms, dc, _gfx_mode_label]

	if _pickup_toast_timer > 0.0 and _pickup_toast_lbl != null:
		_pickup_toast_timer = maxf(_pickup_toast_timer - delta, 0.0)
		_pickup_toast_lbl.modulate.a = clampf(_pickup_toast_timer / 0.5, 0.0, 1.0)
		if _pickup_toast_timer <= 0.0:
			_pickup_toast_lbl.visible = false


func set_ads_and_spread(ads_blend: float, spread_deg: float) -> void:
	_ads_blend = clampf(ads_blend, 0.0, 1.0)
	_target_gap = base_gap + maxf(spread_deg, 0.0) * 3.8


func pulse_recoil(strength: float = 1.0) -> void:
	var kick_s: float = clampf(strength, 0.4, 2.5)
	_current_gap = minf(_current_gap + recoil_gap_boost * clampf(strength, 0.5, 2.4) * lerpf(1.0, 0.25, _ads_blend), base_gap + recoil_gap_boost * 2.8)
	_scope_kick_vel += Vector2(_rng_hud.randf_range(-95.0, 95.0), -260.0) * kick_s
	_scope_kick_pos.y = clampf(_scope_kick_pos.y - 7.5 * kick_s, -46.0, 24.0)
	_scope_flare = clampf(_scope_flare + 0.58 * kick_s, 0.0, 1.35)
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
	var slots_dirty: bool = false
	for i: int in range(mini(all_ammo.size(), _slot_ammo_empty.size())):
		var is_empty: bool = all_ammo[i] <= 0
		if _slot_ammo_empty[i] != is_empty:
			_slot_ammo_empty[i] = is_empty
			slots_dirty = true
	if _weapon_ammo_label != null:
		_weapon_ammo_label.text = "%d / ∞" % _ammo_cur
		var ratio: float = float(_ammo_cur) / float(_ammo_max)
		if _ammo_cur <= 0:
			_weapon_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.30, 0.26, 1.0))
		elif _is_reloading:
			_weapon_ammo_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 1.0))
		elif ratio <= 0.25:
			_weapon_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.24, 1.0))
		else:
			_weapon_ammo_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	if slots_dirty:
		_refresh_weapon_slots()


func flash_damage() -> void:
	_damage_flash = 0.92


func set_health(current: float, maximum: float) -> void:
	_hp_ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	if _hp_val_label != null:
		_hp_val_label.text = "%d / %d" % [int(ceilf(maxf(current, 0.0))), int(roundf(maximum))]
	_update_hp_bars()


func set_score(score: int, destroyed_count: int, combo: int = 1) -> void:
	if _score_val_label != null:
		_score_val_label.text = "%d" % score
	if _targets_val_label != null:
		_targets_val_label.text = "МИШЕНИ: %d" % destroyed_count
	if _combo_label != null:
		_combo_label.text = "×%d" % combo
	if _combo_pill != null:
		var active_combo: bool = combo > 1
		var sb: StyleBoxFlat = _combo_pill.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.95, 0.68, 0.12, 0.28) if active_combo else Color(0.10, 0.18, 0.28, 0.65)
			sb.border_color = Color(1.0, 0.84, 0.28, 0.92) if active_combo else Color(0.32, 0.72, 0.86, 0.35)
		if _combo_label != null:
			_combo_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.34, 1.0) if active_combo else Color(0.75, 0.88, 0.96, 0.82))


func set_match_stats(mode_text: String, kills: int, deaths: int, custom_kd_text: String = "") -> void:
	if _mode_val_label != null:
		_mode_val_label.text = mode_text
	if _kd_val_label != null:
		_kd_val_label.text = custom_kd_text if custom_kd_text != "" else ("ФРАГИ: %d  •  СМЕРТИ: %d" % [kills, deaths])


func add_killfeed_entry(killer_name: String, victim_name: String, weapon_name: String, is_headshot: bool) -> void:
	if _killfeed_vbox == null:
		return
	var star: String = " ★" if is_headshot else ""
	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.08, 0.14, 0.80)
	sb.border_color = Color(1.0, 0.82, 0.24, 0.72) if is_headshot else Color(0.32, 0.86, 0.98, 0.48)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl: Label = Label.new()
	lbl.text = "%s  [%s%s]  %s" % [killer_name, weapon_name, star, victim_name]
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62, 1.0) if is_headshot else Color(0.94, 0.97, 1.0, 0.96))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(lbl)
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
	_scoreboard_card.visible = visible_state
	if not visible_state:
		return
	var nm_node: Node = get_node_or_null("/root/NetworkManager")
	var my_pid: int = int(nm_node.call("get_local_peer_id")) if nm_node != null else 1
	var game_mode: int = int(nm_node.call("get_active_game_mode")) if nm_node != null else 0
	var lim: int = int(nm_node.get("score_limit")) if nm_node != null else 40
	var is_tdm_sb: bool = (game_mode == 1)
	if _scoreboard_hdr_info != null:
		if is_tdm_sb and nm_node != null:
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
			sw.color = Color(0.20, 0.64, 1.0, 1.0) if r_team == 0 else Color(1.0, 0.26, 0.24, 1.0)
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
		k_lbl.text = ("%d" % int(r_item["kills"])) if is_tdm_sb else ("%d/%d" % [int(r_item["kills"]), lim])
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


func set_weapon_index(index: int, total: int, weapon_name: String = "") -> void:
	_weapon_index = clampi(index, 0, maxi(total - 1, 0))
	_weapon_total = maxi(total, 1)
	if _weapon_name_label != null:
		var display_name: String = weapon_name if weapon_name != "" else WeaponShooter.get_weapon_name(_weapon_index)
		_weapon_name_label.text = display_name.to_upper()
	if _weapon_icon_rect != null:
		_weapon_icon_rect.texture = UIThemeHelper.load_weapon_icon(_weapon_index)
	_refresh_weapon_slots()


func set_unlocked_weapons(unlocked: Array[bool]) -> void:
	for i: int in range(mini(unlocked.size(), _slot_unlocked.size())):
		_slot_unlocked[i] = unlocked[i]
	_refresh_weapon_slots()


func show_pickup_toast(msg: String, col: Color = Color(0.45, 1.0, 0.80, 1.0)) -> void:
	if _pickup_toast_lbl == null:
		return
	_pickup_toast_lbl.text = msg
	_pickup_toast_lbl.add_theme_color_override("font_color", col)
	_pickup_toast_lbl.modulate.a = 1.0
	_pickup_toast_lbl.visible = true
	_pickup_toast_timer = 2.4


func set_overcharge(remaining: float) -> void:
	if _overcharge_label == null:
		return
	if remaining > 0.01:
		if _overcharge_panel != null:
			_overcharge_panel.visible = true
		_overcharge_label.visible = true
		_overcharge_label.text = "ЭНЕРГОЗАРЯД: %.1f С" % remaining
		if _overcharge_fill != null:
			_overcharge_fill.size.x = 270.0 * clampf(remaining / OVERCHARGE_MAX_SEC, 0.0, 1.0)
		_overcharge_glow = clampf(remaining / 2.0, 0.35, 1.0)
	else:
		if _overcharge_panel != null:
			_overcharge_panel.visible = false
		_overcharge_label.visible = false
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
	if _stop_btn != null:
		blocks["stop_btn"] = _stop_btn.get_global_rect()
	if _stats_panel != null:
		blocks["stats_panel"] = _stats_panel.get_global_rect()
	if _hp_panel != null:
		blocks["hp_panel"] = _hp_panel.get_global_rect()
	if _radar != null:
		blocks["radar"] = _radar.get_global_rect()
	if _grapple_panel != null:
		blocks["grapple_panel"] = _grapple_panel.get_global_rect()
	if _overcharge_panel != null and _overcharge_panel.visible:
		blocks["overcharge_panel"] = _overcharge_panel.get_global_rect()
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

	# Top-Left: Sleek sci-fi Stop/Pause button with proportional Esc icon
	_stop_btn = UIThemeHelper.make_scifi_button(
		"СТОП",
		Vector2(148.0, 42.0),
		16,
		Color(0.05, 0.11, 0.18, 0.88),
		Color(0.10, 0.22, 0.34, 0.96),
		Color(0.32, 0.86, 0.96, 0.65),
		Color(1.0, 0.78, 0.32, 0.98)
	)
	if ResourceLoader.exists("res://assets/ui/controls/escape_white.png"):
		_stop_btn.icon = load("res://assets/ui/controls/escape_white.png") as Texture2D
		_stop_btn.expand_icon = true
		_stop_btn.add_theme_constant_override("icon_max_width", 32)
		_stop_btn.add_theme_constant_override("h_separation", 10)
	_stop_btn.position = Vector2(20.0, 18.0)
	_stop_btn.focus_mode = Control.FOCUS_NONE
	_stop_btn.pressed.connect(func() -> void: stop_pressed.emit())
	_ui_root.add_child(_stop_btn)

	# Top-Right: Tactical Telemetry & Arsenal Card + Overcharge Banner
	var top_right_stack: VBoxContainer = VBoxContainer.new()
	top_right_stack.anchor_left = 1.0
	top_right_stack.anchor_right = 1.0
	top_right_stack.anchor_top = 0.0
	top_right_stack.anchor_bottom = 0.0
	top_right_stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right_stack.offset_left = -364.0
	top_right_stack.offset_right = -20.0
	top_right_stack.offset_top = 18.0
	top_right_stack.add_theme_constant_override("separation", 8)
	top_right_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(top_right_stack)

	var stats_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.16, 0.84),
		Color(0.02, 0.05, 0.10, 0.90),
		Color(0.28, 0.86, 0.96, 0.50),
		Color(0.32, 0.96, 1.0, 0.94),
		15.0,
		15,
		16,
		10,
		10
	)
	_stats_panel = stats_card["panel"] as PanelContainer
	_stats_card_mat = stats_card["mat"] as ShaderMaterial
	_stats_panel.custom_minimum_size = Vector2(368.0, 0.0)
	_stats_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	top_right_stack.add_child(_stats_panel)

	var stats_vbox: VBoxContainer = VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 6)
	stats_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(stats_card["margin"] as MarginContainer).add_child(stats_vbox)

	# Row 1: Score star + Score value + Targets + Combo pill
	var r1: HBoxContainer = HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	r1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r1.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_score_star.png", Vector2(22.0, 22.0)))

	_score_val_label = Label.new()
	_score_val_label.text = "0"
	if disp_font != null:
		_score_val_label.add_theme_font_override("font", disp_font)
	_score_val_label.add_theme_font_size_override("font_size", 22)
	_score_val_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42, 1.0))
	_score_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r1.add_child(_score_val_label)

	var r1_spacer: Control = Control.new()
	r1_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r1.add_child(r1_spacer)

	_targets_val_label = Label.new()
	_targets_val_label.text = "МИШЕНИ: 0"
	if bold_font != null:
		_targets_val_label.add_theme_font_override("font", bold_font)
	_targets_val_label.add_theme_font_size_override("font_size", 12)
	_targets_val_label.add_theme_color_override("font_color", Color(0.84, 0.93, 1.0, 0.88))
	_targets_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r1.add_child(_targets_val_label)

	_combo_pill = PanelContainer.new()
	var combo_sb: StyleBoxFlat = StyleBoxFlat.new()
	combo_sb.bg_color = Color(0.10, 0.18, 0.28, 0.65)
	combo_sb.border_color = Color(0.32, 0.72, 0.86, 0.35)
	combo_sb.set_border_width_all(1)
	combo_sb.set_corner_radius_all(4)
	combo_sb.content_margin_left = 7.0
	combo_sb.content_margin_right = 7.0
	combo_sb.content_margin_top = 1.0
	combo_sb.content_margin_bottom = 1.0
	_combo_pill.add_theme_stylebox_override("panel", combo_sb)
	_combo_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_label = Label.new()
	_combo_label.text = "×1"
	if disp_font != null:
		_combo_label.add_theme_font_override("font", disp_font)
	_combo_label.add_theme_font_size_override("font_size", 13)
	_combo_label.add_theme_color_override("font_color", Color(0.75, 0.88, 0.96, 0.82))
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_pill.add_child(_combo_label)
	r1.add_child(_combo_pill)
	stats_vbox.add_child(r1)

	# Row 2: Elimination skull + Mode/Players + Frags/Deaths
	var r2: HBoxContainer = HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	r2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r2.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_elim_skull.png", Vector2(20.0, 20.0)))

	_mode_val_label = Label.new()
	_mode_val_label.text = "СОЛО"
	if bold_font != null:
		_mode_val_label.add_theme_font_override("font", bold_font)
	_mode_val_label.add_theme_font_size_override("font_size", 12)
	_mode_val_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 0.98))
	_mode_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r2.add_child(_mode_val_label)

	var r2_spacer: Control = Control.new()
	r2_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r2.add_child(r2_spacer)

	_kd_val_label = Label.new()
	_kd_val_label.text = "ФРАГИ: 0  •  СМЕРТИ: 0"
	if bold_font != null:
		_kd_val_label.add_theme_font_override("font", bold_font)
	_kd_val_label.add_theme_font_size_override("font_size", 12)
	_kd_val_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.62, 0.95))
	_kd_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r2.add_child(_kd_val_label)
	stats_vbox.add_child(r2)

	var sep: HSeparator = HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_vbox.add_child(sep)

	# Row 3: Active Weapon 3D Silhouette Showcase + 6 Slot Selector Pills
	var r3: HBoxContainer = HBoxContainer.new()
	r3.add_theme_constant_override("separation", 10)
	r3.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var w_frame: PanelContainer = PanelContainer.new()
	var w_sb: StyleBoxFlat = StyleBoxFlat.new()
	w_sb.bg_color = Color(0.02, 0.06, 0.11, 0.72)
	w_sb.border_color = Color(0.28, 0.84, 0.96, 0.28)
	w_sb.set_border_width_all(1)
	w_sb.set_corner_radius_all(6)
	w_sb.content_margin_left = 4.0
	w_sb.content_margin_right = 4.0
	w_sb.content_margin_top = 2.0
	w_sb.content_margin_bottom = 2.0
	w_frame.add_theme_stylebox_override("panel", w_sb)
	w_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_weapon_icon_rect = UIThemeHelper.make_icon_rect("res://assets/ui/weapons/blaster_icon_0.png", Vector2(96.0, 48.0))
	w_frame.add_child(_weapon_icon_rect)
	r3.add_child(w_frame)

	var w_info: VBoxContainer = VBoxContainer.new()
	w_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_info.alignment = BoxContainer.ALIGNMENT_CENTER
	w_info.add_theme_constant_override("separation", 6)
	w_info.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var w_hdr_row: HBoxContainer = HBoxContainer.new()
	w_hdr_row.add_theme_constant_override("separation", 8)
	w_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_weapon_name_label = Label.new()
	_weapon_name_label.text = "КАРАБИН"
	_weapon_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_weapon_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if disp_font != null:
		_weapon_name_label.add_theme_font_override("font", disp_font)
	_weapon_name_label.add_theme_font_size_override("font_size", 14)
	_weapon_name_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 0.98))
	_weapon_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w_hdr_row.add_child(_weapon_name_label)

	_weapon_ammo_label = Label.new()
	_weapon_ammo_label.text = "24 / ∞"
	_weapon_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if disp_font != null:
		_weapon_ammo_label.add_theme_font_override("font", disp_font)
	_weapon_ammo_label.add_theme_font_size_override("font_size", 16)
	_weapon_ammo_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 1.0))
	_weapon_ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w_hdr_row.add_child(_weapon_ammo_label)
	w_info.add_child(w_hdr_row)

	var slots_row: HBoxContainer = HBoxContainer.new()
	slots_row.alignment = BoxContainer.ALIGNMENT_END
	slots_row.add_theme_constant_override("separation", 4)
	slots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weapon_slot_pills.clear()
	_weapon_slot_labels.clear()
	for i: int in range(6):
		var pill: PanelContainer = PanelContainer.new()
		pill.custom_minimum_size = Vector2(24.0, 19.0)
		var psb: StyleBoxFlat = StyleBoxFlat.new()
		psb.bg_color = Color(0.08, 0.14, 0.22, 0.72)
		psb.border_color = Color(0.32, 0.62, 0.78, 0.30)
		psb.set_border_width_all(1)
		psb.set_corner_radius_all(3)
		pill.add_theme_stylebox_override("panel", psb)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var plbl: Label = Label.new()
		plbl.text = str(i + 1)
		plbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if disp_font != null:
			plbl.add_theme_font_override("font", disp_font)
		plbl.add_theme_font_size_override("font_size", 11)
		plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(plbl)

		slots_row.add_child(pill)
		_weapon_slot_pills.append(pill)
		_weapon_slot_labels.append(plbl)
	w_info.add_child(slots_row)
	r3.add_child(w_info)
	stats_vbox.add_child(r3)
	_refresh_weapon_slots()

	# Row 4: Compact telemetry footer
	_fps_label = Label.new()
	_fps_label.text = "60 FPS  •  16.7 мс  •  DC 0  •  Высокое GI"
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 11)
	_fps_label.add_theme_color_override("font_color", Color(0.72, 0.92, 0.86, 0.76))
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_vbox.add_child(_fps_label)

	# Separate Overcharge Banner (only visible when active)
	var oc_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.03, 0.16, 0.24, 0.90),
		Color(0.02, 0.10, 0.18, 0.94),
		Color(0.32, 0.96, 1.0, 0.86),
		Color(1.0, 0.88, 0.30, 0.98),
		11.0,
		12,
		14,
		6,
		7
	)
	_overcharge_panel = oc_card["panel"] as PanelContainer
	_overcharge_mat = oc_card["mat"] as ShaderMaterial
	_overcharge_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_overcharge_panel.visible = false
	top_right_stack.add_child(_overcharge_panel)

	var oc_vbox: VBoxContainer = VBoxContainer.new()
	oc_vbox.add_theme_constant_override("separation", 4)
	oc_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(oc_card["margin"] as MarginContainer).add_child(oc_vbox)

	var oc_row: HBoxContainer = HBoxContainer.new()
	oc_row.add_theme_constant_override("separation", 8)
	oc_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_overcharge_bolt.png", Vector2(22.0, 22.0)))

	_overcharge_label = Label.new()
	_overcharge_label.text = "ЭНЕРГОЗАРЯД: 0.0 С"
	if disp_font != null:
		_overcharge_label.add_theme_font_override("font", disp_font)
	_overcharge_label.add_theme_font_size_override("font_size", 14)
	_overcharge_label.add_theme_color_override("font_color", Color(0.45, 0.98, 1.0, 1.0))
	_overcharge_label.visible = false
	_overcharge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_row.add_child(_overcharge_label)
	oc_vbox.add_child(oc_row)

	var oc_track: ColorRect = ColorRect.new()
	oc_track.custom_minimum_size = Vector2(270.0, 4.0)
	oc_track.color = Color(0.06, 0.14, 0.22, 0.85)
	oc_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_vbox.add_child(oc_track)

	_overcharge_fill = ColorRect.new()
	_overcharge_fill.size = Vector2(270.0, 4.0)
	_overcharge_fill.color = Color(0.32, 0.96, 1.0, 0.98)
	_overcharge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc_track.add_child(_overcharge_fill)

	# Bottom-Left: Armored Vitality Module (isolated corner; bottom-center stays 100% empty!)
	var hp_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.16, 0.84),
		Color(0.02, 0.05, 0.10, 0.90),
		Color(0.26, 0.88, 0.62, 0.56),
		Color(0.28, 0.96, 0.68, 0.95),
		14.0,
		14,
		16,
		10,
		12
	)
	_hp_panel = hp_card["panel"] as PanelContainer
	_hp_card_mat = hp_card["mat"] as ShaderMaterial
	_hp_panel.anchor_left = 0.0
	_hp_panel.anchor_top = 1.0
	_hp_panel.anchor_right = 0.0
	_hp_panel.anchor_bottom = 1.0
	_hp_panel.offset_left = 20.0
	_hp_panel.offset_right = 344.0
	_hp_panel.offset_top = -96.0
	_hp_panel.offset_bottom = -20.0
	_ui_root.add_child(_hp_panel)

	var hp_hbox: HBoxContainer = HBoxContainer.new()
	hp_hbox.add_theme_constant_override("separation", 12)
	hp_hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	hp_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(hp_card["margin"] as MarginContainer).add_child(hp_hbox)

	var shield_icon: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/icons/icon_hp_shield.png", Vector2(44.0, 44.0))
	shield_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_hbox.add_child(shield_icon)

	var hp_col: VBoxContainer = VBoxContainer.new()
	hp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_col.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_col.add_theme_constant_override("separation", 6)
	hp_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hbox.add_child(hp_col)

	var hp_hdr: HBoxContainer = HBoxContainer.new()
	hp_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_title: Label = Label.new()
	hp_title.text = "ЗДОРОВЬЕ"
	if bold_font != null:
		hp_title.add_theme_font_override("font", bold_font)
	hp_title.add_theme_font_size_override("font_size", 12)
	hp_title.add_theme_color_override("font_color", Color(0.76, 0.94, 0.88, 0.86))
	hp_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hdr.add_child(hp_title)

	var hp_sp: Control = Control.new()
	hp_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hdr.add_child(hp_sp)

	_hp_val_label = Label.new()
	_hp_val_label.text = "100 / 100"
	if disp_font != null:
		_hp_val_label.add_theme_font_override("font", disp_font)
	_hp_val_label.add_theme_font_size_override("font_size", 19)
	_hp_val_label.add_theme_color_override("font_color", Color(0.96, 1.0, 0.98, 1.0))
	_hp_val_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_hdr.add_child(_hp_val_label)
	hp_col.add_child(hp_hdr)

	var track: ColorRect = ColorRect.new()
	track.custom_minimum_size = Vector2(HP_BAR_WIDTH, 14.0)
	track.color = Color(0.08, 0.13, 0.18, 0.95)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_col.add_child(track)

	_hp_lag_bar = ColorRect.new()
	_hp_lag_bar.size = Vector2(HP_BAR_WIDTH, 14.0)
	_hp_lag_bar.color = Color(1.0, 0.86, 0.44, 0.88)
	_hp_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_lag_bar)

	_hp_fill_bar = ColorRect.new()
	_hp_fill_bar.size = Vector2(HP_BAR_WIDTH, 14.0)
	_hp_fill_bar.color = Color(0.22, 0.88, 0.48, 0.98)
	_hp_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_fill_bar)

	# 10% armor segment dividers overlaid cleanly over HP bar
	for seg: int in range(1, 10):
		var tick: ColorRect = ColorRect.new()
		tick.position = Vector2(HP_BAR_WIDTH * float(seg) * 0.1 - 0.5, 0.0)
		tick.size = Vector2(1.5, 14.0)
		tick.color = Color(0.02, 0.06, 0.10, 0.62)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(tick)

	# Bottom-Right: Holographic Spherical Radar + Styled Grapple Claw Module
	_radar = SphericalRadar.new()
	_radar.name = "SphericalRadar"
	_radar.anchor_left = 1.0
	_radar.anchor_top = 1.0
	_radar.anchor_right = 1.0
	_radar.anchor_bottom = 1.0
	_radar.offset_left = -168.0
	_radar.offset_right = -32.0
	_radar.offset_top = -198.0
	_radar.offset_bottom = -62.0
	_ui_root.add_child(_radar)

	var gr_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.10, 0.17, 0.86),
		Color(0.02, 0.06, 0.11, 0.92),
		Color(0.32, 0.90, 1.0, 0.62),
		Color(0.36, 0.96, 1.0, 0.96),
		10.0,
		10,
		12,
		5,
		7
	)
	_grapple_panel = gr_card["panel"] as PanelContainer
	_grapple_mat = gr_card["mat"] as ShaderMaterial
	_grapple_panel.anchor_left = 1.0
	_grapple_panel.anchor_top = 1.0
	_grapple_panel.anchor_right = 1.0
	_grapple_panel.anchor_bottom = 1.0
	_grapple_panel.offset_left = -188.0
	_grapple_panel.offset_right = -20.0
	_grapple_panel.offset_top = -54.0
	_grapple_panel.offset_bottom = -16.0
	_ui_root.add_child(_grapple_panel)

	var gr_vbox: VBoxContainer = VBoxContainer.new()
	gr_vbox.add_theme_constant_override("separation", 3)
	gr_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(gr_card["margin"] as MarginContainer).add_child(gr_vbox)

	var gr_row: HBoxContainer = HBoxContainer.new()
	gr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gr_row.add_theme_constant_override("separation", 6)
	gr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_row.add_child(UIThemeHelper.make_keycap_icon("q_white.png", 17.0))
	gr_row.add_child(UIThemeHelper.make_icon_rect("res://assets/ui/weapons/grapple_claw_icon.png", Vector2(20.0, 20.0)))

	_grapple_label = Label.new()
	_grapple_label.text = "КРЮК ГОТОВ"
	if disp_font != null:
		_grapple_label.add_theme_font_override("font", disp_font)
	_grapple_label.add_theme_font_size_override("font_size", 11)
	_grapple_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 0.98))
	_grapple_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_row.add_child(_grapple_label)
	gr_vbox.add_child(gr_row)

	var gr_track: ColorRect = ColorRect.new()
	gr_track.custom_minimum_size = Vector2(142.0, 3.0)
	gr_track.color = Color(0.08, 0.14, 0.22, 0.90)
	gr_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_vbox.add_child(gr_track)

	_grapple_cd_fill = ColorRect.new()
	_grapple_cd_fill.size = Vector2(142.0, 3.0)
	_grapple_cd_fill.color = Color(0.32, 0.96, 1.0, 0.95)
	_grapple_cd_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gr_track.add_child(_grapple_cd_fill)

	# Top-Left Killfeed stack directly below Stop button
	_killfeed_vbox = VBoxContainer.new()
	_killfeed_vbox.anchor_left = 0.0
	_killfeed_vbox.anchor_top = 0.0
	_killfeed_vbox.offset_left = 20.0
	_killfeed_vbox.offset_top = 72.0
	_killfeed_vbox.offset_right = 360.0
	_killfeed_vbox.offset_bottom = 220.0
	_killfeed_vbox.add_theme_constant_override("separation", 4)
	_killfeed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_killfeed_vbox)

	# Spawn shield indicator above bottom-left health card
	_shield_badge_label = Label.new()
	_shield_badge_label.anchor_left = 0.0
	_shield_badge_label.anchor_top = 1.0
	_shield_badge_label.offset_left = 24.0
	_shield_badge_label.offset_top = -122.0
	_shield_badge_label.offset_right = 320.0
	_shield_badge_label.offset_bottom = -98.0
	_shield_badge_label.text = "ЩИТ ВОЗРОЖДЕНИЯ: 2.0 С"
	if disp_font != null:
		_shield_badge_label.add_theme_font_override("font", disp_font)
	_shield_badge_label.add_theme_font_size_override("font_size", 13)
	_shield_badge_label.add_theme_color_override("font_color", Color(0.36, 0.96, 1.0, 1.0))
	_shield_badge_label.visible = false
	_shield_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_shield_badge_label)

	# Bottom-center non-blocking pickup / locked-weapon toast
	_pickup_toast_lbl = Label.new()
	_pickup_toast_lbl.anchor_left = 0.5
	_pickup_toast_lbl.anchor_top = 1.0
	_pickup_toast_lbl.anchor_right = 0.5
	_pickup_toast_lbl.anchor_bottom = 1.0
	_pickup_toast_lbl.offset_left = -220.0
	_pickup_toast_lbl.offset_right = 220.0
	_pickup_toast_lbl.offset_top = -124.0
	_pickup_toast_lbl.offset_bottom = -94.0
	_pickup_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if disp_font != null:
		_pickup_toast_lbl.add_theme_font_override("font", disp_font)
	_pickup_toast_lbl.add_theme_font_size_override("font_size", 14)
	_pickup_toast_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	_pickup_toast_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_pickup_toast_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_pickup_toast_lbl.visible = false
	_pickup_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_pickup_toast_lbl)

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

	# Hold-Tab Live PvP Scoreboard Overlay
	var sb_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.03, 0.08, 0.15, 0.90),
		Color(0.02, 0.04, 0.09, 0.94),
		Color(0.32, 0.88, 0.98, 0.72),
		Color(1.0, 0.84, 0.28, 0.96),
		18.0, 22, 22, 16, 16
	)
	_scoreboard_card = sb_card["panel"] as PanelContainer
	_scoreboard_card.anchor_left = 0.5
	_scoreboard_card.anchor_top = 0.5
	_scoreboard_card.anchor_right = 0.5
	_scoreboard_card.anchor_bottom = 0.5
	_scoreboard_card.offset_left = -260.0
	_scoreboard_card.offset_right = 260.0
	_scoreboard_card.offset_top = -150.0
	_scoreboard_card.offset_bottom = 150.0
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
	sb_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44, 1.0))
	sb_vbox.add_child(sb_title)
	_scoreboard_hdr_info = Label.new()
	_scoreboard_hdr_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scoreboard_hdr_info.add_theme_font_size_override("font_size", 11)
	_scoreboard_hdr_info.add_theme_color_override("font_color", Color(0.45, 0.95, 1.0, 0.88))
	sb_vbox.add_child(_scoreboard_hdr_info)
	var col_hdr: HBoxContainer = HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 12)
	var h_nm: Label = Label.new(); h_nm.text = "БОЕЦ"; h_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h_nm.add_theme_font_size_override("font_size", 11); h_nm.add_theme_color_override("font_color", Color(0.7, 0.85, 0.95, 0.7))
	var h_k: Label = Label.new(); h_k.text = "ФРАГИ"; h_k.custom_minimum_size = Vector2(56.0, 0.0); h_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_k.add_theme_font_size_override("font_size", 11); h_k.add_theme_color_override("font_color", Color(0.7, 0.85, 0.95, 0.7))
	var h_d: Label = Label.new(); h_d.text = "СМЕРТИ"; h_d.custom_minimum_size = Vector2(56.0, 0.0); h_d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; h_d.add_theme_font_size_override("font_size", 11); h_d.add_theme_color_override("font_color", Color(0.7, 0.85, 0.95, 0.7))
	var h_s: Label = Label.new(); h_s.text = "СТАТУС"; h_s.custom_minimum_size = Vector2(64.0, 0.0); h_s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h_s.add_theme_font_size_override("font_size", 11); h_s.add_theme_color_override("font_color", Color(0.7, 0.85, 0.95, 0.7))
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


func _refresh_weapon_slots() -> void:
	var accent_col: Color = Color(0.36, 0.94, 1.0, 1.0)
	if _weapon_index >= 0 and _weapon_index < WeaponShooter.WEAPON_SPECS.size():
		accent_col = WeaponShooter.WEAPON_SPECS[_weapon_index].get("color", accent_col) as Color
	for i: int in range(_weapon_slot_pills.size()):
		var is_active: bool = (i == _weapon_index)
		var is_unlocked: bool = (i >= _slot_unlocked.size()) or _slot_unlocked[i]
		var is_empty: bool = is_unlocked and i < _slot_ammo_empty.size() and _slot_ammo_empty[i]
		var pill: PanelContainer = _weapon_slot_pills[i]
		var lbl: Label = _weapon_slot_labels[i]
		var sb: StyleBoxFlat = pill.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			if not is_unlocked:
				sb.bg_color = Color(0.02, 0.04, 0.08, 0.38)
				sb.border_color = Color(0.18, 0.25, 0.34, 0.20)
				sb.set_border_width_all(1)
			elif is_active:
				sb.bg_color = Color(accent_col.r * 0.35, accent_col.g * 0.35, accent_col.b * 0.35, 0.94)
				sb.border_color = Color(1.0, 0.30, 0.26, 0.95) if is_empty else accent_col
				sb.set_border_width_all(2)
			elif is_empty:
				sb.bg_color = Color(0.24, 0.06, 0.08, 0.82)
				sb.border_color = Color(0.92, 0.30, 0.26, 0.72)
				sb.set_border_width_all(1)
			else:
				sb.bg_color = Color(0.06, 0.12, 0.20, 0.72)
				sb.border_color = Color(0.28, 0.56, 0.72, 0.30)
				sb.set_border_width_all(1)
		if lbl != null:
			if not is_unlocked:
				lbl.add_theme_color_override("font_color", Color(0.36, 0.44, 0.52, 0.34))
			elif is_active:
				lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.76, 1.0) if is_empty else Color(1.0, 1.0, 1.0, 1.0))
			elif is_empty:
				lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38, 0.90))
			else:
				lbl.add_theme_color_override("font_color", Color(0.68, 0.80, 0.90, 0.72))
	if _stats_card_mat != null:
		_stats_card_mat.set_shader_parameter("accent_color", Color(accent_col.r, accent_col.g, accent_col.b, 0.92))


func _update_grapple_badge() -> void:
	if _grapple_label == null or _player_ref == null or not is_instance_valid(_player_ref):
		return
	var full_w: float = 142.0
	if _player_ref.is_grappling():
		_grapple_label.text = "ТРОС АКТИВЕН"
		_grapple_label.add_theme_color_override("font_color", Color(0.32, 1.0, 0.88, 1.0))
		if _grapple_cd_fill != null:
			_grapple_cd_fill.size.x = full_w
			_grapple_cd_fill.color = Color(0.32, 1.0, 0.88, 1.0)
		if _grapple_mat != null:
			_grapple_mat.set_shader_parameter("border_color", Color(0.32, 1.0, 0.88, 0.90))
	else:
		var rem: float = _player_ref.get_grapple_cooldown_remaining()
		if rem > 0.05:
			_grapple_label.text = "КРЮК: %.1f С" % rem
			_grapple_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.94, 0.78))
			if _grapple_cd_fill != null:
				_grapple_cd_fill.size.x = full_w * clampf(1.0 - rem / GRAPPLE_MAX_COOLDOWN, 0.0, 1.0)
				_grapple_cd_fill.color = Color(0.98, 0.72, 0.24, 0.85)
			if _grapple_mat != null:
				_grapple_mat.set_shader_parameter("border_color", Color(0.38, 0.56, 0.72, 0.48))
		else:
			_grapple_label.text = "КРЮК ГОТОВ"
			_grapple_label.add_theme_color_override("font_color", Color(0.42, 0.96, 1.0, 0.98))
			if _grapple_cd_fill != null:
				_grapple_cd_fill.size.x = full_w
				_grapple_cd_fill.color = Color(0.32, 0.96, 1.0, 0.96)
			if _grapple_mat != null:
				_grapple_mat.set_shader_parameter("border_color", Color(0.32, 0.90, 1.0, 0.68))


func _update_hp_bars() -> void:
	if _hp_lag_bar != null:
		_hp_lag_bar.size.x = HP_BAR_WIDTH * _hp_lag_ratio
	if _hp_fill_bar != null:
		_hp_fill_bar.size.x = HP_BAR_WIDTH * _hp_ratio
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
			_reload_hint_label.text = "ПЕРЕЗАРЯДКА %.1f С" % _reload_rem_sec
			_reload_hint_label.add_theme_color_override("font_color", Color(0.38, 0.96, 1.0, 0.98))
		elif _ammo_cur <= 0:
			_reload_hint_label.text = "[R] НЕТ ПАТРОНОВ"
			_reload_hint_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 0.98))
		elif low_ammo:
			_reload_hint_label.text = "[R] МАЛО"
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
