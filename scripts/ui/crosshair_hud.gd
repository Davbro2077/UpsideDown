class_name CrosshairHUD
extends CanvasLayer

@export var base_gap: float = 5.0
@export var recoil_gap_boost: float = 8.0
@export var line_length: float = 8.0
@export var line_thickness: float = 2.0

var _current_gap: float = 5.0
var _target_gap: float = 5.0
var _ads_blend: float = 0.0
var _overcharge_glow: float = 0.0
var _gfx_mode_label: String = "Высокое GI"
var _hitmarker_timer: float = 0.0
var _vignette_mat: ShaderMaterial = null
var _crosshair_root: Control = null
var _dot: ColorRect = null
var _line_top: ColorRect = null
var _line_bottom: ColorRect = null
var _line_left: ColorRect = null
var _line_right: ColorRect = null
var _score_label: Label = null
var _weapon_label: Label = null
var _fps_label: Label = null
var _overcharge_label: Label = null


func _ready() -> void:
	_current_gap = base_gap
	_target_gap = base_gap
	_build_ui()


func _process(delta: float) -> void:
	_current_gap = lerpf(_current_gap, _target_gap, clampf(delta * 14.0, 0.0, 1.0))
	_update_crosshair_rects()

	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(_hitmarker_timer - delta, 0.0)
	_apply_crosshair_visuals()

	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("vignette_intensity", lerpf(0.17, 0.31, _ads_blend))
		_vignette_mat.set_shader_parameter("overcharge_glow", _overcharge_glow)

	if _fps_label != null:
		var fps: int = Engine.get_frames_per_second()
		var ms: float = 1000.0 / maxf(float(fps), 1.0)
		_fps_label.text = "FPS: %d (%.1f мс) | %s" % [fps, ms, _gfx_mode_label]


func set_ads_and_spread(ads_blend: float, spread_deg: float) -> void:
	_ads_blend = clampf(ads_blend, 0.0, 1.0)
	_target_gap = base_gap + maxf(spread_deg, 0.0) * 3.8


func pulse_recoil() -> void:
	_current_gap = minf(_current_gap + recoil_gap_boost * lerpf(1.0, 0.25, _ads_blend), base_gap + recoil_gap_boost * 2.8)
	_update_crosshair_rects()


func flash_hitmarker() -> void:
	_hitmarker_timer = 0.12
	_apply_crosshair_visuals()


func set_score(score: int, destroyed_count: int, combo: int = 1) -> void:
	if _score_label != null:
		_score_label.text = "Счёт: %d  |  Мишеней: %d  |  Комбо: x%d" % [score, destroyed_count, combo]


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

	var hint: Label = Label.new()
	hint.text = "WASD — бег | Shift — спринт | Space — прыжок | C/Ctrl — присесть | ЛКМ — огонь | ПКМ — прицел | 1–6 — бластер | R — раунд | F3 — графика | Esc — курсор"
	hint.position = Vector2(18.0, 14.0)
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.85))
	hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)

	_score_label = Label.new()
	_score_label.text = "Счёт: 0  |  Мишеней: 0  |  Комбо: x1"
	_score_label.anchor_left = 1.0
	_score_label.anchor_right = 1.0
	_score_label.anchor_top = 0.0
	_score_label.anchor_bottom = 0.0
	_score_label.offset_left = -380.0
	_score_label.offset_right = -18.0
	_score_label.offset_top = 14.0
	_score_label.offset_bottom = 42.0
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.add_theme_font_size_override("font_size", 18)
	_score_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82, 0.95))
	_score_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_score_label.add_theme_constant_override("shadow_offset_x", 1)
	_score_label.add_theme_constant_override("shadow_offset_y", 1)
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_score_label)

	_weapon_label = Label.new()
	_weapon_label.text = "Бластер: 1 / 6"
	_weapon_label.anchor_left = 1.0
	_weapon_label.anchor_right = 1.0
	_weapon_label.anchor_top = 0.0
	_weapon_label.anchor_bottom = 0.0
	_weapon_label.offset_left = -290.0
	_weapon_label.offset_right = -18.0
	_weapon_label.offset_top = 42.0
	_weapon_label.offset_bottom = 66.0
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon_label.add_theme_font_size_override("font_size", 15)
	_weapon_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.85))
	_weapon_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.68))
	_weapon_label.add_theme_constant_override("shadow_offset_x", 1)
	_weapon_label.add_theme_constant_override("shadow_offset_y", 1)
	_weapon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_weapon_label)

	_fps_label = Label.new()
	_fps_label.text = "FPS: 60 (16.7 мс) | Высокое GI"
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.anchor_top = 0.0
	_fps_label.anchor_bottom = 0.0
	_fps_label.offset_left = -360.0
	_fps_label.offset_right = -18.0
	_fps_label.offset_top = 66.0
	_fps_label.offset_bottom = 90.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.add_theme_color_override("font_color", Color(0.84, 0.96, 0.82, 0.78))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_fps_label.add_theme_constant_override("shadow_offset_x", 1)
	_fps_label.add_theme_constant_override("shadow_offset_y", 1)
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fps_label)

	_overcharge_label = Label.new()
	_overcharge_label.text = "ЭНЕРГОЗАРЯД: 0.0 с"
	_overcharge_label.visible = false
	_overcharge_label.anchor_left = 1.0
	_overcharge_label.anchor_right = 1.0
	_overcharge_label.anchor_top = 0.0
	_overcharge_label.anchor_bottom = 0.0
	_overcharge_label.offset_left = -280.0
	_overcharge_label.offset_right = -18.0
	_overcharge_label.offset_top = 92.0
	_overcharge_label.offset_bottom = 118.0
	_overcharge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overcharge_label.add_theme_font_size_override("font_size", 16)
	_overcharge_label.add_theme_color_override("font_color", Color(0.28, 0.96, 1.0, 0.95))
	_overcharge_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	_overcharge_label.add_theme_constant_override("shadow_offset_x", 1)
	_overcharge_label.add_theme_constant_override("shadow_offset_y", 1)
	_overcharge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overcharge_label)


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
