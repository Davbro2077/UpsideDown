class_name SunGodRays
extends Node3D

@export var beam_count: int = 16
@export var rotation_speed: float = 0.025


func _ready() -> void:
	_build_beams()


func _process(delta: float) -> void:
	rotation.y += delta * rotation_speed
	rotation.x += delta * (rotation_speed * 0.45)


func _build_beams() -> void:
	var shader: Shader = load("res://shaders/god_ray.gdshader") as Shader
	if shader == null:
		return

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 902

	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(beam_count):
		var y: float = 1.0 - (float(i) / float(maxi(beam_count - 1, 1))) * 2.0
		var r: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var dir: Vector3 = Vector3(cos(theta) * r, y, sin(theta) * r).normalized()

		var beam_len: float = rng.randf_range(54.0, 64.0)
		var top_r: float = rng.randf_range(1.2, 1.7)
		var bottom_r: float = rng.randf_range(8.5, 12.0)

		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = top_r
		cyl.bottom_radius = bottom_r
		cyl.height = beam_len
		cyl.radial_segments = 14
		cyl.cap_top = false
		cyl.cap_bottom = false

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Align cylinder -Y axis outward along dir (narrow end at sun, wide end outward).
		var up: Vector3 = -dir
		var ref_axis: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var right: Vector3 = ref_axis.cross(up).normalized()
		var forward: Vector3 = up.cross(right).normalized()
		mi.transform = Transform3D(Basis(right, up, forward), dir * (beam_len * 0.5 + 2.8))
		add_child(mi)
