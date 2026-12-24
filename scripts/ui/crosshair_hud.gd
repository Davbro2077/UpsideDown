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
var _pulse_time: float = 0.0
var _fps_timer: float = 0.0

var _vignette_mat: ShaderMaterial = null
var _crosshair_root: Control = null
var _dot: ColorRect = null
var _line_top: ColorRect = null
var _line_bottom: ColorRect = null
var _line_left: ColorRect = null
var _line_right: ColorRect = null
var _score_label: Label = null
var _zombie_label: Label = null
var _weapon_label: Label = null
var _fps_label: Label = null
var _overcharge_label: Label = null
var _hp_label: Label = null
var _hp_lag_bar: ColorRect = null
var _hp_fill_bar: ColorRect = null
var _pause_overlay: ColorRect = null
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


func flash_hitmarker() -> void:
	_hitmarker_timer = 0.12
	_apply_crosshair_visuals()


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


func set_weapon_index(index: int, total: int) -> void:
	if _weapon_label != null:
		_weapon_label.text = "Бластер: %d / %d" % [index + 1, total]


func set_overcharge(remaining: float) -> void:
	if _overcharge_label == null:
		return
	if remaining > 0.01:
		_overcharge_label.visible = true
		_overcharge_label.text = "ЭНЕРГОЗАРЯД: %.1f с" % remaining
		_overcharge_glow = clampf(remaining / 2.0, 0.35, 1.0)
	else:
		_overcharge_label.visible = false
		_overcharge_glow = 0.0


func set_graphics_mode(label_text: String) -> void:
	_gfx_mode_label = label_text


func set_paused_overlay(visible_state: bool) -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = visible_state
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

	# Top-left clickable "СТОП" (Pause) button with Esc icon.
	var stop_btn: Button = _make_styled_button(
		"⏸  СТОП",
		Vector2(138.0, 36.0),
		14,
		Color(0.08, 0.13, 0.20, 0.84),
		Color(0.18, 0.26, 0.36, 0.96),
		Color(0.98, 0.72, 0.34, 0.76)
	)
	if ResourceLoader.exists("res://assets/ui/controls/escape_white.png"):
		stop_btn.icon = load("res://assets/ui/controls/escape_white.png") as Texture2D
		stop_btn.expand_icon = true
	stop_btn.position = Vector2(18.0, 14.0)
	stop_btn.focus_mode = Control.FOCUS_NONE
	stop_btn.pressed.connect(func() -> void: stop_pressed.emit())
	add_child(stop_btn)

	# Bottom-center compact control key-cap strip (Vector Keyboard Controls).
	var hint_bar: PanelContainer = PanelContainer.new()
	hint_bar.anchor_left = 0.5
	hint_bar.anchor_right = 0.5
	hint_bar.anchor_top = 1.0
	hint_bar.anchor_bottom = 1.0
	hint_bar.offset_left = -335.0
	hint_bar.offset_right = 335.0
	hint_bar.offset_top = -46.0
	hint_bar.offset_bottom = -12.0
	hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.08, 0.13, 0.68), Color(1.0, 1.0, 1.0, 0.18), 10))
	add_child(hint_bar)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_bar.add_child(hbox)

	var key_chips: Array[Dictionary] = [
		{"icons": ["w_white.png", "a_white.png", "s_white.png", "d_white.png"], "label": "Бег"},
		{"icons": ["shift_white.png"], "label": "Спринт"},
		{"icons": ["space_md_white.png"], "label": "Прыжок"},
		{"icons": ["c_white.png"], "label": "Присед"},
		{"icons": ["mouse_left.png"], "label": "Огонь"},
		{"icons": ["mouse_right.png"], "label": "Прицел"},
		{"icons": ["1_white.png", "6_white.png"], "label": "Оружие"},
		{"icons": ["tab_white.png"], "label": "Курсор"},
	]
	for chip: Dictionary in key_chips:
		var item: HBoxContainer = HBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for icon_name: String in (chip["icons"] as Array):
			var ipath: String = "res://assets/ui/controls/" + icon_name
			if ResourceLoader.exists(ipath):
				var tr: TextureRect = TextureRect.new()
				tr.texture = load(ipath) as Texture2D
				tr.custom_minimum_size = Vector2(20.0, 20.0)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				item.add_child(tr)
		var lbl: Label = Label.new()
		lbl.text = chip["label"] as String
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.88))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(lbl)
		hbox.add_child(item)

	# Top-right stats stack.
	_score_label = _make_hud_label("Счёт: 0  |  Мишеней: 0  |  Комбо: x1", 18, Color(1.0, 0.96, 0.82, 0.95), -400.0, 14.0, 42.0)
	_zombie_label = _make_hud_label("Зомби: 0 / 14  |  Убито: 0", 16, Color(1.0, 0.68, 0.52, 0.95), -360.0, 42.0, 68.0)
	_weapon_label = _make_hud_label("Бластер: 1 / 6", 15, Color(1.0, 1.0, 1.0, 0.85), -290.0, 68.0, 92.0)
	_fps_label = _make_hud_label("FPS: 60 (16.7 мс) | Высокое GI", 13, Color(0.84, 0.96, 0.82, 0.78), -360.0, 92.0, 114.0)

	_overcharge_label = _make_hud_label("ЭНЕРГОЗАРЯД: 0.0 с", 16, Color(0.28, 0.96, 1.0, 0.95), -280.0, 116.0, 142.0)
	_overcharge_label.visible = false

	# Bottom-left health bar card.
	var hp_panel: PanelContainer = PanelContainer.new()
	hp_panel.anchor_left = 0.0
	hp_panel.anchor_top = 1.0
	hp_panel.anchor_right = 0.0
	hp_panel.anchor_bottom = 1.0
	hp_panel.offset_left = 18.0
	hp_panel.offset_right = 312.0
	hp_panel.offset_top = -80.0
	hp_panel.offset_bottom = -18.0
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
	card.offset_top = -170.0
	card.offset_bottom = 170.0
	card.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.14, 0.92), Color(0.32, 0.86, 0.90, 0.55), 18))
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
	title.text = "⏸  ИГРА ОСТАНОВЛЕНА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	vbox.add_child(title)

	var resume_btn: Button = _make_styled_button(
		"▶  ПРОДОЛЖИТЬ",
		Vector2(300.0, 48.0),
		18,
		Color(0.14, 0.54, 0.42, 0.94),
		Color(0.18, 0.68, 0.52, 1.0),
		Color(0.42, 0.96, 0.80, 0.72)
	)
	resume_btn.pressed.connect(func() -> void: resume_pressed.emit())
	vbox.add_child(resume_btn)

	var restart_btn: Button = _make_styled_button(
		"↻  НАЧАТЬ ЗАНОВО",
		Vector2(300.0, 48.0),
		18,
		Color(0.14, 0.24, 0.36, 0.92),
		Color(0.20, 0.34, 0.50, 1.0),
		Color(0.40, 0.82, 0.94, 0.58)
	)
	restart_btn.pressed.connect(func() -> void: restart_pressed.emit())
	vbox.add_child(restart_btn)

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


func _make_hud_label(text_val: String, font_sz: int, color_val: Color, off_left: float, off_top: float, off_bot: float) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.anchor_left = 1.0
	lbl.anchor_right = 1.0
	lbl.anchor_top = 0.0
	lbl.anchor_bottom = 0.0
	lbl.offset_left = off_left
	lbl.offset_right = -18.0
	lbl.offset_top = off_top
	lbl.offset_bottom = off_bot
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color_val)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lbl)
	return lbl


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
	var line_col: Color = Color(base_rgb.r, base_rgb.g, base_rgb.b, line_alpha)
	if _dot != null:
		_dot.color = Color(base_rgb.r, base_rgb.g, base_rgb.b, dot_alpha)
	if _line_top != null:
		_line_top.color = line_col
		_line_bottom.color = line_col
		_line_left.color = line_col
		_line_right.color = line_col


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
