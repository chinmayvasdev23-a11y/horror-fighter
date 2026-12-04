extends TestCase


func test_breaks_at_max_and_recovers() -> void:
	var p: Posture = Posture.new(PostureConfig.new())
	assert_false(p.add(50.0))
	assert_true(p.add(60.0))
	assert_true(p.is_broken)
	assert_false(p.add(10.0), "no further breaks while broken")
	p.tick(2.9)
	assert_true(p.is_broken)
	p.tick(0.2)
	assert_false(p.is_broken)
	assert_almost(p.value, 0.0)


func test_player_never_breaks_from_deflect() -> void:
	var p: Posture = Posture.new(PostureConfig.player_default())
	assert_false(p.add(500.0, true))
	assert_false(p.is_broken)
	assert_true(p.add(10.0, false), "guarding can still break it")


func test_decay_waits_for_delay() -> void:
	var cfg: PostureConfig = PostureConfig.new()
	var p: Posture = Posture.new(cfg)
	p.add(50.0)
	p.tick(3.0)
	assert_almost(p.value, 50.0)
	p.tick(3.5)
	assert_almost(p.value, 50.0 - cfg.regen_rate * 3.5)


func test_decay_slows_at_low_hp() -> void:
	var p: Posture = Posture.new(PostureConfig.new())
	assert_almost(p.hp_factor(1.0), 1.0)
	assert_almost(p.hp_factor(0.5), 1.0)
	assert_almost(p.hp_factor(0.25), 0.675)
	assert_almost(p.hp_factor(0.0), 0.35)


func test_immune_during_transition() -> void:
	var p: Posture = Posture.new(PostureConfig.new())
	p.immune = true
	assert_false(p.add(200.0))
	assert_false(p.is_broken)
