@tool
class_name GearResidue
extends Node3D
## What an effect leaves behind. It appears, lingers, fades and removes itself.
## Effects spawn these for you; you can also drop one into a level by hand.

## Total seconds on screen, including the fade.
@export var duration := 4.0
## Seconds spent fading out at the end.
@export var fade_time := 1.4

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var fade := minf(fade_time, duration * 0.5)
	rotation.y += randf() * TAU
	var tween := create_tween().set_parallel()
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var mat := m.material_override as ShaderMaterial
		if mat and mat.shader.resource_path.ends_with("residue.gdshader"):
			mat.set_shader_parameter("seed", randf() * 40.0)
			mat.set_shader_parameter("strength", 0.0)
			tween.tween_property(mat, "shader_parameter/strength", 1.0, 0.15)
			tween.tween_property(mat, "shader_parameter/strength", 0.0, fade).set_delay(duration - fade)
		else:
			# Rubble and crystals pop up, then shrink away.
			var full := m.scale
			m.scale = full * 0.01
			tween.tween_property(m, "scale", full, 0.2)
			tween.tween_property(m, "scale", full * 0.01, fade).set_delay(duration - fade)
	for l: OmniLight3D in find_children("*", "OmniLight3D", true, false):
		tween.tween_property(l, "light_energy", 0.0, fade).set_delay(duration - fade)
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.restart()
		# Stop early enough that the last particle is gone in time.
		tween.tween_callback(p.set.bind("emitting", false)).set_delay(maxf(duration - p.lifetime, 0.1))
	await get_tree().create_timer(duration, false).timeout
	queue_free()
