class_name SettingsPanel
extends VBoxContainer

# Tabbed settings (Graphics & Screen | Controls | Sound). Used by MainMenu and the in-game pause menu.
# Avoids bare GameSettings autoload references so headless/CLI --script runs compile cleanly.

const WINDOW_MODE_NAMES: Array[String] = ["Оконный", "Без рамки", "Полный экран"]
const RESOLUTION_NAMES: Array[String] = ["Нативное", "1280×720", "1600×900", "1920×1080", "2560×1440"]
const UPSCALER_NAMES: Array[String] = ["Билинейный", "FSR 1.0", "FSR 2.2"]
const RENDERER_NAMES: Array[String] = ["Forward+ (ПК)", "Mobile (ноутбук)", "Compatibility (старые ПК)"]
const FPS_LIMIT_NAMES: Array[String] = ["Без лимита", "30", "45", "60", "120", "144", "165"]
const PRESET_NAMES: Array[String] = ["Низкое", "Среднее", "Высокое", "Ноутбук (60 FPS)", "Свои"]
const SHADOW_NAMES: Array[String] = ["Выкл", "Низкие (1024)", "Средние (2048)", "Высокие (4096)"]
const GRASS_NAMES: Array[String] = ["25%", "55%", "75%", "100%"]
const VIEW_DIST_NAMES: Array[String] = ["Ближняя", "Средняя", "Дальняя"]
const AA_NAMES: Array[String] = ["Выкл", "FXAA", "MSAA 2×"]
const PRESET_CUSTOM: int = 4

var _gs: Node = null
var _refreshers: Array[Callable] = []
var _scale_label: Label = null
var _sens_label: Label = null
var _vol_label: Label = null
var _music_vol_label: Label = null
var _sens_slider: HSlider = null
var _vol_slider: HSlider = null
var _music_vol_slider: HSlider = null
var _restart_renderer_btn: Button = null


func _ready() -> void:
	_gs = get_node_or_null("/root/GameSettings")
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(0.0, 320.0)
	add_child(tabs)
	if _gs == null:
		return
	if _gs.has_signal("settings_changed") and not _gs.is_connected("settings_changed", _refresh_all):
		_gs.connect("settings_changed", _refresh_all)
	tabs.add_child(_build_graphics_tab())
	tabs.set_tab_title(0, "Графика")
	tabs.add_child(_build_image_tab())
	tabs.set_tab_title(1, "Картинка")
	tabs.add_child(_build_controls_tab())
	tabs.set_tab_title(2, "Управление")
	tabs.add_child(_build_sound_tab())
	tabs.set_tab_title(3, "Звук")


func _exit_tree() -> void:
	if _gs != null and _gs.has_signal("settings_changed") and _gs.is_connected("settings_changed", _refresh_all):
		_gs.disconnect("settings_changed", _refresh_all)


func refresh_from_settings() -> void:
	_refresh_all()


func _make_scroll(tab_name: String) -> Array:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 7)
	scroll.add_child(box)
	return [scroll, box]


func _section(box: VBoxContainer, text: String) -> void:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.42, 0.94, 1.0))
	box.add_child(l)


func _add_option(box: VBoxContainer, caption: String, items: Array[String], getter: Callable, setter: Callable, is_gfx: bool) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = caption
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var ob: OptionButton = OptionButton.new()
	ob.custom_minimum_size = Vector2(170.0, 0.0)
	for it: String in items:
		ob.add_item(it)
	ob.selected = int(getter.call())
	ob.item_selected.connect(func(i: int) -> void:
		setter.call(i)
		if is_gfx:
			_gs.call("mark_custom")
		_gs.call("notify_changed")
		_refresh_all()
	)
	row.add_child(ob)
	box.add_child(row)
	_refreshers.append(func() -> void: ob.select(int(getter.call())))


func _add_check(box: VBoxContainer, caption: String, getter: Callable, setter: Callable, is_gfx: bool) -> void:
	var cb: CheckButton = CheckButton.new()
	cb.text = caption
	cb.add_theme_font_size_override("font_size", 12)
	cb.button_pressed = bool(getter.call())
	cb.toggled.connect(func(p: bool) -> void:
		setter.call(p)
		if is_gfx:
			_gs.call("mark_custom")
		_gs.call("notify_changed")
		_refresh_all()
	)
	box.add_child(cb)
	_refreshers.append(func() -> void: cb.set_pressed_no_signal(bool(getter.call())))


func _refresh_all() -> void:
	if _gs == null:
		return
	for r: Callable in _refreshers:
		r.call()
	if _scale_label != null:
		_scale_label.text = "Масштаб 3D-рендера: %d%%" % int(roundf(float(_gs.get("render_scale")) * 100.0))
	if _sens_label != null:
		var sv: float = float(_gs.get("mouse_sensitivity_scale"))
		_sens_label.text = "Чувствительность мыши: %.2f×" % sv
		if _sens_slider != null:
			_sens_slider.set_value_no_signal(sv)
	if _vol_label != null:
		var vv: float = float(_gs.get("master_volume"))
		_vol_label.text = "Общая громкость: %d%%" % int(roundf(vv * 100.0))
		if _vol_slider != null:
			_vol_slider.set_value_no_signal(vv)
	if _music_vol_label != null:
		var mv: float = float(_gs.get("music_volume"))
		_music_vol_label.text = "Громкость музыки (эмбиент): %d%%" % int(roundf(mv * 100.0))
		if _music_vol_slider != null:
			_music_vol_slider.set_value_no_signal(mv)
	if _restart_renderer_btn != null and _gs.has_method("is_renderer_restart_needed"):
		_restart_renderer_btn.visible = bool(_gs.call("is_renderer_restart_needed"))


func _build_graphics_tab() -> Control:
	var pair: Array = _make_scroll("Графика")
	var box: VBoxContainer = pair[1] as VBoxContainer

	_section(box, "ЭКРАН")
	_add_option(box, "Режим окна", WINDOW_MODE_NAMES, func() -> int: return int(_gs.get("window_mode")), func(i: int) -> void: _gs.set("window_mode", i), false)
	_add_option(box, "Фиксация разрешения", RESOLUTION_NAMES, func() -> int: return int(_gs.get("resolution_idx")), func(i: int) -> void: _gs.set("resolution_idx", i), false)

	_scale_label = Label.new()
	_scale_label.text = "Масштаб 3D-рендера: %d%%" % int(roundf(float(_gs.get("render_scale")) * 100.0))
	_scale_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_scale_label)
	var sc: HSlider = HSlider.new()
	sc.min_value = 0.5
	sc.max_value = 1.0
	sc.step = 0.05
	sc.value = float(_gs.get("render_scale"))
	sc.value_changed.connect(func(v: float) -> void:
		_gs.set("render_scale", v)
		_scale_label.text = "Масштаб 3D-рендера: %d%%" % int(roundf(v * 100.0))
		_gs.call("notify_changed")
	)
	box.add_child(sc)
	_refreshers.append(func() -> void: sc.set_value_no_signal(float(_gs.get("render_scale"))))

	_add_option(box, "Апскейлер", UPSCALER_NAMES, func() -> int: return int(_gs.get("upscaler")), func(i: int) -> void: _gs.set("upscaler", i), false)
	_add_option(box, "Лимит FPS", FPS_LIMIT_NAMES, func() -> int: return int(_gs.get("fps_limit_idx")), func(i: int) -> void: _gs.set("fps_limit_idx", i), false)
	_add_check(box, "Вертикальная синхронизация", func() -> bool: return bool(_gs.get("vsync_enabled")), func(p: bool) -> void: _gs.set("vsync_enabled", p), false)
	_add_option(box, "Рендерер (для ноутбуков)", RENDERER_NAMES, func() -> int: return int(_gs.get("renderer_mode")), func(i: int) -> void:
		_gs.set("renderer_mode", i)
		if _gs.has_method("write_renderer_override"):
			_gs.call("write_renderer_override")
	, false)
	_restart_renderer_btn = UIThemeHelper.make_scifi_button(
		"ПЕРЕЗАПУСТИТЬ С НОВЫМ РЕНДЕРЕРОМ",
		Vector2(280.0, 32.0),
		12,
		Color(0.10, 0.34, 0.44, 0.95),
		Color(0.14, 0.48, 0.62, 1.0),
		Color(0.36, 0.90, 1.0, 0.78),
		Color(0.55, 0.96, 1.0, 1.0)
	)
	_restart_renderer_btn.visible = bool(_gs.call("is_renderer_restart_needed")) if _gs.has_method("is_renderer_restart_needed") else false
	_restart_renderer_btn.pressed.connect(func() -> void:
		if _gs.has_method("restart_with_selected_renderer"):
			_gs.call("restart_with_selected_renderer")
	)
	box.add_child(_restart_renderer_btn)

	box.add_child(HSeparator.new())
	_section(box, "КАЧЕСТВО ГРАФИКИ")
	_add_option(box, "Пресет", PRESET_NAMES, func() -> int: return int(_gs.get("graphics_preset")), _set_preset, false)
	_add_option(box, "Тени", SHADOW_NAMES, func() -> int: return int(_gs.get("shadow_quality")), func(i: int) -> void: _gs.set("shadow_quality", i), true)
	_add_option(box, "Плотность травы", GRASS_NAMES, func() -> int: return int(_gs.get("grass_idx")), func(i: int) -> void: _gs.set("grass_idx", i), true)
	_add_option(box, "Дальность прорисовки", VIEW_DIST_NAMES, func() -> int: return int(_gs.get("view_distance_idx")), func(i: int) -> void: _gs.set("view_distance_idx", i), true)
	_add_option(box, "Сглаживание", AA_NAMES, func() -> int: return int(_gs.get("aa_mode")), func(i: int) -> void: _gs.set("aa_mode", i), true)
	_add_check(box, "SSAO (затенение углов)", func() -> bool: return bool(_gs.get("ssao_enabled")), func(p: bool) -> void: _gs.set("ssao_enabled", p), true)
	_add_check(box, "Контур мира", func() -> bool: return bool(_gs.get("outline_enabled")), func(p: bool) -> void: _gs.set("outline_enabled", p), true)
	_add_check(box, "Лучи солнца и частицы", func() -> bool: return bool(_gs.get("rays_enabled")), func(p: bool) -> void: _gs.set("rays_enabled", p), true)
	_add_check(box, "Тени облаков", func() -> bool: return bool(_gs.get("cloud_shadows_enabled")), func(p: bool) -> void: _gs.set("cloud_shadows_enabled", p), true)
	return pair[0] as Control


func _set_preset(i: int) -> void:
	if i < PRESET_CUSTOM:
		_gs.call("apply_preset", i)
	else:
		_gs.set("graphics_preset", i)


func _add_visual_slider(
	box: VBoxContainer,
	title_prefix: String,
	prop_name: String,
	min_v: float,
	max_v: float,
	step_v: float
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = title_prefix
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var init_v: float = float(_gs.get(prop_name))
	var val_lbl: Label = Label.new()
	val_lbl.text = "%d%%" % int(roundf(init_v * 100.0))
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	row.add_child(val_lbl)
	box.add_child(row)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.value_changed.connect(func(v: float) -> void:
		_gs.set(prop_name, v)
		val_lbl.text = "%d%%" % int(roundf(v * 100.0))
		_gs.call("notify_visual_changed")
	)
	box.add_child(sl)
	_refreshers.append(func() -> void:
		var cv: float = float(_gs.get(prop_name))
		sl.set_value_no_signal(cv)
		val_lbl.text = "%d%%" % int(roundf(cv * 100.0))
	)


func _build_image_tab() -> Control:
	var pair: Array = _make_scroll("Картинка")
	var box: VBoxContainer = pair[1] as VBoxContainer

	_section(box, "ЦВЕТ И КОМФОРТ ГЛАЗ")
	_add_visual_slider(box, "Яркость (гамма)", "user_brightness", 0.65, 1.40, 0.05)
	_add_visual_slider(box, "Контрастность", "user_contrast", 0.70, 1.35, 0.05)
	_add_visual_slider(box, "Насыщенность цветов", "user_saturation", 0.55, 1.35, 0.05)

	box.add_child(HSeparator.new())
	_section(box, "ПОДСВЕТКА ВРАГОВ И ДРУЗЕЙ")
	_add_visual_slider(box, "Яркость подсветки игроков", "user_outline_brightness", 0.25, 1.60, 0.05)
	_add_visual_slider(box, "Толщина обводки игроков", "user_outline_thickness", 0.40, 1.80, 0.05)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	box.add_child(spacer)

	var reset_btn: Button = UIThemeHelper.make_scifi_button(
		"СБРОСИТЬ ПО УМОЛЧАНИЮ (100%)",
		Vector2(280.0, 36.0),
		12,
		Color(0.08, 0.18, 0.30, 0.94),
		Color(0.14, 0.28, 0.44, 1.0),
		Color(0.32, 0.84, 0.96, 0.65),
		Color(0.45, 0.96, 1.0, 1.0)
	)
	reset_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reset_btn.pressed.connect(func() -> void:
		_gs.call("reset_image_defaults")
		_refresh_all()
	)
	box.add_child(reset_btn)
	return pair[0] as Control


func _build_controls_tab() -> Control:
	var pair: Array = _make_scroll("Управление")
	var box: VBoxContainer = pair[1] as VBoxContainer

	_sens_label = Label.new()
	_sens_label.text = "Чувствительность мыши: %.2f×" % float(_gs.get("mouse_sensitivity_scale"))
	_sens_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_sens_label)
	var s: HSlider = HSlider.new()
	s.min_value = 0.4
	s.max_value = 2.0
	s.step = 0.05
	s.value = float(_gs.get("mouse_sensitivity_scale"))
	s.value_changed.connect(func(v: float) -> void:
		_gs.set("mouse_sensitivity_scale", v)
		_sens_label.text = "Чувствительность мыши: %.2f×" % v
		_gs.call("save_settings")
	)
	_sens_slider = s
	box.add_child(s)

	_add_check(
		box,
		"Спринт по переключению (Shift)",
		func() -> bool: return bool(_gs.get("sprint_toggle_mode")),
		func(p: bool) -> void: _gs.set("sprint_toggle_mode", p),
		false
	)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 7)
	box.add_child(grid)
	var keys: Array[Dictionary] = [
		{"icons": ["w_white.png", "a_white.png", "s_white.png", "d_white.png"], "label": "Бег"},
		{"icons": ["shift_white.png"], "label": "Спринт"},
		{"icons": ["space_md_white.png"], "label": "Прыжок"},
		{"icons": ["c_white.png", "ctrl_white.png"], "label": "Присед"},
		{"icons": ["shift_white.png", "c_white.png"], "label": "Подкат"},
		{"icons": ["c_white.png"], "label": "Грави-удар (возд.)"},
		{"icons": ["q_white.png"], "label": "Крюк-кошка"},
		{"icons": ["mouse_left.png"], "label": "Огонь / Заряд"},
		{"icons": ["mouse_right.png"], "label": "Прицел (ADS)"},
		{"icons": ["1_white.png", "6_white.png"], "label": "6 Бластеров"},
		{"icons": ["r_white.png"], "label": "Перезарядка"},
		{"icons": ["tab_white.png"], "label": "Счёт (PvP)"},
		{"icons": ["f5_white.png"], "label": "Сброс (Соло)"},
		{"icons": ["f3_white.png"], "label": "Графика / GI"},
		{"icons": ["escape_white.png"], "label": "Пауза / Курсор"},
	]
	for mk: Dictionary in keys:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		for icon_name: String in (mk["icons"] as Array):
			row.add_child(UIThemeHelper.make_keycap_icon(icon_name, 17.0))
		var lbl: Label = Label.new()
		lbl.text = mk["label"] as String
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)
		grid.add_child(row)
	return pair[0] as Control


func _build_sound_tab() -> Control:
	var pair: Array = _make_scroll("Звук")
	var box: VBoxContainer = pair[1] as VBoxContainer
	_section(box, "ЗВУК И САУНДТРЕК")

	_vol_label = Label.new()
	_vol_label.text = "Общая громкость: %d%%" % int(roundf(float(_gs.get("master_volume")) * 100.0))
	_vol_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_vol_label)
	var v: HSlider = HSlider.new()
	v.min_value = 0.0
	v.max_value = 1.0
	v.step = 0.05
	v.value = float(_gs.get("master_volume"))
	v.value_changed.connect(func(val: float) -> void:
		_gs.set("master_volume", val)
		_gs.call("apply_audio")
		_gs.call("save_settings")
		_vol_label.text = "Общая громкость: %d%%" % int(roundf(val * 100.0))
	)
	_vol_slider = v
	box.add_child(v)

	_music_vol_label = Label.new()
	_music_vol_label.text = "Громкость музыки (эмбиент): %d%%" % int(roundf(float(_gs.get("music_volume")) * 100.0))
	_music_vol_label.add_theme_font_size_override("font_size", 12)
	box.add_child(_music_vol_label)
	var mv: HSlider = HSlider.new()
	mv.min_value = 0.0
	mv.max_value = 1.0
	mv.step = 0.05
	mv.value = float(_gs.get("music_volume"))
	mv.value_changed.connect(func(val: float) -> void:
		_gs.set("music_volume", val)
		_gs.call("apply_audio")
		_gs.call("save_settings")
		_music_vol_label.text = "Громкость музыки (эмбиент): %d%%" % int(roundf(val * 100.0))
	)
	_music_vol_slider = mv
	box.add_child(mv)
	return pair[0] as Control
