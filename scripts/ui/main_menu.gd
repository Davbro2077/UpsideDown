class_name MainMenu
extends Node3D

@onready var _hollow_sphere: HollowSphere = $HollowSphere
@onready var _menu_camera: Camera3D = $MenuCamera
@onready var _world_env: WorldEnvironment = $WorldEnvironment
@onready var _god_rays: Node3D = $CentralSun/GodRays
@onready var _ambient_particles: GPUParticles3D = $CentralSun/AmbientParticles
@onready var _sfx: SFXManager = $SFXManager

var _orbit_angle: float = 0.35
var _mouse_offset: Vector2 = Vector2.ZERO
var _settings_panel: PanelContainer = null
var _fade_rect: ColorRect = null
var _loading_label: Label = null
var _transitioning: bool = false

var _zombie_val_label: Label = null
var _sens_val_label: Label = null
var _vol_val_label: Label = null
var _cel_outline_quad: MeshInstance3D = null


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cel_outline_quad = StylizedPostFX.attach_outline(_menu_camera)
	_apply_gi_settings()
	_build_ui()
	_update_camera(0.0)


func _process(delta: float) -> void:
	_orbit_angle += delta * 0.085
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		var m_norm: Vector2 = (get_viewport().get_mouse_position() / vp_size) * 2.0 - Vector2.ONE
		_mouse_offset = _mouse_offset.lerp(m_norm, clampf(delta * 4.5, 0.0, 1.0))
	_update_camera(delta)


func _update_camera(_delta: float) -> void:
	if _menu_camera == null or _hollow_sphere == null:
		return

	# Orbit along a scenic band inside the hollow sphere overlooking ridges, lakes, trees, and central sun.
	var elev_band: float = sin(_orbit_angle * 0.55) * 0.14 - 0.52
	var dir: Vector3 = Vector3(
		cos(_orbit_angle) * cos(elev_band),
		sin(elev_band),
		sin(_orbit_angle) * cos(elev_band)
	).normalized()

	var water_r: float = _hollow_sphere.get_water_radius()
	var surface_r: float = _hollow_sphere.get_surface_radius_at(dir)
	var cam_r: float = minf(surface_r, water_r) - 7.5
	var cam_pos: Vector3 = dir * cam_r
	var up_dir: Vector3 = -dir

	# Look ahead along the curved inner horizon and slightly toward the sun.
	var tangent: Vector3 = Vector3(-sin(_orbit_angle), 0.0, cos(_orbit_angle)).normalized()
	tangent = (tangent - up_dir * tangent.dot(up_dir)).normalized()
	var right: Vector3 = tangent.cross(up_dir).normalized()

	var look_target: Vector3 = cam_pos + tangent * 28.0 + up_dir * (10.5 - _mouse_offset.y * 2.8) + right * (_mouse_offset.x * 3.8 + 4.5)
	_menu_camera.global_position = cam_pos
	_menu_camera.look_at(look_target, up_dir)


func _apply_gi_settings() -> void:
	var high_gi: bool = true
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		high_gi = bool(gs.get("high_gi_enabled"))
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.ssil_enabled = high_gi
		_world_env.environment.ssao_enabled = high_gi
	if _god_rays != null:
		_god_rays.visible = high_gi
	if _ambient_particles != null:
		_ambient_particles.visible = high_gi
	if _cel_outline_quad != null:
		_cel_outline_quad.visible = high_gi


func _build_ui() -> void:
	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	# Subtle warm-dark vignette so UI stays crisp over the sunny 3D diorama.
	var vig_rect: ColorRect = ColorRect.new()
	vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_shader: Shader = load("res://shaders/post_vignette.gdshader") as Shader
	if vig_shader != null:
		var vmat: ShaderMaterial = ShaderMaterial.new()
		vmat.shader = vig_shader
		vmat.set_shader_parameter("vignette_intensity", 0.34)
		vig_rect.material = vmat
	canvas.add_child(vig_rect)

	# Left glassmorphism main card.
	var card: PanelContainer = PanelContainer.new()
	card.anchor_left = 0.0
	card.anchor_top = 0.5
	card.anchor_right = 0.0
	card.anchor_bottom = 0.5
	card.offset_left = 48.0
	card.offset_right = 448.0
	card.offset_top = -225.0
	card.offset_bottom = 225.0
	card.add_theme_stylebox_override("panel", _make_glass_panel_style(Color(0.05, 0.09, 0.14, 0.80), Color(0.32, 0.86, 0.90, 0.45)))
	canvas.add_child(card)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	card.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var badge: Label = Label.new()
	badge.text = "ШУТЕР ВНУТРИ ПОЛОЙ ПЛАНЕТЫ"
	badge.add_theme_font_size_override("font_size", 12)
	badge.add_theme_color_override("font_color", Color(0.36, 0.94, 0.96, 0.92))
	vbox.add_child(badge)

	var title: Label = Label.new()
	title.text = "UPSIDE DOWN"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.78, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.text = "Инвертированная гравитация • Выживание против орды"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.84, 0.92, 0.96, 0.85))
	vbox.add_child(subtitle)

	var sep: HSeparator = HSeparator.new()
	vbox.add_child(sep)

	var play_btn: Button = _make_styled_button("▶  ИГРАТЬ", Color(0.14, 0.56, 0.44, 0.92), Color(0.18, 0.70, 0.54, 1.0), Color(0.45, 0.98, 0.82, 0.75))
	play_btn.pressed.connect(_on_play_pressed)
	vbox.add_child(play_btn)

	var settings_btn: Button = _make_styled_button("⚙  НАСТРОЙКИ И УПРАВЛЕНИЕ", Color(0.12, 0.22, 0.32, 0.90), Color(0.18, 0.32, 0.46, 0.98), Color(0.36, 0.82, 0.92, 0.55))
	settings_btn.pressed.connect(_on_settings_pressed)
	vbox.add_child(settings_btn)

	var quit_btn: Button = _make_styled_button("✕  ВЫХОД", Color(0.28, 0.12, 0.14, 0.88), Color(0.44, 0.17, 0.19, 0.96), Color(0.95, 0.42, 0.38, 0.50))
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)

	var footer: Label = Label.new()
	footer.text = "Godot 4.8 • Forward+ • CC0 Kenney & Quaternius"
	footer.add_theme_font_size_override("font_size", 11)
	footer.add_theme_color_override("font_color", Color(0.75, 0.84, 0.90, 0.62))
	vbox.add_child(footer)

	# Right-side settings & controls glassmorphism panel (toggled).
	_settings_panel = _build_settings_panel()
	_settings_panel.visible = false
	canvas.add_child(_settings_panel)

	# Fullscreen fade rect for smooth scene launch.
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.04, 0.07, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_fade_rect)

	_loading_label = Label.new()
	_loading_label.text = "ЗАГРУЗКА МИРА..."
	_loading_label.set_anchors_preset(Control.PRESET_CENTER)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading_label.offset_left = -220.0
	_loading_label.offset_right = 220.0
	_loading_label.offset_top = -28.0
	_loading_label.offset_bottom = 28.0
	_loading_label.add_theme_font_size_override("font_size", 28)
	_loading_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.78, 0.96))
	_loading_label.visible = false
	_fade_rect.add_child(_loading_label)


func _build_settings_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_top = 0.5
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.5
	panel.offset_left = -468.0
	panel.offset_right = -48.0
	panel.offset_top = -268.0
	panel.offset_bottom = 268.0
	panel.add_theme_stylebox_override("panel", _make_glass_panel_style(Color(0.05, 0.09, 0.14, 0.84), Color(0.98, 0.78, 0.38, 0.42)))

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var hdr: Label = Label.new()
	hdr.text = "НАСТРОЙКИ И УПРАВЛЕНИЕ"
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.90, 0.62))
	vbox.add_child(hdr)

	var gs: Node = get_node_or_null("/root/GameSettings")
	var init_zombies: int = int(gs.get("max_active_zombies")) if gs != null else 14
	var init_sens: float = float(gs.get("mouse_sensitivity_scale")) if gs != null else 1.0
	var init_vol: float = float(gs.get("master_volume")) if gs != null else 0.85
	var init_gi: bool = bool(gs.get("high_gi_enabled")) if gs != null else true

	# Zombie cap slider
	_zombie_val_label = Label.new()
	_zombie_val_label.text = "Лимит живых зомби: %d" % init_zombies
	_zombie_val_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_zombie_val_label)
	var z_slider: HSlider = HSlider.new()
	z_slider.min_value = 6.0
	z_slider.max_value = 24.0
	z_slider.step = 1.0
	z_slider.value = float(init_zombies)
	z_slider.value_changed.connect(_on_zombie_cap_changed)
	vbox.add_child(z_slider)

	# Sensitivity slider
	_sens_val_label = Label.new()
	_sens_val_label.text = "Чувствительность мыши: %.2f×" % init_sens
	_sens_val_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_sens_val_label)
	var s_slider: HSlider = HSlider.new()
	s_slider.min_value = 0.4
	s_slider.max_value = 2.0
	s_slider.step = 0.05
	s_slider.value = init_sens
	s_slider.value_changed.connect(_on_sensitivity_changed)
	vbox.add_child(s_slider)

	# Volume slider
	_vol_val_label = Label.new()
	_vol_val_label.text = "Громкость звука: %d%%" % int(roundf(init_vol * 100.0))
	_vol_val_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_vol_val_label)
	var v_slider: HSlider = HSlider.new()
	v_slider.min_value = 0.0
	v_slider.max_value = 1.0
	v_slider.step = 0.05
	v_slider.value = init_vol
	v_slider.value_changed.connect(_on_volume_changed)
	vbox.add_child(v_slider)

	# High GI toggle
	var gi_check: CheckButton = CheckButton.new()
	gi_check.text = "Высокое GI (SSIL + Лучи солнца)"
	gi_check.button_pressed = init_gi
	gi_check.toggled.connect(_on_gi_toggled)
	vbox.add_child(gi_check)

	var sep: HSeparator = HSeparator.new()
	vbox.add_child(sep)

	var ctrl_hdr: Label = Label.new()
	ctrl_hdr.text = "УПРАВЛЕНИЕ"
	ctrl_hdr.add_theme_font_size_override("font_size", 15)
	ctrl_hdr.add_theme_color_override("font_color", Color(0.45, 0.92, 0.98))
	vbox.add_child(ctrl_hdr)

	var ctrl_grid: GridContainer = GridContainer.new()
	ctrl_grid.columns = 2
	ctrl_grid.add_theme_constant_override("h_separation", 14)
	ctrl_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(ctrl_grid)

	var menu_keys: Array[Dictionary] = [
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
	for mk: Dictionary in menu_keys:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 3)
		for icon_name: String in (mk["icons"] as Array):
			if icon_name.begins_with("__badge:") and icon_name.ends_with("__"):
				var badge_txt: String = icon_name.substr(8, icon_name.length() - 10)
				var pc: PanelContainer = PanelContainer.new()
				pc.custom_minimum_size = Vector2(18.0, 18.0)
				var sb_k: StyleBoxFlat = StyleBoxFlat.new()
				sb_k.bg_color = Color(0.95, 0.97, 1.0, 0.95)
				sb_k.set_corner_radius_all(4)
				pc.add_theme_stylebox_override("panel", sb_k)
				var l_k: Label = Label.new()
				l_k.text = badge_txt
				l_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l_k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				l_k.add_theme_font_size_override("font_size", 10)
				l_k.add_theme_color_override("font_color", Color(0.08, 0.12, 0.18, 1.0))
				pc.add_child(l_k)
				row.add_child(pc)
				continue
			var ipath: String = "res://assets/ui/controls/" + icon_name
			if ResourceLoader.exists(ipath):
				var tr: TextureRect = TextureRect.new()
				tr.texture = load(ipath) as Texture2D
				tr.custom_minimum_size = Vector2(18.0, 18.0)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				row.add_child(tr)
		var lbl: Label = Label.new()
		lbl.text = mk["label"] as String
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 0.92))
		row.add_child(lbl)
		ctrl_grid.add_child(row)

	return panel


func _on_play_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	if _sfx != null:
		_sfx.play_ui_click()
	get_tree().paused = false
	var tween: Tween = create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, 0.22)
	await tween.finished
	if _loading_label != null:
		_loading_label.visible = true
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_settings_pressed() -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	if _settings_panel != null:
		_settings_panel.visible = not _settings_panel.visible


func _on_quit_pressed() -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	get_tree().quit()


func _on_zombie_cap_changed(val: float) -> void:
	var cap: int = int(roundf(val))
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("max_active_zombies", cap)
	if _zombie_val_label != null:
		_zombie_val_label.text = "Лимит живых зомби: %d" % cap


func _on_sensitivity_changed(val: float) -> void:
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("mouse_sensitivity_scale", val)
	if _sens_val_label != null:
		_sens_val_label.text = "Чувствительность мыши: %.2f×" % val


func _on_volume_changed(val: float) -> void:
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("master_volume", val)
		gs.call("apply_audio")
	if _vol_val_label != null:
		_vol_val_label.text = "Громкость звука: %d%%" % int(roundf(val * 100.0))


func _on_gi_toggled(pressed: bool) -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("high_gi_enabled", pressed)
	_apply_gi_settings()


func _make_glass_panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 18
	sb.corner_radius_top_right = 18
	sb.corner_radius_bottom_left = 18
	sb.corner_radius_bottom_right = 18
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 14
	return sb


func _make_styled_button(label_text: String, normal_bg: Color, hover_bg: Color, border_col: Color) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(300.0, 52.0)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))

	var sb_norm: StyleBoxFlat = StyleBoxFlat.new()
	sb_norm.bg_color = normal_bg
	sb_norm.border_color = border_col
	sb_norm.set_border_width_all(1)
	sb_norm.set_corner_radius_all(12)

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
