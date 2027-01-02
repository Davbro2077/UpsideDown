class_name CentralSun
extends Node3D

const DAY_LIGHT_POS: Vector3 = Vector3(13.5, 9.0, 10.5)
const NIGHT_LIGHT_POS: Vector3 = Vector3(-11.5, 9.5, 12.5)

@export var orbit_radius: float = 0.0
@export var orbit_speed: float = 0.22
@export var shadow_light_offset_radius: float = 22.5
@export var sky_bounce_path: NodePath
@export var meadow_bounce_path: NodePath

@onready var _halo: MeshInstance3D = $SunHalo
@onready var _sun_mesh: MeshInstance3D = get_node_or_null("SunMesh") as MeshInstance3D
@onready var _sun_light: OmniLight3D = get_node_or_null("SunLight") as OmniLight3D
@onready var _god_rays: SunGodRays = get_node_or_null("GodRays") as SunGodRays
@onready var _particles: GPUParticles3D = get_node_or_null("AmbientParticles") as GPUParticles3D

var _sky_bounce: OmniLight3D = null
var _meadow_bounce: OmniLight3D = null
var _moon_tex: ImageTexture = null
var _sun_mat_dup: StandardMaterial3D = null
var _halo_mat_dup: StandardMaterial3D = null
var _particle_mat_dup: StandardMaterial3D = null
var _time: float = 0.0
var _is_night: bool = false
var _shadows_enabled: bool = true
var _has_baked: bool = false
var _shadow_opacity: float = 0.74
var _bake_serial: int = 0
var _last_baked_night: int = -1


func get_active_light_pos() -> Vector3:
	return NIGHT_LIGHT_POS if _is_night else DAY_LIGHT_POS


func set_shadows_enabled(enabled: bool) -> void:
	_shadows_enabled = enabled
	if _sun_light != null:
		_sun_light.shadow_enabled = enabled
	RenderingServer.global_shader_parameter_set(
		"baked_shadow_params",
		Vector4(1.0 if (enabled and _has_baked) else 0.0, _shadow_opacity, StaticShadowBaker.MAX_BAKE_DIST, StaticShadowBaker.HALF_TAN)
	)


func set_night_mode(is_night: bool) -> void:
	var mode_changed: bool = (int(is_night) != _last_baked_night)
	_is_night = is_night
	_shadow_opacity = 0.78 if is_night else 0.74
	orbit_speed = 0.075 if is_night else 0.22
	if _sun_mesh != null:
		if _sun_mat_dup == null and _sun_mesh.material_override is StandardMaterial3D:
			_sun_mat_dup = (_sun_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			_sun_mesh.material_override = _sun_mat_dup
		if _sun_mat_dup != null:
			if is_night:
				_sun_mat_dup.albedo_color = Color(0.84, 0.93, 1.06, 1.0)
				_sun_mat_dup.albedo_texture = _get_or_create_moon_tex()
			else:
				_sun_mat_dup.albedo_color = Color(1.85, 1.52, 0.78, 1.0)
				_sun_mat_dup.albedo_texture = null
	if _halo != null:
		if _halo_mat_dup == null and _halo.material_override is StandardMaterial3D:
			_halo_mat_dup = (_halo.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			_halo.material_override = _halo_mat_dup
		if _halo_mat_dup != null:
			_halo_mat_dup.albedo_color = Color(0.40, 0.62, 0.92, 0.12) if is_night else Color(1.0, 0.80, 0.34, 0.15)
	if _sun_light != null:
		if is_night:
			_sun_light.light_color = Color(0.54, 0.70, 0.96)
			_sun_light.light_energy = 0.38
			_sun_light.shadow_opacity = 0.78
		else:
			_sun_light.light_color = Color(1.0, 0.92, 0.74)
			_sun_light.light_energy = 1.34
			_sun_light.shadow_opacity = 0.74
	if _particles != null and _particles.draw_pass_1 is SphereMesh:
		var sm: SphereMesh = _particles.draw_pass_1 as SphereMesh
		if _particle_mat_dup == null and sm.material is StandardMaterial3D:
			_particle_mat_dup = (sm.material as StandardMaterial3D).duplicate() as StandardMaterial3D
			sm.material = _particle_mat_dup
		if _particle_mat_dup != null:
			_particle_mat_dup.albedo_color = Color(0.55, 1.0, 0.80, 0.78) if is_night else Color(1.0, 0.94, 0.65, 0.74)
	if _god_rays != null:
		_god_rays.set_night_mode(is_night)
	_apply_fixed_light_transform()
	if mode_changed and is_inside_tree():
		request_static_shadow_bake()


func request_static_shadow_bake() -> void:
	_bake_serial += 1
	var my_serial: int = _bake_serial
	_last_baked_night = int(_is_night)
	call_deferred("_run_bake_deferred", my_serial)


func _run_bake_deferred(serial: int) -> void:
	if not is_inside_tree() or serial != _bake_serial:
		return
	var tree: SceneTree = get_tree()
	await tree.process_frame
	if not is_inside_tree() or serial != _bake_serial:
		return
	await tree.process_frame
	if not is_inside_tree() or serial != _bake_serial:
		return
	var scene_root: Node = get_parent()
	if scene_root == null:
		return
	var ok: bool = await StaticShadowBaker.bake_scene_static_shadows(
		scene_root,
		get_active_light_pos(),
		_is_night,
		_shadows_enabled,
		_shadow_opacity
	)
	if serial == _bake_serial:
		_has_baked = ok


func _get_or_create_moon_tex() -> ImageTexture:
	if _moon_tex != null:
		return _moon_tex
	var size: int = 128
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 314
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 3
	noise.frequency = 0.045
	for y: int in range(size):
		for x: int in range(size):
			var n: float = (noise.get_noise_2d(float(x), float(y)) + 1.0) * 0.5
			var mare: float = smoothstep(0.32, 0.68, n)
			var val: float = lerpf(0.52, 0.96, mare)
			img.set_pixel(x, y, Color(val * 0.92, val * 0.97, val * 1.05, 1.0))
	_moon_tex = ImageTexture.create_from_image(img)
	return _moon_tex


func _ready() -> void:
	if not sky_bounce_path.is_empty():
		_sky_bounce = get_node_or_null(sky_bounce_path) as OmniLight3D
	if not meadow_bounce_path.is_empty():
		_meadow_bounce = get_node_or_null(meadow_bounce_path) as OmniLight3D
	_apply_fixed_light_transform()
	request_static_shadow_bake()


func _process(delta: float) -> void:
	_time += delta
	if _sun_mesh != null:
		_sun_mesh.rotation.y += delta * (0.04 if _is_night else 0.08)
	if _halo != null:
		var pulse: float = 1.01 + sin(_time * 1.4) * 0.04
		_halo.scale = Vector3.ONE * pulse
		_halo.rotation.y += delta * 0.18
		_halo.rotation.x += delta * 0.09


func _apply_fixed_light_transform() -> void:
	# Keep visual SunMesh/SunHalo/GodRays/SkyClouds centered inside the hollow sphere.
	position = Vector3.ZERO
	# Stationary angled light position so baked static shadows match dynamic shadows identically.
	var light_world: Vector3 = get_active_light_pos()
	if _sun_light != null and is_inside_tree():
		_sun_light.global_position = light_world
	if _sky_bounce != null:
		_sky_bounce.position = -light_world * 0.75
	if _meadow_bounce != null:
		_meadow_bounce.position = Vector3(-light_world.z * 0.65, -light_world.y * 0.45 - 4.0, light_world.x * 0.65)
	RenderingServer.global_shader_parameter_set("baked_sun_light_pos", light_world)
