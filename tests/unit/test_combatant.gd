extends TestCase


func test_start_action_spends_stamina() -> void:
	var c: Combatant = Combatant.new(&"p", CombatantStats.new())
	var dodge: ActionDefinition = DefenseState.build_dodge_action(c.defense.config)
	assert_true(c.start_action(dodge))
	assert_almost(c.stamina.value, 86.0)


func test_special_needs_meter() -> void:
	var c: Combatant = Combatant.new(&"p", CombatantStats.new())
	var special: ActionDefinition = ActionDefinition.new()
	special.action_id = &"special_opener"
	special.meter_cost = 100.0
	assert_false(c.start_action(special))
	c.meter.add_flat(100.0)
	assert_true(c.start_action(special))
	assert_almost(c.meter.value, 0.0)


func test_frozen_tick_returns_zero() -> void:
	var c: Combatant = Combatant.new(&"p", CombatantStats.new())
	c.clock.freeze(0.1)
	assert_almost(c.tick(1.0 / 60.0), 0.0)


func test_stun_stops_action_and_gates_buffer() -> void:
	var c: Combatant = Combatant.new(&"p", CombatantStats.new())
	c.start_action(DefenseState.build_guard_action())
	c.begin_stun(0.5)
	assert_false(c.executor.is_running())
	assert_false(c.can_act())
	assert_false(c.buffer.push(InputBuffer.Command.LIGHT))
	for i: int in 31:
		c.tick(1.0 / 60.0)
	assert_true(c.can_act())


func test_heal_uses_charges() -> void:
	var stats: CombatantStats = CombatantStats.new()
	stats.heal_charges = 1
	stats.heal_amount = 30.0
	var c: Combatant = Combatant.new(&"p", stats)
	c.health.damage(50.0)
	assert_true(c.use_heal())
	assert_almost(c.health.hp, 80.0)
	assert_false(c.use_heal())


func test_deflect_press_applies_mash_scale() -> void:
	var c: Combatant = Combatant.new(&"p", CombatantStats.new())
	var deflect: ActionDefinition = DefenseState.build_deflect_action(c.defense.config)
	c.start_action(deflect)
	assert_almost(c.executor.deflect_window_scale, 1.0)
	c.tick(0.1)
	c.start_action(deflect)
	assert_lt(c.executor.deflect_window_scale, 1.0)


func test_scaling() -> void:
	var c: Combatant = Combatant.new(&"b", CombatantStats.new())
	c.apply_scaling(2.0, 1.5, 1.2)
	assert_almost(c.health.max_hp, 200.0)
	assert_almost(c.damage_scale, 1.5)
	assert_almost(c.posture.max_value, 120.0)
