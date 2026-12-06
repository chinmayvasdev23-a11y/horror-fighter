extends TestCase
# S3.7c: specials that lock onto a giant's lock point, and specials started
# while climbing, in the headless simulation. The "giant" is the dummy with
# the GIANT mass class, 1.8 m in front of the player.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var player: SimFighter
var dummy: SimFighter
var runner: SpecialRunner
var special: SpecialDefinition
var coord: ClimbCoordinator
var intent: ClimbIntent
var points: Array = []
var events: Array = []


func after_each() -> void:
	if runner != null:
		runner.abort()
	runner = null
	sim = null
	player = null
	dummy = null
	coord = null


func setup() -> void:
	events = []
	points = []
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	var stats: CombatantStats = PlaceholderMoves.dummy_stats()
	stats.mass_class = CombatantStats.MassClass.GIANT
	var dc: Combatant = Combatant.new(&"dummy", stats, 1)
	dummy = SimFighter.new(&"dummy", 1, dc)
	dummy.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	dummy.set_position(Vector3(0.0, 0.0, -1.8))
	dummy.face(Vector3.BACK)
	sim.add(player)
	sim.add(dummy)
	runner = SpecialRunner.new(sim)
	runner.lock_points_of = _points_of
	special = PlaceholderMoves.player_special()
	special.full_sequence = _sequence()
	special.snap_sequence = _sequence()
	special.lock_point_target = true
	runner.register_special(&"player", special)
	runner.lock_started.connect(_on_lock_started)
	runner.lock_ended.connect(_on_lock_ended)
	runner.burst_landed.connect(_on_burst)


func _points_of(victim: SimFighter) -> Array:
	return points if victim == dummy else []


func _on_lock_started(a: StringName, v: StringName, _s: CinematicSequence) -> void:
	events.append(["lock", a, v])


func _on_lock_ended(a: StringName, v: StringName, reason: StringName) -> void:
	events.append(["end", a, v, reason])


func _on_burst(a: StringName, v: StringName, hp: float) -> void:
	events.append(["burst", a, v, hp])


# wait 0.5 s, the whole climax, wait 0.5 s.
func _sequence() -> CinematicSequence:
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = &"full"
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.5
	q.steps.append(w)
	var d: DamageStep = DamageStep.new()
	d.source = SpecialStage.ATTACKER
	d.target = SpecialStage.VICTIM
	d.max_hp_share = 1.0
	q.steps.append(d)
	var w2: WaitStep = WaitStep.new()
	w2.seconds = 0.5
	q.steps.append(w2)
	return q


func _kinds() -> Array:
	var out: Array = []
	for e: Array in events:
		out.append(e[0])
	return out


func run(ticks: int) -> void:
	for i: int in ticks:
		var results: Array[HitResult] = sim.step(TICK)
		if coord != null:
			coord.step(TICK)
		runner.step(results, TICK)


func fire() -> void:
	player.combatant.meter.add_flat(100.0)
	assert_true(player.combatant.start_action(special.opener), "opener starts")


func run_until_lock(limit: int = 60) -> void:
	for i: int in limit:
		run(1)
		if runner.is_locked():
			return


# The opener's hit, made by hand (a climber's sweep geometry is not the point).
func land_opener(at: Vector3) -> void:
	var none: Array[HitResult] = []
	runner.step(none, TICK)
	var r: HitResult = HitResult.new()
	r.outcome = HitResult.Outcome.HIT
	r.attacker_id = &"player"
	r.defender_id = &"dummy"
	r.action_id = special.opener.action_id
	r.point = at
	var results: Array[HitResult] = [r]
	runner.step(results, TICK)


# A climb zone on the giant whose face (+Z) is 1 m in front of the player,
# and the player holding it.
func climb_setup() -> void:
	coord = ClimbCoordinator.new()
	runner.climb = coord
	var z: ClimbZoneDef = ClimbZoneDef.new()
	z.zone_id = &"chest"
	z.half_extents = Vector3(1.0, 2.0, 0.2)
	z.grip_cost = 10.0
	var zones: Array[ClimbZoneDef] = [z]
	coord.add_body(&"dummy", zones, _zone_world, dummy)
	intent = ClimbIntent.new()
	coord.add_climber(player, intent)
	intent.grab = true
	coord.step(TICK)
	assert_eq(coord.climbed_body(&"player"), &"dummy", "the player climbs the giant")


func _zone_world(_zone_id: StringName) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -1.2))


# --- Lock points on the ground ----------------------------------------------------

func test_lock_point_places_the_attacker_and_leaves_the_giant() -> void:
	setup()
	var arm: Vector3 = dummy.position() + Vector3(1.0, 1.0, 0.0)
	points = [{"socket": &"", "position": dummy.position()}, {"socket": &"left_arm", "position": arm}]
	var giant_before: Transform3D = dummy.xform
	fire()
	run_until_lock()
	assert_true(runner.is_locked(), "a lock-point special locks a giant")
	assert_eq(_kinds(), ["lock"])
	assert_true(dummy.xform.is_equal_approx(giant_before), "the giant is not moved")
	var stage: SpecialStage = runner.stage
	assert_eq(stage.lock_point_socket, &"left_arm")
	assert_vec_almost(stage.anchor(SpecialStage.LOCK_POINT).origin, arm, 0.001)
	assert_almost(player.position().y, 0.0, 0.001, "the attacker stays on its floor")
	var flat: Vector3 = Vector3(arm.x - player.position().x, 0.0, arm.z - player.position().z)
	assert_almost(flat.length(), 1.6, 0.001, "pair_offset's length from the lock point")
	assert_gt(player.forward().dot(flat.normalized()), 0.999, "the attacker faces the lock point")
	assert_true(stage.combat_anchor.is_equal_approx(player.xform), "the anchor is the placed attacker")
	assert_true(stage.is_fixed(&"dummy"))
	stage.place_actor(SpecialStage.VICTIM, Transform3D.IDENTITY)
	assert_true(dummy.xform.is_equal_approx(giant_before), "the sequence cannot move a fixed victim")


func test_nearest_lock_point_in_reach_is_taken() -> void:
	setup()
	points = [{"socket": &"head", "position": dummy.position() + Vector3(0.0, 9.0, 0.0)}, {"socket": &"ankle", "position": dummy.position() + Vector3(0.3, 0.4, 0.0)}]
	fire()
	run_until_lock()
	assert_true(runner.is_locked())
	assert_eq(runner.stage.lock_point_socket, &"ankle")


func test_no_lock_point_in_reach_gives_the_burst() -> void:
	setup()
	points = [{"socket": &"head", "position": dummy.position() + Vector3(0.0, 12.0, 0.0)}]
	fire()
	run(60)
	assert_false(runner.is_locked())
	assert_eq(_kinds(), ["burst"])
	assert_almost(events[0][3], 108.0, 0.01, "18% of 600")


func test_no_room_for_the_attacker_gives_the_burst() -> void:
	setup()
	points = [{"socket": &"left_arm", "position": dummy.position() + Vector3(0.0, 1.0, 0.0)}]
	var asked: Array = []
	runner.clearance_check = func(at: Vector3, _radius: float) -> bool:
		asked.append(at)
		return false
	fire()
	run(60)
	assert_eq(asked.size(), 1, "the attacker's spot is checked")
	assert_almost(asked[0].y, 0.0, 0.001)
	assert_false(runner.is_locked())
	assert_eq(_kinds(), ["burst"])
	assert_false(player.combatant.in_cinematic)
	runner.clearance_check = Callable()


func test_without_lock_point_target_a_giant_still_bursts() -> void:
	setup()
	special.lock_point_target = false
	points = [{"socket": &"left_arm", "position": dummy.position() + Vector3(0.0, 1.0, 0.0)}]
	fire()
	run(60)
	assert_eq(_kinds(), ["burst"])


# --- Specials from a climb ----------------------------------------------------------

func test_climber_locks_the_body_it_climbs_and_stays_on_its_zone() -> void:
	setup()
	climb_setup()
	var held: Transform3D = player.xform
	var grip: float = coord.climb_state(&"player").grip_fraction()
	points = [{"socket": &"chest", "position": Vector3(0.0, 1.5, -1.8)}]
	fire()
	land_opener(Vector3(0.0, 1.2, -1.2))
	assert_true(runner.is_locked(), "a lock-point special from the climb locks")
	assert_true(runner.stage.is_fixed(&"player"), "the climber is fixed")
	assert_true(player.xform.is_equal_approx(held), "the climber is not moved")
	runner.stage.place_actor(SpecialStage.ATTACKER, Transform3D.IDENTITY)
	assert_true(player.xform.is_equal_approx(held), "nor can the sequence move it")
	run(30)
	assert_true(runner.is_locked())
	assert_almost(coord.climb_state(&"player").grip_fraction(), grip, 0.0001, "grip holds during the lock")
	run(90)
	assert_false(runner.is_locked())
	assert_eq(events.back()[0], "end")
	assert_eq(coord.climbed_body(&"player"), &"dummy", "back on its zone at the exit")
	assert_false(coord.is_falling(&"player"))


func test_release_climb_lets_go_at_the_exit() -> void:
	setup()
	climb_setup()
	special.release_climb = true
	points = [{"socket": &"chest", "position": Vector3(0.0, 1.5, -1.8)}]
	fire()
	land_opener(Vector3(0.0, 1.2, -1.2))
	assert_true(runner.is_locked())
	runner.abort()
	assert_false(runner.is_locked())
	assert_eq(coord.climbed_body(&"player"), &"", "the climber let go")
	assert_true(coord.is_falling(&"player"))


func test_other_special_from_a_climb_is_a_burst() -> void:
	setup()
	climb_setup()
	special.lock_point_target = false
	fire()
	land_opener(Vector3(0.0, 1.2, -1.2))
	assert_false(runner.is_locked())
	assert_eq(_kinds(), ["burst"])
	assert_eq(coord.climbed_body(&"player"), &"dummy")


func test_a_climbing_victim_counts_as_airborne() -> void:
	setup()
	climb_setup()
	assert_eq(runner.bypass_flags(player), SpecialDefinition.BYPASS_AIRBORNE)
	assert_eq(runner.bypass_flags(dummy), SpecialDefinition.BYPASS_GIANT)


func test_climber_is_not_shaken_during_a_lock() -> void:
	setup()
	climb_setup()
	points = [{"socket": &"chest", "position": Vector3(0.0, 1.5, -1.8)}]
	fire()
	land_opener(Vector3(0.0, 1.2, -1.2))
	assert_true(runner.is_locked())
	coord.shake_body(&"dummy", 1000.0)
	assert_eq(coord.climbed_body(&"player"), &"dummy", "a shake-off cannot throw a locked climber")
