class_name MotionTrackPlayer
extends RefCounted
# Plays a MotionTrackDef (S3.13, D-30): pre-recorded colossus motion with
# marked windows. Pure: the owner calls tick(dt) on the fighter's combat
# clock, reads root_transform() to place the body (CombatActor with
# external_motion, as the crawler does) and plays track.animation on the
# animation driver. Windows are reported on entry and exit, so the boss brain
# (S3.5) or the encounter reacts to them: VULNERABLE, SHAKE_OFF, ATTACK
# (start window.action) and DEVICE_REACHABLE.

signal window_entered(window: MotionWindowDef)
signal window_exited(window: MotionWindowDef)
signal finished(track: MotionTrackDef)

var track: MotionTrackDef = null
# Seconds into the track (wrapped for a looping track).
var time: float = 0.0
# Where the track's root path is placed in the arena (identity = arena space).
var origin: Transform3D = Transform3D.IDENTITY

var _playing: bool = false
var _active: Array[MotionWindowDef] = []


func is_playing() -> bool:
	return _playing


func play(t: MotionTrackDef, start_time: float = 0.0) -> void:
	stop()
	track = t
	time = clampf(start_time, 0.0, t.length)
	_playing = true
	_update_windows()


# Stops at once; open windows are reported as exited.
func stop() -> void:
	if not _playing:
		return
	_playing = false
	_close_windows()


func tick(dt: float) -> void:
	if not _playing:
		return
	time += maxf(dt, 0.0)
	if track.loop:
		# Windows that wrap past the end close and reopen through the diff.
		time = fposmod(time, track.length)
		_update_windows()
		return
	if time >= track.length:
		time = track.length
		_playing = false
		_close_windows()
		finished.emit(track)
		return
	_update_windows()


func active_windows() -> Array[MotionWindowDef]:
	return _active.duplicate()


func has_window(kind: MotionWindowDef.Kind) -> bool:
	for w: MotionWindowDef in _active:
		if w.kind == kind:
			return true
	return false


# The body's transform on the root path at the current time, or `origin`
# when the track has no path.
func root_transform() -> Transform3D:
	if track == null or track.root_path == null or track.root_path.point_count < 2:
		return origin
	var path: Curve3D = track.root_path
	var fraction: float = clampf(time / track.length, 0.0, 1.0) if track.length > 0.0 else 0.0
	var sampled: Transform3D = path.sample_baked_with_rotation(path.get_baked_length() * fraction)
	return origin * sampled


func _update_windows() -> void:
	var now_active: Array[MotionWindowDef] = []
	if _playing:
		now_active = track.windows_at(time)
	for w: MotionWindowDef in _active.duplicate():
		if not now_active.has(w):
			_active.erase(w)
			window_exited.emit(w)
	for w: MotionWindowDef in now_active:
		if not _active.has(w):
			_active.append(w)
			window_entered.emit(w)


func _close_windows() -> void:
	for w: MotionWindowDef in _active.duplicate():
		_active.erase(w)
		window_exited.emit(w)
