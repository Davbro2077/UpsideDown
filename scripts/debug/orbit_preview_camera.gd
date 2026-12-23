extends Camera3D

@export var move_speed: float = 16.0
@export var look_sensitivity: float = 0.004
@export var max_distance_from_center: float = 57.5

var _looking: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.35


func _ready() -> void:
	position = Vector3(0.0, -56.5, 0.0)
	_apply_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_LEFT:
			_looking = mb.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _looking:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_yaw -= mm.relative.x * look_sensitivity
		_pitch = clampf(_pitch - mm.relative.y * look_sensitivity, -1.48, 1.48)
		_apply_rotation()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_looking = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	var dir: Vector3 = Vector3.ZERO
	if Input.is_action_pressed("move_forward"):
		dir -= transform.basis.z
	if Input.is_action_pressed("move_back"):
		dir += transform.basis.z
	if Input.is_action_pressed("move_left"):
		dir -= transform.basis.x
	if Input.is_action_pressed("move_right"):
		dir += transform.basis.x
	if Input.is_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		dir -= Vector3.UP

	if dir.length_squared() > 0.0001:
		var speed: float = move_speed * (2.0 if Input.is_action_pressed("sprint") else 1.0)
		position += dir.normalized() * speed * delta
		if position.length() > max_distance_from_center:
			position = position.normalized() * max_distance_from_center


func _apply_rotation() -> void:
	rotation = Vector3(_pitch, _yaw, 0.0)
