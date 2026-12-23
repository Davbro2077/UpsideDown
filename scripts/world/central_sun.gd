class_name CentralSun
extends Node3D

@onready var _halo: MeshInstance3D = $SunHalo

var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	if _halo != null:
		var pulse: float = 1.01 + sin(_time * 1.4) * 0.04
		_halo.scale = Vector3.ONE * pulse
		_halo.rotation.y += delta * 0.18
		_halo.rotation.x += delta * 0.09
