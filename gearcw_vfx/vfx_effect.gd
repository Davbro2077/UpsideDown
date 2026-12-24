@tool
class_name GearVFX
extends Node3D
## Root of every effect. Add the scene to your game and it plays.
## Call play() to replay it, stop() to fade out a looping one.

signal finished

## Play as soon as the effect enters the tree.
@export var autoplay := true
## Looping effects (auras, loot glows, projectiles) run until stop().
@export var looping := false
## Remove the node once a one-shot effect has finished, or after stop().
@export var free_when_done := true
## Seconds until a one-shot effect is over, or the tail after stop().
@export var duration := 1.0
## Playback speed. 2 is twice as fast, 0.5 is slow motion.
@export var time_scale := 1.0

@export_group("Residue")
## Leave a mark behind (scorch, frost, puddle, sparkles) that fades away.
@export var leave_residue := true
## The mark to leave.
@export var residue: PackedScene
## Seconds the mark stays, including its fade.
@export var residue_time := 4.0
## One-shot effects drop their mark this many seconds after they start.
## Looping effects drop it when you call stop().
@export var residue_delay := 0.05
## Physics layers treated as ground when placing the mark.
@export_flags_3d_physics var ground_mask := 1

@export_group("Mark on target")
## The mark to leave on whatever was hit. leave_residue, residue_time and
## residues_enabled control it along with the ground mark.
@export var target_mark: PackedScene
## What was hit: set it before add_child(), or call mark() later. Effects added
## under a character (see _parent_target) use that character.
@export var target: Node3D
## Colour of the blood from cuts and punctures. A GearBody node on the character
## overrides it.
@export var blood_color := Color("46e614")

var _held: GearTargetMark

## Master switch for every effect: GearVFX.residues_enabled = false
static var residues_enabled := true

var _run := 0
var _stopped := false

func _ready() -> void:
	if autoplay and not Engine.is_editor_hint():
		play()

func play() -> void:
	_run += 1
	var run := _run
	visible = true
	if _stopped:
		_stopped = false
		for child in get_children():
			if child is Node3D and not child is GPUParticles3D:
				child.visible = true
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.speed_scale = time_scale
		if p.has_meta("delay"):
			p.emitting = false
			_start_later(p, run)
		else:
			p.restart()
	var anim := get_node_or_null("Anim") as AnimationPlayer
	if anim:
		anim.stop()
		anim.play("play", -1, time_scale)
	_mark_later(run)
	if not looping:
		_residue_later(run)
		await get_tree().create_timer(duration / time_scale, false).timeout
		if run == _run:
			_end()

func _start_later(p: GPUParticles3D, run: int) -> void:
	await get_tree().create_timer(p.get_meta("delay") / time_scale, false).timeout
	if run == _run and is_instance_valid(p):
		p.restart()

func stop() -> void:
	if not looping or _stopped:
		return
	_run += 1
	var run := _run
	_stopped = true
	drop_residue.call_deferred()
	if is_instance_valid(_held):
		_held.release(residue_time)
	_held = null
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.emitting = false
	var anim := get_node_or_null("Anim") as AnimationPlayer
	if anim:
		anim.stop()
	for child in get_children():
		if child is Node3D and not child is GPUParticles3D:
			child.visible = false
	await get_tree().create_timer(duration, false).timeout
	if run == _run:
		_end()

func _residue_later(run: int) -> void:
	await get_tree().create_timer(maxf(residue_delay, 0.02) / time_scale, false).timeout
	if run == _run:
		drop_residue()

func _mark_later(run: int) -> void:
	if not target_mark:
		return
	await get_tree().create_timer(maxf(residue_delay, 0.02) / time_scale, false).timeout
	if run != _run:
		return
	var on := target if is_instance_valid(target) else _parent_target()
	if on:
		mark(on)

## The nearest node above the effect that is clearly a character: a
## CharacterBody3D or RigidBody3D, a node with a GearBody child, or one in the
## "gear_character" group. Anything else may be part of the level, so it is left
## alone. Set "target" to mark something else.
func _parent_target() -> Node3D:
	var node := get_parent()
	while node and node != get_tree().current_scene and node != get_tree().root:
		if node is Node3D and _is_character(node):
			return node
		node = node.get_parent()
	return null

func _is_character(node: Node) -> bool:
	if node is CharacterBody3D or node is RigidBody3D or node.is_in_group("gear_character"):
		return true
	return node.get_children().any(func(c: Node) -> bool: return c is GearBody)

## Marks something this effect hit. Call it once for each thing an explosion
## catches; "target" covers the usual single hit.
func mark(node: Node3D) -> void:
	if not (target_mark and leave_residue and residues_enabled) or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var made := GearTargetMark.put(target_mark, node, residue_time, looping, blood_color)
	if looping:
		_held = made

# A looping effect removed without stop() must not leave its mark stuck on.
func _exit_tree() -> void:
	if is_instance_valid(_held):
		_held.release.call_deferred(residue_time)

## Places the residue under the effect. It outlives the effect itself.
func drop_residue() -> void:
	if not (leave_residue and residues_enabled and residue) or not is_inside_tree() or Engine.is_editor_hint():
		return
	var mark := residue.instantiate() as GearResidue
	mark.duration = residue_time
	_residue_parent().add_child(mark)
	var at := global_position
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0, ground_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit and hit.normal.y > 0.7:
		at.y = hit.position.y
	mark.global_position = at
	mark.scale = global_basis.get_scale()

## Marks go into the level, so they stay put when the effect is a child of a
## character that moves or is removed. Override this to use your own node.
func _residue_parent() -> Node:
	var level := get_tree().current_scene
	if level and level.is_ancestor_of(self) and level.get_viewport() == get_viewport():
		return level
	return get_parent()

func _end() -> void:
	finished.emit()
	if free_when_done and not Engine.is_editor_hint():
		queue_free()
