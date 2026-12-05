extends TestCase
# S3.13b: climbing in the combat step. A kinematic "colossus" body with two
# linked climb zones, moved by hand; the player is driven by scripted intents.
# Times are in ticks of 1/60 s.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var coord: ClimbCoordinator
var player: SimFighter
var brain: PlayerBrain
var colossus: SimFighter
var boss_brain: BossBrain
var back: ClimbZoneDef
var head: ClimbZoneDef
var detaches: Array = []


func before_each() -> void:
	detaches = []
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), pc.defense.config)
	player.brain = brain
	# The player stands 2 m in front of the colossus (+Z), facing it.
	player.set_position(Vector3(0.0, 0.0, 2.0))
	player.face(Vector3(0.0, 0.0, -1.0))
	var cc: Combatant = Combatant.new(&"colossus", PlaceholderMoves.dummy_stats(), 1)
	colossus = SimFighter.new(&"colossus", 1, cc)
	colossus.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	sim.add(player)
	sim.add(colossus)
	# Back: a 3 x 4 m face 1.3 m in front of the body centre, from the floor up.
	back = ClimbZoneDef.new()
	back.zone_id = &"back"
	back.bone = &"spine"
	back.offset = Vector3(0.0, 2.0, 1.0)
	back.half_extents = Vector3(1.5, 2.0, 0.3)
	back.grip_cost = 10.0
	back.connects = PackedStringArray(["head"])
	# Head: a rest spot above the back.
	head = ClimbZoneDef.new()
	head.zone_id = &"head"
	head.bone = &"head"
	head.offset = Vector3(0.0, 6.0, 0.5)
	head.half_extents = Vector3(1.0, 1.0, 0.3)
	head.grip_cost = 10.0
	head.rest_spot = true
	boss_brain = BossBrain.new(BossDefinition.new(), DeterministicRng.new(7))
	coord = ClimbCoordinator.new()
	var zones: Array[ClimbZoneDef] = [back, head]
	coord.add_body(&"colossus", zones, _zone_world, colossus, boss_brain)
	coord.add_climber(player, brain.climb)
	coord.detached.connect(_on_detached)


func after_each() -> void:
	coord = null
	boss_brain = null
	sim = null


func _zone_world(zone_id: StringName) -> Transform3D:
	var z: ClimbZoneDef = back if zone_id == &"back" else head
	return colossus.xform * z.local_transform()


func _on_detached(_climber: StringName, _owner: StringName, reason: ClimbCoordinator.DetachReason) -> void:
	detaches.append(reason)


func run(ticks: int, presses: Array = [], move: Vector2 = Vector2.ZERO) -> void:
	brain.intent.move = move
	for t: int in ticks:
		if t == 0:
			for action: Variant in presses:
				brain.intent.press(StringName(str(action)))
		sim.step(TICK)
		coord.step(TICK)


func grab() -> void:
	run(1, [InputActions.INTERACT])


func test_grab_in_reach_attaches_and_out_of_reach_does_not() -> void:
	player.set_position(Vector3(0.0, 0.0, 4.0))
	grab()
	assert_false(brain.climb.climbing, "2.7 m from the face is out of reach")
	assert_false(boss_brain.player_climbing)
	player.set_position(Vector3(0.0, 0.0, 2.0))
	grab()
	assert_true(brain.climb.climbing, "0.7 m from the face")
	assert_eq(coord.climbed_body(&"player"), &"colossus")
	assert_true(boss_brain.player_climbing, "the boss brain sees the climber")
	# On the face, at the nearest point (the bottom edge), facing into it.
	assert_vec_almost(player.position(), Vector3(0.0, 0.0, 1.3), 0.0001)
	assert_vec_almost(-player.xform.basis.z, Vector3(0.0, 0.0, -1.0), 0.0001)


func test_the_climber_rides_a_moving_turning_body() -> void:
	grab()
	run(30, [], Vector2(0.5, 1.0))
	var state: ClimbState = coord.climb_state(&"player")
	var local_before: Vector2 = state.local
	assert_gt(local_before.y, -2.0, "climbed up")
	assert_gt(local_before.x, 0.0, "and sideways")
	# The body turns and walks; the climber stays at the same spot of the zone.
	for t: int in 60:
		colossus.xform = Transform3D(Basis(Vector3.UP, 0.02 * float(t + 1)) * Basis(Vector3.RIGHT, 0.004 * float(t + 1)), Vector3(0.05 * float(t + 1), 0.0, -0.03 * float(t + 1)))
		run(1)
	assert_true(brain.climb.climbing)
	var expected: Vector3 = _zone_world(&"back") * Vector3(state.local.x, state.local.y, back.half_extents.z)
	assert_vec_almost(player.position(), expected, 0.0001, "placed from the zone's current transform")
	assert_almost(state.local.x, local_before.x, 0.0001, "still: no drift on the face")
	assert_almost(state.local.y, local_before.y, 0.0001)


func test_ground_moves_do_not_start_while_climbing() -> void:
	grab()
	run(10, [InputActions.DODGE, InputActions.HEAL, InputActions.SPECIAL, InputActions.GUARD])
	assert_false(player.combatant.executor.is_running(), "no ground action on the wall")
	assert_true(brain.climb.climbing)


func test_grip_runs_out_and_the_climber_falls_to_the_floor() -> void:
	back.grip_cost = 50.0
	grab()
	run(60, [], Vector2(0.0, 1.0))
	var height: float = player.position().y
	assert_gt(height, 1.0, "climbed before tiring")
	run(90)
	assert_false(brain.climb.climbing, "grip gone")
	assert_eq(detaches, [ClimbCoordinator.DetachReason.FELL_STAMINA])
	assert_false(boss_brain.player_climbing)
	assert_almost(player.position().y, 0.0, 0.0001, "landed on the floor")
	assert_false(coord.is_falling(&"player"))
	assert_vec_almost(player.xform.basis.y, Vector3.UP, 0.0001, "upright again")
	# Walking works again.
	var x: float = player.position().x
	run(20, [], Vector2(1.0, 0.0))
	assert_gt(player.position().x, x + 0.5, "the player walks after the fall")


# Review of S3.13b: grip used to stay at 0 after a fall, so the player could
# never climb again in that fight.
func test_grip_comes_back_on_the_ground_not_in_the_air() -> void:
	back.grip_cost = 50.0
	grab()
	run(60, [], Vector2(0.0, 1.0))
	run(90)
	assert_eq(detaches, [ClimbCoordinator.DetachReason.FELL_STAMINA])
	assert_almost(player.position().y, 0.0, 0.0001, "landed")
	var state: ClimbState = coord.climb_state(&"player")
	assert_lt(state.grip_fraction(), 0.6, "some grip back since landing, not all")
	run(180)
	assert_almost(state.grip_fraction(), 1.0, 0.0001, "full again after standing a while")
	assert_almost(brain.climb.grip_fraction, 1.0, 0.0001, "published")
	player.set_position(Vector3(0.0, 0.0, 2.0))
	grab()
	run(30, [], Vector2(0.0, 1.0))
	assert_true(brain.climb.climbing, "climbs again")
	# Thrown from high up: no grab and no grip back while falling.
	run(30, [], Vector2(0.0, 1.0))
	var thrown: MotionWindowDef = MotionWindowDef.new()
	thrown.kind = MotionWindowDef.Kind.SHAKE_OFF
	thrown.shake_strength = 5.0
	boss_brain.track_window.emit(thrown, true)
	assert_false(brain.climb.climbing)
	assert_almost(state.grip, 0.0, 0.0001)
	grab()
	assert_true(coord.is_falling(&"player"))
	assert_false(brain.climb.climbing, "no grab in the air")
	assert_almost(state.grip, 0.0, 0.0001, "no grip back in the air")


func test_a_shake_window_throws_a_weak_grip_and_costs_a_strong_one() -> void:
	grab()
	var weak: MotionWindowDef = MotionWindowDef.new()
	weak.kind = MotionWindowDef.Kind.SHAKE_OFF
	weak.shake_strength = 1.0
	boss_brain.track_window.emit(weak, true)
	assert_true(brain.climb.climbing, "a weak shake costs grip")
	assert_almost(coord.climb_state(&"player").grip, 70.0, 0.0001)
	boss_brain.track_window.emit(weak, false)
	assert_true(brain.climb.climbing, "leaving the window does nothing")
	var strong: MotionWindowDef = MotionWindowDef.new()
	strong.kind = MotionWindowDef.Kind.SHAKE_OFF
	strong.shake_strength = 3.0
	boss_brain.track_window.emit(strong, true)
	assert_false(brain.climb.climbing, "thrown")
	assert_eq(detaches, [ClimbCoordinator.DetachReason.SHAKEN_OFF])
	run(1)
	assert_false(boss_brain.player_climbing)
	var attack: MotionWindowDef = MotionWindowDef.new()
	attack.kind = MotionWindowDef.Kind.ATTACK
	boss_brain.track_window.emit(attack, true)
	assert_eq(detaches.size(), 1, "other windows do not shake")


func test_jump_to_a_linked_zone_and_rest_there() -> void:
	grab()
	run(160, [], Vector2(0.0, 1.0))
	assert_almost(coord.climb_state(&"player").local.y, 2.0, 0.0001, "top of the back")
	var grip: float = coord.climb_state(&"player").grip
	run(1, [InputActions.JUMP], Vector2(0.0, 1.0))
	assert_eq(coord.climb_state(&"player").zone, head, "jumped up to the head")
	assert_almost(coord.climb_state(&"player").grip, grip - 10.0, 0.0001, "the jump costs grip")
	assert_almost(player.position().z, 0.8, 0.0001, "on the head's face")
	assert_false(brain.climb_resting, "moving is not resting")
	run(2)
	assert_true(brain.climb.resting, "still on a rest spot")
	assert_true(brain.climb_resting)
	assert_eq(player.combatant.vulnerability_tag, Combatant.VULNERABLE_CLIMB_REST, "published for the boss's fairness gate")
	var g: float = coord.climb_state(&"player").grip
	run(30)
	assert_gt(coord.climb_state(&"player").grip, g, "grip comes back on a rest spot")


func test_jump_needs_a_linked_zone_that_way_and_a_released_stick_lets_go() -> void:
	grab()
	run(1, [InputActions.JUMP], Vector2(0.0, -1.0))
	assert_true(brain.climb.climbing, "no linked zone below: nothing happens")
	assert_eq(coord.climb_state(&"player").zone, back)
	run(1, [InputActions.JUMP])
	assert_false(brain.climb.climbing, "jump with the stick released lets go")
	assert_eq(detaches, [ClimbCoordinator.DetachReason.LET_GO])
	assert_false(brain.climb_resting)


func test_the_body_dying_drops_the_climber() -> void:
	grab()
	run(30, [], Vector2(0.0, 1.0))
	colossus.combatant.health.damage(1000000.0)
	run(1)
	assert_false(brain.climb.climbing)
	assert_eq(detaches, [ClimbCoordinator.DetachReason.BODY_GONE])
	run(90)
	assert_false(coord.is_falling(&"player"), "landed")
	player.set_position(Vector3(0.0, 0.0, 2.0))
	grab()
	assert_false(brain.climb.climbing, "a dead body cannot be climbed")
	coord.remove_body(&"colossus")
	assert_eq(boss_brain.track_window.get_connections().size(), 0, "the brain's signal is released")


func test_a_stab_while_gripping_hits_the_weak_point() -> void:
	var weak: HurtCapsuleDef = HurtCapsuleDef.new()
	weak.region_id = &"weak"
	weak.point_a = Vector3(0.0, 2.5, 0.9)
	weak.point_b = Vector3(0.0, 4.0, 0.9)
	weak.radius = 0.3
	weak.damage_mult = 2.0
	weak.priority = 10
	colossus.hurt_defs.append(weak)
	back.weak_point_region = &"weak"
	var hits: Array[HitResult] = []
	sim.hit_resolved.connect(func(r: HitResult) -> void: hits.append(r))
	assert_true(PlaceholderMoves.player_climb_stab().validate().is_empty(), "the stab is valid data")
	grab()
	run(75, [], Vector2(0.0, 1.0))
	var at: Vector2 = coord.climb_state(&"player").local
	run(1, [InputActions.ATTACK_LIGHT], Vector2(0.0, 1.0))
	assert_eq(player.combatant.executor.action, brain.moveset.climb_stab, "the stab, not a ground light")
	run(40, [], Vector2(0.0, 1.0))
	assert_eq(hits.size(), 1)
	if hits.size() == 1:
		assert_eq(hits[0].region_id, coord.climb_state(&"player").weak_point_region(), "hit the zone's weak point")
		assert_eq(hits[0].defender_id, &"colossus")
	assert_true(brain.climb.climbing, "still holding on")
	assert_almost(coord.climb_state(&"player").local.y, at.y, 0.0001, "no climbing during the stab")
	run(5, [], Vector2(0.0, 1.0))
	assert_gt(coord.climb_state(&"player").local.y, at.y, "climbs again after it")


# S3.9: an arena transit lets the climber go.
func test_drop_lets_go_only_when_climbing() -> void:
	coord.drop(&"player")
	assert_eq(detaches, [])
	grab()
	assert_true(brain.climb.climbing)
	coord.drop(&"player")
	assert_false(brain.climb.climbing)
	assert_eq(detaches, [ClimbCoordinator.DetachReason.LET_GO])
