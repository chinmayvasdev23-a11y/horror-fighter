extends TestCase


func test_stamina_spend_and_regen_delay() -> void:
	var s: ResourcePool = ResourcePool.new(100.0, 0.6, 45.0)
	assert_true(s.try_spend(30.0))
	assert_almost(s.value, 70.0)
	s.tick(0.5)
	assert_almost(s.value, 70.0, 0.0001, "no regen before the delay")
	s.tick(0.2)
	assert_almost(s.value, 79.0)


func test_overdraw_to_zero_then_refuse() -> void:
	var s: ResourcePool = ResourcePool.new(100.0)
	var emptied: Array = []
	s.emptied.connect(func() -> void: emptied.append(true))
	s.drain(95.0)
	assert_true(s.try_spend(20.0), "something left, so the action is allowed")
	assert_almost(s.value, 0.0)
	assert_eq(emptied.size(), 1)
	assert_false(s.try_spend(5.0))


func test_regen_caps_at_max() -> void:
	var s: ResourcePool = ResourcePool.new(50.0, 0.0, 100.0)
	s.drain(10.0)
	s.tick(1.0)
	assert_almost(s.value, 50.0)


func test_set_max_keeps_ratio() -> void:
	var s: ResourcePool = ResourcePool.new(100.0)
	s.drain(50.0)
	s.set_max(200.0)
	assert_almost(s.value, 100.0)


func test_regain_from_guarded_chip() -> void:
	var h: HealthPool = HealthPool.new(100.0)
	h.damage(30.0, true)
	assert_almost(h.hp, 70.0)
	assert_almost(h.regain, 30.0)
	var won: float = h.on_dealt_damage(20.0)
	assert_almost(won, 12.0, 0.0001, "60% of damage dealt")
	assert_almost(h.hp, 82.0)
	assert_almost(h.regain, 18.0)


func test_regain_expires() -> void:
	var h: HealthPool = HealthPool.new(100.0)
	h.damage(30.0, true)
	h.tick(4.1)
	assert_almost(h.regain, 0.0)
	assert_almost(h.on_dealt_damage(50.0), 0.0)


func test_clean_hit_forfeits_regain() -> void:
	var h: HealthPool = HealthPool.new(100.0)
	h.damage(30.0, true)
	h.damage(10.0, false)
	assert_almost(h.regain, 0.0)
	assert_almost(h.hp, 60.0)


func test_death_and_heal() -> void:
	var h: HealthPool = HealthPool.new(100.0)
	var deaths: Array = []
	h.died.connect(func() -> void: deaths.append(true))
	assert_almost(h.damage(150.0), 100.0, 0.0001, "damage is capped at remaining HP")
	assert_true(h.is_dead())
	assert_eq(deaths.size(), 1)
	assert_almost(h.heal(50.0), 0.0, 0.0001, "the dead cannot heal")


func test_heal_caps() -> void:
	var h: HealthPool = HealthPool.new(100.0)
	h.damage(20.0)
	assert_almost(h.heal(50.0), 20.0)
	assert_almost(h.hp, 100.0)
