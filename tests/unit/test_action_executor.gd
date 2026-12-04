extends TestCase

const TICK: float = 1.0 / 60.0


static func make_attack() -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"slash"
	a.total_duration = 0.8
	a.whiff_recovery_add = 0.1
	a.block_recovery_add = 0.2
	var w: ActiveWindow = ActiveWindow.new()
	w.start = 0.3
	w.end = 0.42
	a.active_windows.append(w)
	a.sweeps.append(SweptVolume.new())
	a.payload = HitPayload.new()
	var c: CancelWindow = CancelWindow.new()
	c.start = 0.45
	c.end = 0.8
	c.into_tags = PackedStringArray(["light", "dodge"])
	a.cancel_windows.append(c)
	var confirm: CancelWindow = CancelWindow.new()
	confirm.start = 0.3
	confirm.end = 0.6
	confirm.into_tags = PackedStringArray(["special"])
	confirm.hit_confirm_only = true
	a.cancel_windows.append(confirm)
	var armor: ArmorWindow = ArmorWindow.new()
	armor.start = 0.1
	armor.end = 0.3
	a.armor_windows.append(armor)
	var cue0: FxCue = FxCue.new()
	cue0.cue_id = &"start"
	cue0.time = 0.0
	var cue1: FxCue = FxCue.new()
	cue1.cue_id = &"swing"
	cue1.time = 0.3
	a.fx_cues.append(cue1)
	a.fx_cues.append(cue0)
	a.branch_markers = PackedFloat32Array([0.5])
	return a


func _run_until_end(ex: ActionExecutor, limit: float = 3.0) -> float:
	var elapsed: float = 0.0
	while ex.is_running() and elapsed < limit:
		ex.tick(TICK)
		elapsed += TICK
	return elapsed


func test_phases_follow_windows() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(make_attack())
	assert_eq(ex.state.phase, ActionState.Phase.STARTUP)
	assert_null(ex.state.armor)
	ex.tick(0.15)
	assert_not_null(ex.state.armor, "armour window 0.1-0.3")
	ex.tick(0.2)
	assert_eq(ex.state.phase, ActionState.Phase.ACTIVE)
	assert_true(ex.state.open_hit_groups.has(0))
	assert_null(ex.state.armor, "armour closed at 0.3")
	ex.tick(0.1)
	assert_eq(ex.state.phase, ActionState.Phase.RECOVERY)
	assert_true(ex.state.open_hit_groups.is_empty())


func test_cues_fire_in_time_order() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var fired: Array = []
	ex.cue_fired.connect(func(_a: ActionDefinition, cue: FxCue) -> void: fired.append(cue.cue_id))
	ex.start(make_attack())
	assert_eq(fired, [&"start"], "time-0 cue fires on start")
	ex.tick(0.29)
	assert_eq(fired.size(), 1)
	ex.tick(0.02)
	assert_eq(fired, [&"start", &"swing"])


func test_branch_marker_fires_once() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var markers: Array = []
	ex.branch_marker_reached.connect(func(_a: ActionDefinition, index: int) -> void: markers.append(index))
	ex.start(make_attack())
	_run_until_end(ex)
	assert_eq(markers, [0])


func test_whiff_adds_recovery() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(make_attack())
	var elapsed: float = _run_until_end(ex)
	assert_almost(elapsed, 0.9, TICK + 0.0001)


func test_hit_has_base_recovery() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(make_attack())
	ex.tick(0.35)
	ex.notify_contact(false)
	var elapsed: float = 0.35 + _run_until_end(ex)
	assert_almost(elapsed, 0.8, TICK + 0.0001)


func test_block_adds_recovery() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(make_attack())
	ex.tick(0.35)
	ex.notify_contact(true)
	var elapsed: float = 0.35 + _run_until_end(ex)
	assert_almost(elapsed, 1.0, TICK + 0.0001)


func test_cancel_windows() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(make_attack())
	ex.tick(0.2)
	assert_false(ex.can_cancel_into(PackedStringArray(["light"])))
	ex.tick(0.15)
	assert_false(ex.can_cancel_into(PackedStringArray(["special"])), "special needs a hit confirm")
	ex.notify_contact(false)
	assert_true(ex.can_cancel_into(PackedStringArray(["special"])))
	ex.tick(0.15)
	assert_true(ex.can_cancel_into(PackedStringArray(["dodge"])))
	assert_false(ex.can_cancel_into(PackedStringArray(["heavy"])))


func test_nothing_running_allows_anything() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	assert_true(ex.can_cancel_into(PackedStringArray(["heavy"])))


func test_stop_clears_state_and_reports_reason() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var reasons: Array = []
	ex.ended.connect(func(_a: ActionDefinition, reason: StringName) -> void: reasons.append(reason))
	ex.start(make_attack())
	ex.tick(0.35)
	ex.stop(ActionExecutor.END_INTERRUPTED)
	assert_false(ex.is_running())
	assert_eq(ex.state.phase, ActionState.Phase.NONE)
	assert_true(ex.state.open_hit_groups.is_empty())
	assert_eq(reasons, [ActionExecutor.END_INTERRUPTED])


func test_starting_another_action_cancels_the_first() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var reasons: Array = []
	ex.ended.connect(func(_a: ActionDefinition, reason: StringName) -> void: reasons.append(reason))
	ex.start(make_attack())
	ex.start(make_attack())
	assert_eq(reasons, [ActionExecutor.END_CANCELLED])
	assert_almost(ex.time, 0.0)


func test_short_window_is_never_skipped() -> void:
	var a: ActionDefinition = make_attack()
	a.active_windows[0].start = 0.205
	a.active_windows[0].end = 0.206
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(a)
	var seen: bool = false
	while ex.is_running():
		ex.tick(TICK)
		if ex.live_hit_groups().has(0):
			seen = true
	assert_true(seen, "a 1 ms window inside a 16.7 ms tick is still live")


func test_deflect_window_scale() -> void:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"deflect"
	a.total_duration = 0.3
	var w: DefenseWindow = DefenseWindow.new()
	w.kind = DefenseWindow.Kind.DEFLECT
	w.start = 0.0
	w.end = 0.18
	a.defense_windows.append(w)
	var ex: ActionExecutor = ActionExecutor.new()
	ex.deflect_window_scale = 0.5
	ex.start(a)
	ex.tick(0.05)
	assert_true(ex.state.deflect_open)
	ex.tick(0.05)
	assert_false(ex.state.deflect_open, "closed at 0.09 s with half scale")
