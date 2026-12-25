class_name SphericalRadar
extends Control

const RADAR_RANGE: float = 68.0
const RADAR_RADIUS: float = 56.0

var player: PlayerController = null
var zombie_spawner: ZombieSpawner = null
var geyser_spawner: GravityGeyserSpawner = null
var shooter_props: ShooterPropSpawner = null

var _redraw_timer: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(124.0, 124.0)
	size = Vector2(124.0, 124.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = 0.06
		queue_redraw()


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = RADAR_RADIUS

	# Translucent glass backdrop & concentric rings
	draw_circle(c, r, Color(0.03, 0.08, 0.13, 0.72))
	draw_arc(c, r, 0.0, TAU, 48, Color(0.28, 0.88, 0.94, 0.58), 1.8)
	draw_arc(c, r * 0.55, 0.0, TAU, 36, Color(0.28, 0.88, 0.94, 0.22), 1.0)
	draw_line(c + Vector2(-r + 4.0, 0.0), c + Vector2(r - 4.0, 0.0), Color(0.28, 0.88, 0.94, 0.16), 1.0)
	draw_line(c + Vector2(0.0, -r + 4.0), c + Vector2(0.0, r - 4.0), Color(0.28, 0.88, 0.94, 0.16), 1.0)

	# Forward FOV cone
	var cone_pts: PackedVector2Array = PackedVector2Array([
		c,
		c + Vector2(-24.0, -r + 6.0),
		c + Vector2(24.0, -r + 6.0),
	])
	draw_colored_polygon(cone_pts, Color(0.28, 0.92, 0.98, 0.10))

	if player == null or not is_instance_valid(player):
		draw_circle(c, 3.2, Color(0.95, 1.0, 1.0, 0.95))
		return

	var p_pos: Vector3 = player.global_position
	var p_up: Vector3 = player.up_direction.normalized()
	var p_right: Vector3 = player.global_transform.basis.x.normalized()
	var p_fwd: Vector3 = -player.global_transform.basis.z.normalized()

	# Gravity geysers (cyan rings)
	if geyser_spawner != null and is_instance_valid(geyser_spawner):
		for g_pos: Vector3 in geyser_spawner.get_geyser_positions():
			var pt: Vector2 = _project_point(g_pos, p_pos, p_right, p_fwd, c, r)
			draw_arc(pt, 3.6, 0.0, TAU, 10, Color(0.28, 0.96, 1.0, 0.88), 1.5)

	# Energy pickups (bright green dots)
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
				draw_circle(pt_p, 2.8, Color(0.32, 1.0, 0.56, 0.94))

	# Active zombies (solid dot on floor side, hollow ring on upper/ceiling hemisphere!)
	if zombie_spawner != null and is_instance_valid(zombie_spawner):
		var zombies: Array[ZombieNPC] = zombie_spawner.get_active_zombies()
		for z: ZombieNPC in zombies:
			if not is_instance_valid(z):
				continue
			var z_pos: Vector3 = z.global_position
			var overhead: bool = (z_pos - p_pos).dot(p_up) > 22.0
			var pt_z: Vector2 = _project_point(z_pos, p_pos, p_right, p_fwd, c, r)
			var col: Color = Color(1.0, 0.30, 0.24, 0.96)
			var dot_r: float = 3.2
			if z.archetype == ZombieNPC.Archetype.BRUTE:
				col = Color(1.0, 0.16, 0.16, 1.0)
				dot_r = 4.6
			elif z.archetype == ZombieNPC.Archetype.RUNNER:
				col = Color(1.0, 0.72, 0.20, 0.98)
				dot_r = 3.1
			if overhead:
				draw_arc(pt_z, dot_r + 0.6, 0.0, TAU, 12, col, 1.6)
			else:
				draw_circle(pt_z, dot_r, col)

	# Player center chevron
	draw_circle(c, 3.4, Color(0.96, 1.0, 1.0, 0.98))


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
	if mag > 0.92:
		v = v / mag * 0.92
	return center + v * radius_px
