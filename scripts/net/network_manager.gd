extends Node

enum NetMode {
	SOLO,
	HOST,
	CLIENT,
}

signal roster_updated
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal connected_ok
signal connection_failed_msg(reason: String)
signal server_closed_msg(reason: String)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

const PLAYER_COLORS: Array[Color] = [
	Color(0.20, 0.90, 1.0, 1.0),   # Cyan
	Color(1.0, 0.34, 0.30, 1.0),   # Coral Red
	Color(1.0, 0.82, 0.22, 1.0),   # Solar Gold
	Color(0.28, 0.96, 0.52, 1.0),  # Emerald
	Color(0.76, 0.42, 1.0, 1.0),   # Violet
	Color(1.0, 0.56, 0.18, 1.0),   # Plasma Orange
]

const PLAYER_COLOR_NAMES: Array[String] = [
	"Циан",
	"Коралл",
	"Золото",
	"Изумруд",
	"Аметист",
	"Янтарь",
]

var mode: int = NetMode.SOLO
var active_port: int = DEFAULT_PORT
var connected_ip: String = "127.0.0.1"
var players: Dictionary = {}

var _enet_peer: ENetMultiplayerPeer = null
var _signals_bound: bool = false


func _ready() -> void:
	_bind_multiplayer_signals()
	_reset_solo_roster()


func _bind_multiplayer_signals() -> void:
	if _signals_bound:
		return
	_signals_bound = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	return mode == NetMode.HOST or mode == NetMode.CLIENT


func is_host() -> bool:
	return mode == NetMode.HOST


func is_solo() -> bool:
	return mode == NetMode.SOLO


func get_local_peer_id() -> int:
	if not is_online() or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func get_player_color(color_idx: int) -> Color:
	return PLAYER_COLORS[clampi(color_idx, 0, PLAYER_COLORS.size() - 1)]


func get_local_nickname() -> String:
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		var nm: String = str(gs.get("player_nickname")).strip_edges()
		if nm != "":
			return nm.left(18)
	return "Боец"


func get_local_color_index() -> int:
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		return clampi(int(gs.get("player_color_index")), 0, PLAYER_COLORS.size() - 1)
	return 0


func get_player_name(peer_id: int) -> String:
	if players.has(peer_id):
		var rec: Dictionary = players[peer_id] as Dictionary
		return str(rec.get("name", "Боец #%d" % peer_id))
	return "Боец #%d" % peer_id


func get_local_ips() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for raw_ip: String in IP.get_local_addresses():
		if raw_ip.contains(":"):
			continue
		if raw_ip.begins_with("127.") or raw_ip.begins_with("169.254.") or raw_ip == "0.0.0.0":
			continue
		if seen.has(raw_ip):
			continue
		seen[raw_ip] = true
		result.append(raw_ip)
	if result.is_empty():
		result.append("127.0.0.1")
	return result


func start_solo() -> void:
	leave_game()
	mode = NetMode.SOLO
	_reset_solo_roster()
	roster_updated.emit()


func host_game(port: int, nickname: String, color_idx: int) -> Error:
	leave_game()
	_bind_multiplayer_signals()
	var safe_port: int = clampi(port, 1024, 65535)
	var clean_name: String = nickname.strip_edges().left(18)
	if clean_name == "":
		clean_name = "Хост"
	var clean_col: int = clampi(color_idx, 0, PLAYER_COLORS.size() - 1)
	_save_profile(clean_name, clean_col, connected_ip, safe_port)

	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(safe_port, MAX_CLIENTS)
	if err != OK:
		mode = NetMode.SOLO
		_reset_solo_roster()
		return err

	_enet_peer = peer
	multiplayer.multiplayer_peer = peer
	mode = NetMode.HOST
	active_port = safe_port
	players.clear()
	players[1] = _make_entry(clean_name, clean_col)
	roster_updated.emit()
	return OK


func join_game(ip: String, port: int, nickname: String, color_idx: int) -> Error:
	leave_game()
	_bind_multiplayer_signals()
	var target_ip: String = ip.strip_edges()
	if target_ip == "":
		target_ip = "127.0.0.1"
	var safe_port: int = clampi(port, 1024, 65535)
	var clean_name: String = nickname.strip_edges().left(18)
	if clean_name == "":
		clean_name = "Боец"
	var clean_col: int = clampi(color_idx, 0, PLAYER_COLORS.size() - 1)
	_save_profile(clean_name, clean_col, target_ip, safe_port)

	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(target_ip, safe_port)
	if err != OK:
		mode = NetMode.SOLO
		_reset_solo_roster()
		connection_failed_msg.emit("Не удалось открыть соединение (%s)" % error_string(err))
		return err

	_enet_peer = peer
	multiplayer.multiplayer_peer = peer
	mode = NetMode.CLIENT
	connected_ip = target_ip
	active_port = safe_port
	players.clear()
	return OK


func leave_game() -> void:
	if _enet_peer != null:
		_enet_peer.close()
		_enet_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	players.clear()
	mode = NetMode.SOLO
	_reset_solo_roster()
	roster_updated.emit()


func broadcast_roster_from_host() -> void:
	if mode != NetMode.HOST:
		return
	_rpc_sync_roster.rpc(players)
	roster_updated.emit()


func _make_entry(nickname: String, color_idx: int) -> Dictionary:
	return {
		"name": nickname,
		"color_idx": clampi(color_idx, 0, PLAYER_COLORS.size() - 1),
		"kills": 0,
		"deaths": 0,
		"hp": 100.0,
		"dead": false,
	}


func _reset_solo_roster() -> void:
	players.clear()
	players[1] = _make_entry(get_local_nickname(), get_local_color_index())


func _save_profile(nickname: String, color_idx: int, ip: String, port: int) -> void:
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set("player_nickname", nickname)
		gs.set("player_color_index", color_idx)
		gs.set("last_join_ip", ip)
		gs.set("network_port", port)


func _on_peer_connected(peer_id: int) -> void:
	if mode == NetMode.HOST:
		if not players.has(peer_id):
			players[peer_id] = _make_entry("Боец #%d" % peer_id, peer_id % PLAYER_COLORS.size())
		_rpc_sync_roster.rpc(players)
		roster_updated.emit()
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if players.has(peer_id):
		players.erase(peer_id)
	if mode == NetMode.HOST:
		_rpc_sync_roster.rpc(players)
	roster_updated.emit()
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	var my_id: int = multiplayer.get_unique_id()
	players[my_id] = _make_entry(get_local_nickname(), get_local_color_index())
	_rpc_register_player.rpc_id(1, get_local_nickname(), get_local_color_index())
	connected_ok.emit()


func _on_connection_failed() -> void:
	leave_game()
	connection_failed_msg.emit("Не удалось подключиться к серверу. Проверьте IP, порт и брандмауэр.")


func _on_server_disconnected() -> void:
	leave_game()
	server_closed_msg.emit("Хост закрыл сервер или соединение потеряно.")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_player(nickname: String, color_idx: int) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var clean_name: String = nickname.strip_edges().left(18)
	if clean_name == "":
		clean_name = "Боец #%d" % sender_id
	var entry: Dictionary = _make_entry(clean_name, color_idx)
	if players.has(sender_id):
		var old_rec: Dictionary = players[sender_id] as Dictionary
		entry["kills"] = int(old_rec.get("kills", 0))
		entry["deaths"] = int(old_rec.get("deaths", 0))
		entry["hp"] = float(old_rec.get("hp", 100.0))
		entry["dead"] = bool(old_rec.get("dead", false))
	players[sender_id] = entry
	_rpc_sync_roster.rpc(players)
	roster_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_roster(roster_data: Dictionary) -> void:
	players = roster_data.duplicate(true)
	roster_updated.emit()
