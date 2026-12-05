extends TestCase

# Fairness gates (S3.4): vision cone, line of sight, punish delay, punish
# chance, hidden devices, and what PlayerBrain publishes for them.

const TICK: float = 1.0 / 60.0
const SEED: int = 4711


# Runs the gates from think(), as the boss brain will, and records the result
# of every step.
class WatcherBrain:
	extends FighterBrain

	var gates: Fairness
	var rng: DeterministicRng
	var seen: Array[StringName] = []

	func think(fighter: SimFighter, sim: CombatSimulation, _dt: float) -> void:
		seen.append(gates.update(fighter, sim.get_fighter(&"player"), sim.los_check, rng))


# A line-of-sight check that records its rays and answers `clear`.
class Sight:
	extends RefCounted

	var clear: bool = true
	var rays: Array = []

	func check(from: Vector3, to: Vector3) -> bool:
		rays.append([from, to])
		return clear


var sim: CombatSimulation
var player: SimFighter
var boss: SimFighter
var brain: PlayerBrain


# The boss at the origin facing -Z, the player 4 m in front of it.
func before_each() -> void:
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, -4.0))
	brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), PlaceholderMoves.player_stats().defense_or_default())
	player.brain = brain
	var bc: Combatant = Combatant.new(&"boss", PlaceholderMoves.dummy_stats(), 1)
	boss = SimFighter.new(&"boss", 1, bc)
	boss.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	sim.add(player)
	sim.add(boss)


# Gates that always punish once the other gates pass.
func sure() -> Fairness:
	var config: ReactionConfig = ReactionConfig.new()
	config.punish_base_chance = 1.0
	return Fairness.new(config)


# Exposes the player and lets `seconds` of their clock pass.
func expose(tag: StringName, seconds: float = 0.3, device_id: StringName = &"") -> void:
	var c: Combatant = player.combatant
	c.set_vulnerability(tag, device_id, true)
	c.clock.local_time += seconds


func look(gates: Fairness, los_check: Callable = Callable()) -> StringName:
	return gates.update(boss, player, los_check, DeterministicRng.new(SEED))


func press(action: StringName) -> void:
	brain.intent.press(action)
	brain.intent.hold(action, false)


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)


func device(id: StringName, known: bool) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = id
	d.known_to_boss = known
	return d


func arena_with_devices() -> ArenaDefinition:
	var a: ArenaDefinition = ArenaDefinition.new()
	var list: Array[ArenaDeviceDef] = [device(&"sword", true), device(&"secret", false)]
	a.devices = list
	return a


func point_at(angle_deg: float, distance: float = 4.0) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(angle_deg)) * distance


# --- sight ------------------------------------------------------------------

func test_vision_cone_is_140_degrees_wide() -> void:
	for angle: float in [0.0, 45.0, 69.9, -69.9, 70.0, -70.0]:
		assert_true(Fairness.in_vision_cone(boss, point_at(angle), 140.0), "inside at %.1f" % angle)
	for angle: float in [70.2, -70.2, 120.0, 180.0]:
		assert_false(Fairness.in_vision_cone(boss, point_at(angle), 140.0), "outside at %.1f" % angle)


func test_vision_cone_turns_with_the_boss_and_ignores_height() -> void:
	boss.face(Vector3.BACK)
	assert_false(Fairness.in_vision_cone(boss, point_at(0.0), 140.0))
	assert_true(Fairness.in_vision_cone(boss, point_at(180.0) + Vector3.UP * 20.0, 140.0), "overhead in front")
	assert_true(Fairness.in_vision_cone(boss, Vector3.UP * 3.0, 140.0), "straight above")


func test_vision_cone_follows_a_crawlers_body() -> void:
	# Upside down on a ceiling, still heading -Z.
	boss.xform.basis = Basis(Vector3.FORWARD, PI)
	assert_true(Fairness.in_vision_cone(boss, Vector3(0.5, -3.0, -4.0), 140.0))
	assert_false(Fairness.in_vision_cone(boss, Vector3(0.0, -3.0, 4.0), 140.0))
	# Climbing straight up a wall: its heading is world up.
	boss.xform.basis = Basis(Vector3.RIGHT, PI * 0.5)
	assert_true(Fairness.in_vision_cone(boss, Vector3(0.0, 4.0, 0.5), 140.0))
	assert_false(Fairness.in_vision_cone(boss, Vector3(0.0, -4.0, 0.5), 140.0))


func test_player_behind_the_boss_is_not_punished() -> void:
	var gates: Fairness = sure()
	player.set_position(Vector3(0.0, 0.0, 4.0))
	expose(Combatant.VULNERABLE_HEAL)
	assert_eq(look(gates), &"")
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_HEAL), 0, "an unseen heal does not count")
	boss.face(Vector3.BACK)
	assert_eq(look(gates), Combatant.VULNERABLE_HEAL, "turned around while it is still going")


func test_line_of_sight_runs_from_the_eyes_and_blocks() -> void:
	var gates: Fairness = sure()
	gates.eye_height = 2.5
	gates.target_height = 0.9
	var sight: Sight = Sight.new()
	sight.clear = false
	expose(Combatant.VULNERABLE_HEAL)
	assert_eq(look(gates, sight.check), &"")
	assert_eq(sight.rays.size(), 1)
	var ray: Array = sight.rays[0]
	var from: Vector3 = ray[0]
	var to: Vector3 = ray[1]
	assert_vec_almost(from, Vector3(0.0, 2.5, 0.0))
	assert_vec_almost(to, Vector3(0.0, 0.9, -4.0))
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_HEAL), 0)
	sight.clear = true
	assert_eq(look(gates, sight.check), Combatant.VULNERABLE_HEAL)
	sight.clear = false
	assert_eq(look(gates, sight.check), &"", "stepping behind cover ends the punish")


func test_line_of_sight_can_be_switched_off() -> void:
	var gates: Fairness = sure()
	gates.config.requires_line_of_sight = false
	var sight: Sight = Sight.new()
	sight.clear = false
	expose(Combatant.VULNERABLE_HEAL)
	assert_eq(look(gates, sight.check), Combatant.VULNERABLE_HEAL)
	assert_eq(sight.rays.size(), 0)


# --- delay ------------------------------------------------------------------

func test_punish_delay() -> void:
	var gates: Fairness = sure()
	expose(Combatant.VULNERABLE_HEAL, 0.2)
	assert_eq(look(gates), &"")
	player.combatant.clock.local_time += 0.05
	assert_eq(look(gates), Combatant.VULNERABLE_HEAL)


func test_a_heal_is_seen_a_quarter_second_in() -> void:
	var watcher: WatcherBrain = WatcherBrain.new()
	watcher.gates = sure()
	watcher.rng = DeterministicRng.new(SEED)
	boss.brain = watcher
	press(InputActions.HEAL)
	run(20)
	# The player thinks first, so step 0 starts the heal at age 0.
	assert_eq(watcher.seen[14], &"", "14 steps in")
	assert_eq(watcher.seen[15], Combatant.VULNERABLE_HEAL, "0.25 s in")
	run(80)
	assert_eq(watcher.seen[99], &"", "the heal is over")


func test_hit_stop_holds_back_the_delay() -> void:
	var watcher: WatcherBrain = WatcherBrain.new()
	watcher.gates = sure()
	watcher.rng = DeterministicRng.new(SEED)
	boss.brain = watcher
	press(InputActions.HEAL)
	run(5)
	player.combatant.clock.freeze(0.2)
	run(15)
	assert_eq(watcher.seen[19], &"", "12 of those steps were frozen")
	run(10)
	assert_eq(watcher.seen[29], Combatant.VULNERABLE_HEAL)


# --- chance -----------------------------------------------------------------

func test_punish_chance_rises_with_each_repeat() -> void:
	var config: ReactionConfig = ReactionConfig.new()
	assert_almost(Fairness.punish_chance(config, 0), 0.3)
	assert_almost(Fairness.punish_chance(config, 1), 0.55)
	assert_almost(Fairness.punish_chance(config, 2), 0.8)
	assert_almost(Fairness.punish_chance(config, 3), 1.0)
	assert_almost(Fairness.punish_chance(config, 9), 1.0)


func test_one_roll_per_exposure() -> void:
	var gates: Fairness = Fairness.new()
	var rng: DeterministicRng = DeterministicRng.new(SEED)
	var twin: DeterministicRng = DeterministicRng.new(SEED)
	var expected: StringName = Combatant.VULNERABLE_HEAL if twin.chance(0.3) else &""
	expose(Combatant.VULNERABLE_HEAL)
	for i: int in 30:
		assert_eq(gates.update(boss, player, Callable(), rng), expected, "same answer all exposure long")
	assert_eq(rng.get_state(), twin.get_state(), "drew once")
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_HEAL), 1)


func test_rolls_follow_the_seed_and_the_ramp() -> void:
	var gates: Fairness = Fairness.new()
	var rng: DeterministicRng = DeterministicRng.new(SEED)
	var twin: DeterministicRng = DeterministicRng.new(SEED)
	for i: int in 3:
		expose(Combatant.VULNERABLE_HEAL)
		var passed: bool = twin.chance(0.3 + 0.25 * i)
		assert_eq(gates.update(boss, player, Callable(), rng) != &"", passed, "heal %d" % i)
	expose(Combatant.VULNERABLE_HEAL)
	assert_eq(gates.update(boss, player, Callable(), rng), Combatant.VULNERABLE_HEAL, "certain from the fourth")


func test_a_quarter_to_a_third_of_first_heals_are_punished() -> void:
	var rng: DeterministicRng = DeterministicRng.new(SEED)
	var punished: int = 0
	for i: int in 2000:
		var gates: Fairness = Fairness.new()
		expose(Combatant.VULNERABLE_HEAL)
		if gates.update(boss, player, Callable(), rng) != &"":
			punished += 1
	assert_between(punished / 2000.0, 0.25, 0.35)


func test_repeats_are_counted_per_tag() -> void:
	var gates: Fairness = sure()
	expose(Combatant.VULNERABLE_HEAL)
	look(gates)
	expose(Combatant.VULNERABLE_HEAL)
	look(gates)
	expose(Combatant.VULNERABLE_CAST)
	look(gates)
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_HEAL), 2)
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_CAST), 1)
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_CLIMB_REST), 0)


func test_nothing_to_punish() -> void:
	var gates: Fairness = sure()
	assert_eq(look(gates), &"", "not exposed")
	assert_eq(gates.update(boss, null, Callable(), DeterministicRng.new()), &"", "no player")
	expose(Combatant.VULNERABLE_HEAL)
	player.combatant.health.damage(10000.0)
	assert_eq(look(gates), &"", "dead player")


# --- devices ----------------------------------------------------------------

func test_unknown_device_is_ignored_until_revealed() -> void:
	var gates: Fairness = sure()
	gates.arena = arena_with_devices()
	expose(Combatant.VULNERABLE_DEVICE, 0.3, &"secret")
	assert_eq(look(gates), &"")
	assert_eq(gates.perceived_device(player), &"")
	assert_eq(gates.repeats_of(Combatant.VULNERABLE_DEVICE), 0)
	gates.reveal(&"secret")
	assert_eq(gates.perceived_device(player), &"secret")
	assert_eq(look(gates), Combatant.VULNERABLE_DEVICE)


func test_known_device_is_noticed() -> void:
	var gates: Fairness = sure()
	gates.arena = arena_with_devices()
	expose(Combatant.VULNERABLE_DEVICE, 0.3, &"sword")
	assert_eq(gates.perceived_device(player), &"sword")
	assert_eq(look(gates), Combatant.VULNERABLE_DEVICE)


func test_device_the_arena_does_not_have_is_unknown() -> void:
	var gates: Fairness = sure()
	assert_false(gates.knows_device(&"sword"), "no arena")
	gates.arena = arena_with_devices()
	assert_false(gates.knows_device(&"missing"))
	expose(Combatant.VULNERABLE_DEVICE, 0.3, &"missing")
	assert_eq(look(gates), &"")


# --- what the player publishes ----------------------------------------------

func test_player_publishes_heal_while_healing() -> void:
	var c: Combatant = player.combatant
	run(1)
	assert_eq(c.vulnerability_tag, &"")
	press(InputActions.HEAL)
	run(1)
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_HEAL)
	assert_almost(c.vulnerability_since, TICK, 0.0001, "the clock when the heal started")
	var serial: int = c.vulnerability_serial
	run(60)
	assert_eq(c.vulnerability_serial, serial, "one exposure for one heal")
	run(30)
	assert_eq(c.vulnerability_tag, &"")


func test_a_second_heal_is_a_new_exposure() -> void:
	var c: Combatant = player.combatant
	press(InputActions.HEAL)
	run(1)
	var serial: int = c.vulnerability_serial
	# Press again near the end so the buffered heal starts with no idle step.
	run(73)
	press(InputActions.HEAL)
	run(16)
	assert_eq(c.executor.current_id(), &"player_heal")
	assert_true(c.executor.time < 0.5, "the second heal is the one running")
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_HEAL)
	assert_eq(c.vulnerability_serial, serial + 1)
	assert_gt(c.vulnerability_since, 1.0)


func test_stun_cancel_and_death_end_the_exposure() -> void:
	var c: Combatant = player.combatant
	press(InputActions.HEAL)
	run(10)
	c.begin_stun(0.5)
	run(1)
	assert_eq(c.vulnerability_tag, &"", "stunned")
	run(40)
	press(InputActions.HEAL)
	run(66)
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_HEAL)
	press(InputActions.DODGE)
	run(2)
	assert_eq(c.vulnerability_tag, &"", "dodged out of the recovery")
	run(90)
	press(InputActions.HEAL)
	run(5)
	c.health.damage(10000.0)
	run(1)
	assert_eq(c.vulnerability_tag, &"", "dead")


func test_an_attack_is_not_an_exposure() -> void:
	press(InputActions.ATTACK_HEAVY)
	run(5)
	assert_true(player.combatant.executor.is_running())
	assert_eq(player.combatant.vulnerability_tag, &"")


func test_an_action_tagged_cast_is_published() -> void:
	var spell: ActionDefinition = ActionDefinition.new()
	spell.action_id = &"spell"
	spell.tags = PackedStringArray(["cast"])
	spell.total_duration = 0.5
	player.combatant.start_action(spell)
	run(1)
	assert_eq(player.combatant.vulnerability_tag, Combatant.VULNERABLE_CAST)


func test_player_publishes_device_and_climb_rest() -> void:
	var c: Combatant = player.combatant
	brain.climb_resting = true
	run(1)
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_CLIMB_REST)
	brain.using_device_id = &"sword"
	run(1)
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_DEVICE, "a device comes before resting")
	assert_eq(c.vulnerability_device_id, &"sword")
	press(InputActions.HEAL)
	run(1)
	assert_eq(c.vulnerability_tag, Combatant.VULNERABLE_HEAL, "a heal comes first")
	assert_eq(c.vulnerability_device_id, &"")
	run(90)
	brain.using_device_id = &""
	brain.climb_resting = false
	run(1)
	assert_eq(c.vulnerability_tag, &"")
	assert_eq(c.vulnerability_device_id, &"")
