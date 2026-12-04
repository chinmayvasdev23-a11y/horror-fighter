extends TestCase
# Dead blending maths (D-11). One bone unless stated; 60 Hz frames.

const DT: float = 1.0 / 60.0


func run_frames(b: DeadBlend, frames: int, pos_fn: Callable, rot_fn: Callable, start_frame: int = 0) -> Array:
	# Feeds the animation pose from pos_fn/rot_fn(frame) and returns the
	# outputs [Vector3, Quaternion] of the last frame.
	var last: Array = []
	for f: int in range(start_frame, start_frame + frames):
		var pa: Vector3 = pos_fn.call(f)
		var qa: Quaternion = rot_fn.call(f)
		last = b.evaluate(0, pa, qa, Vector3.ONE)
		b.store(0, last[0], last[1], Vector3.ONE)
		b.end_frame(DT)
	return last


func test_passthrough_when_idle() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1)
	var out: Array = b.evaluate(0, Vector3(1, 2, 3), Quaternion.IDENTITY, Vector3.ONE)
	assert_vec_almost(out[0], Vector3(1, 2, 3))


func test_continuity_at_the_cut() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1)
	var moving: Callable = func(f: int) -> Vector3: return Vector3(0.1 * f, 0, 0)
	var still_rot: Callable = func(_f: int) -> Quaternion: return Quaternion.IDENTITY
	var before: Array = run_frames(b, 10, moving, still_rot)
	b.capture()
	var first: Array = b.evaluate(0, Vector3(5, 5, 5), Quaternion(Vector3.UP, 1.0), Vector3.ONE)
	assert_vec_almost(first[0], before[0], 0.0001, "the first frame after a cut equals the last output")
	var q: Quaternion = first[1]
	assert_almost(q.angle_to(Quaternion.IDENTITY), 0.0, 0.0001)


func test_converges_to_the_new_animation() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1)
	b.blend_time = 0.18
	var moving: Callable = func(f: int) -> Vector3: return Vector3(0.1 * f, 0, 0)
	var still_rot: Callable = func(_f: int) -> Quaternion: return Quaternion.IDENTITY
	run_frames(b, 10, moving, still_rot)
	b.capture()
	var target: Callable = func(_f: int) -> Vector3: return Vector3(0, 1, 0)
	var turned: Callable = func(_f: int) -> Quaternion: return Quaternion(Vector3.UP, 1.0)
	run_frames(b, 12, target, turned)
	assert_false(b.active, "blend over after blend_time")
	var out: Array = b.evaluate(0, Vector3(0, 1, 0), Quaternion(Vector3.UP, 1.0), Vector3.ONE)
	assert_vec_almost(out[0], Vector3(0, 1, 0))


func test_extrapolates_captured_velocity() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1, 0.08)
	b.blend_time = 1.0
	var moving: Callable = func(f: int) -> Vector3: return Vector3(0.1 * f, 0, 0)
	var still_rot: Callable = func(_f: int) -> Quaternion: return Quaternion.IDENTITY
	run_frames(b, 10, moving, still_rot)
	b.capture()
	var hold: Callable = func(_f: int) -> Vector3: return Vector3(0.9, 0, 0)
	var out: Array = run_frames(b, 3, hold, still_rot)
	# Velocity was 6 m/s; at t = 2 frames the extrapolation moved forward,
	# so the output is ahead of the captured 0.9 even though the target is 0.9.
	var p: Vector3 = out[0]
	assert_gt(p.x, 0.9)
	assert_lt(p.x, 0.9 + 6.0 * 0.08 / log(2.0) + 0.0001, "never beyond the decayed travel limit")


func test_velocity_is_clamped() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1, 0.2)
	b.max_linear_velocity = 1.0
	b.blend_time = 1.0
	var teleport: Callable = func(f: int) -> Vector3: return Vector3(100.0 * f, 0, 0)
	var still_rot: Callable = func(_f: int) -> Quaternion: return Quaternion.IDENTITY
	var before: Array = run_frames(b, 3, teleport, still_rot)
	b.capture()
	var hold: Callable = func(_f: int) -> Vector3: return before[0]
	var out: Array = run_frames(b, 30, hold, still_rot)
	var p: Vector3 = out[0]
	var start: Vector3 = before[0]
	assert_lt(p.x - start.x, 1.0 * 0.2 / log(2.0) + 0.0001)


func test_back_to_back_cuts_stay_continuous() -> void:
	var b: DeadBlend = DeadBlend.new()
	b.resize(1)
	var moving: Callable = func(f: int) -> Vector3: return Vector3(0.1 * f, 0, 0)
	var still_rot: Callable = func(_f: int) -> Quaternion: return Quaternion.IDENTITY
	run_frames(b, 10, moving, still_rot)
	b.capture()
	var a_target: Callable = func(_f: int) -> Vector3: return Vector3(0, 2, 0)
	var mid: Array = run_frames(b, 4, a_target, still_rot)
	b.capture()
	var first: Array = b.evaluate(0, Vector3(-3, 0, 0), Quaternion.IDENTITY, Vector3.ONE)
	assert_vec_almost(first[0], mid[0], 0.0001, "second cut starts from the blended pose")


func test_rotation_vector_round_trip() -> void:
	var q: Quaternion = Quaternion(Vector3(0, 1, 1).normalized(), 0.7)
	var back: Quaternion = DeadBlend.from_rotation_vector(DeadBlend.rotation_vector(q))
	assert_almost(back.angle_to(q), 0.0, 0.0001)
	assert_vec_almost(DeadBlend.rotation_vector(Quaternion.IDENTITY), Vector3.ZERO)
