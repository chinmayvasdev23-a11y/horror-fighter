extends TestCase
# The goal stack and every goal (S3.2) with a bare boss fighter in the
# headless simulation: no brain of its own beyond the stack under test.

const TICK: float = 1.0 / 60.0


# Ticks a stack from think(), building the context each time as the boss brain
# will. `facts` holds GoalContext properties to set.
class StackBrain:
	extends FighterBrain

	var stack: GoalStack = GoalStack.new()
	var target_id: StringName = &"player"
	var facts: Dictionary = {}
	var status: Goal.Status = Goal.Status.SUCCESS

	func think(fighter: SimFighter, sim: CombatSimulation, _dt: float) -> void:
		var context: GoalContext = GoalContext.new(fighter, sim.get_fighter(target_id))
		for key: Variant in facts.keys():
			var property: String = key
			context.set(property, facts[key])
		status = stack.tick(context)


var sim: CombatSimulation
var player: SimFighter
var boss: SimFighter
var brain: StackBrain


func before_each() -> void:
	setup(5.0)


# The boss at the origin facing the player, `distance` metres along -Z.
func setup(distance: float) -> void:
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, -distance))
	var bc: Combatant = Combatant.new(&"boss", PlaceholderMoves.dummy_stats(), 1)
	boss = SimFighter.new(&"boss", 1, bc)
	boss.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	brain = StackBrain.new()
	boss.brain = brain
	sim.add(player)
	sim.add(boss)


func run(ticks: int) -> Array[HitResult]:
	var out: Array[HitResult] = []
	for i: int in ticks:
		out.append_array(sim.step(TICK))
	return out


# Steps until the stack reports other than RUNNING; returns the steps taken,
# or -1 when it is still running after max_ticks.
func run_until_done(max_ticks: int = 900) -> int:
	for i: int in max_ticks:
		sim.step(TICK)
		if brain.status != Goal.Status.RUNNING:
			return i + 1
	return -1


func gap() -> float:
	return boss.distance_to(player)


func sweep() -> ActionDefinition:
	return PlaceholderMoves.dummy_sweep()


# --- stack ------------------------------------------------------------------

func test_empty_stack_is_neutral() -> void:
	boss.velocity = Vector3.RIGHT
	run(1)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_vec_almost(boss.velocity, Vector3.ZERO)
	assert_null(brain.stack.top())


func test_sequence_runs_in_order_and_hands_over_in_the_same_step() -> void:
	var first: WaitGoal = WaitGoal.new(0.1)
	var second: WaitGoal = WaitGoal.new(0.1)
	brain.stack.push_sequence([first, second])
	assert_eq(brain.stack.size(), 2)
	assert_eq(brain.stack.top(), first)
	run(6)
	assert_eq(brain.stack.top(), first)
	# Step 7 finishes the first wait and starts the second.
	run(1)
	assert_eq(brain.stack.top(), second)
	assert_true(second.started)
	assert_almost(second.elapsed, 0.0)
	assert_eq(run_until_done(), 6)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_true(brain.stack.is_empty())


func test_pushed_goal_interrupts_and_the_one_below_resumes() -> void:
	var below: WaitGoal = WaitGoal.new(0.5)
	brain.stack.push(below)
	run(13)
	assert_almost(below.elapsed, 0.2, 0.001)
	brain.stack.push(RecoverGoal.new(0.5))
	run(30)
	assert_almost(below.elapsed, 0.2, 0.02, "a covered goal does not age")
	assert_eq(brain.stack.size(), 2)
	run_until_done()
	assert_almost(below.elapsed, 0.5, 0.02)
	assert_eq(brain.status, Goal.Status.SUCCESS)


func test_failure_unwinds_everything_to_neutral() -> void:
	setup(30.0)
	brain.stack.push_sequence([ApproachGoal.new(0.0, 2.0, 0.5), AttackGoal.new(sweep())])
	var steps: int = run_until_done()
	assert_eq(brain.status, Goal.Status.FAIL)
	assert_eq(steps, 31, "0.5 s timeout")
	assert_true(brain.stack.is_empty())
	assert_vec_almost(boss.velocity, Vector3.ZERO)
	assert_vec_almost(boss.desired_facing, Vector3.ZERO)
	assert_false(boss.combatant.executor.is_running())


func test_stagger_unwinds_the_stack() -> void:
	brain.stack.push_sequence([WaitGoal.new(2.0), WaitGoal.new(2.0)])
	run(5)
	boss.combatant.begin_stun(0.5)
	run(1)
	assert_eq(brain.status, Goal.Status.FAIL)
	assert_true(brain.stack.is_empty())


func test_hit_stop_does_not_use_up_goal_time() -> void:
	var goal: WaitGoal = WaitGoal.new(0.5)
	brain.stack.push(goal)
	run(7)
	var before: float = goal.elapsed
	boss.combatant.clock.freeze(0.2)
	run(12)
	assert_almost(goal.elapsed, before, 0.02)
	var steps: int = run_until_done()
	assert_between(float(steps), 23.0, 26.0)


func test_stack_leaves_no_reference_cycle() -> void:
	brain.stack.push_sequence([ApproachGoal.new(0.0, 2.0), AttackGoal.new(sweep())])
	run(10)
	var fighter_ref: WeakRef = weakref(boss)
	var brain_ref: WeakRef = weakref(brain)
	sim = null
	boss = null
	brain = null
	assert_null(fighter_ref.get_ref())
	assert_null(brain_ref.get_ref())


# --- approach, reposition, strafe -------------------------------------------

func test_approach_walks_into_the_band() -> void:
	setup(6.0)
	brain.facts = {"walk_speed": 3.0}
	brain.stack.push(ApproachGoal.new(1.0, 2.5))
	var steps: int = run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_between(gap(), 2.4, 2.5001)
	# 3.5 m at 3 m/s is 70 steps.
	assert_between(float(steps), 70.0, 73.0)
	assert_vec_almost(boss.velocity, Vector3.ZERO)


func test_approach_backs_off_when_too_close() -> void:
	setup(1.0)
	brain.stack.push(ApproachGoal.new(2.0, 3.0))
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_between(gap(), 1.9999, 2.1)


func test_approach_turns_to_the_target_and_fails_without_one() -> void:
	player.set_position(Vector3(6.0, 0.0, 0.0))
	brain.stack.push(ApproachGoal.new(0.0, 2.0))
	run(30)
	assert_vec_almost(boss.forward(), Vector3.RIGHT, 0.01)
	player.combatant.health.damage(100000.0)
	run(1)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_reposition_backs_away_while_facing() -> void:
	setup(2.0)
	brain.stack.push(RepositionGoal.new(4.0))
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_between(gap(), 3.999, 4.1)
	assert_vec_almost(boss.forward(), Vector3.FORWARD, 0.01)


func test_reposition_times_out_when_cornered() -> void:
	setup(2.0)
	# A mover that never moves stands in for a wall.
	boss.mover = func(_f: SimFighter, _v: Vector3, _s: float, _r: float) -> void: pass
	brain.stack.push(RepositionGoal.new(4.0, 1.0))
	assert_eq(run_until_done(), 61)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_strafe_circles_for_its_duration() -> void:
	setup(4.0)
	brain.stack.push(StrafeGoal.new(1.0, StrafeGoal.StrafeSide.LEFT))
	var steps: int = run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_eq(steps, 61)
	assert_lt(boss.position().x, -1.3, "the boss's left is -X when it faces -Z")
	assert_almost(gap(), 4.0, 0.05)
	assert_almost(boss.forward().dot(boss.direction_to(player)), 1.0, 0.001)


func test_strafe_right_goes_the_other_way() -> void:
	setup(4.0)
	brain.stack.push(StrafeGoal.new(0.5, StrafeGoal.StrafeSide.RIGHT))
	run_until_done()
	assert_gt(boss.position().x, 0.6)


# --- wait, recover ----------------------------------------------------------

func test_wait_holds_position_and_watches() -> void:
	player.set_position(Vector3(5.0, 0.0, 0.0))
	brain.stack.push(WaitGoal.new(0.5))
	var steps: int = run_until_done()
	assert_eq(steps, 31)
	assert_vec_almost(boss.position(), Vector3.ZERO)
	assert_vec_almost(boss.forward(), Vector3.RIGHT, 0.01)


func test_recover_neither_moves_nor_turns() -> void:
	player.set_position(Vector3(5.0, 0.0, 0.0))
	brain.stack.push(RecoverGoal.new(0.5))
	var steps: int = run_until_done()
	assert_eq(steps, 31)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_vec_almost(boss.position(), Vector3.ZERO)
	assert_vec_almost(boss.forward(), Vector3.FORWARD)


# --- attack -----------------------------------------------------------------

func test_attack_performs_the_move_and_ends_with_it() -> void:
	setup(1.8)
	var goal: AttackGoal = AttackGoal.new(sweep())
	brain.stack.push(goal)
	run(1)
	assert_true(goal.performed)
	assert_eq(boss.combatant.executor.current_id(), sweep().action_id)
	assert_eq(boss.warp_target_id, &"player")
	var hits: Array[HitResult] = run(120)
	assert_eq(hits.size(), 1)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_false(boss.combatant.executor.is_running())
	assert_true(brain.stack.is_empty())


func test_attack_does_not_snap_around() -> void:
	player.set_position(Vector3(0.0, 0.0, 2.0))
	var move: ActionDefinition = ActionDefinition.new()
	move.action_id = &"flourish"
	move.total_duration = 0.4
	brain.stack.push(AttackGoal.new(move))
	run(5)
	assert_vec_almost(boss.forward(), Vector3.FORWARD, 0.01)


func test_attack_waits_for_the_body_and_counts_a_chained_follow_up() -> void:
	setup(1.8)
	boss.combatant.start_action(PlaceholderMoves.dummy_slam())
	var goal: AttackGoal = AttackGoal.new(sweep())
	brain.stack.push(goal)
	run(5)
	assert_false(goal.performed)
	for i: int in 600:
		run(1)
		if goal.performed:
			break
	assert_true(goal.performed)
	# A branch chains another move: still the same attack.
	boss.combatant.start_action(PlaceholderMoves.dummy_thrust())
	run(2)
	assert_eq(brain.stack.top(), goal)
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_false(boss.combatant.executor.is_running())


func test_attack_fails_when_it_cannot_be_paid_for() -> void:
	var move: ActionDefinition = sweep()
	move.meter_cost = 100.0
	brain.stack.push(AttackGoal.new(move))
	run(1)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_attack_without_a_move_fails() -> void:
	brain.stack.push(AttackGoal.new(null))
	run(1)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_approach_then_attack_then_recover() -> void:
	setup(6.0)
	brain.facts = {"walk_speed": 3.0}
	brain.stack.push_sequence([ApproachGoal.new(0.0, 2.0), AttackGoal.new(sweep()), RecoverGoal.new(0.3)])
	var hits: Array[HitResult] = run(300)
	assert_eq(hits.size(), 1)
	assert_true(brain.stack.is_empty())
	assert_eq(brain.status, Goal.Status.SUCCESS)


# --- contest device ---------------------------------------------------------

func test_contest_walks_to_the_player_at_the_device_and_strikes() -> void:
	setup(6.0)
	brain.facts = {"device_id": &"sword", "device_position": Vector3(0.0, 0.0, -6.5), "walk_speed": 3.0}
	var goal: ContestDeviceGoal = ContestDeviceGoal.new(&"sword", sweep(), 2.0)
	brain.stack.push(goal)
	var hits: Array[HitResult] = run(300)
	assert_true(goal.performed)
	assert_eq(hits.size(), 1)
	assert_eq(brain.status, Goal.Status.SUCCESS)


func test_contest_can_go_for_the_device_itself() -> void:
	brain.facts = {"device_id": &"ballista", "device_position": Vector3(4.0, 0.0, 0.0), "walk_speed": 3.0}
	var goal: ContestDeviceGoal = ContestDeviceGoal.new(&"ballista", sweep(), 2.0, ContestDeviceGoal.Aim.DEVICE)
	brain.stack.push(goal)
	for i: int in 300:
		run(1)
		if goal.performed:
			break
	assert_true(goal.performed)
	assert_between(boss.position().x, 1.9, 2.1)
	assert_gt(boss.forward().dot(Vector3.RIGHT), 0.95)
	assert_eq(boss.warp_target_id, Goal.NO_WARP_TARGET)


func test_contest_turns_before_striking() -> void:
	player.set_position(Vector3(0.0, 0.0, 1.5))
	brain.facts = {"device_id": &"sword"}
	var goal: ContestDeviceGoal = ContestDeviceGoal.new(&"sword", sweep(), 2.0)
	brain.stack.push(goal)
	run(1)
	assert_false(goal.performed)
	run(20)
	assert_true(goal.performed)
	assert_gt(boss.forward().dot(Vector3.BACK), 0.95)


func test_contest_succeeds_when_the_player_lets_go_first() -> void:
	brain.facts = {"device_id": &"sword"}
	var goal: ContestDeviceGoal = ContestDeviceGoal.new(&"sword", sweep(), 2.0)
	brain.stack.push(goal)
	run(10)
	brain.facts = {}
	run(1)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_false(goal.performed)


func test_contest_times_out_when_it_cannot_get_there() -> void:
	setup(40.0)
	brain.facts = {"device_id": &"sword"}
	brain.stack.push(ContestDeviceGoal.new(&"sword", sweep(), 2.0, ContestDeviceGoal.Aim.PLAYER, 1.0))
	assert_eq(run_until_done(), 61)
	assert_eq(brain.status, Goal.Status.FAIL)


# --- shake off --------------------------------------------------------------

func test_shake_off_succeeds_when_the_player_falls() -> void:
	brain.facts = {"player_climbing": true}
	var goal: ShakeOffGoal = ShakeOffGoal.new(sweep())
	brain.stack.push(goal)
	player.set_position(Vector3(5.0, 0.0, 0.0))
	run(10)
	assert_eq(goal.attempts, 1)
	assert_eq(boss.warp_target_id, Goal.NO_WARP_TARGET)
	assert_vec_almost(boss.forward(), Vector3.FORWARD, 0.001, "no turning with the player on its back")
	brain.facts = {}
	run(1)
	assert_eq(brain.status, Goal.Status.RUNNING, "the move finishes first")
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_false(boss.combatant.executor.is_running())


func test_shake_off_retries_then_fails_while_the_player_holds_on() -> void:
	brain.facts = {"player_climbing": true}
	var goal: ShakeOffGoal = ShakeOffGoal.new(sweep(), 2)
	brain.stack.push(goal)
	run_until_done()
	assert_eq(goal.attempts, 2)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_shake_off_does_nothing_when_nobody_climbs() -> void:
	var goal: ShakeOffGoal = ShakeOffGoal.new(sweep())
	brain.stack.push(goal)
	run(1)
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_eq(goal.attempts, 0)


# --- hover ------------------------------------------------------------------

func test_hover_rises_into_the_band_and_stays() -> void:
	brain.stack.push(HoverGoal.new(2.0, 2.5))
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_true(boss.hovering)
	assert_between(boss.position().y, 1.999, 2.1)
	var height: float = boss.position().y
	run(60)
	assert_almost(boss.position().y, height, 0.0001, "no gravity, no drift")


func test_hover_sinks_into_the_band_above_the_floor_height() -> void:
	boss.set_position(Vector3(0.0, 8.0, 0.0))
	brain.facts = {"floor_height": 2.0, "hover_speed": 3.0}
	brain.stack.push(HoverGoal.new(1.0, 1.5))
	run_until_done()
	assert_eq(brain.status, Goal.Status.SUCCESS)
	assert_between(boss.position().y, 3.4, 3.5001)


func test_hover_holds_for_the_asked_time() -> void:
	boss.set_position(Vector3(0.0, 1.5, 0.0))
	brain.stack.push(HoverGoal.new(1.0, 2.0, 0.5))
	assert_between(float(run_until_done()), 31.0, 32.0)
	assert_eq(brain.status, Goal.Status.SUCCESS)


func test_hover_times_out_when_it_cannot_reach_the_band() -> void:
	brain.stack.push(HoverGoal.new(50.0, 51.0, 0.0, 1.0))
	run_until_done(300)
	assert_eq(brain.status, Goal.Status.FAIL)


func test_walking_goals_keep_a_hovering_boss_at_its_height() -> void:
	setup(6.0)
	boss.hovering = true
	boss.set_position(Vector3(0.0, 2.0, 0.0))
	brain.stack.push(ApproachGoal.new(0.0, 2.0))
	run_until_done()
	assert_almost(boss.position().y, 2.0)
	assert_lt(gap(), 2.001)
