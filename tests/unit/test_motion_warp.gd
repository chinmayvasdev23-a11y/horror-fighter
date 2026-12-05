extends TestCase


func window(max_distance: float = 3.0, stop: float = 1.2, angle: float = 120.0) -> WarpWindow:
	var w: WarpWindow = WarpWindow.new()
	w.start = 0.2
	w.end = 0.45
	w.max_distance = max_distance
	w.stop_distance = stop
	w.switch_off_angle_deg = angle
	return w


func test_inactive_outside_window() -> void:
	var r: Dictionary = MotionWarp.velocity(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -5), window(), 0.1, 0.0)
	assert_false(r["active"])


func test_reaches_stop_distance_in_remaining_time() -> void:
	var r: Dictionary = MotionWarp.velocity(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -3.2), window(), 0.25, 0.0)
	assert_true(r["active"])
	var v: Vector3 = r["velocity"]
	assert_vec_almost(v, Vector3(0, 0, -2.0 / 0.2), 0.0001, "2 m to cover in 0.2 s")


func test_clamped_by_max_distance_and_travelled() -> void:
	var r: Dictionary = MotionWarp.velocity(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -10), window(3.0), 0.25, 1.0)
	var v: Vector3 = r["velocity"]
	assert_almost(v.length(), 2.0 / 0.2, 0.0001, "only 2 m of budget left")


func test_switches_off_behind() -> void:
	var r: Dictionary = MotionWarp.velocity(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, 5), window(), 0.25, 0.0)
	assert_false(r["active"])


func test_no_travel_when_already_close() -> void:
	var r: Dictionary = MotionWarp.velocity(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -1.0), window(), 0.25, 0.0)
	var v: Vector3 = r["velocity"]
	assert_almost(v.length(), 0.0)


func test_lunge_closes_distance_in_simulation() -> void:
	var sim: CombatSimulation = CombatSimulation.new()
	var player: SimFighter = SimFighter.new(&"player", 0, Combatant.new(&"player", PlaceholderMoves.player_stats(), 0))
	var dummy: SimFighter = SimFighter.new(&"dummy", 1, Combatant.new(&"dummy", PlaceholderMoves.dummy_stats(), 1))
	dummy.set_position(Vector3(0, 0, -4.0))
	dummy.face(Vector3(0, 0, 1))
	sim.add(player)
	sim.add(dummy)
	dummy.combatant.start_action(PlaceholderMoves.dummy_thrust())
	dummy.action_direction = dummy.forward()
	for i: int in 27:
		sim.step(1.0 / 60.0)
	# The thrust's warp window (0.2-0.45 s, stop 1.2 m) has closed.
	assert_almost(dummy.distance_to(player), 1.2, 0.15)


func test_repeated_lunge_warps_again() -> void:
	# S3.F1: the warped distance belongs to one run of the action, so the
	# same lunge started again straight away warps its full distance again.
	var sim: CombatSimulation = CombatSimulation.new()
	var player: SimFighter = SimFighter.new(&"player", 0, Combatant.new(&"player", PlaceholderMoves.player_stats(), 0))
	var dummy: SimFighter = SimFighter.new(&"dummy", 1, Combatant.new(&"dummy", PlaceholderMoves.dummy_stats(), 1))
	sim.add(player)
	sim.add(dummy)
	var thrust: ActionDefinition = PlaceholderMoves.dummy_thrust()
	for attempt: int in 2:
		dummy.set_position(Vector3(0, 0, -4.0))
		dummy.face(Vector3(0, 0, 1))
		player.set_position(Vector3.ZERO)
		assert_true(dummy.combatant.start_action(thrust), "attempt %d starts" % attempt)
		dummy.action_direction = dummy.forward()
		for i: int in 27:
			sim.step(1.0 / 60.0)
		assert_almost(dummy.distance_to(player), 1.2, 0.15, "attempt %d closes in" % attempt)
		var guard: int = 0
		while dummy.combatant.executor.is_running() and guard < 600:
			sim.step(1.0 / 60.0)
			guard += 1
		assert_false(dummy.combatant.executor.is_running(), "attempt %d ends" % attempt)


func test_lunge_cancelled_into_itself_warps_again() -> void:
	var sim: CombatSimulation = CombatSimulation.new()
	var player: SimFighter = SimFighter.new(&"player", 0, Combatant.new(&"player", PlaceholderMoves.player_stats(), 0))
	var dummy: SimFighter = SimFighter.new(&"dummy", 1, Combatant.new(&"dummy", PlaceholderMoves.dummy_stats(), 1))
	sim.add(player)
	sim.add(dummy)
	var thrust: ActionDefinition = PlaceholderMoves.dummy_thrust()
	dummy.set_position(Vector3(0, 0, -4.0))
	dummy.face(Vector3(0, 0, 1))
	dummy.combatant.start_action(thrust)
	dummy.action_direction = dummy.forward()
	for i: int in 27:
		sim.step(1.0 / 60.0)
	assert_almost(dummy.distance_to(player), 1.2, 0.15, "first run closes in")
	var run_before: int = dummy.combatant.executor.run_serial
	dummy.set_position(Vector3(0, 0, -4.0))
	dummy.combatant.executor.start(thrust)
	assert_eq(dummy.combatant.executor.run_serial, run_before + 1)
	for i: int in 27:
		sim.step(1.0 / 60.0)
	assert_almost(dummy.distance_to(player), 1.2, 0.15)
