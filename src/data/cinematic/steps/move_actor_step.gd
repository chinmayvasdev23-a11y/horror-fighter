class_name MoveActorStep
extends SequenceStep
# Moves an actor to `offset` in the frame of `anchor`, turned `facing_deg`
# about the anchor's up axis, over `duration` seconds with ease in and out
# (0 = place at once). The sequencer places the actor every tick, so the move
# is deterministic; a skip places it at the end at once.

@export var actor: StringName = &""
@export var anchor: StringName = &"combat_anchor"
@export var offset: Vector3 = Vector3.ZERO
@export var facing_deg: float = 0.0
@export var duration: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor != &"", "actor is empty")
	DataValidation.check(errors, anchor != &"", "anchor is empty")
	DataValidation.check(errors, duration >= 0.0, "duration is negative")
	return errors
