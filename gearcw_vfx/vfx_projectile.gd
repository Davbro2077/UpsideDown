@tool
class_name GearProjectile
extends GearVFX
## A flying effect. Point its -Z axis at the target; it travels on its own.
## Call hit() when your collision code says so, and the impact effect appears.

## Sent when the projectile ends, just after the impact appears.
signal hit_landed

## Metres per second. Set to 0 to move it yourself.
@export var speed := 12.0
## Spawned where the projectile ends.
@export var impact: PackedScene
## Calls hit() by itself after this many metres. 0 means never.
@export var max_distance := 30.0

var _travelled := 0.0
var _done := false

func _physics_process(delta: float) -> void:
	if _done or Engine.is_editor_hint():
		return
	var step := speed * delta
	global_position -= global_basis.z.normalized() * step
	_travelled += step
	if max_distance > 0.0 and _travelled >= max_distance:
		hit()

## Pass what you hit, and the impact leaves its mark on it.
func hit(body: Node3D = null) -> void:
	if _done:
		return
	_done = true
	if impact:
		var burst := impact.instantiate() as Node3D
		if burst is GearVFX:
			burst.target = body if body else target
		get_parent().add_child(burst)
		# Impact scenes are built around chest height, one metre above their origin.
		burst.global_position = global_position - Vector3.UP
	hit_landed.emit()
	stop()
