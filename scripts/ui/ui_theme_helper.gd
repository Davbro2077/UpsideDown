class_name UIThemeHelper
extends RefCounted

const DISPLAY_FONT_PATH: String = "res://assets/ui/fonts/RussoOne-Regular.ttf"
const BODY_FONT_PATH: String = "res://assets/ui/fonts/Exo2-Variable.ttf"
const PANEL_SHADER_PATH: String = "res://shaders/ui_scifi_panel.gdshader"
const WEAPON_SILHOUETTE_SHADER_PATH: String = "res://shaders/ui_weapon_silhouette.gdshader"

const CONTROLS_DIR: String = "res://assets/ui/controls/"
const WEAPONS_DIR: String = "res://assets/ui/weapons/"
const ICONS_DIR: String = "res://assets/ui/icons/"

static var _display_font: Font = null
static var _body_font: Font = null
static var _bold_font: Font = null
static var _panel_shader: Shader = null
static var _weapon_sil_shader: Shader = null
static var _theme_cache: Theme = null


static func get_display_font() -> Font:
	if _display_font == null and ResourceLoader.exists(DISPLAY_FONT_PATH):
		_display_font = load(DISPLAY_FONT_PATH) as Font
	return _display_font


static func get_body_font() -> Font:
	if _body_font == null and ResourceLoader.exists(BODY_FONT_PATH):
		var base: FontFile = load(BODY_FONT_PATH) as FontFile
		if base != null:
			var v: FontVariation = FontVariation.new()
			v.base_font = base
			v.variation_opentype = {2003265652: 600} # 'wght' = 600 SemiBold
			_body_font = v
	return _body_font if _body_font != null else get_display_font()


static func get_bold_font() -> Font:
	if _bold_font == null and ResourceLoader.exists(BODY_FONT_PATH):
		var base: FontFile = load(BODY_FONT_PATH) as FontFile
		if base != null:
			var v: FontVariation = FontVariation.new()
			v.base_font = base
			v.variation_opentype = {2003265652: 750} # 'wght' = 750 ExtraBold
			_bold_font = v
	return _bold_font if _bold_font != null else get_display_font()


static func get_panel_shader() -> Shader:
	if _panel_shader == null and ResourceLoader.exists(PANEL_SHADER_PATH):
		_panel_shader = load(PANEL_SHADER_PATH) as Shader
	return _panel_shader


static func get_weapon_silhouette_shader() -> Shader:
	if _weapon_sil_shader == null and ResourceLoader.exists(WEAPON_SILHOUETTE_SHADER_PATH):
		_weapon_sil_shader = load(WEAPON_SILHOUETTE_SHADER_PATH) as Shader
	return _weapon_sil_shader


static func build_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	var t: Theme = Theme.new()
	var body: Font = get_body_font()
	var disp: Font = get_display_font()
	if body != null:
		t.default_font = body
		t.default_font_size = 14
		t.set_font("font", "Label", body)
		t.set_font("font", "CheckButton", body)
	if disp != null:
		t.set_font("font", "Button", disp)

	# Styled HSlider track & glowing cyan grabber
	var slider_bg: StyleBoxFlat = StyleBoxFlat.new()
	slider_bg.bg_color = Color(0.08, 0.14, 0.22, 0.92)
	slider_bg.border_color = Color(0.28, 0.78, 0.92, 0.42)
	slider_bg.set_border_width_all(1)
	slider_bg.set_corner_radius_all(4)
	slider_bg.content_margin_top = 4.0
	slider_bg.content_margin_bottom = 4.0

	var slider_fill: StyleBoxFlat = StyleBoxFlat.new()
	slider_fill.bg_color = Color(0.22, 0.86, 0.96, 0.92)
	slider_fill.set_corner_radius_all(4)
	slider_fill.content_margin_top = 4.0
	slider_fill.content_margin_bottom = 4.0

	var slider_fill_hi: StyleBoxFlat = slider_fill.duplicate() as StyleBoxFlat
	slider_fill_hi.bg_color = Color(0.45, 0.96, 1.0, 1.0)

	var grabber_norm: Texture2D = _make_diamond_grabber(Color(0.32, 0.94, 1.0, 1.0), Color(0.04, 0.12, 0.20, 1.0), 16)
	var grabber_hi: Texture2D = _make_diamond_grabber(Color(1.0, 0.86, 0.30, 1.0), Color(0.06, 0.10, 0.16, 1.0), 18)

	t.set_stylebox("slider", "HSlider", slider_bg)
	t.set_stylebox("grabber_area", "HSlider", slider_fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hi)
	t.set_icon("grabber", "HSlider", grabber_norm)
	t.set_icon("grabber_highlight", "HSlider", grabber_hi)
	t.set_icon("grabber_disabled", "HSlider", grabber_norm)

	# Styled HSeparator
	var sep_sb: StyleBoxLine = StyleBoxLine.new()
	sep_sb.color = Color(0.30, 0.86, 0.96, 0.30)
	sep_sb.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep_sb)

	# CheckButton styling
	t.set_color("font_color", "CheckButton", Color(0.90, 0.96, 1.0, 0.95))
	t.set_color("font_hover_color", "CheckButton", Color(0.42, 0.96, 1.0, 1.0))
	t.set_color("font_pressed_color", "CheckButton", Color(0.42, 0.96, 1.0, 1.0))

	_theme_cache = t
	return t


static func create_scifi_card(
	bg_top: Color,
	bg_bot: Color,
	border_col: Color,
	accent_col: Color,
	cut_px: float = 14.0,
	pad_l: int = 14,
	pad_r: int = 14,
	pad_t: int = 10,
	pad_b: int = 10
) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
	panel.add_theme_stylebox_override("panel", empty_sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg: ColorRect = ColorRect.new()
	bg.color = Color.WHITE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat: ShaderMaterial = null
	var sh: Shader = get_panel_shader()
	if sh != null:
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("cut_px", cut_px)
		mat.set_shader_parameter("bg_top", bg_top)
		mat.set_shader_parameter("bg_bottom", bg_bot)
		mat.set_shader_parameter("border_color", border_col)
		mat.set_shader_parameter("accent_color", accent_col)
		mat.set_shader_parameter("border_px", 1.6)
		mat.set_shader_parameter("scanline_alpha", 0.04)
		mat.set_shader_parameter("corner_len", 22.0)
		bg.material = mat
	panel.add_child(bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", pad_l)
	margin.add_theme_constant_override("margin_right", pad_r)
	margin.add_theme_constant_override("margin_top", pad_t)
	margin.add_theme_constant_override("margin_bottom", pad_b)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	return {"panel": panel, "margin": margin, "bg": bg, "mat": mat}


static func make_scifi_button(
	label_text: String,
	min_sz: Vector2,
	font_sz: int,
	normal_bg: Color,
	hover_bg: Color,
	border_col: Color,
	accent_col: Color = Color(0.45, 0.96, 1.0, 1.0)
) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_sz
	var disp: Font = get_display_font()
	if disp != null:
		btn.add_theme_font_override("font", disp)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0, 0.98))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.92, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.82, 0.96, 1.0, 1.0))
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.10, 0.72))
	btn.add_theme_constant_override("outline_size", 2)

	var sb_norm: StyleBoxTexture = _make_button_9patch(normal_bg, border_col, accent_col, false)
	var sb_hover: StyleBoxTexture = _make_button_9patch(hover_bg, accent_col, accent_col.lightened(0.22), true)
	var sb_press: StyleBoxTexture = _make_button_9patch(normal_bg.darkened(0.22), accent_col, border_col, false)

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb_press)
	btn.add_theme_stylebox_override("focus", sb_hover)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return btn


static func make_keycap_icon(icon_name: String, height_px: float = 20.0) -> TextureRect:
	var tr: TextureRect = TextureRect.new()
	var eff_h: float = height_px + 3.0 if icon_name.begins_with("mouse_") else height_px
	var path: String = CONTROLS_DIR + icon_name
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path) as Texture2D
		if tex != null:
			tr.texture = tex
			var sz: Vector2 = tex.get_size()
			var aspect: float = sz.x / maxf(sz.y, 1.0)
			tr.custom_minimum_size = Vector2(eff_h * aspect, eff_h)
		else:
			tr.custom_minimum_size = Vector2(eff_h, eff_h)
	else:
		tr.custom_minimum_size = Vector2(eff_h, eff_h)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_icon_rect(res_path: String, icon_size: Vector2) -> TextureRect:
	var tr: TextureRect = TextureRect.new()
	tr.custom_minimum_size = icon_size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(res_path):
		tr.texture = load(res_path) as Texture2D
	return tr


static func load_weapon_icon(index: int) -> Texture2D:
	var p: String = "%sblaster_icon_%d.png" % [WEAPONS_DIR, index]
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


static func make_weapon_silhouette_rect(weapon_idx: int, icon_size: Vector2, accent_col: Color) -> Dictionary:
	var tr: TextureRect = TextureRect.new()
	tr.custom_minimum_size = icon_size
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = load_weapon_icon(weapon_idx)
	var mat: ShaderMaterial = null
	var sh: Shader = get_weapon_silhouette_shader()
	if sh != null:
		mat = ShaderMaterial.new()
		mat.shader = sh
		tr.material = mat
		apply_weapon_silhouette_state(mat, accent_col, false, 0.0, false, false)
	return {"rect": tr, "mat": mat}


static func apply_weapon_silhouette_state(
	mat: ShaderMaterial,
	accent_col: Color,
	is_reloading: bool,
	reload_prog: float,
	is_empty: bool,
	is_locked: bool
) -> void:
	if mat == null:
		return
	var bright: Color = Color(0.95, 0.98, 1.0, 0.98).lerp(accent_col.lightened(0.45), 0.30)
	var dark: Color = accent_col.darkened(0.46)
	dark.a = 0.94
	mat.set_shader_parameter("fill_bright", bright)
	mat.set_shader_parameter("fill_dark", dark)
	mat.set_shader_parameter("rim_color", Color(accent_col.r, accent_col.g, accent_col.b, 0.96))
	mat.set_shader_parameter("is_reloading", 1.0 if is_reloading else 0.0)
	mat.set_shader_parameter("reload_progress", clampf(reload_prog, 0.0, 1.0))
	mat.set_shader_parameter("empty_alert", 1.0 if is_empty else 0.0)
	mat.set_shader_parameter("locked_dim", 1.0 if is_locked else 0.0)


static func _make_button_9patch(bg: Color, border: Color, stripe: Color, glow: bool) -> StyleBoxTexture:
	var w: int = 64
	var h: int = 40
	var cut: int = 9
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y: int in range(h):
		var vt: float = float(y) / float(h - 1)
		var fill: Color = bg.lightened(0.08 * (1.0 - vt)) if vt < 0.5 else bg.darkened(0.14 * (vt - 0.5) * 2.0)
		for x: int in range(w):
			# Chamfer top-right & bottom-left
			var in_tr: bool = (x >= w - cut) and (y < cut) and ((x - (w - cut)) + (cut - 1 - y) >= cut)
			var in_bl: bool = (x < cut) and (y >= h - cut) and (((cut - 1 - x) + (y - (h - cut))) >= cut)
			if in_tr or in_bl:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Crisp left accent stripe (4 px wide)
			if x <= 4 and y >= 4 and y <= h - cut - 1:
				img.set_pixel(x, y, stripe)
				continue
			# Outer 2px border & diagonal edge border
			var on_border: bool = (x <= 1 or x >= w - 2 or y <= 1 or y >= h - 2)
			var d_tr: int = (x - (w - cut)) + (cut - 1 - y)
			var d_bl: int = (cut - 1 - x) + (y - (h - cut))
			if (x >= w - cut and y < cut and d_tr >= cut - 2) or (x < cut and y >= h - cut and d_bl >= cut - 2):
				on_border = true
			if on_border:
				img.set_pixel(x, y, border)
			else:
				var px_col: Color = fill
				if glow and y <= 4:
					px_col = px_col.lerp(stripe, 0.22 * (1.0 - float(y) / 5.0))
				img.set_pixel(x, y, px_col)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var sbt: StyleBoxTexture = StyleBoxTexture.new()
	sbt.texture = tex
	sbt.texture_margin_left = 12.0
	sbt.texture_margin_right = 12.0
	sbt.texture_margin_top = 12.0
	sbt.texture_margin_bottom = 12.0
	sbt.content_margin_left = 16.0
	sbt.content_margin_right = 14.0
	sbt.content_margin_top = 6.0
	sbt.content_margin_bottom = 6.0
	return sbt


static func _make_diamond_grabber(fill: Color, rim: Color, sz: int) -> ImageTexture:
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c: float = float(sz - 1) * 0.5
	var max_d: float = float(sz) * 0.44
	for y: int in range(sz):
		for x: int in range(sz):
			var d: float = absf(float(x) - c) + absf(float(y) - c)
			if d <= max_d - 2.0:
				img.set_pixel(x, y, fill)
			elif d <= max_d:
				img.set_pixel(x, y, rim)
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)
