extends Node

var mouse_sensitivity_scale: float = 1.0
var master_volume: float = 0.85
var high_gi_enabled: bool = true
var vsync_enabled: bool = false
var player_nickname: String = "Боец"
var player_color_index: int = 0
var last_join_ip: String = "127.0.0.1"
var network_port: int = 7777


func _ready() -> void:
	apply_audio()
	apply_display()


func apply_display() -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	)


func apply_audio() -> void:
	var bus_idx: int = 0
	if AudioServer.bus_count <= bus_idx:
		return
	var muted: bool = master_volume <= 0.001
	AudioServer.set_bus_mute(bus_idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(master_volume, 0.0001)))
