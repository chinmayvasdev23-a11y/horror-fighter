class_name MotionTrackStep
extends SequenceStep
# Plays a scripted motion track on an actor (S3.6 v2, D-30): a colossus's
# pre-recorded stretch. The stage returns the track's length; with
# wait_for_completion the sequence waits for it.

@export var actor: StringName = &""
@export var track_id: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor != &"", "actor is empty")
	DataValidation.check(errors, track_id != &"", "track_id is empty")
	return errors
