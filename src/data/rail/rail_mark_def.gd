class_name RailMarkDef
extends Resource
# A named stop on a first-person path (S5.7). A TravelStep walks to it.
# `distance` is metres along the path from its start; `face_yaw_deg` turns the
# resting view there away from the path's own direction (positive = left), for
# something on a side wall.

@export var mark_id: StringName = &""
@export var distance: float = 0.0
@export var face_yaw_deg: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, mark_id != &"", "mark_id is empty")
	DataValidation.check(errors, distance >= 0.0, "distance must not be negative")
	DataValidation.in_range(errors, face_yaw_deg, -180.0, 180.0, "face_yaw_deg")
	return errors
