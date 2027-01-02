extends Node

enum NetMode {
	SOLO,
	HOST,
	CLIENT,
}

enum GameMode {
	FFA = 0,
	TDM = 1,
}

enum Team {
	BLUE = 0,
	RED = 1,
}

signal roster_updated
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal connected_ok
signal connection_failed_msg(reason: String)
signal server_closed_msg(reason: String)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8
const SCORE_LIMIT: int = 40
const DEFAULT_MAX_SHIELD: float = 50.0
const GAME_MODE_SHORT_NAMES: Array[String] = ["FFA", "TDM"]
const TEAM_NAMES: Array[String] = ["СИНИЕ", "КРАСНЫЕ"]
const TEAM_COLORS: Array[Color] = [
	Color(0.20, 0.64, 1.0, 1.0),
	Color(1.0, 0.26, 0.24, 1.0),
]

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
var active_map_index: int = 0
var active_game_mode: int = GameMode.FFA
var score_limit: int = SCORE_LIMIT
var team_kills: Array[int] = [0, 0]
var match_over: bool = false
var match_winner_title: String = ""
var match_winner_sub: String = ""
var match_winner_team: int = -1
var connected_ip: String = "127.0.0.1"
var players: Dictionary = {}

var _enet_peer: ENetMultiplayerPeer = null
var _signals_bound: bool = false
var _client_welcome_received: bool = false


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


func get_active_map_index() -> int:
	if is_online():
		return clampi(active_map_index, 0, 1)
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		active_map_index = clampi(int(gs.get("selected_map_index")), 0, 1)
	return clampi(active_map_index, 0, 1)


func get_active_game_mode() -> int:
	if is_online():
		return clampi(active_game_mode, 0, 1)
	var gs: Node = get_node_or_null("/root/GameSettings")
	if gs != null:
		active_game_mode = clampi(int(gs.get("selected_game_mode")), 0, 1)
	return clampi(active_game_mode, 0, 1)


func is_tdm() -> bool:
	return mode != NetMode.SOLO and active_game_mode == GameMode.TDM


func get_player_team(peer_id: int) -> int:
	if players.has(peer_id):
		var rec: Dictionary = players[peer_id] as Dictionary
		return clampi(int(rec.get("team", 0)), 0, 1)
	return 0


func get_team_color(team_idx: int) -> Color:
	return TEAM_COLORS[clampi(team_idx, 0, 1)]


func get_team_name(team_idx: int) -> String:
	return TEAM_NAMES[clampi(team_idx, 0, 1)]


func are_teammates(peer_a: int, peer_b: int) -> bool:
	return (
		active_game_mode == GameMode.TDM
		and peer_a != peer_b
		and players.has(peer_a)
		and players.has(peer_b)
		and get_player_team(peer_a) == get_player_team(peer_b)
	)


func get_leader_kills() -> int:
	var best: int = 0
	for rec_var: Variant in players.values():
		var rec: Dictionary = rec_var as Dictionary
		var k: int = int(rec.get("kills", 0))
		if k > best:
			best = k
	return best


func get_best_rival_kills(exclude_peer_id: int) -> int:
	var best: int = 0
	for pid_var: Variant in players.keys():
		if int(pid_var) == exclude_peer_id:
			continue
		var rec: Dictionary = players[pid_var] as Dictionary
		var k: int = int(rec.get("kills", 0))
		if k > best:
			best = k
	return best


func pick_team_for_pref(team_pref: int, exclude_peer_id: int = -1) -> int:
	if team_pref == 1:
		return Team.BLUE
	if team_pref == 2:
		return Team.RED
	var blue_c: int = 0
	var red_c: int = 0
	for pid_var: Variant in players.keys():
		var pid: int = int(pid_var)
		if pid == exclude_peer_id:
			continue
		if get_player_team(pid) == Team.BLUE:
			blue_c += 1
		else:
			red_c += 1
	return Team.BLUE if blue_c <= red_c else Team.RED


func reset_match_scores() -> void:
	team_kills = [0, 0]
	match_over = false
	match_winner_title = ""
	match_winner_sub = ""
	match_winner_team = -1
	for pid_var: Variant in players.keys():
		var rec: Dictionary = players[pid_var] as Dictionary
		rec["kills"] = 0
		rec["deaths"] = 0
		rec["hp"] = 100.0
		rec["shield"] = DEFAULT_MAX_SHIELD
		rec["dead"] = false
		players[pid_var] = rec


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


func start_solo(map_idx: int = -1) -> void:
	leave_game()
	mode = NetMode.SOLO
	if map_idx >= 0:
		active_map_index = clampi(map_idx, 0, 1)
		var gs_s: Node = get_node_or_null("/root/GameSettings")
		if gs_s != null:
			gs_s.set("selected_map_index", active_map_index)
	else:
		var gs: Node = get_node_or_null("/root/GameSettings")
		active_map_index = clampi(int(gs.get("selected_map_index")), 0, 1) if gs != null else 0
	_reset_solo_roster()
	roster_updated.emit()


func host_game(
	port: int,
	nickname: String,
	color_idx: int,
	map_idx: int = -1,
	game_mode_idx: int = -1,
	team_pref: int = -1
) -> Error:
	leave_game()
	_bind_multiplayer_signals()
	var safe_port: int = clampi(port, 1024, 65535)
	var clean_name: String = nickname.strip_edges().left(18)
	if clean_name == "":
		clean_name = "Хост"
	var clean_col: int = clampi(color_idx, 0, PLAYER_COLORS.size() - 1)
	var chosen_map: int = clampi(map_idx if map_idx >= 0 else get_active_map_index(), 0, 1)
	var gs: Node = get_node_or_null("/root/GameSettings")
	var chosen_mode: int = clampi(
		game_mode_idx if game_mode_idx >= 0 else (int(gs.get("selected_game_mode")) if gs != null else GameMode.FFA),
		0,
		1
	)
	var resolved_team_pref: int = clampi(
		team_pref if team_pref >= 0 else (int(gs.get("selected_team_pref")) if gs != null else 0),
		0,
		2
	)
	if gs != null:
		gs.set("selected_game_mode", chosen_mode)
		gs.set("selected_team_pref", resolved_team_pref)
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
	active_map_index = chosen_map
	active_game_mode = chosen_mode
	score_limit = SCORE_LIMIT
	team_kills = [0, 0]
	match_over = false
	match_winner_title = ""
	match_winner_sub = ""
	match_winner_team = -1
	players.clear()
	var host_team: int = pick_team_for_pref(resolved_team_pref, 1)
	players[1] = _make_entry(clean_name, clean_col, host_team)
	roster_updated.emit()
	return OK


func join_game(ip: String, port: int, nickname: String, color_idx: int, team_pref: int = -1) -> Error:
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
	if team_pref >= 0:
		var gs: Node = get_node_or_null("/root/GameSettings")
		if gs != null:
			gs.set("selected_team_pref", clampi(team_pref, 0, 2))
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
	team_kills = [0, 0]
	match_over = false
	match_winner_title = ""
	match_winner_sub = ""
	match_winner_team = -1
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
	team_kills = [0, 0]
	match_over = false
	match_winner_title = ""
	match_winner_sub = ""
	match_winner_team = -1
	_reset_solo_roster()
	roster_updated.emit()


func broadcast_roster_from_host() -> void:
	if mode != NetMode.HOST:
		return
	_rpc_sync_roster.rpc(players, active_game_mode, team_kills)
	roster_updated.emit()


func request_switch_team() -> void:
	if not is_online():
		return
	if mode == NetMode.HOST:
		if players.has(1):
			var rec: Dictionary = players[1] as Dictionary
			rec["team"] = 1 - get_player_team(1)
			players[1] = rec
			broadcast_roster_from_host()
	else:
		_rpc_request_switch_team.rpc_id(1)


func _make_entry(nickname: String, color_idx: int, team_idx: int = 0) -> Dictionary:
	return {
		"name": nickname,
		"color_idx": clampi(color_idx, 0, PLAYER_COLORS.size() - 1),
		"team": clampi(team_idx, 0, 1),
		"kills": 0,
		"deaths": 0,
		"hp": 100.0,
		"shield": DEFAULT_MAX_SHIELD,
		"dead": false,
	}


func _reset_solo_roster() -> void:
	players.clear()
	players[1] = _make_entry(get_local_nickname(), get_local_color_index(), Team.BLUE)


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
			var auto_team: int = pick_team_for_pref(0, peer_id)
			players[peer_id] = _make_entry("Боец #%d" % peer_id, peer_id % PLAYER_COLORS.size(), auto_team)
		_rpc_welcome_sync.rpc_id(peer_id, active_map_index, active_game_mode, team_kills, players, match_over, match_winner_title, match_winner_sub, match_winner_team)
		_rpc_sync_roster.rpc(players, active_game_mode, team_kills)
		roster_updated.emit()
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if players.has(peer_id):
		players.erase(peer_id)
	if mode == NetMode.HOST:
		_rpc_sync_roster.rpc(players, active_game_mode, team_kills)
	roster_updated.emit()
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	_client_welcome_received = false
	var my_id: int = multiplayer.get_unique_id()
	var gs: Node = get_node_or_null("/root/GameSettings")
	var local_team_pref: int = clampi(int(gs.get("selected_team_pref")), 0, 2) if gs != null else 0
	players[my_id] = _make_entry(get_local_nickname(), get_local_color_index(), 0 if local_team_pref != 2 else 1)
	_rpc_register_player.rpc_id(1, get_local_nickname(), get_local_color_index(), local_team_pref)


func _on_connection_failed() -> void:
	leave_game()
	connection_failed_msg.emit("Не удалось подключиться к серверу. Проверьте IP, порт и брандмауэр.")


func _on_server_disconnected() -> void:
	leave_game()
	server_closed_msg.emit("Хост закрыл сервер или соединение потеряно.")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register_player(nickname: String, color_idx: int, team_pref: int = 0) -> void:
	if mode != NetMode.HOST:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var clean_name: String = nickname.strip_edges().left(18)
	if clean_name == "":
		clean_name = "Боец #%d" % sender_id
	var assigned_team: int = pick_team_for_pref(team_pref, sender_id)
	var entry: Dictionary = _make_entry(clean_name, color_idx, assigned_team)
	if players.has(sender_id):
		var old_rec: Dictionary = players[sender_id] as Dictionary
		entry["kills"] = int(old_rec.get("kills", 0))
		entry["deaths"] = int(old_rec.get("deaths", 0))
		entry["hp"] = float(old_rec.get("hp", 100.0))
		entry["shield"] = float(old_rec.get("shield", DEFAULT_MAX_SHIELD))
		entry["dead"] = bool(old_rec.get("dead", false))
	players[sender_id] = entry
	_rpc_welcome_sync.rpc_id(sender_id, active_map_index, active_game_mode, team_kills, players, match_over, match_winner_title, match_winner_sub, match_winner_team)
	_rpc_sync_roster.rpc(players, active_game_mode, team_kills)
	roster_updated.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_switch_team() -> void:
	if mode != NetMode.HOST:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0 or not players.has(sender_id):
		return
	var rec: Dictionary = players[sender_id] as Dictionary
	rec["team"] = 1 - get_player_team(sender_id)
	players[sender_id] = rec
	broadcast_roster_from_host()


@rpc("authority", "call_remote", "reliable")
func _rpc_welcome_sync(
	host_map_idx: int,
	host_game_mode: int,
	host_team_kills: Array,
	roster_data: Dictionary,
	is_over: bool,
	win_title: String,
	win_sub: String,
	win_team: int
) -> void:
	active_map_index = clampi(host_map_idx, 0, 1)
	active_game_mode = clampi(host_game_mode, 0, 1)
	if host_team_kills.size() >= 2:
		team_kills = [int(host_team_kills[0]), int(host_team_kills[1])]
	match_over = is_over
	match_winner_title = win_title
	match_winner_sub = win_sub
	match_winner_team = win_team
	players = roster_data.duplicate(true)
	roster_updated.emit()
	if mode == NetMode.CLIENT and not _client_welcome_received:
		_client_welcome_received = true
		connected_ok.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_roster(roster_data: Dictionary, host_game_mode: int, host_team_kills: Array) -> void:
	active_game_mode = clampi(host_game_mode, 0, 1)
	if host_team_kills.size() >= 2:
		team_kills = [int(host_team_kills[0]), int(host_team_kills[1])]
	players = roster_data.duplicate(true)
	roster_updated.emit()
