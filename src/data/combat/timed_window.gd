class_name TimedWindow
extends Resource
# Base for every window in an action's timeline. Times are seconds on the
# action's own clock, from 0 at the first frame (D-12).

@export var start: float = 0.0
@export var end: float = 0.0


func contains(t: float) -> bool:
	return t >= start and t < end


func length() -> float:
	return end - start


func validate_window(label: String, total_duration: float) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if start < 0.0:
		errors.append("%s starts before 0 (%.3f)" % [label, start])
	if end <= start:
		errors.append("%s ends at %.3f, not after its start %.3f" % [label, end, start])
	if total_duration > 0.0 and end > total_duration + 0.0001:
		errors.append("%s ends at %.3f, after the action's duration %.3f" % [label, end, total_duration])
	return errors
