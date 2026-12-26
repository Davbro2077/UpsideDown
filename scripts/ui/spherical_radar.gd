class_name SphericalRadar
extends Control

const RADAR_RANGE: float = 68.0
const RADAR_RADIUS: float = 58.0

var player: PlayerController = null
var zombie_spawner: ZombieSpawner = null
var geyser_spawner: GravityGeyserSpawner = null
var shooter_props: ShooterPropSpawner = null

var _redraw_timer: float = 0.0
var _sweep_angle: float = 0.0
var _label_font: Font = null


func _ready() -> void:
	custom_minimum_size = Vector2(136.0, 136.0)
	size = Vector2(136.0, 136.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label_font = UIThemeHelper.get_bold_font()


func _process(delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + delta * 1.45, TAU)
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.04
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = RADAR_RADIUS

	# Outer chamfered bezel halo & dark navy holographic disc
	draw_circle(c, r + 8.0, Color(0.02, 0.05, 0.10, 0.62))
	draw_circle(c, r + 4.0, Color(0.04, 0.10, 0.17, 0.88))
	draw_circle(c, r, Color(0.03, 0.09, 0.15, 0.90))

	# Outer dual tactical bezel rings & degree notches
	draw_arc(c, r + 6.5, 0.0, TAU, 64, Color(0.26, 0.88, 0.98, 0.34), 1.4, true)
	draw_arc(c, r + 1.5, 0.0, TAU, 64, Color(0.32, 0.94, 1.0, 0.78), 2.0, true)
	# Glowing corner arc accents (4 tactical brackets)
	for q: int in range(4):
		var a0: float = float(q) * PI * 0.5 - 0.30
		var a1: float = float(q) * PI * 0.5 + 0.30
		draw_arc(c, r + 6.5, a0, a1, 14, Color(0.40, 0.96, 1.0, 0.92), 2.4, true)

	for i: int in range(12):
		var ang: float = float(i) * TAU / 12.0
		var tick_in: float = r - (6.0 if i % 3 == 0 else 3.0)
		var dir_v: Vector2 = Vector2(cos(ang), sin(ang))
		var t_col: Color = Color(0.42, 0.96, 1.0, 0.65) if (i % 3 == 0) else Color(0.30, 0.84, 0.94, 0.28)
		draw_line(c + dir_v * tick_in, c + dir_v * (r + 1.0), t_col, 1.4 if (i % 3 == 0) else 1.0)

	# Concentric range rings & cross axes
	draw_arc(c, r * 0.68, 0.0, TAU, 48, Color(0.28, 0.88, 0.94, 0.22), 1.0, true)
	draw_arc(c, r * 0.35, 0.0, TAU, 36, Color(0.28, 0.88, 0.94, 0.20), 1.0, true)
	draw_line(c + Vector2(-r + 5.0, 0.0), c + Vector2(r - 5.0, 0.0), Color(0.28, 0.88, 0.94, 0.16), 1.0)
	draw_line(c + Vector2(0.0, -r + 5.0), c + Vector2(0.0, r - 5.0), Color(0.28, 0.88, 0.94, 0.16), 1.0)

	# Rotating holographic sweep sector (soft cyan fan)
	var sweep_steps: int = 12
	var sweep_arc: float = 0.85
	for s: int in range(sweep_steps):
		var t0: float = float(s) / float(sweep_steps)
		var t1: float = float(s + 1) / float(sweep_steps)
		var sa0: float = _sweep_angle - sweep_arc * (1.0 - t0)
		var sa1: float = _sweep_angle - sweep_arc * (1.0 - t1)
		var fan_pts: PackedVector2Array = PackedVector2Array([
			c,
			c + Vector2(cos(sa0), sin(sa0)) * (r - 1.5),
			c + Vector2(cos(sa1), sin(sa1)) * (r - 1.5),
		])
		draw_colored_polygon(fan_pts, Color(0.28, 0.96, 1.0, 0.14 * t1 * t1))
	draw_line(c, c + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * (r - 1.5), Color(0.45, 1.0, 1.0, 0.55), 1.3)

	# Forward FOV cone
	var cone_pts: PackedVector2Array = PackedVector2Array([
		c,
		c + Vector2(-24.0, -r + 7.0),
		c + Vector2(24.0, -r + 7.0),
	])
	draw_colored_polygon(cone_pts, Color(0.28, 0.92, 0.98, 0.12))
	draw_line(c, c + Vector2(-24.0, -r + 7.0), Color(0.42, 0.96, 1.0, 0.28), 1.0)
	draw_line(c, c + Vector2(24.0, -r + 7.0), Color(0.42, 0.96, 1.0, 0.28), 1.0)

	# Forward heading marker ("С" = ahead relative to player camera)
	if _label_font != null:
		draw_string(_label_font, c + Vector2(-4.0, -r + 12.0), "▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.88, 0.36, 0.92))

	if player == null or not is_instance_valid(player):
		_draw_player_chevron(c)
		return

	var p_pos: Vector3 = player.global_position
	var p_up: Vector3 = player.up_direction.normalized()
	var p_right: Vector3 = player.global_transform.basis.x.normalized()
	var p_fwd: Vector3 = -player.global_transform.basis.z.normalized()

	# Gravity geysers (cyan double rings)
	if geyser_spawner != null and is_instance_valid(geyser_spawner):
		for g_pos: Vector3 in geyser_spawner.get_geyser_positions():
			var pt: Vector2 = _project_point(g_pos, p_pos, p_right, p_fwd, c, r)
			draw_arc(pt, 4.0, 0.0, TAU, 12, Color(0.28, 0.96, 1.0, 0.92), 1.5, true)
			draw_circle(pt, 1.5, Color(0.75, 1.0, 1.0, 0.92))

	# Energy pickups (emerald diamonds)
	var pickup_roots: Array[Node] = []
	if shooter_props != null and is_instance_valid(shooter_props):
		var pr1: Node = shooter_props.get_node_or_null("EnergyPickups")
		if pr1 != null:
			pickup_roots.append(pr1)
	if zombie_spawner != null and is_instance_valid(zombie_spawner):
		var pr2: Node = zombie_spawner.get_node_or_null("ZombiePickups")
		if pr2 != null:
			pickup_roots.append(pr2)
	for pr: Node in pickup_roots:
		for child: Node in pr.get_children():
			if child is Node3D and is_instance_valid(child):
				var pt_p: Vector2 = _project_point((child as Node3D).global_position, p_pos, p_right, p_fwd, c, r)
				_draw_diamond(pt_p, 3.6, Color(0.28, 1.0, 0.56, 0.98), Color(0.02, 0.14, 0.08, 0.9))

	# Active zombies (solid on floor hemisphere, hollow ring on upper/ceiling hemisphere)
	if zombie_spawner != null and is_instance_valid(zombie_spawner):
		var zombies: Array[ZombieNPC] = zombie_spawner.get_active_zombies()
		for z: ZombieNPC in zombies:
			if not is_instance_valid(z):
				continue
			var z_pos: Vector3 = z.global_position
			var overhead: bool = (z_pos - p_pos).dot(p_up) > 22.0
			var pt_z: Vector2 = _project_point(z_pos, p_pos, p_right, p_fwd, c, r)
			var col: Color = Color(1.0, 0.30, 0.24, 0.98)
			var dot_r: float = 3.4
			if z.archetype == ZombieNPC.Archetype.BRUTE:
				col = Color(1.0, 0.18, 0.22, 1.0)
				dot_r = 5.0
				if overhead:
					draw_arc(pt_z, dot_r + 0.5, 0.0, TAU, 4, col, 1.8)
				else:
					_draw_diamond(pt_z, dot_r, col, Color(0.2, 0.02, 0.04, 0.85))
				continue
			elif z.archetype == ZombieNPC.Archetype.RUNNER:
				col = Color(1.0, 0.76, 0.22, 0.98)
				dot_r = 3.2
			if overhead:
				draw_arc(pt_z, dot_r + 0.7, 0.0, TAU, 12, col, 1.7, true)
			else:
				draw_circle(pt_z, dot_r + 0.8, Color(0.08, 0.02, 0.02, 0.65))
				draw_circle(pt_z, dot_r, col)

	# Player center chevron
	_draw_player_chevron(c)


func _draw_player_chevron(c: Vector2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -5.8),
		c + Vector2(4.4, 3.8),
		c + Vector2(0.0, 1.8),
		c + Vector2(-4.4, 3.8),
	])
	draw_colored_polygon(pts, Color(0.96, 1.0, 1.0, 0.98))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.18, 0.92, 1.0, 0.95), 1.2, true)


func _draw_diamond(pt: Vector2, rad: float, fill: Color, outline: Color) -> void:
	var d_pts: PackedVector2Array = PackedVector2Array([
		pt + Vector2(0.0, -rad),
		pt + Vector2(rad, 0.0),
		pt + Vector2(0.0, rad),
		pt + Vector2(-rad, 0.0),
	])
	draw_colored_polygon(d_pts, fill)
	draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), outline, 1.0, true)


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
