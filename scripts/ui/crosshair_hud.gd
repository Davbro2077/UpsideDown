class_name CrosshairHUD
extends CanvasLayer

signal stop_pressed
signal resume_pressed
signal restart_pressed
signal main_menu_pressed

@export var base_gap: float = 5.0
@export var recoil_gap_boost: float = 8.0
@export var line_length: float = 8.0
@export var line_thickness: float = 2.0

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
var _heat_ratio: float = 0.0
var _heat_overheated: bool = false
var _heat_perfect: bool = false
var _charge_ratio: float = 0.0
var _pulse_time: float = 0.0
var _fps_timer: float = 0.0

var _vignette_mat: ShaderMaterial = null
var _crosshair_root: Control = null
var _dot: ColorRect = null
var _line_top: ColorRect = null
var _line_bottom: ColorRect = null
var _line_left: ColorRect = null
var _line_right: ColorRect = null
var _crit_marks: Array[ColorRect] = []
var _heat_root: Control = null
var _heat_fill: ColorRect = null
var _charge_fill: ColorRect = null
var _heat_hint_label: Label = null
var _score_label: Label = null
var _zombie_label: Label = null
var _weapon_label: Label = null
var _fps_label: Label = null
var _overcharge_panel: PanelContainer = null
var _overcharge_label: Label = null
var _hp_label: Label = null
var _hp_lag_bar: ColorRect = null
var _hp_fill_bar: ColorRect = null
var _radar: SphericalRadar = null
var _grapple_label: Label = null
var _player_ref: PlayerController = null
var _pause_overlay: ColorRect = null
var _pause_main_card: PanelContainer = null
var _pause_controls_card: PanelContainer = null
var _gameover_overlay: ColorRect = null
var _gameover_stats: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_current_gap = base_gap
	_target_gap = base_gap
	_build_ui()


func _process(delta: float) -> void:
	_pulse_time += delta
	_current_gap = lerpf(_current_gap, _target_gap, clampf(delta * 14.0, 0.0, 1.0))
	_update_crosshair_rects()

	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
	_apply_crosshair_visuals()
	_update_heat_bar()

	if _damage_flash > 0.0:
		_damage_flash = maxf(_damage_flash - delta * 2.4, 0.0)

	var critical_pulse: float = 0.0
	if _hp_ratio < 0.25 and _hp_ratio > 0.0:
		critical_pulse = (0.5 + 0.5 * sin(_pulse_time * 7.5)) * 0.45

	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("vignette_intensity", lerpf(0.17, 0.31, _ads_blend))
		_vignette_mat.set_shader_parameter("overcharge_glow", _overcharge_glow)
		_vignette_mat.set_shader_parameter("damage_flash", maxf(_damage_flash, critical_pulse))

	# Smooth trailing HP bar animation.
	_hp_lag_ratio = lerpf(_hp_lag_ratio, _hp_ratio, clampf(delta * 3.8, 0.0, 1.0))
	_update_hp_bars()

	if _grapple_label != null and _player_ref != null and is_instance_valid(_player_ref):
		if _player_ref.is_grappling():
			_grapple_label.text = "[Q] ТРОС АКТИВЕН"
			_grapple_label.add_theme_color_override("font_color", Color(0.32, 1.0, 0.88, 0.98))
		else:
			var rem: float = _player_ref.get_grapple_cooldown_remaining()
			if rem > 0.05:
				_grapple_label.text = "[Q] КРЮК: %.1f с" % rem
				_grapple_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.94, 0.72))
			else:
				_grapple_label.text = "[Q] КРЮК: ГОТОВ"
				_grapple_label.add_theme_color_override("font_color", Color(0.36, 0.94, 1.0, 0.96))

	if _fps_label != null:
		_fps_timer -= delta
		if _fps_timer <= 0.0:
			_fps_timer = 0.25
			var fps: int = Engine.get_frames_per_second()
			var ms: float = 1000.0 / maxf(float(fps), 1.0)
			var dc: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			_fps_label.text = "FPS: %d (%.1f мс) | DC: %d | %s" % [fps, ms, dc, _gfx_mode_label]


func set_ads_and_spread(ads_blend: float, spread_deg: float) -> void:
	_ads_blend = clampf(ads_blend, 0.0, 1.0)
	_target_gap = base_gap + maxf(spread_deg, 0.0) * 3.8


func pulse_recoil() -> void:
	_current_gap = minf(_current_gap + recoil_gap_boost * lerpf(1.0, 0.25, _ads_blend), base_gap + recoil_gap_boost * 2.8)
	_update_crosshair_rects()


func flash_hitmarker(is_crit: bool = false, is_kill: bool = false) -> void:
	_hitmarker_timer = 0.18 if (is_crit or is_kill) else 0.12
	_hitmarker_is_crit = is_crit
	_hitmarker_is_kill = is_kill
	_apply_crosshair_visuals()


func set_heat_and_charge(heat: float, overheated: bool, perfect_cool: bool, charge: float) -> void:
	_heat_ratio = clampf(heat, 0.0, 1.0)
	_heat_overheated = overheated
	_heat_perfect = perfect_cool
	_charge_ratio = clampf(charge, 0.0, 1.0)


func flash_damage() -> void:
	_damage_flash = 0.92


func set_health(current: float, maximum: float) -> void:
	_hp_ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	if _hp_label != null:
		_hp_label.text = "ЗДОРОВЬЕ: %d / %d" % [int(ceilf(maxf(current, 0.0))), int(roundf(maximum))]
	_update_hp_bars()


func set_score(score: int, destroyed_count: int, combo: int = 1) -> void:
	if _score_label != null:
		_score_label.text = "Счёт: %d  |  Мишеней: %d  |  Комбо: x%d" % [score, destroyed_count, combo]


func set_zombie_stats(active: int, max_cap: int, killed: int) -> void:
	if _zombie_label != null:
		_zombie_label.text = "Зомби: %d / %d  |  Убито: %d" % [active, max_cap, killed]


func set_weapon_index(index: int, total: int, weapon_name: String = "") -> void:
	if _weapon_label != null:
		if weapon_name != "":
			_weapon_label.text = "Бластер %d/%d • %s" % [index + 1, total, weapon_name]
		else:
			_weapon_label.text = "Бластер: %d / %d" % [index + 1, total]


func set_overcharge(remaining: float) -> void:
	if _overcharge_label == null:
		return
	if remaining > 0.01:
		if _overcharge_panel != null:
			_overcharge_panel.visible = true
		_overcharge_label.visible = true
		_overcharge_label.text = "ЭНЕРГОЗАРЯД: %.1f с" % remaining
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
	zs: ZombieSpawner,
	gs: GravityGeyserSpawner,
	sp: ShooterPropSpawner
) -> void:
	_player_ref = p
	if _radar != null:
		_radar.player = p
		_radar.zombie_spawner = zs
		_radar.geyser_spawner = gs
		_radar.shooter_props = sp


func set_paused_overlay(visible_state: bool) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = visible_state
	if visible_state:
		if _pause_main_card != null:
			_pause_main_card.visible = true
		if _pause_controls_card != null:
			_pause_controls_card.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = not visible_state and (_gameover_overlay == null or not _gameover_overlay.visible)


func show_game_over(final_score: int, zombies_killed: int) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = false
	if _gameover_stats != null:
		_gameover_stats.text = "Счёт: %d   •   Убито зомби: %d" % [final_score, zombies_killed]
	if _gameover_overlay != null:
		_gameover_overlay.visible = true
	if _crosshair_root != null:
		_crosshair_root.visible = false


func hide_game_over() -> void:
	if _gameover_overlay != null:
		_gameover_overlay.visible = false
	if _crosshair_root != null:
		_crosshair_root.visible = true


func _build_ui() -> void:
	var vig_rect: ColorRect = ColorRect.new()
	vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_shader: Shader = load("res://shaders/post_vignette.gdshader") as Shader
	if vig_shader != null:
		_vignette_mat = ShaderMaterial.new()
		_vignette_mat.shader = vig_shader
		vig_rect.material = _vignette_mat
	add_child(vig_rect)

	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_root)

	_dot = ColorRect.new()
	_dot.color = Color(1.0, 1.0, 1.0, 0.92)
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
		mark.size = Vector2(10.0, 2.5)
		mark.pivot_offset = Vector2(0.0, 1.25)
		var dir_v: Vector2 = Vector2(cos(ang), sin(ang))
		mark.position = dir_v * 6.5 - Vector2(0.0, 1.25)
		mark.rotation = ang
		mark.color = Color(1.0, 0.85, 0.2, 0.0)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(mark)
		_crit_marks.append(mark)

	# Compact under-reticle heat & railgun charge indicator (auto-hides when cool/idle).
	_heat_root = Control.new()
	_heat_root.position = Vector2(-42.0, 28.0)
	_heat_root.size = Vector2(84.0, 22.0)
	_heat_root.visible = false
	_heat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(_heat_root)

	var charge_bg: ColorRect = ColorRect.new()
	charge_bg.position = Vector2(0.0, -4.0)
	charge_bg.size = Vector2(84.0, 3.0)
	charge_bg.color = Color(0.06, 0.08, 0.14, 0.55)
	charge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_root.add_child(charge_bg)

	_charge_fill = ColorRect.new()
	_charge_fill.position = Vector2(0.0, -4.0)
	_charge_fill.size = Vector2(0.0, 3.0)
	_charge_fill.color = Color(0.88, 0.45, 1.0, 0.96)
	_charge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_root.add_child(_charge_fill)

	var heat_bg: ColorRect = ColorRect.new()
	heat_bg.size = Vector2(84.0, 6.0)
	heat_bg.color = Color(0.05, 0.08, 0.12, 0.72)
	heat_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_root.add_child(heat_bg)

	# Golden active-vent zone (60% .. 88%).
	var sweet_spot: ColorRect = ColorRect.new()
	sweet_spot.position = Vector2(84.0 * 0.60, 0.0)
	sweet_spot.size = Vector2(84.0 * 0.28, 6.0)
	sweet_spot.color = Color(1.0, 0.84, 0.24, 0.34)
	sweet_spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heat_bg.add_child(sweet_spot)

	_heat_fill = ColorRect.new()
	_heat_fill.size = Vector2(0.0, 6.0)
	_heat_fill.color = Color(0.28, 0.92, 0.96, 0.95)
	_heat_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heat_bg.add_child(_heat_fill)

	_heat_hint_label = Label.new()
	_heat_hint_label.position = Vector2(-18.0, 7.0)
	_heat_hint_label.size = Vector2(120.0, 16.0)
	_heat_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heat_hint_label.add_theme_font_size_override("font_size", 10)
	_heat_hint_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.82))
	_heat_hint_label.add_theme_constant_override("shadow_offset_x", 1)
	_heat_hint_label.add_theme_constant_override("shadow_offset_y", 1)
	_heat_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_root.add_child(_heat_hint_label)

	# Top-left clickable "СТОП" (Pause) button with compact Esc icon.
	var stop_btn: Button = _make_styled_button(
		"⏸  СТОП",
		Vector2(134.0, 38.0),
		14,
		Color(0.08, 0.13, 0.20, 0.84),
		Color(0.18, 0.26, 0.36, 0.96),
		Color(0.98, 0.72, 0.34, 0.76)
	)
	if ResourceLoader.exists("res://assets/ui/controls/escape_white.png"):
		stop_btn.icon = load("res://assets/ui/controls/escape_white.png") as Texture2D
		stop_btn.expand_icon = true
		stop_btn.add_theme_constant_override("icon_max_width", 22)
		stop_btn.add_theme_constant_override("h_separation", 8)
	stop_btn.position = Vector2(20.0, 18.0)
	stop_btn.focus_mode = Control.FOCUS_NONE
	stop_btn.pressed.connect(func() -> void: stop_pressed.emit())
	add_child(stop_btn)

	# Top-right stats stack wrapped in a cohesive glass card.
	var top_right_stack: VBoxContainer = VBoxContainer.new()
	top_right_stack.anchor_left = 1.0
	top_right_stack.anchor_right = 1.0
	top_right_stack.anchor_top = 0.0
	top_right_stack.anchor_bottom = 0.0
	top_right_stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right_stack.offset_left = -360.0
	top_right_stack.offset_right = -20.0
	top_right_stack.offset_top = 18.0
	top_right_stack.add_theme_constant_override("separation", 8)
	top_right_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_right_stack)

	var stats_panel: PanelContainer = PanelContainer.new()
	stats_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.14, 0.74), Color(0.32, 0.86, 0.90, 0.36), 12))
	top_right_stack.add_child(stats_panel)

	var stats_margin: MarginContainer = MarginContainer.new()
	stats_margin.add_theme_constant_override("margin_left", 14)
	stats_margin.add_theme_constant_override("margin_right", 14)
	stats_margin.add_theme_constant_override("margin_top", 10)
	stats_margin.add_theme_constant_override("margin_bottom", 10)
	stats_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.add_child(stats_margin)

	var stats_vbox: VBoxContainer = VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 4)
	stats_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_margin.add_child(stats_vbox)

	_score_label = _make_stat_label("Счёт: 0  |  Мишеней: 0  |  Комбо: x1", 16, Color(1.0, 0.96, 0.82, 0.96))
	stats_vbox.add_child(_score_label)
	_zombie_label = _make_stat_label("Зомби: 0 / 14  |  Убито: 0", 15, Color(1.0, 0.68, 0.52, 0.96))
	stats_vbox.add_child(_zombie_label)
	_weapon_label = _make_stat_label("Бластер: 1 / 6", 14, Color(0.95, 0.97, 1.0, 0.90))
	stats_vbox.add_child(_weapon_label)
	_fps_label = _make_stat_label("FPS: 60 (16.7 мс) | Высокое GI", 12, Color(0.84, 0.96, 0.82, 0.82))
	stats_vbox.add_child(_fps_label)

	_overcharge_panel = PanelContainer.new()
	_overcharge_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_overcharge_panel.visible = false
	_overcharge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overcharge_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.14, 0.20, 0.84), Color(0.28, 0.96, 1.0, 0.72), 10))
	top_right_stack.add_child(_overcharge_panel)

	var oc_margin: MarginContainer = MarginContainer.new()
	oc_margin.add_theme_constant_override("margin_left", 12)
	oc_margin.add_theme_constant_override("margin_right", 12)
	oc_margin.add_theme_constant_override("margin_top", 6)
	oc_margin.add_theme_constant_override("margin_bottom", 6)
	oc_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overcharge_panel.add_child(oc_margin)

	_overcharge_label = _make_stat_label("ЭНЕРГОЗАРЯД: 0.0 с", 14, Color(0.28, 0.96, 1.0, 0.98))
	_overcharge_label.visible = false
	oc_margin.add_child(_overcharge_label)

	# Bottom-left health bar card (isolated with clean bottom-center & bottom-right view).
	var hp_panel: PanelContainer = PanelContainer.new()
	hp_panel.anchor_left = 0.0
	hp_panel.anchor_top = 1.0
	hp_panel.anchor_right = 0.0
	hp_panel.anchor_bottom = 1.0
	hp_panel.offset_left = 20.0
	hp_panel.offset_right = 316.0
	hp_panel.offset_top = -84.0
	hp_panel.offset_bottom = -20.0
	hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.14, 0.76), Color(0.32, 0.86, 0.90, 0.42), 12))
	add_child(hp_panel)

	var hp_margin: MarginContainer = MarginContainer.new()
	hp_margin.add_theme_constant_override("margin_left", 14)
	hp_margin.add_theme_constant_override("margin_right", 14)
	hp_margin.add_theme_constant_override("margin_top", 8)
	hp_margin.add_theme_constant_override("margin_bottom", 10)
	hp_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_panel.add_child(hp_margin)

	var hp_vbox: VBoxContainer = VBoxContainer.new()
	hp_vbox.add_theme_constant_override("separation", 6)
	hp_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_margin.add_child(hp_vbox)

	_hp_label = Label.new()
	_hp_label.text = "ЗДОРОВЬЕ: 100 / 100"
	_hp_label.add_theme_font_size_override("font_size", 14)
	_hp_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	_hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_vbox.add_child(_hp_label)

	var track: ColorRect = ColorRect.new()
	track.custom_minimum_size = Vector2(262.0, 14.0)
	track.color = Color(0.12, 0.15, 0.19, 0.92)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_vbox.add_child(track)

	_hp_lag_bar = ColorRect.new()
	_hp_lag_bar.size = Vector2(262.0, 14.0)
	_hp_lag_bar.color = Color(1.0, 0.88, 0.56, 0.85)
	_hp_lag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_lag_bar)

	_hp_fill_bar = ColorRect.new()
	_hp_fill_bar.size = Vector2(262.0, 14.0)
	_hp_fill_bar.color = Color(0.24, 0.86, 0.46, 0.98)
	_hp_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_hp_fill_bar)

	# Bottom-right holographic spherical radar & grapple cooldown badge (isolated corner).
	_radar = SphericalRadar.new()
	_radar.name = "SphericalRadar"
	_radar.anchor_left = 1.0
	_radar.anchor_top = 1.0
	_radar.anchor_right = 1.0
	_radar.anchor_bottom = 1.0
	_radar.offset_left = -144.0
	_radar.offset_right = -20.0
	_radar.offset_top = -162.0
	_radar.offset_bottom = -38.0
	add_child(_radar)

	_grapple_label = Label.new()
	_grapple_label.text = "[Q] КРЮК: ГОТОВ"
	_grapple_label.anchor_left = 1.0
	_grapple_label.anchor_top = 1.0
	_grapple_label.anchor_right = 1.0
	_grapple_label.anchor_bottom = 1.0
	_grapple_label.offset_left = -160.0
	_grapple_label.offset_right = -20.0
	_grapple_label.offset_top = -36.0
	_grapple_label.offset_bottom = -16.0
	_grapple_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grapple_label.add_theme_font_size_override("font_size", 11)
	_grapple_label.add_theme_color_override("font_color", Color(0.36, 0.94, 1.0, 0.96))
	_grapple_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	_grapple_label.add_theme_constant_override("shadow_offset_x", 1)
	_grapple_label.add_theme_constant_override("shadow_offset_y", 1)
	_grapple_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grapple_label)

	# Pause ("ИГРА ОСТАНОВЛЕНА") overlay.
	_pause_overlay = _build_pause_overlay()
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	# Game Over ("ВЫ ПОГИБЛИ") overlay.
	_gameover_overlay = _build_gameover_overlay()
	_gameover_overlay.visible = false
	add_child(_gameover_overlay)


func _build_pause_overlay() -> ColorRect:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.07, 0.62)

	var card: PanelContainer = PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -205.0
	card.offset_right = 205.0
	card.offset_top = -195.0
	card.offset_bottom = 195.0
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.14, 0.92), Color(0.32, 0.86, 0.90, 0.55), 18))
	dim.add_child(card)
	_pause_main_card = card

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	card.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title: Label = Label.new()
	title.text = "⏸  ИГРА ОСТАНОВЛЕНА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	vbox.add_child(title)

	var resume_btn: Button = _make_styled_button(
		"▶  ПРОДОЛЖИТЬ",
		Vector2(300.0, 46.0),
		17,
		Color(0.14, 0.54, 0.42, 0.94),
		Color(0.18, 0.68, 0.52, 1.0),
		Color(0.42, 0.96, 0.80, 0.72)
	)
	resume_btn.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(resume_btn)

	var controls_btn: Button = _make_styled_button(
		"⚙  УПРАВЛЕНИЕ",
		Vector2(300.0, 46.0),
		17,
		Color(0.16, 0.24, 0.34, 0.92),
		Color(0.24, 0.34, 0.48, 1.0),
		Color(0.98, 0.78, 0.38, 0.55)
	)
	controls_btn.pressed.connect(func() -> void:
		if _pause_main_card != null:
			_pause_main_card.visible = false
		if _pause_controls_card != null:
			_pause_controls_card.visible = true
	)
	vbox.add_child(controls_btn)

	var restart_btn: Button = _make_styled_button(
		"↻  НАЧАТЬ ЗАНОВО",
		Vector2(300.0, 46.0),
		17,
		Color(0.14, 0.24, 0.36, 0.92),
		Color(0.20, 0.34, 0.50, 1.0),
		Color(0.40, 0.82, 0.94, 0.58)
	)
	restart_btn.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(restart_btn)

	var menu_btn: Button = _make_styled_button(
		"⌂  В ГЛАВНОЕ МЕНЮ",
		Vector2(300.0, 46.0),
		17,
		Color(0.28, 0.14, 0.16, 0.90),
		Color(0.42, 0.19, 0.22, 0.98),
		Color(0.96, 0.48, 0.40, 0.55)
	)
	menu_btn.pressed.connect(func() -> void: main_menu_pressed.emit())
	vbox.add_child(menu_btn)

	# Switchable centered controls reference card (replaces pause card cleanly without overlapping).
	var ctrl_card: PanelContainer = PanelContainer.new()
	ctrl_card.anchor_left = 0.5
	ctrl_card.anchor_top = 0.5
	ctrl_card.anchor_right = 0.5
	ctrl_card.anchor_bottom = 0.5
	ctrl_card.offset_left = -232.0
	ctrl_card.offset_right = 232.0
	ctrl_card.offset_top = -206.0
	ctrl_card.offset_bottom = 206.0
	ctrl_card.visible = false
	ctrl_card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.14, 0.94), Color(0.98, 0.78, 0.38, 0.50), 18))
	dim.add_child(ctrl_card)
	_pause_controls_card = ctrl_card

	var ctrl_margin: MarginContainer = MarginContainer.new()
	ctrl_margin.add_theme_constant_override("margin_left", 24)
	ctrl_margin.add_theme_constant_override("margin_right", 24)
	ctrl_margin.add_theme_constant_override("margin_top", 22)
	ctrl_margin.add_theme_constant_override("margin_bottom", 22)
	ctrl_card.add_child(ctrl_margin)

	var ctrl_vbox: VBoxContainer = VBoxContainer.new()
	ctrl_vbox.add_theme_constant_override("separation", 14)
	ctrl_margin.add_child(ctrl_vbox)

	var ctrl_title: Label = Label.new()
	ctrl_title.text = "⚙  УПРАВЛЕНИЕ"
	ctrl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctrl_title.add_theme_font_size_override("font_size", 22)
	ctrl_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	ctrl_vbox.add_child(ctrl_title)

	var ctrl_grid: GridContainer = GridContainer.new()
	ctrl_grid.columns = 2
	ctrl_grid.add_theme_constant_override("h_separation", 18)
	ctrl_grid.add_theme_constant_override("v_separation", 10)
	ctrl_vbox.add_child(ctrl_grid)

	var key_rows: Array[Dictionary] = [
		{"icons": ["w_white.png", "a_white.png", "s_white.png", "d_white.png"], "label": "Бег"},
		{"icons": ["shift_white.png"], "label": "Спринт"},
		{"icons": ["space_md_white.png"], "label": "Прыжок"},
		{"icons": ["c_white.png", "ctrl_white.png"], "label": "Присед"},
		{"icons": ["shift_white.png", "c_white.png"], "label": "Подкат"},
		{"icons": ["c_white.png"], "label": "Грави-удар (возд.)"},
		{"icons": ["__badge:Q__"], "label": "Крюк-кошка"},
		{"icons": ["mouse_left.png"], "label": "Огонь / Заряд"},
		{"icons": ["mouse_right.png"], "label": "Прицел (ADS)"},
		{"icons": ["1_white.png", "6_white.png"], "label": "6 Бластеров"},
		{"icons": ["r_white.png"], "label": "Охлаждение"},
		{"icons": ["tab_white.png"], "label": "Курсор"},
		{"icons": ["f3_white.png"], "label": "Графика / GI"},
		{"icons": ["escape_white.png"], "label": "Пауза / Стоп"},
	]
	for kr: Dictionary in key_rows:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		for icon_name: String in (kr["icons"] as Array):
			if icon_name.begins_with("__badge:") and icon_name.ends_with("__"):
				var badge_txt: String = icon_name.substr(8, icon_name.length() - 10)
				row.add_child(_make_key_badge(badge_txt, 20.0))
				continue
			var ipath: String = "res://assets/ui/controls/" + icon_name
			if ResourceLoader.exists(ipath):
				var tr: TextureRect = TextureRect.new()
				tr.texture = load(ipath) as Texture2D
				tr.custom_minimum_size = Vector2(20.0, 20.0)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				row.add_child(tr)
		var lbl: Label = Label.new()
		lbl.text = kr["label"] as String
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0, 0.94))
		row.add_child(lbl)
		ctrl_grid.add_child(row)

	var back_btn: Button = _make_styled_button(
		"←  НАЗАД",
		Vector2(260.0, 44.0),
		16,
		Color(0.14, 0.24, 0.36, 0.92),
		Color(0.20, 0.34, 0.50, 1.0),
		Color(0.40, 0.82, 0.94, 0.58)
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
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.14, 0.02, 0.03, 0.68)

	var card: PanelContainer = PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -215.0
	card.offset_right = 215.0
	card.offset_top = -155.0
	card.offset_bottom = 155.0
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.10, 0.04, 0.06, 0.94), Color(0.96, 0.30, 0.24, 0.68), 18))
	dim.add_child(card)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	card.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var title: Label = Label.new()
	title.text = "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.30))
	vbox.add_child(title)

	_gameover_stats = Label.new()
	_gameover_stats.text = "Счёт: 0   •   Убито зомби: 0"
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_stats.add_theme_font_size_override("font_size", 17)
	_gameover_stats.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
	vbox.add_child(_gameover_stats)

	var replay_btn: Button = _make_styled_button(
		"↻  СЫГРАТЬ СНОВА",
		Vector2(300.0, 48.0),
		18,
		Color(0.14, 0.54, 0.42, 0.94),
		Color(0.18, 0.68, 0.52, 1.0),
		Color(0.42, 0.96, 0.80, 0.72)
	)
	replay_btn.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(replay_btn)

	var menu_btn: Button = _make_styled_button(
		"⌂  В ГЛАВНОЕ МЕНЮ",
		Vector2(300.0, 48.0),
		18,
		Color(0.28, 0.14, 0.16, 0.90),
		Color(0.42, 0.19, 0.22, 0.98),
		Color(0.96, 0.48, 0.40, 0.55)
	)
	menu_btn.pressed.connect(func() -> void: main_menu_pressed.emit())
	vbox.add_child(menu_btn)

	return dim


func _update_hp_bars() -> void:
	var full_w: float = 262.0
	if _hp_lag_bar != null:
		_hp_lag_bar.size.x = full_w * _hp_lag_ratio
	if _hp_fill_bar != null:
		_hp_fill_bar.size.x = full_w * _hp_ratio
		if _hp_ratio > 0.55:
			_hp_fill_bar.color = Color(0.24, 0.86, 0.46, 0.98)
		elif _hp_ratio > 0.25:
			_hp_fill_bar.color = Color(0.98, 0.72, 0.18, 0.98)
		else:
			var blink: float = 0.72 + 0.28 * sin(_pulse_time * 9.0)
			_hp_fill_bar.color = Color(0.96 * blink, 0.20, 0.18, 0.98)


func _make_stat_label(text_val: String, font_sz: int, color_val: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color_val)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_key_badge(letter: String, side_px: float) -> PanelContainer:
	var pc: PanelContainer = PanelContainer.new()
	pc.custom_minimum_size = Vector2(side_px, side_px)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.97, 1.0, 0.95)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	pc.add_theme_stylebox_override("panel", sb)
	var l: Label = Label.new()
	l.text = letter
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.08, 0.12, 0.18, 1.0))
	pc.add_child(l)
	return pc


func _make_panel_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	return sb


func _make_styled_button(
	label_text: String,
	min_sz: Vector2,
	font_sz: int,
	normal_bg: Color,
	hover_bg: Color,
	border_col: Color
) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_sz
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))

	var sb_norm: StyleBoxFlat = StyleBoxFlat.new()
	sb_norm.bg_color = normal_bg
	sb_norm.border_color = border_col
	sb_norm.set_border_width_all(1)
	sb_norm.set_corner_radius_all(10)

	var sb_hover: StyleBoxFlat = sb_norm.duplicate() as StyleBoxFlat
	sb_hover.bg_color = hover_bg
	sb_hover.set_border_width_all(2)

	var sb_press: StyleBoxFlat = sb_norm.duplicate() as StyleBoxFlat
	sb_press.bg_color = normal_bg.darkened(0.18)

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb_press)
	btn.add_theme_stylebox_override("focus", sb_hover)
	return btn


func _apply_crosshair_visuals() -> void:
	var is_hit: bool = _hitmarker_timer > 0.0
	var line_alpha: float = 0.95 if is_hit else lerpf(0.9, 0.0, clampf(_ads_blend * 1.35, 0.0, 1.0))
	var dot_alpha: float = 0.95 if is_hit else lerpf(0.92, 0.0, clampf(_ads_blend * 1.35, 0.0, 1.0))
	var base_rgb: Color = Color(1.0, 0.35, 0.2) if is_hit else Color(1.0, 1.0, 1.0)
	if is_hit and _hitmarker_is_crit:
		base_rgb = Color(1.0, 0.84, 0.16)
	elif is_hit and _hitmarker_is_kill:
		base_rgb = Color(1.0, 0.24, 0.18)
	var line_col: Color = Color(base_rgb.r, base_rgb.g, base_rgb.b, line_alpha)
	if _dot != null:
		_dot.color = Color(base_rgb.r, base_rgb.g, base_rgb.b, dot_alpha)
	if _line_top != null:
		_line_top.color = line_col
		_line_bottom.color = line_col
		_line_left.color = line_col
		_line_right.color = line_col
	var crit_alpha: float = clampf(_hitmarker_timer / 0.18, 0.0, 1.0) if (is_hit and (_hitmarker_is_crit or _hitmarker_is_kill)) else 0.0
	var crit_rgb: Color = Color(1.0, 0.84, 0.16, crit_alpha) if _hitmarker_is_crit else Color(1.0, 0.26, 0.20, crit_alpha)
	for mark: ColorRect in _crit_marks:
		mark.color = crit_rgb


func _update_heat_bar() -> void:
	if _heat_root == null or _heat_fill == null:
		return
	var show_bar: bool = _heat_ratio > 0.02 or _charge_ratio > 0.02 or _heat_overheated or _heat_perfect
	_heat_root.visible = show_bar
	if not show_bar:
		return

	_heat_fill.size.x = 84.0 * _heat_ratio
	if _heat_perfect:
		_heat_fill.size.x = 84.0
		_heat_fill.color = Color(0.28, 1.0, 0.88, 0.94)
	elif _heat_overheated:
		var blink: float = 0.65 + 0.35 * sin(_pulse_time * 16.0)
		_heat_fill.color = Color(1.0 * blink, 0.22, 0.18, 0.98)
	elif _heat_ratio >= 0.60 and _heat_ratio <= 0.88:
		_heat_fill.color = Color(1.0, 0.84, 0.20, 0.98)
	elif _heat_ratio > 0.88:
		_heat_fill.color = Color(1.0, 0.42, 0.16, 0.98)
	else:
		_heat_fill.color = Color(0.28, 0.90, 0.98, 0.92)

	if _charge_fill != null:
		_charge_fill.visible = _charge_ratio > 0.02
		_charge_fill.size.x = 84.0 * _charge_ratio

	if _heat_hint_label != null:
		if _heat_overheated:
			_heat_hint_label.text = "ПЕРЕГРЕВ [R]"
			_heat_hint_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28, 0.98))
		elif _heat_perfect:
			_heat_hint_label.text = "ОХЛАЖДЕНО!"
			_heat_hint_label.add_theme_color_override("font_color", Color(0.32, 1.0, 0.88, 0.98))
		elif _heat_ratio >= 0.60 and _heat_ratio <= 0.88:
			_heat_hint_label.text = "[R] СБРОС"
			_heat_hint_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.24, 0.98))
		else:
			_heat_hint_label.text = ""


func _make_rect(rect_size: Vector2) -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = Color(1.0, 1.0, 1.0, 0.9)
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
