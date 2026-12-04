extends TestCase
# Two fighters in the headless simulation: a player driven by scripted
# intents and a scripted dummy. Times are in ticks of 1/60 s.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var player: SimFighter
var dummy: SimFighter
var brain: PlayerBrain
var dummy_brain: ScriptedBrain


func setup(distance: float, dummy_moves: Array[ActionDefinition], dummy_delay: float, paused: bool) -> void:
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), pc.defense.config)
	player.brain = brain
	var dc: Combatant = Combatant.new(&"dummy", PlaceholderMoves.dummy_stats(), 1)
	dummy = SimFighter.new(&"dummy", 1, dc)
	dummy.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	dummy.set_position(Vector3(0.0, 0.0, -distance))
	dummy.face(Vector3(0.0, 0.0, 1.0))
	dummy_brain = ScriptedBrain.new(dummy_moves, dummy_delay)
	dummy_brain.paused = paused
	dummy.brain = dummy_brain
	sim.add(player)
	sim.add(dummy)


func run(ticks: int, script: Dictionary = {}) -> Array[HitResult]:
	# script: tick number -> Array of input action names pressed that tick.
	# The special name "hold:<action>" holds an action from that tick on and
	# "release:<action>" releases it; "move:x,y" sets the move stick.
	var all: Array[HitResult] = []
	for t: int in range(1, ticks + 1):
		if script.has(t):
			for entry: String in script[t]:
				if entry.begins_with("hold:"):
					brain.intent.hold(StringName(entry.substr(5)))
				elif entry.begins_with("release:"):
					brain.intent.hold(StringName(entry.substr(8)), false)
				elif entry.begins_with("move:"):
					var parts: PackedStringArray = entry.substr(5).split(",")
					brain.intent.move = Vector2(float(parts[0]), float(parts[1]))
				else:
					brain.intent.press(StringName(entry))
					brain.intent.held.erase(StringName(entry))
		all.append_array(sim.step(TICK))
	return all


func outcomes(results: Array[HitResult]) -> Array:
	var out: Array = []
	for r: HitResult in results:
		out.append("%s>%s:%s" % [r.attacker_id, r.defender_id, r.outcome_name()])
	return out


func sweep_only() -> Array[ActionDefinition]:
	var moves: Array[ActionDefinition] = [PlaceholderMoves.dummy_sweep()]
	return moves


func test_player_light_hits_dummy() -> void:
	setup(1.6, sweep_only(), 0.0, true)
	var results: Array[HitResult] = run(40, {1: ["attack_light"]})
	assert_eq(outcomes(results), ["player>dummy:HIT"])
	assert_almost(dummy.combatant.health.hp, 592.0)
	assert_almost(player.combatant.meter.value, 5.0)


func test_dummy_sweep_hits_idle_player() -> void:
	setup(1.8, sweep_only(), 0.0, false)
	var results: Array[HitResult] = run(60)
	assert_eq(outcomes(results), ["dummy>player:HIT"])
	assert_almost(player.combatant.health.hp, 88.0)


func test_well_timed_deflect() -> void:
	setup(1.8, sweep_only(), 0.0, false)
	var results: Array[HitResult] = run(60, {28: ["guard"]})
	assert_eq(outcomes(results), ["dummy>player:DEFLECTED"])
	assert_almost(player.combatant.health.hp, 100.0)
	assert_almost(dummy.combatant.posture.value, 22.5)
	assert_almost(player.combatant.meter.value, 14.0)


func test_held_guard_blocks() -> void:
	setup(1.8, sweep_only(), 0.0, false)
	var results: Array[HitResult] = run(60, {10: ["guard", "hold:guard"]})
	assert_eq(outcomes(results), ["dummy>player:GUARDED"])
	assert_almost(player.combatant.health.hp, 100.0 - 12.0 * 0.2)


func test_perfect_dodge() -> void:
	setup(1.8, sweep_only(), 0.0, false)
	var results: Array[HitResult] = run(60, {31: ["move:1,0", "dodge"]})
	assert_eq(outcomes(results), ["dummy>player:PERFECT_EVADE"])
	assert_true(dummy.combatant.clock.is_slowed() or dummy.combatant.clock.local_time < sim.time, "the attacker was slowed")


func test_light_chain() -> void:
	setup(6.0, sweep_only(), 0.0, true)
	run(1, {1: ["attack_light"]})
	assert_eq(player.combatant.executor.current_id(), &"player_light_1")
	run(19, {19: ["attack_light"]})
	assert_eq(player.combatant.executor.current_id(), &"player_light_2")
	run(20, {20: ["attack_light"]})
	assert_eq(player.combatant.executor.current_id(), &"player_light_3")
	assert_eq(brain.combo_index(), 2)


func test_buffered_dodge_waits_for_cancel_window() -> void:
	setup(6.0, sweep_only(), 0.0, true)
	run(1, {1: ["attack_light"]})
	run(9, {9: ["dodge"]})
	assert_eq(player.combatant.executor.current_id(), &"player_light_1", "cancel window not open yet")
	run(8)
	assert_eq(player.combatant.executor.current_id(), &"dodge", "buffered dodge fired when the window opened")


func test_heal_applies_mid_action() -> void:
	setup(6.0, sweep_only(), 0.0, true)
	player.combatant.health.damage(50.0)
	run(30, {1: ["heal"]})
	assert_almost(player.combatant.health.hp, 50.0, 0.0001, "not yet at 0.5 s")
	run(30)
	assert_almost(player.combatant.health.hp, 85.0)
	assert_eq(player.combatant.heal_charges, 2)


func test_kinematic_push_apart() -> void:
	setup(0.2, sweep_only(), 0.0, true)
	run(1)
	assert_true(player.distance_to(dummy) >= 0.8 - 0.0001)


func test_determinism() -> void:
	var script: Dictionary = {5: ["attack_light"], 28: ["guard"], 70: ["move:1,0", "dodge"], 100: ["attack_heavy"]}
	var moves: Array[ActionDefinition] = PlaceholderMoves.dummy_moves()
	setup(1.8, moves, 0.0, false)
	var first: Array = outcomes(run(600, script))
	var first_hp: float = player.combatant.health.hp
	var moves2: Array[ActionDefinition] = PlaceholderMoves.dummy_moves()
	setup(1.8, moves2, 0.0, false)
	var second: Array = outcomes(run(600, script))
	assert_not_empty(first)
	assert_eq(second, first)
	assert_almost(player.combatant.health.hp, first_hp)
