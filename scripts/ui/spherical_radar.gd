class_name SphericalRadar
extends Control

const RADAR_RANGE: float = 68.0
const RADAR_RADIUS: float = 58.0

var player: PlayerController = null
var building_spawner: BuildingSpawner = null
var remote_players_root: Node = null
var geyser_spawner: GravityGeyserSpawner = null
var shooter_props: ShooterPropSpawner = null

var last_drawn_ally_count: int = 0
var last_drawn_enemy_count: int = 0
var last_ally_radar_points: Array[Vector2] = []

var _redraw_timer: float = 0.0
var _sweep_angle: float = 0.0
var _label_font: Font = null
var _fan_pts: PackedVector2Array = PackedVector2Array()
var _cone_pts: PackedVector2Array = PackedVector2Array()
var _geyser_ch_pts: PackedVector2Array = PackedVector2Array()
var _player_chev_fill: PackedVector2Array = PackedVector2Array()
var _player_chev_line: PackedVector2Array = PackedVector2Array()
var _diamond_fill: PackedVector2Array = PackedVector2Array()
var _diamond_line: PackedVector2Array = PackedVector2Array()
var _allies_scratch: Array[RemotePlayer] = []


func _ready() -> void:
	custom_minimum_size = Vector2(136.0, 136.0)
	size = Vector2(136.0, 136.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_font = UIThemeHelper.get_bold_font()
	_fan_pts.resize(3)
	_cone_pts.resize(3)
	_geyser_ch_pts.resize(3)
	_player_chev_fill.resize(4)
	_player_chev_line.resize(5)
	_diamond_fill.resize(4)
	_diamond_line.resize(5)


func _process(delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + delta * 1.45, TAU)
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.04
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = RADAR_RADIUS

	# Outer chamfered bezel halo & dark warm obsidian-graphite disc (zero blue so allies pop cleanly!)
	draw_circle(c, r + 8.0, Color(0.05, 0.05, 0.065, 0.68))
	draw_circle(c, r + 4.0, Color(0.065, 0.066, 0.082, 0.90))
	draw_circle(c, r, Color(0.075, 0.078, 0.096, 0.92))

	# Outer dual tactical bezel rings & degree notches (warm amber-gold)
	draw_arc(c, r + 6.5, 0.0, TAU, 64, Color(0.95, 0.73, 0.25, 0.36), 1.4, true)
	draw_arc(c, r + 1.5, 0.0, TAU, 64, Color(0.95, 0.73, 0.25, 0.80), 2.0, true)
	# Glowing corner arc accents (4 tactical amber brackets)
	for q: int in range(4):
		var a0: float = float(q) * PI * 0.5 - 0.30
		var a1: float = float(q) * PI * 0.5 + 0.30
		draw_arc(c, r + 6.5, a0, a1, 14, Color(1.0, 0.84, 0.36, 0.94), 2.4, true)

	for i: int in range(12):
		var ang: float = float(i) * TAU / 12.0
		var tick_in: float = r - (6.0 if i % 3 == 0 else 3.0)
		var dir_v: Vector2 = Vector2(cos(ang), sin(ang))
		var t_col: Color = Color(1.0, 0.84, 0.36, 0.72) if (i % 3 == 0) else Color(0.90, 0.70, 0.28, 0.28)
		draw_line(c + dir_v * tick_in, c + dir_v * (r + 1.0), t_col, 1.4 if (i % 3 == 0) else 1.0)

	# Concentric range rings & cross axes (muted brass-amber)
	draw_arc(c, r * 0.68, 0.0, TAU, 48, Color(0.90, 0.70, 0.28, 0.24), 1.0, true)
	draw_arc(c, r * 0.35, 0.0, TAU, 36, Color(0.90, 0.70, 0.28, 0.20), 1.0, true)
	draw_line(c + Vector2(-r + 5.0, 0.0), c + Vector2(r - 5.0, 0.0), Color(0.90, 0.70, 0.28, 0.18), 1.0)
	draw_line(c + Vector2(0.0, -r + 5.0), c + Vector2(0.0, r - 5.0), Color(0.90, 0.70, 0.28, 0.18), 1.0)

	# Rotating holographic sweep sector (soft warm amber fan)
	var sweep_steps: int = 12
	var sweep_arc: float = 0.85
	for s: int in range(sweep_steps):
		var t0: float = float(s) / float(sweep_steps)
		var t1: float = float(s + 1) / float(sweep_steps)
		var sa0: float = _sweep_angle - sweep_arc * (1.0 - t0)
		var sa1: float = _sweep_angle - sweep_arc * (1.0 - t1)
		_fan_pts[0] = c
		_fan_pts[1] = c + Vector2(cos(sa0), sin(sa0)) * (r - 1.5)
		_fan_pts[2] = c + Vector2(cos(sa1), sin(sa1)) * (r - 1.5)
		draw_colored_polygon(_fan_pts, Color(0.98, 0.76, 0.24, 0.11 * t1 * t1))
	draw_line(c, c + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * (r - 1.5), Color(1.0, 0.84, 0.36, 0.48), 1.3)

	# Forward FOV cone (soft warm amber)
	_cone_pts[0] = c
	_cone_pts[1] = c + Vector2(-24.0, -r + 7.0)
	_cone_pts[2] = c + Vector2(24.0, -r + 7.0)
	draw_colored_polygon(_cone_pts, Color(0.98, 0.76, 0.24, 0.10))
	draw_line(c, c + Vector2(-24.0, -r + 7.0), Color(1.0, 0.84, 0.36, 0.28), 1.0)
	draw_line(c, c + Vector2(24.0, -r + 7.0), Color(1.0, 0.84, 0.36, 0.28), 1.0)

	# Forward heading marker
	if _label_font != null:
		draw_string(_label_font, c + Vector2(-4.0, -r + 12.0), "▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.86, 0.34, 0.96))

	if player == null or not is_instance_valid(player):
		_draw_player_chevron(c)
		return

	var p_pos: Vector3 = player.global_position
	var p_up: Vector3 = player.up_direction.normalized()
	var p_right: Vector3 = player.global_transform.basis.x.normalized()
	var p_fwd: Vector3 = -player.global_transform.basis.z.normalized()

	# Enterable tactical buildings (neutral steel-gray hollow squares — zero blue!)
	if building_spawner != null and is_instance_valid(building_spawner):
		for b_pos: Vector3 in building_spawner.get_building_positions():
			var pt_b: Vector2 = _project_point(b_pos, p_pos, p_right, p_fwd, c, r)
			draw_rect(Rect2(pt_b - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(0.22, 0.22, 0.27, 0.45), true)
			draw_rect(Rect2(pt_b - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color(0.68, 0.68, 0.74, 0.66), false, 1.1)

	# Gravity geysers / jump pads (light mint-white upward chevron — zero blue!)
	if geyser_spawner != null and is_instance_valid(geyser_spawner):
		for g_pos: Vector3 in geyser_spawner.get_geyser_positions():
			var pt: Vector2 = _project_point(g_pos, p_pos, p_right, p_fwd, c, r)
			draw_circle(pt, 4.4, Color(0.06, 0.06, 0.08, 0.72))
			_geyser_ch_pts[0] = pt + Vector2(-3.2, 2.0)
			_geyser_ch_pts[1] = pt + Vector2(0.0, -2.4)
			_geyser_ch_pts[2] = pt + Vector2(3.2, 2.0)
			draw_polyline(_geyser_ch_pts, Color(0.90, 0.98, 0.92, 0.90), 1.6, true)

	# Available ground weapon pickups (high-contrast diamonds/squares with dark rim + white center dot)
	if shooter_props != null and is_instance_valid(shooter_props) and shooter_props.has_method("get_available_weapon_pickups"):
		var raw_wp: Variant = shooter_props.call("get_available_weapon_pickups")
		if raw_wp is Array:
			for wp_var: Variant in (raw_wp as Array):
				var wp_rec: Dictionary = wp_var as Dictionary
				var w_pos: Vector3 = wp_rec.get("pos", Vector3.ZERO) as Vector3
				if w_pos.distance_to(p_pos) > RADAR_RANGE * 1.05:
					continue
				var w_idx: int = int(wp_rec.get("weapon_idx", 3))
				var w_col: Color = Color(0.24, 0.96, 0.62, 0.98)
				if w_idx == 4:
					w_col = Color(0.46, 1.0, 0.36, 0.98)
				elif w_idx == 5:
					w_col = Color(0.90, 0.40, 1.0, 0.98)
				var pt_w: Vector2 = _project_point(w_pos, p_pos, p_right, p_fwd, c, r)
				draw_rect(Rect2(pt_w - Vector2(3.6, 3.6), Vector2(7.2, 7.2)), Color(0.04, 0.04, 0.05, 0.92), true)
				draw_rect(Rect2(pt_w - Vector2(2.6, 2.6), Vector2(5.2, 5.2)), w_col, true)
				draw_circle(pt_w, 1.0, Color(1.0, 1.0, 1.0, 0.95))

	# Energy pickups (bright green '+' cross marker with dark backing)
	if shooter_props != null and is_instance_valid(shooter_props):
		var pr1: Node = shooter_props.get_node_or_null("EnergyPickups")
		if pr1 != null:
			var ep_count: int = pr1.get_child_count()
			for e_idx: int in range(ep_count):
				var child: Node = pr1.get_child(e_idx)
				if child is Node3D and is_instance_valid(child):
					var pt_p: Vector2 = _project_point((child as Node3D).global_position, p_pos, p_right, p_fwd, c, r)
					draw_line(pt_p + Vector2(-4.0, 0.0), pt_p + Vector2(4.0, 0.0), Color(0.04, 0.05, 0.05, 0.92), 3.4)
					draw_line(pt_p + Vector2(0.0, -4.0), pt_p + Vector2(0.0, 4.0), Color(0.04, 0.05, 0.05, 0.92), 3.4)
					draw_line(pt_p + Vector2(-3.0, 0.0), pt_p + Vector2(3.0, 0.0), Color(0.26, 1.0, 0.50, 0.98), 1.6)
					draw_line(pt_p + Vector2(0.0, -3.0), pt_p + Vector2(0.0, 3.0), Color(0.26, 1.0, 0.50, 0.98), 1.6)

	# Live players: enemies are crimson circles; teammates are the ONLY bright blue markers on the whole radar!
	last_drawn_ally_count = 0
	last_drawn_enemy_count = 0
	last_ally_radar_points.clear()
	if remote_players_root != null and is_instance_valid(remote_players_root):
		_allies_scratch.clear()
		var rp_count: int = remote_players_root.get_child_count()
		for r_idx: int in range(rp_count):
			var node: Node = remote_players_root.get_child(r_idx)
			if not (node is RemotePlayer) or not is_instance_valid(node):
				continue
			var rp: RemotePlayer = node as RemotePlayer
			if rp.is_dead:
				continue
			if rp.is_ally:
				_allies_scratch.append(rp)
				continue
			var r_pos: Vector3 = rp.global_position
			var dist_3d: float = r_pos.distance_to(p_pos)
			if dist_3d > RADAR_RANGE * 1.08:
				continue
			var overhead: bool = (r_pos - p_pos).dot(p_up) > 22.0
			var pt_r: Vector2 = _project_point(r_pos, p_pos, p_right, p_fwd, c, r)
			var col: Color = Color(1.0, 0.26, 0.22, 0.98)
			if overhead:
				draw_arc(pt_r, 4.8, 0.0, TAU, 12, Color(0.08, 0.02, 0.02, 0.85), 3.0, true)
				draw_arc(pt_r, 4.8, 0.0, TAU, 12, col, 1.8, true)
			else:
				draw_circle(pt_r, 4.8, Color(0.08, 0.02, 0.02, 0.84))
				draw_circle(pt_r, 3.6, col)
			last_drawn_enemy_count += 1

		# Draw teammates on top with vivid sky-blue diamond & crisp white rim, clamped to outer rim at any distance.
		for ally_rp: RemotePlayer in _allies_scratch:
			var a_pos: Vector3 = ally_rp.global_position
			var a_overhead: bool = (a_pos - p_pos).dot(p_up) > 22.0
			var pt_a: Vector2 = _project_entity_point(a_pos, p_pos, p_right, p_fwd, c, r)
			draw_circle(pt_a, 6.4, Color(0.02, 0.06, 0.14, 0.86))
			draw_arc(pt_a, 6.0, 0.0, TAU, 16, Color(0.32, 0.82, 1.0, 0.95), 1.6, true)
			if a_overhead:
				draw_arc(pt_a, 3.7, 0.0, TAU, 12, Color(0.16, 0.66, 1.0, 1.0), 1.9, true)
				draw_circle(pt_a, 1.7, Color(0.92, 0.98, 1.0, 1.0))
			else:
				_draw_diamond(pt_a, 4.5, Color(0.16, 0.66, 1.0, 1.0), Color(0.94, 0.99, 1.0, 0.98))
			last_drawn_ally_count += 1
			last_ally_radar_points.append(pt_a)

	# Player center chevron
	_draw_player_chevron(c)


func _draw_player_chevron(c: Vector2) -> void:
	_player_chev_fill[0] = c + Vector2(0.0, -5.8)
	_player_chev_fill[1] = c + Vector2(4.4, 3.8)
	_player_chev_fill[2] = c + Vector2(0.0, 1.8)
	_player_chev_fill[3] = c + Vector2(-4.4, 3.8)
	_player_chev_line[0] = _player_chev_fill[0]
	_player_chev_line[1] = _player_chev_fill[1]
	_player_chev_line[2] = _player_chev_fill[2]
	_player_chev_line[3] = _player_chev_fill[3]
	_player_chev_line[4] = _player_chev_fill[0]
	draw_colored_polygon(_player_chev_fill, Color(0.98, 0.98, 0.98, 0.98))
	draw_polyline(_player_chev_line, Color(1.0, 0.82, 0.30, 0.96), 1.3, true)


func _draw_diamond(pt: Vector2, rad: float, fill: Color, outline: Color) -> void:
	_diamond_fill[0] = pt + Vector2(0.0, -rad)
	_diamond_fill[1] = pt + Vector2(rad, 0.0)
	_diamond_fill[2] = pt + Vector2(0.0, rad)
	_diamond_fill[3] = pt + Vector2(-rad, 0.0)
	_diamond_line[0] = _diamond_fill[0]
	_diamond_line[1] = _diamond_fill[1]
	_diamond_line[2] = _diamond_fill[2]
	_diamond_line[3] = _diamond_fill[3]
	_diamond_line[4] = _diamond_fill[0]
	draw_colored_polygon(_diamond_fill, fill)
	draw_polyline(_diamond_line, outline, 1.0, true)


func _project_entity_point(
	world_pos: Vector3,
	origin: Vector3,
	right_axis: Vector3,
	fwd_axis: Vector3,
	center: Vector2,
	radius_px: float
) -> Vector2:
	var rel: Vector3 = world_pos - origin
	var dist_3d: float = rel.length()
	if dist_3d <= 0.5:
		return center
	var flat_v: Vector2 = Vector2(rel.dot(right_axis), -rel.dot(fwd_axis))
	var flat_len: float = flat_v.length()
	var dir_2d: Vector2 = (flat_v / flat_len) if flat_len > 0.25 else Vector2(0.0, -1.0)
	var norm_d: float = minf(dist_3d / RADAR_RANGE, 0.90)
	return center + dir_2d * (norm_d * radius_px)


func _project_point(
	world_pos: Vector3,
	origin: Vector3,
	right_axis: Vector3,
	fwd_axis: Vector3,
	center: Vector2,
	radius_px: float
) -> Vector2:
	var rel: Vector3 = world_pos - origin
	var dx: float = rel.dot(right_axis)
	var dy: float = -rel.dot(fwd_axis)
	var v: Vector2 = Vector2(dx, dy) / RADAR_RANGE
	var mag: float = v.length()
	if mag > 0.90:
		v = v / mag * 0.90
	return center + v * radius_px
