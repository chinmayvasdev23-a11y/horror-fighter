class_name CameraShotStep
extends SequenceStep
# Cuts or blends the camera to a shot (S3.6). The position is `offset` in the
# frame of `anchor` (an anchor name the stage resolves; specials use the
# combat anchor); the camera looks at `look_at_actor` (empty = along the
# anchor's -Z). With wait_for_completion the sequence waits blend + hold.

@export var anchor: StringName = &"combat_anchor"
@export var offset: Vector3 = Vector3(0.0, 1.6, 4.0)
@export var look_at_actor: StringName = &""
@export var fov: float = 60.0
@export var blend_time: float = 0.0
@export var hold: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, anchor != &"", "anchor is empty")
	DataValidation.in_range(errors, fov, 10.0, 130.0, "fov")
	DataValidation.check(errors, blend_time >= 0.0 and hold >= 0.0, "blend_time and hold must not be negative")
	return errors
