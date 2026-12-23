class_name CrosshairHUD
extends CanvasLayer

@export var base_gap: float = 5.0
@export var recoil_gap_boost: float = 8.0
@export var line_length: float = 8.0
@export var line_thickness: float = 2.0

var _current_gap: float = 5.0
var _crosshair_root: Control = null
var _line_top: ColorRect = null
var _line_bottom: ColorRect = null
var _line_left: ColorRect = null
var _line_right: ColorRect = null


func _ready() -> void:
	_current_gap = base_gap
	_build_ui()


func _process(delta: float) -> void:
	_current_gap = lerpf(_current_gap, base_gap, clampf(delta * 14.0, 0.0, 1.0))
	_update_crosshair_rects()


func pulse_recoil() -> void:
	_current_gap = minf(_current_gap + recoil_gap_boost, base_gap + recoil_gap_boost * 2.2)
	_update_crosshair_rects()


func _build_ui() -> void:
	_crosshair_root = Control.new()
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair_root)

	var dot: ColorRect = ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 0.92)
	dot.size = Vector2(2.0, 2.0)
	dot.position = Vector2(-1.0, -1.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair_root.add_child(dot)

	_line_top = _make_rect(Vector2(line_thickness, line_length))
	_line_bottom = _make_rect(Vector2(line_thickness, line_length))
	_line_left = _make_rect(Vector2(line_length, line_thickness))
	_line_right = _make_rect(Vector2(line_length, line_thickness))
	_update_crosshair_rects()

	var hint: Label = Label.new()
	hint.text = "WASD — бег | Shift — спринт | Space — прыжок | ЛКМ — огонь | 1–6 — бластер | Esc — курсор"
	hint.position = Vector2(18.0, 14.0)
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.85))
	hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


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
