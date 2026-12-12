extends TestCase
# S5.7: the walk along the path, the look limits and the gaze timer.

const STEP: float = 1.0 / 60.0


func test_a_travel_never_goes_over_the_asked_speed() -> void:
	var motion: RailMotion = RailMotion.new()
	var seconds: float = motion.start(&"a", 4.0, 2.0)
	assert_almost(seconds, 3.0, 0.0001, "smoothstep peaks at 1.5 times the average")
	var fastest: float = 0.0
	var before: float = motion.distance
	var steps: int = 0
	while motion.is_moving() and steps < 600:
		motion.advance(STEP)
		fastest = maxf(fastest, (motion.distance - before) / STEP)
		before = motion.distance
		steps += 1
	assert_between(fastest, 1.9, 2.001)
	assert_almost(motion.distance, 4.0, 0.0001)
	assert_almost(motion.fraction(), 1.0)


func test_arriving_only_ends_the_current_travel() -> void:
	var motion: RailMotion = RailMotion.new()
	motion.start(&"first", 2.0, 1.0)
	motion.start(&"second", 5.0, 1.0)
	motion.arrive(&"first")
	assert_true(motion.is_moving(), "an earlier travel does not end a later one")
	motion.arrive(&"second")
	assert_false(motion.is_moving())
	assert_almost(motion.distance, 5.0)
	assert_almost(motion.start(&"same", 5.0, 1.0), 0.0, 0.0001, "already there")


func test_the_heading_follows_the_path() -> void:
	var curve: Curve3D = Curve3D.new()
	curve.add_point(Vector3.ZERO)
	curve.add_point(Vector3(0.0, 0.0, -4.0))
	curve.add_point(Vector3(-4.0, 0.0, -4.0))
	assert_almost(RailMotion.heading_at(curve, 2.0), 0.0, 0.01, "-Z is yaw 0")
	assert_almost(RailMotion.heading_at(curve, 6.0), PI / 2.0, 0.01, "-X is a left turn")


func test_the_look_stays_inside_its_limits() -> void:
	var look: RailLook = RailLook.new()
	look.set_limits(30.0, 20.0, 10.0)
	look.add(5.0, 5.0)
	assert_almost(look.yaw, deg_to_rad(30.0))
	assert_almost(look.pitch, deg_to_rad(20.0))
	look.add(-9.0, -9.0)
	assert_almost(look.yaw, deg_to_rad(-30.0))
	assert_almost(look.pitch, deg_to_rad(-10.0))
	look.snap(PI / 2.0)
	assert_vec_almost(look.forward(), Vector3(-1.0, 0.0, 0.0), 0.001)


func test_the_resting_view_turns_at_a_capped_rate_the_short_way() -> void:
	var look: RailLook = RailLook.new()
	look.turn_toward(PI / 2.0, 0.5)
	assert_almost(look.base_yaw, deg_to_rad(RailLook.MAX_TURN_DEG_PER_S) * 0.5, 0.0001)
	look.snap(deg_to_rad(170.0))
	look.turn_toward(deg_to_rad(-170.0), 1.0)
	assert_almost(angle_difference(look.base_yaw, deg_to_rad(-170.0)), 0.0, 0.0001, "20 degrees through the back")


func test_reach_counts_the_limits_and_the_size_of_the_thing() -> void:
	var look: RailLook = RailLook.new()
	look.set_limits(45.0, 30.0, 30.0)
	var eye: Vector3 = Vector3(0.0, 1.6, 0.0)
	assert_true(look.reaches(eye, Vector3(0.0, 1.6, -3.0), 0.3, 0.0))
	assert_false(look.reaches(eye, Vector3(0.0, 1.6, 3.0), 0.3, 0.0), "behind")
	assert_false(look.reaches(eye, Vector3(0.0, 0.0, -0.8), 0.1, 0.0), "too far down")
	assert_true(look.reaches(eye, Vector3(0.0, 1.6, 3.0), 0.3, PI), "ahead once the view rests that way")


func test_the_gaze_picks_the_nearest_thing_in_range() -> void:
	var gaze: GazeTracker = GazeTracker.new()
	var near: RailObjectDef = _object(Vector3(0.0, 0.0, -2.0), 0.3)
	var far: RailObjectDef = _object(Vector3(0.0, 0.0, -4.0), 0.3)
	var objects: Array[RailObjectDef] = [far, near]
	assert_true(gaze.pick(Vector3.ZERO, Vector3.FORWARD, objects) == near)
	near.max_distance = 1.0
	assert_true(gaze.pick(Vector3.ZERO, Vector3.FORWARD, objects) == far)
	assert_true(gaze.pick(Vector3.ZERO, Vector3.BACK, objects) == null, "behind the eye")
	var wall: Callable = func(_eye: Vector3, object: RailObjectDef) -> bool: return object == far
	assert_true(gaze.pick(Vector3.ZERO, Vector3.FORWARD, objects, wall) == null, "near is out of range, far is hidden")


func test_the_gaze_holds_on_to_what_it_has() -> void:
	var gaze: GazeTracker = GazeTracker.new()
	var thing: RailObjectDef = _object(Vector3(0.35, 0.0, -2.0), 0.3)
	var objects: Array[RailObjectDef] = [thing]
	assert_true(gaze.pick(Vector3.ZERO, Vector3.FORWARD, objects) == null, "just outside")
	gaze.target = thing
	assert_true(gaze.pick(Vector3.ZERO, Vector3.FORWARD, objects) == thing, "but not let go of once on it")


func test_dwell_completes_once_and_rearms_after_looking_away() -> void:
	var gaze: GazeTracker = GazeTracker.new()
	var thing: RailObjectDef = _object(Vector3(0.0, 0.0, -2.0), 0.3)
	thing.dwell = 1.0
	assert_true(gaze.update(0.6, thing) == null)
	assert_almost(gaze.fraction(), 0.6)
	gaze.update(0.1, null)
	assert_almost(gaze.fraction(), 0.4, 0.0001, "drains at twice the rate")
	assert_true(gaze.update(0.6, thing) == thing)
	assert_true(gaze.update(5.0, thing) == null, "only once while looked at")
	assert_false(gaze.is_on_target())
	gaze.update(1.0, null)
	assert_true(gaze.update(1.0, thing) == thing, "again after looking away")


func test_selecting_needs_the_gaze_on_the_thing() -> void:
	var gaze: GazeTracker = GazeTracker.new()
	var thing: RailObjectDef = _object(Vector3(0.0, 0.0, -2.0), 0.3)
	assert_true(gaze.confirm() == null)
	gaze.update(0.1, thing)
	gaze.update(0.01, null)
	assert_true(gaze.confirm() == null, "looked away")
	gaze.update(0.1, thing)
	assert_true(gaze.confirm() == thing)
	assert_true(gaze.confirm() == null)


func _object(at: Vector3, radius: float) -> RailObjectDef:
	var object: RailObjectDef = RailObjectDef.new()
	object.position = at
	object.radius = radius
	return object
