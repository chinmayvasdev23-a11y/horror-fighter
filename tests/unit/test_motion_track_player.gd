extends TestCase
# S3.13: scripted colossus motion tracks.

var _entered: Array[MotionWindowDef] = []
var _exited: Array[MotionWindowDef] = []
var _finished: int = 0


func before_each() -> void:
	_entered = []
	_exited = []
	_finished = 0


func _on_entered(w: MotionWindowDef) -> void:
	_entered.append(w)


func _on_exited(w: MotionWindowDef) -> void:
	_exited.append(w)


func _on_finished(_t: MotionTrackDef) -> void:
	_finished += 1


func _window(kind: MotionWindowDef.Kind, start: float, end: float) -> MotionWindowDef:
	var w: MotionWindowDef = MotionWindowDef.new()
	w.kind = kind
	w.start = start
	w.end = end
	return w


func _track(loop: bool) -> MotionTrackDef:
	var t: MotionTrackDef = MotionTrackDef.new()
	t.track_id = &"walk"
	t.length = 4.0
	t.loop = loop
	var windows: Array[MotionWindowDef] = [
		_window(MotionWindowDef.Kind.VULNERABLE, 1.0, 2.0),
		_window(MotionWindowDef.Kind.SHAKE_OFF, 1.5, 3.0),
		_window(MotionWindowDef.Kind.DEVICE_REACHABLE, 3.5, 4.0),
	]
	t.windows = windows
	return t


func _player(t: MotionTrackDef) -> MotionTrackPlayer:
	var p: MotionTrackPlayer = MotionTrackPlayer.new()
	p.window_entered.connect(_on_entered)
	p.window_exited.connect(_on_exited)
	p.finished.connect(_on_finished)
	p.play(t)
	return p


func _run(p: MotionTrackPlayer, seconds: float) -> void:
	for i: int in roundi(seconds * 60.0):
		p.tick(1.0 / 60.0)


func test_window_lookup_by_time() -> void:
	var t: MotionTrackDef = _track(false)
	var p: MotionTrackPlayer = _player(t)
	assert_empty(p.active_windows())
	_run(p, 1.25)
	assert_true(p.has_window(MotionWindowDef.Kind.VULNERABLE))
	assert_false(p.has_window(MotionWindowDef.Kind.SHAKE_OFF))
	_run(p, 0.5)
	assert_true(p.has_window(MotionWindowDef.Kind.VULNERABLE))
	assert_true(p.has_window(MotionWindowDef.Kind.SHAKE_OFF), "windows overlap")
	_run(p, 0.5)
	assert_false(p.has_window(MotionWindowDef.Kind.VULNERABLE), "end is exclusive")
	assert_true(p.has_window(MotionWindowDef.Kind.SHAKE_OFF))
	assert_eq(_entered.size(), 2)
	assert_eq(_exited.size(), 1)
	assert_eq(_exited[0], t.windows[0])


func test_track_ends_closes_windows_and_finishes_once() -> void:
	var t: MotionTrackDef = _track(false)
	var p: MotionTrackPlayer = _player(t)
	_run(p, 3.75)
	assert_true(p.has_window(MotionWindowDef.Kind.DEVICE_REACHABLE))
	_run(p, 1.0)
	assert_false(p.is_playing())
	assert_eq(_finished, 1)
	assert_empty(p.active_windows())
	assert_eq(_entered.size(), 3)
	assert_eq(_exited.size(), 3, "every window that opened closed")
	assert_almost(p.time, 4.0, 0.0001)


func test_looping_track_reopens_windows() -> void:
	var t: MotionTrackDef = _track(true)
	var p: MotionTrackPlayer = _player(t)
	_run(p, 5.25)
	assert_true(p.is_playing())
	assert_eq(_finished, 0)
	assert_almost(p.time, 1.25, 0.001)
	assert_true(p.has_window(MotionWindowDef.Kind.VULNERABLE))
	# VULNERABLE entered twice; DEVICE_REACHABLE closed at the wrap.
	var vulnerable: int = 0
	for w: MotionWindowDef in _entered:
		if w.kind == MotionWindowDef.Kind.VULNERABLE:
			vulnerable += 1
	assert_eq(vulnerable, 2)
	assert_has(_exited, t.windows[2])


func test_stop_closes_windows() -> void:
	var t: MotionTrackDef = _track(false)
	var p: MotionTrackPlayer = _player(t)
	_run(p, 1.75)
	p.stop()
	assert_false(p.is_playing())
	assert_empty(p.active_windows())
	assert_eq(_exited.size(), 2)
	assert_eq(_finished, 0, "a stop is not a finish")


func test_play_from_a_time_opens_its_windows() -> void:
	var t: MotionTrackDef = _track(false)
	var p: MotionTrackPlayer = MotionTrackPlayer.new()
	p.play(t, 1.5)
	assert_true(p.has_window(MotionWindowDef.Kind.VULNERABLE))
	assert_true(p.has_window(MotionWindowDef.Kind.SHAKE_OFF))


func test_root_follows_the_path() -> void:
	var t: MotionTrackDef = _track(false)
	var path: Curve3D = Curve3D.new()
	path.add_point(Vector3(0, 0, 0))
	path.add_point(Vector3(0, 0, -20))
	t.root_path = path
	var p: MotionTrackPlayer = MotionTrackPlayer.new()
	p.origin = Transform3D(Basis.IDENTITY, Vector3(100, 0, 0))
	p.play(t)
	assert_vec_almost(p.root_transform().origin, Vector3(100, 0, 0), 0.01)
	_run(p, 2.0)
	assert_vec_almost(p.root_transform().origin, Vector3(100, 0, -10), 0.05)
	_run(p, 3.0)
	assert_vec_almost(p.root_transform().origin, Vector3(100, 0, -20), 0.01)


func test_no_path_keeps_the_origin() -> void:
	var p: MotionTrackPlayer = MotionTrackPlayer.new()
	p.origin = Transform3D(Basis.IDENTITY, Vector3(1, 2, 3))
	p.play(_track(false))
	_run(p, 1.0)
	assert_vec_almost(p.root_transform().origin, Vector3(1, 2, 3), 0.0001)
