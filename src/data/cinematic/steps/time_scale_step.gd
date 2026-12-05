class_name TimeScaleStep
extends SequenceStep
# Slows or speeds time while the sequence runs (S3.6). The stage passes the
# request to TimeService (never Engine.time_scale, D-03). With a positive
# `duration` the request is released after it (waiting only with
# wait_for_completion); otherwise it holds until the sequence ends. Every
# request is released when the sequence ends or aborts.

@export var request_id: StringName = &"sequence"
@export var scale: float = 0.25
@export var duration: float = -1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, request_id != &"", "request_id is empty")
	DataValidation.in_range(errors, scale, 0.0, 4.0, "scale")
	return errors
