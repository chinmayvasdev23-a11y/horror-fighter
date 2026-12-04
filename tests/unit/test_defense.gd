extends TestCase


func test_mash_decay_and_reset() -> void:
	var d: DefenseState = DefenseState.new()
	assert_almost(d.on_deflect_pressed(0.0), 0.18)
	assert_almost(d.on_deflect_pressed(0.3), 0.18 - 0.08 / 3.0)
	assert_almost(d.on_deflect_pressed(0.6), 0.18 - 0.16 / 3.0)
	assert_almost(d.on_deflect_pressed(0.9), 0.10)
	assert_almost(d.on_deflect_pressed(1.2), 0.10, 0.0001, "floor")
	d.on_deflect_success()
	assert_almost(d.on_deflect_pressed(1.3), 0.18, 0.0001, "success resets")
	d.on_deflect_pressed(1.5)
	assert_almost(d.on_deflect_pressed(2.5), 0.18, 0.0001, "a pause resets")


func test_window_scale() -> void:
	var d: DefenseState = DefenseState.new()
	d.on_deflect_pressed(0.0)
	assert_almost(d.window_scale_for_current(), 1.0)
	d.on_deflect_pressed(0.1)
	d.on_deflect_pressed(0.2)
	d.on_deflect_pressed(0.3)
	assert_almost(d.window_scale_for_current(), 0.10 / 0.18)


func test_dodge_action_windows() -> void:
	var cfg: DefenseConfig = DefenseConfig.new()
	var dodge: ActionDefinition = DefenseState.build_dodge_action(cfg)
	assert_empty(dodge.validate())
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(dodge)
	ex.tick(0.1)
	assert_eq(ex.state.open_invulns.size(), 1)
	assert_true(ex.state.open_invulns[0].is_perfect_at(ex.time))
	ex.tick(0.1)
	assert_false(ex.state.open_invulns[0].is_perfect_at(ex.time), "perfect window ends at 0.16 s")
	ex.tick(0.05)
	assert_eq(ex.state.open_invulns.size(), 0, "invulnerability ends at 0.22 s")
	ex.tick(0.11)
	assert_false(ex.can_cancel_into(PackedStringArray(["light"])), "attacks unlock at 0.37 s")
	ex.tick(0.02)
	assert_true(ex.can_cancel_into(PackedStringArray(["light"])))
	assert_false(ex.can_cancel_into(PackedStringArray(["dodge"])), "re-dodge unlocks at 0.453 s")
	ex.tick(0.08)
	assert_true(ex.can_cancel_into(PackedStringArray(["dodge"])))


func test_deflect_action_turns_into_guard() -> void:
	var cfg: DefenseConfig = DefenseConfig.new()
	var deflect: ActionDefinition = DefenseState.build_deflect_action(cfg)
	assert_empty(deflect.validate())
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(deflect)
	ex.tick(0.05)
	assert_true(ex.state.deflect_open)
	assert_false(ex.state.guard_open)
	ex.tick(0.15)
	assert_false(ex.state.deflect_open)
	assert_true(ex.state.guard_open)


func test_guard_action() -> void:
	var guard: ActionDefinition = DefenseState.build_guard_action()
	assert_empty(guard.validate())
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(guard)
	ex.tick(5.0)
	assert_true(ex.state.guard_open)
	assert_true(ex.can_cancel_into(PackedStringArray(["light"])))
