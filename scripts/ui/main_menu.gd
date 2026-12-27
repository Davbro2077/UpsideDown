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
var _hero_card: PanelContainer = null
var _mp_panel: PanelContainer = null
var _settings_panel: PanelContainer = null
var _fade_rect: ColorRect = null
var _loading_label: Label = null
var _transitioning: bool = false

var _nick_edit: LineEdit = null
var _ip_edit: LineEdit = null
var _port_edit: SpinBox = null
var _mp_status_label: Label = null
var _selected_color_idx: int = 0
var _color_buttons: Array[Button] = []
var _sens_val_label: Label = null
var _vol_val_label: Label = null
var _cel_outline_quad: MeshInstance3D = null


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cel_outline_quad = StylizedPostFX.attach_outline(_menu_camera)
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		_selected_color_idx = clampi(int(gs.get("player_color_index")), 0, NetworkManager.PLAYER_COLORS.size() - 1)
	NetworkManager.connected_ok.connect(_on_net_connected)
	NetworkManager.connection_failed_msg.connect(_on_net_error)
	NetworkManager.server_closed_msg.connect(_on_net_error)
	_apply_gi_settings()
	_build_ui()
	_update_camera(0.0)


func _exit_tree() -> void:
	if NetworkManager.connected_ok.is_connected(_on_net_connected):
		NetworkManager.connected_ok.disconnect(_on_net_connected)
	if NetworkManager.connection_failed_msg.is_connected(_on_net_error):
		NetworkManager.connection_failed_msg.disconnect(_on_net_error)
	if NetworkManager.server_closed_msg.is_connected(_on_net_error):
		NetworkManager.server_closed_msg.disconnect(_on_net_error)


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
		_world_env.environment.ssil_enabled = false
		_world_env.environment.ssao_enabled = high_gi
	if _god_rays != null:
		_god_rays.visible = high_gi
	if _ambient_particles != null:
		_ambient_particles.visible = high_gi
	if _cel_outline_quad != null:
		_cel_outline_quad.visible = high_gi


func get_menu_bounds_report() -> Dictionary:
	var blocks: Dictionary = {}
	if _hero_card != null:
		blocks["hero_card"] = _hero_card.get_global_rect()
	if _mp_panel != null and _mp_panel.visible:
		blocks["mp_panel"] = _mp_panel.get_global_rect()
	if _settings_panel != null and _settings_panel.visible:
		blocks["settings_panel"] = _settings_panel.get_global_rect()
	return blocks


func set_mp_lobby_visible(state: bool) -> void:
	if _mp_panel != null:
		_mp_panel.visible = state
	if state and _settings_panel != null:
		_settings_panel.visible = false


func set_settings_visible(state: bool) -> void:
	if _settings_panel != null:
		_settings_panel.visible = state
	if state and _mp_panel != null:
		_mp_panel.visible = false


func _build_ui() -> void:
	var disp_font: Font = UIThemeHelper.get_display_font()
	var bold_font: Font = UIThemeHelper.get_bold_font()

	var canvas: CanvasLayer = CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)

	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIThemeHelper.build_theme()
	canvas.add_child(root)

	# Subtle warm-dark vignette so sci-fi glass cards pop against the sunny 3D diorama.
	var vig_rect: ColorRect = ColorRect.new()
	vig_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_shader: Shader = load("res://shaders/post_vignette.gdshader") as Shader
	if vig_shader != null:
		var vmat: ShaderMaterial = ShaderMaterial.new()
		vmat.shader = vig_shader
		vmat.set_shader_parameter("vignette_intensity", 0.34)
		vig_rect.material = vmat
	root.add_child(vig_rect)

	# Left Hero Card (48 .. 468, leaves generous open 3D vista window in center)
	var h_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.16, 0.86),
		Color(0.02, 0.05, 0.10, 0.92),
		Color(0.30, 0.88, 0.98, 0.62),
		Color(1.0, 0.84, 0.30, 0.96),
		22.0,
		28,
		28,
		26,
		24
	)
	_hero_card = h_card["panel"] as PanelContainer
	_hero_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_hero_card.anchor_left = 0.0
	_hero_card.anchor_top = 0.5
	_hero_card.anchor_right = 0.0
	_hero_card.anchor_bottom = 0.5
	_hero_card.offset_left = 48.0
	_hero_card.offset_right = 468.0
	_hero_card.offset_top = -238.0
	_hero_card.offset_bottom = 238.0
	root.add_child(_hero_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 13)
	(h_card["margin"] as MarginContainer).add_child(vbox)

	# Emblem + Genre badge header
	var brand_row: HBoxContainer = HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 12)
	brand_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var emblem: TextureRect = UIThemeHelper.make_icon_rect("res://assets/ui/weapons/hollow_planet_emblem.png", Vector2(56.0, 56.0))
	brand_row.add_child(emblem)

	var brand_txt: VBoxContainer = VBoxContainer.new()
	brand_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_txt.add_theme_constant_override("separation", 2)

	var badge: Label = Label.new()
	badge.text = "ПОЛАЯ ПЛАНЕТА • FPS"
	if bold_font != null:
		badge.add_theme_font_override("font", bold_font)
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color(0.36, 0.96, 1.0, 0.95))
	brand_txt.add_child(badge)

	var title: Label = Label.new()
	title.text = "UPSIDE DOWN"
	if disp_font != null:
		title.add_theme_font_override("font", disp_font)
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.68, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	brand_txt.add_child(title)
	brand_row.add_child(brand_txt)
	vbox.add_child(brand_row)

	var subtitle: Label = Label.new()
	subtitle.text = "Инвертированная гравитация • Сетевой PvP-шутер и тренировка"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.84, 0.93, 0.98, 0.88))
	vbox.add_child(subtitle)

	var sep: HSeparator = HSeparator.new()
	vbox.add_child(sep)

	var mp_btn: Button = UIThemeHelper.make_scifi_button(
		"СЕТЕВАЯ ИГРА (PVP)",
		Vector2(300.0, 52.0),
		19,
		Color(0.08, 0.44, 0.35, 0.95),
		Color(0.12, 0.60, 0.47, 1.0),
		Color(0.32, 0.96, 0.74, 0.82),
		Color(0.48, 1.0, 0.82, 1.0)
	)
	mp_btn.pressed.connect(_on_mp_lobby_pressed)
	vbox.add_child(mp_btn)

	var play_btn: Button = UIThemeHelper.make_scifi_button(
		"ТРЕНИРОВКА (СОЛО)",
		Vector2(300.0, 46.0),
		16,
		Color(0.09, 0.24, 0.36, 0.94),
		Color(0.14, 0.35, 0.52, 1.0),
		Color(0.36, 0.90, 1.0, 0.72),
		Color(0.55, 0.98, 1.0, 1.0)
	)
	play_btn.pressed.connect(_on_solo_pressed)
	vbox.add_child(play_btn)

	var settings_btn: Button = UIThemeHelper.make_scifi_button(
		"НАСТРОЙКИ И УПРАВЛЕНИЕ",
		Vector2(300.0, 44.0),
		14,
		Color(0.08, 0.17, 0.29, 0.94),
		Color(0.13, 0.28, 0.44, 1.0),
		Color(0.32, 0.84, 0.96, 0.66),
		Color(1.0, 0.86, 0.36, 1.0)
	)
	settings_btn.pressed.connect(_on_settings_pressed)
	vbox.add_child(settings_btn)

	var quit_btn: Button = UIThemeHelper.make_scifi_button(
		"ВЫХОД",
		Vector2(300.0, 42.0),
		16,
		Color(0.24, 0.09, 0.12, 0.92),
		Color(0.38, 0.14, 0.18, 1.0),
		Color(0.96, 0.42, 0.36, 0.62),
		Color(1.0, 0.52, 0.42, 1.0)
	)
	quit_btn.pressed.connect(_on_quit_pressed)
	vbox.add_child(quit_btn)

	var footer: Label = Label.new()
	footer.text = "Godot 4.8 • Forward+ • ENet PvP • CC0 Kenney & Quaternius"
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", Color(0.72, 0.84, 0.92, 0.62))
	vbox.add_child(footer)

	# Right-side Multiplayer Lobby Card (mutually exclusive with Settings)
	_mp_panel = _build_mp_lobby_panel(disp_font, bold_font)
	_mp_panel.visible = false
	root.add_child(_mp_panel)

	# Right-side Settings & Controls Card (fits inside 1280x720 with generous center gap)
	_settings_panel = _build_settings_panel(disp_font, bold_font)
	_settings_panel.visible = false
	root.add_child(_settings_panel)

	# Fullscreen fade rect for smooth scene launch.
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.02, 0.04, 0.07, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade_rect)

	_loading_label = Label.new()
	_loading_label.text = "ЗАГРУЗКА МИРА..."
	_loading_label.set_anchors_preset(Control.PRESET_CENTER)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading_label.offset_left = -260.0
	_loading_label.offset_right = 260.0
	_loading_label.offset_top = -28.0
	_loading_label.offset_bottom = 28.0
	if disp_font != null:
		_loading_label.add_theme_font_override("font", disp_font)
	_loading_label.add_theme_font_size_override("font_size", 28)
	_loading_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62, 0.98))
	_loading_label.visible = false
	_fade_rect.add_child(_loading_label)


func _build_mp_lobby_panel(disp_font: Font, bold_font: Font) -> PanelContainer:
	var m_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.16, 0.92),
		Color(0.02, 0.05, 0.10, 0.95),
		Color(0.32, 0.94, 0.74, 0.68),
		Color(0.36, 0.96, 1.0, 0.96),
		20.0, 22, 22, 20, 18
	)
	var panel: PanelContainer = m_card["panel"] as PanelContainer
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.anchor_left = 1.0
	panel.anchor_top = 0.5
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.5
	panel.offset_left = -526.0
	panel.offset_right = -48.0
	panel.offset_top = -258.0
	panel.offset_bottom = 258.0

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	(m_card["margin"] as MarginContainer).add_child(vbox)

	var hdr: Label = Label.new()
	hdr.text = "СЕТЕВАЯ ИГРА (PVP)"
	if disp_font != null:
		hdr.add_theme_font_override("font", disp_font)
	hdr.add_theme_font_size_override("font_size", 21)
	hdr.add_theme_color_override("font_color", Color(0.45, 1.0, 0.80, 1.0))
	vbox.add_child(hdr)

	var gs: Node = get_node_or_null("/root/GameSettings")
	var init_nick: String = str(gs.get("player_nickname")) if gs != null else "Боец"
	var init_ip: String = str(gs.get("last_join_ip")) if gs != null else "127.0.0.1"
	var init_port: int = int(gs.get("network_port")) if gs != null else NetworkManager.DEFAULT_PORT

	var nick_row: HBoxContainer = HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 10)
	var nick_lbl: Label = Label.new()
	nick_lbl.text = "Позывной:"
	nick_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	nick_lbl.add_theme_font_size_override("font_size", 13)
	nick_row.add_child(nick_lbl)
	_nick_edit = LineEdit.new()
	_nick_edit.text = init_nick
	_nick_edit.max_length = 18
	_nick_edit.placeholder_text = "Ваш ник"
	_nick_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nick_row.add_child(_nick_edit)
	vbox.add_child(nick_row)

	# Color swatch picker
	var col_row: HBoxContainer = HBoxContainer.new()
	col_row.add_theme_constant_override("separation", 8)
	var col_lbl: Label = Label.new()
	col_lbl.text = "Цвет брони:"
	col_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	col_lbl.add_theme_font_size_override("font_size", 13)
	col_row.add_child(col_lbl)
	_color_buttons.clear()
	for ci: int in range(NetworkManager.PLAYER_COLORS.size()):
		var cbtn: Button = Button.new()
		cbtn.custom_minimum_size = Vector2(34.0, 26.0)
		var captured_ci: int = ci
		cbtn.pressed.connect(func() -> void:
			_selected_color_idx = captured_ci
			_refresh_color_swatches()
		)
		col_row.add_child(cbtn)
		_color_buttons.append(cbtn)
	_refresh_color_swatches()
	vbox.add_child(col_row)

	var port_row: HBoxContainer = HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	var port_lbl: Label = Label.new()
	port_lbl.text = "Порт (UDP):"
	port_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	port_lbl.add_theme_font_size_override("font_size", 13)
	port_row.add_child(port_lbl)
	_port_edit = SpinBox.new()
	_port_edit.min_value = 1024.0
	_port_edit.max_value = 65535.0
	_port_edit.value = float(init_port)
	_port_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_row.add_child(_port_edit)
	vbox.add_child(port_row)

	vbox.add_child(HSeparator.new())

	# HOST SECTION
	var host_hdr: Label = Label.new()
	host_hdr.text = "СОЗДАТЬ МАТЧ (ХОСТ • ДО 8 ИГРОКОВ)"
	if bold_font != null:
		host_hdr.add_theme_font_override("font", bold_font)
	host_hdr.add_theme_font_size_override("font_size", 13)
	host_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42, 1.0))
	vbox.add_child(host_hdr)

	var ips: PackedStringArray = NetworkManager.get_local_ips()
	var ip_info_row: HBoxContainer = HBoxContainer.new()
	ip_info_row.add_theme_constant_override("separation", 8)
	var ip_lbl: Label = Label.new()
	ip_lbl.text = "Ваш IP: %s" % (", ".join(ips))
	ip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_lbl.add_theme_font_size_override("font_size", 12)
	ip_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 1.0, 0.95))
	ip_info_row.add_child(ip_lbl)
	var copy_btn: Button = Button.new()
	copy_btn.text = "КОПИР."
	copy_btn.custom_minimum_size = Vector2(72.0, 28.0)
	copy_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(ips[0])
		if _mp_status_label != null:
			_mp_status_label.text = "IP скопирован: %s" % ips[0]
			_mp_status_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.80, 1.0))
	)
	ip_info_row.add_child(copy_btn)
	vbox.add_child(ip_info_row)

	var host_btn: Button = UIThemeHelper.make_scifi_button(
		"СОЗДАТЬ СЕРВЕР",
		Vector2(300.0, 44.0),
		16,
		Color(0.08, 0.42, 0.34, 0.95),
		Color(0.12, 0.58, 0.46, 1.0),
		Color(0.32, 0.96, 0.74, 0.80),
		Color(0.48, 1.0, 0.82, 1.0)
	)
	host_btn.pressed.connect(_on_host_pressed)
	vbox.add_child(host_btn)

	vbox.add_child(HSeparator.new())

	# JOIN SECTION
	var join_hdr: Label = Label.new()
	join_hdr.text = "ПОДКЛЮЧИТЬСЯ К ДРУГУ"
	if bold_font != null:
		join_hdr.add_theme_font_override("font", bold_font)
	join_hdr.add_theme_font_size_override("font_size", 13)
	join_hdr.add_theme_color_override("font_color", Color(0.42, 0.94, 1.0, 1.0))
	vbox.add_child(join_hdr)

	var ip_row: HBoxContainer = HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	var j_lbl: Label = Label.new()
	j_lbl.text = "IP хоста:"
	j_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	j_lbl.add_theme_font_size_override("font_size", 13)
	ip_row.add_child(j_lbl)
	_ip_edit = LineEdit.new()
	_ip_edit.text = init_ip
	_ip_edit.placeholder_text = "127.0.0.1 или IP из Radmin VPN"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_edit)
	vbox.add_child(ip_row)

	var join_btn: Button = UIThemeHelper.make_scifi_button(
		"ПОДКЛЮЧИТЬСЯ",
		Vector2(300.0, 44.0),
		16,
		Color(0.09, 0.24, 0.40, 0.95),
		Color(0.14, 0.36, 0.56, 1.0),
		Color(0.36, 0.90, 1.0, 0.78),
		Color(0.55, 0.98, 1.0, 1.0)
	)
	join_btn.pressed.connect(_on_join_pressed)
	vbox.add_child(join_btn)

	_mp_status_label = Label.new()
	_mp_status_label.text = "Локально: 127.0.0.1 • Интернет: Radmin VPN / Tailscale"
	_mp_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_label.add_theme_font_size_override("font_size", 12)
	_mp_status_label.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96, 0.82))
	vbox.add_child(_mp_status_label)

	return panel


func _refresh_color_swatches() -> void:
	for i: int in range(_color_buttons.size()):
		var btn: Button = _color_buttons[i]
		var col: Color = NetworkManager.get_player_color(i)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = col
		sb.border_color = Color.WHITE if i == _selected_color_idx else Color(0.08, 0.14, 0.20, 0.9)
		sb.set_border_width_all(3 if i == _selected_color_idx else 1)
		sb.set_corner_radius_all(5)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)


func _build_settings_panel(disp_font: Font, bold_font: Font) -> PanelContainer:
	var s_card: Dictionary = UIThemeHelper.create_scifi_card(
		Color(0.04, 0.09, 0.16, 0.90),
		Color(0.02, 0.05, 0.10, 0.94),
		Color(0.98, 0.78, 0.34, 0.56),
		Color(0.36, 0.96, 1.0, 0.96),
		20.0,
		22,
		22,
		20,
		18
	)
	var panel: PanelContainer = s_card["panel"] as PanelContainer
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.anchor_left = 1.0
	panel.anchor_top = 0.5
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.5
	panel.offset_left = -516.0
	panel.offset_right = -48.0
	panel.offset_top = -260.0
	panel.offset_bottom = 260.0

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	(s_card["margin"] as MarginContainer).add_child(vbox)

	var hdr: Label = Label.new()
	hdr.text = "НАСТРОЙКИ И УПРАВЛЕНИЕ"
	if disp_font != null:
		hdr.add_theme_font_override("font", disp_font)
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	vbox.add_child(hdr)

	var gs: Node = get_node_or_null("/root/GameSettings")
	var init_sens: float = float(gs.get("mouse_sensitivity_scale")) if gs != null else 1.0
	var init_vol: float = float(gs.get("master_volume")) if gs != null else 0.85
	var init_gi: bool = bool(gs.get("high_gi_enabled")) if gs != null else true

	# Sensitivity slider
	_sens_val_label = Label.new()
	_sens_val_label.text = "Чувствительность мыши: %.2f×" % init_sens
	_sens_val_label.add_theme_font_size_override("font_size", 13)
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
	_vol_val_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_vol_val_label)
	var v_slider: HSlider = HSlider.new()
	v_slider.min_value = 0.0
	v_slider.max_value = 1.0
	v_slider.step = 0.05
	v_slider.value = init_vol
	v_slider.value_changed.connect(_on_volume_changed)
	vbox.add_child(v_slider)

	# Quality & V-Sync toggles
	var gi_check: CheckButton = CheckButton.new()
	gi_check.text = "Высокое качество (SSAO + Лучи + Обводка)"
	gi_check.button_pressed = init_gi
	gi_check.toggled.connect(_on_gi_toggled)
	vbox.add_child(gi_check)

	var init_vsync: bool = bool(gs.get("vsync_enabled")) if gs != null else false
	var vsync_check: CheckButton = CheckButton.new()
	vsync_check.text = "Вертикальная синхронизация (V-Sync)"
	vsync_check.button_pressed = init_vsync
	vsync_check.toggled.connect(_on_vsync_toggled)
	vbox.add_child(vsync_check)

	var sep: HSeparator = HSeparator.new()
	vbox.add_child(sep)

	var ctrl_hdr: Label = Label.new()
	ctrl_hdr.text = "УПРАВЛЕНИЕ"
	if bold_font != null:
		ctrl_hdr.add_theme_font_override("font", bold_font)
	ctrl_hdr.add_theme_font_size_override("font_size", 14)
	ctrl_hdr.add_theme_color_override("font_color", Color(0.42, 0.94, 1.0))
	vbox.add_child(ctrl_hdr)

	var ctrl_grid: GridContainer = GridContainer.new()
	ctrl_grid.columns = 2
	ctrl_grid.add_theme_constant_override("h_separation", 14)
	ctrl_grid.add_theme_constant_override("v_separation", 7)
	vbox.add_child(ctrl_grid)

	var menu_keys: Array[Dictionary] = [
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
		{"icons": ["r_white.png"], "label": "Охлаждение"},
		{"icons": ["tab_white.png"], "label": "Счёт (PvP)"},
		{"icons": ["f5_white.png"], "label": "Сброс (Соло)"},
		{"icons": ["f3_white.png"], "label": "Графика / GI"},
		{"icons": ["escape_white.png"], "label": "Пауза / Курсор"},
	]
	for mk: Dictionary in menu_keys:
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)
		for icon_name: String in (mk["icons"] as Array):
			row.add_child(UIThemeHelper.make_keycap_icon(icon_name, 17.0))
		var lbl: Label = Label.new()
		lbl.text = mk["label"] as String
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0, 0.94))
		row.add_child(lbl)
		ctrl_grid.add_child(row)

	return panel


func _on_mp_lobby_pressed() -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	if _mp_panel != null:
		set_mp_lobby_visible(not _mp_panel.visible)


func _on_solo_pressed() -> void:
	if _transitioning:
		return
	NetworkManager.start_solo()
	_launch_match_scene()


func _on_host_pressed() -> void:
	if _transitioning:
		return
	if _sfx != null:
		_sfx.play_ui_click()
	var nick: String = _nick_edit.text.strip_edges() if _nick_edit != null else "Хост"
	var port: int = int(_port_edit.value) if _port_edit != null else NetworkManager.DEFAULT_PORT
	var err: Error = NetworkManager.host_game(port, nick, _selected_color_idx)
	if err != OK:
		if _mp_status_label != null:
			_mp_status_label.text = "Ошибка создания сервера на порту %d (%s)" % [port, error_string(err)]
			_mp_status_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36, 1.0))
		return
	_launch_match_scene()


func _on_join_pressed() -> void:
	if _transitioning:
		return
	if _sfx != null:
		_sfx.play_ui_click()
	var nick: String = _nick_edit.text.strip_edges() if _nick_edit != null else "Боец"
	var ip: String = _ip_edit.text.strip_edges() if _ip_edit != null else "127.0.0.1"
	var port: int = int(_port_edit.value) if _port_edit != null else NetworkManager.DEFAULT_PORT
	if _mp_status_label != null:
		_mp_status_label.text = "Подключение к %s:%d..." % [ip, port]
		_mp_status_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38, 1.0))
	NetworkManager.join_game(ip, port, nick, _selected_color_idx)


func _on_net_connected() -> void:
	_launch_match_scene()


func _on_net_error(reason: String) -> void:
	if _mp_panel != null:
		set_mp_lobby_visible(true)
	if _mp_status_label != null:
		_mp_status_label.text = reason
		_mp_status_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.36, 1.0))


func _launch_match_scene() -> void:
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
		set_settings_visible(not _settings_panel.visible)


func _on_quit_pressed() -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	NetworkManager.leave_game()
	get_tree().quit()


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


func _on_vsync_toggled(pressed: bool) -> void:
	if _sfx != null:
		_sfx.play_ui_click()
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("vsync_enabled", pressed)
		gs.call("apply_display")
