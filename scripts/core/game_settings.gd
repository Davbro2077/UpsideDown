extends Node

var mouse_sensitivity_scale: float = 1.0
var master_volume: float = 0.85
var max_active_zombies: int = 14
var high_gi_enabled: bool = true


func _ready() -> void:
	apply_audio()


func apply_audio() -> void:
	var bus_idx: int = 0
	if AudioServer.bus_count <= bus_idx:
		return
	var muted: bool = master_volume <= 0.001
	AudioServer.set_bus_mute(bus_idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(master_volume, 0.0001)))
