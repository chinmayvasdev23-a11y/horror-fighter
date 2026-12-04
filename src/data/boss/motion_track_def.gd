class_name MotionTrackDef
extends Resource
# Pre-recorded colossus motion (D-30, S3.13), like Cronos in God of War III:
# an animation clip plus an optional root path the body follows, with marked
# windows. A colossus can run only tracks, only its brain, or switch between
# them (S3.5).

@export var track_id: StringName = &""
@export var animation: StringName = &""
@export var length: float = 10.0
@export var loop: bool = false
# Root path in arena space; empty = the body stays where it is.
@export var root_path: Curve3D
@export var windows: Array[MotionWindowDef] = []


func windows_at(time: float) -> Array[MotionWindowDef]:
	var t: float = fposmod(time, length) if loop and length > 0.0 else time
	var out: Array[MotionWindowDef] = []
	for w: MotionWindowDef in windows:
		if w != null and w.contains(t):
			out.append(w)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, track_id != &"", "track_id is empty")
	DataValidation.check(errors, length > 0.0, "length must be above 0")
	for i: int in windows.size():
		var w: MotionWindowDef = windows[i]
		if w == null:
			errors.append("window %d is empty" % i)
			continue
		DataValidation.check(errors, w.end <= length + 0.0001, "window %d ends after the track (%.2f s)" % [i, length])
		DataValidation.merge(errors, "window %d" % i, w.validate())
	return errors
