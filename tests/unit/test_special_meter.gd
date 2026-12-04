extends TestCase
# A4's worked examples (research plan R-A4 §4) are the reference values.

const LIGHT: int = ActionDefinition.Category.LIGHT
const HEAVY: int = ActionDefinition.Category.HEAVY
const DASH: int = ActionDefinition.Category.DASH
const THROW: int = ActionDefinition.Category.THROW
const TOOL: int = ActionDefinition.Category.TOOL


func test_scenario_a_light_spam() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	for i: int in 12:
		m.on_action_landed(LIGHT, false)
	assert_almost(m.value, 18.88, 0.01)


func test_scenario_b_two_move_loop() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	for i: int in 6:
		m.on_action_landed(LIGHT, false)
		m.on_action_landed(HEAVY, false)
	assert_almost(m.value, 48.66, 0.01)


func test_scenario_c_three_move_rotation() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	for i: int in 4:
		m.on_action_landed(LIGHT, false)
		m.on_action_landed(HEAVY, false)
		m.on_action_landed(DASH, false)
	assert_almost(m.value, 76.0, 0.001)
	m.on_action_landed(LIGHT, false)
	m.on_action_landed(HEAVY, false)
	m.on_action_landed(DASH, false)
	m.on_action_landed(LIGHT, false)
	assert_almost(m.value, 100.0, 0.001, "full at hit 16")


func test_scenario_d_variety_and_just_parry() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	for c: int in [LIGHT, HEAVY, DASH, TOOL]:
		m.on_action_landed(c, false)
	assert_almost(m.value, 25.5, 0.001)
	m.on_just_parry()
	assert_almost(m.value, 39.5, 0.001)
	for c: int in [LIGHT, HEAVY, THROW, DASH, TOOL, LIGHT, HEAVY]:
		m.on_action_landed(c, false)
	assert_almost(m.value, 85.0, 0.001)


func test_block_gain_and_staleness() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	assert_almost(m.on_action_landed(LIGHT, true), 1.75)
	assert_almost(m.staleness_of(LIGHT), 0.5)


func test_whiff_and_non_attacks_gain_nothing() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	assert_almost(m.on_whiff(LIGHT), 0.0)
	assert_almost(m.on_action_landed(ActionDefinition.Category.DEFENSIVE, false), 0.0)
	assert_almost(m.value, 0.0)


func test_hurt_gain() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	assert_almost(m.on_hurt(false), 3.0)
	assert_almost(m.on_hurt(true), 0.0)


func test_tiers() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	assert_eq(m.tier_of(LIGHT), SpecialMeter.Tier.FRESH)
	m.on_action_landed(LIGHT, false)
	assert_eq(m.tier_of(LIGHT), SpecialMeter.Tier.STALE)
	m.on_action_landed(LIGHT, false)
	m.on_action_landed(LIGHT, false)
	assert_eq(m.tier_of(LIGHT), SpecialMeter.Tier.SPENT)


func test_staleness_decays_after_grace() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	m.on_action_landed(LIGHT, false)
	m.tick(2.0)
	assert_almost(m.staleness_of(LIGHT), 1.0)
	m.tick(1.0)
	assert_almost(m.staleness_of(LIGHT), 0.85)


func test_overcharge_drains_to_cap() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	m.add_flat(140.0)
	assert_almost(m.value, 130.0)
	m.tick(1.0)
	assert_almost(m.value, 128.0)
	m.tick(30.0)
	assert_almost(m.value, 100.0)


func test_spend_and_refund() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	m.add_flat(100.0)
	assert_true(m.spend(100.0))
	assert_almost(m.value, 0.0)
	assert_false(m.spend(1.0))
	m.refund(50.0)
	assert_almost(m.value, 50.0)


func test_history_keeps_last_four() -> void:
	var m: SpecialMeter = SpecialMeter.new()
	for c: int in [LIGHT, HEAVY, DASH, TOOL, THROW]:
		m.on_action_landed(c, false)
	assert_eq(m.history, [HEAVY, DASH, TOOL, THROW])


func test_boss_mode_is_time_based() -> void:
	var cfg: MeterConfig = MeterConfig.new()
	cfg.time_based = true
	cfg.gain_per_second = 10.0
	var m: SpecialMeter = SpecialMeter.new(cfg)
	m.on_action_landed(LIGHT, false)
	assert_almost(m.value, 0.0)
	m.tick(2.0)
	assert_almost(m.value, 20.0)
