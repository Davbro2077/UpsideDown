class_name CentralSun
extends Node3D

@export var orbit_radius: float = 0.65
@export var orbit_speed: float = 0.22
@export var sky_bounce_path: NodePath
@export var meadow_bounce_path: NodePath

@onready var _halo: MeshInstance3D = $SunHalo

var _sky_bounce: OmniLight3D = null
var _meadow_bounce: OmniLight3D = null
var _angle: float = 0.6
var _time: float = 0.0


func _ready() -> void:
	if not sky_bounce_path.is_empty():
		_sky_bounce = get_node_or_null(sky_bounce_path) as OmniLight3D
	if not meadow_bounce_path.is_empty():
		_meadow_bounce = get_node_or_null(meadow_bounce_path) as OmniLight3D
	_update_orbit()


func _process(delta: float) -> void:
	_time += delta
	_angle += delta * orbit_speed
	_update_orbit()

	if _halo != null:
		var pulse: float = 1.01 + sin(_time * 1.4) * 0.04
		_halo.scale = Vector3.ONE * pulse
		_halo.rotation.y += delta * 0.18
		_halo.rotation.x += delta * 0.09


func _update_orbit() -> void:
	position = Vector3(
		cos(_angle) * orbit_radius,
		sin(_angle * 0.7) * (orbit_radius * 0.65),
		sin(_angle) * orbit_radius
	)
	var bounce_r: float = 14.0
	if _sky_bounce != null:
		_sky_bounce.position = Vector3(-cos(_angle) * bounce_r, -sin(_angle * 0.7) * 6.0, -sin(_angle) * bounce_r)
	if _meadow_bounce != null:
		_meadow_bounce.position = Vector3(-sin(_angle) * bounce_r, sin(_angle * 0.7) * 5.0 - 4.0, cos(_angle) * bounce_r)
