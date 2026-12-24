class_name CentralSun
extends Node3D

@export var orbit_radius: float = 0.55
@export var orbit_speed: float = 0.22
@export var shadow_light_offset_radius: float = 22.5
@export var sky_bounce_path: NodePath
@export var meadow_bounce_path: NodePath

@onready var _halo: MeshInstance3D = $SunHalo
@onready var _sun_light: OmniLight3D = get_node_or_null("SunLight") as OmniLight3D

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
	# Keep visual SunMesh/SunHalo/GodRays/SkyClouds centered inside the hollow sphere.
	position = Vector3(
		cos(_angle) * orbit_radius,
		sin(_angle * 0.7) * (orbit_radius * 0.65),
		sin(_angle) * orbit_radius
	)
	# Offset the shadow-casting OmniLight3D on a tilted orbit so shadows slant ~18-25 degrees instead of collapsing overhead.
	var light_ang: float = _angle * 0.35 + 0.55
	var light_world: Vector3 = Vector3(
		cos(light_ang) * shadow_light_offset_radius,
		sin(light_ang * 0.72) * (shadow_light_offset_radius * 0.52) + 5.5,
		sin(light_ang) * shadow_light_offset_radius
	)
	if _sun_light != null and is_inside_tree():
		_sun_light.global_position = light_world
	if _sky_bounce != null:
		_sky_bounce.position = -light_world * 0.75
	if _meadow_bounce != null:
		_meadow_bounce.position = Vector3(-light_world.z * 0.65, -light_world.y * 0.45 - 4.0, light_world.x * 0.65)
