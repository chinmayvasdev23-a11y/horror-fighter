extends TestCase
# TelegraphTracker (S4.F1): telegraphs open at lead_time before the first
# active frame and close at it, on the executor's own action time.

const TICK: float = 1.0 / 60.0


static func _attack(lead: float, glow: bool = false) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"slam"
	a.total_duration = 1.2
	var w: ActiveWindow = ActiveWindow.new()
	w.start = 0.6
	w.end = 0.7
	a.active_windows.append(w)
	var cue: TelegraphCue = TelegraphCue.new()
	cue.lead_time = lead
	cue.strength = 0.4
	cue.glow = glow
	a.telegraph = cue
	return a


static func _run(ex: ActionExecutor, tracker: TelegraphTracker, seconds: float, step: float) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	var t: float = 0.0
	while t < seconds - 0.00001:
		ex.tick(step)
		t += step
		all.append_array(tracker.poll())
	return all


func test_opens_at_lead_and_closes_at_first_active_frame() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var tracker: TelegraphTracker = TelegraphTracker.new()
	tracker.track(&"boss", ex)
	ex.start(_attack(0.4))
	assert_true(tracker.poll().is_empty(), "nothing at the start of the wind-up")
	var events: Array[Dictionary] = _run(ex, tracker, 0.15, TICK)
	assert_true(events.is_empty(), "still closed before 0.2 s")
	events = _run(ex, tracker, 0.1, TICK)
	assert_eq(events.size(), 1, "opens near 0.2 s")
	if events.size() != 1:
		return
	assert_eq(StringName(events[0]["kind"]), TelegraphTracker.KIND_OPEN)
	assert_eq(StringName(events[0]["action_id"]), &"slam")
	assert_true(tracker.is_open(&"boss"))
	assert_almost(tracker.lead_left(&"boss"), 0.6 - ex.time, 0.0001)
	events = _run(ex, tracker, 0.3, TICK)
	assert_true(events.is_empty(), "open until the first active frame")
	events = _run(ex, tracker, 0.1, TICK)
	assert_eq(events.size(), 1)
	assert_eq(StringName(events[0]["kind"]), TelegraphTracker.KIND_CLOSE)
	assert_false(tracker.is_open(&"boss"))
	assert_true(_run(ex, tracker, 0.5, TICK).is_empty(), "opens once per action")


func test_slow_clock_stretches_the_telegraph() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var tracker: TelegraphTracker = TelegraphTracker.new()
	tracker.track(&"boss", ex)
	ex.start(_attack(0.4))
	# Quarter speed: the executor advances a quarter tick per frame.
	var frames_open: int = 0
	var opened: bool = false
	for i: int in 400:
		ex.tick(TICK * 0.25)
		for e: Dictionary in tracker.poll():
			opened = opened or StringName(e["kind"]) == TelegraphTracker.KIND_OPEN
		if tracker.is_open(&"boss"):
			frames_open += 1
	assert_true(opened)
	# 0.4 action seconds at quarter speed is 96 frames of 60 Hz.
	assert_true(frames_open >= 94 and frames_open <= 97, "open %d frames" % frames_open)


func test_cancelled_move_closes_and_next_move_opens() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var tracker: TelegraphTracker = TelegraphTracker.new()
	tracker.track(&"boss", ex)
	ex.start(_attack(0.5))
	_run(ex, tracker, 0.3, TICK)
	assert_true(tracker.is_open(&"boss"))
	ex.start(_attack(0.6))
	var events: Array[Dictionary] = tracker.poll()
	assert_eq(events.size(), 2, "close the old one and open the new one (lead covers the whole wind-up)")
	assert_eq(StringName(events[0]["kind"]), TelegraphTracker.KIND_CLOSE)
	assert_eq(StringName(events[1]["kind"]), TelegraphTracker.KIND_OPEN)
	ex.stop()
	events = tracker.poll()
	assert_eq(events.size(), 1)
	assert_eq(StringName(events[0]["kind"]), TelegraphTracker.KIND_CLOSE)


func test_untracked_actor_closes_and_moves_without_cue_are_ignored() -> void:
	var ex: ActionExecutor = ActionExecutor.new()
	var tracker: TelegraphTracker = TelegraphTracker.new()
	tracker.track(&"boss", ex)
	var plain: ActionDefinition = _attack(0.4)
	plain.telegraph = null
	ex.start(plain)
	assert_true(_run(ex, tracker, 0.7, TICK).is_empty(), "no cue, no telegraph")
	ex.start(_attack(0.6))
	assert_eq(tracker.poll().size(), 1)
	tracker.untrack(&"boss")
	var events: Array[Dictionary] = tracker.poll()
	assert_eq(events.size(), 1)
	assert_eq(StringName(events[0]["kind"]), TelegraphTracker.KIND_CLOSE)
	assert_eq(tracker.tracked_count(), 0)


func test_payload_is_marked_tracked() -> void:
	var cue: TelegraphCue = _attack(0.4, true).telegraph
	var d: Dictionary = TelegraphTracker.cue_payload(cue, &"slam", 0.25)
	assert_true(bool(d["tracked"]))
	assert_true(bool(d["glow"]))
	assert_almost(float(d["lead_time"]), 0.25, 0.0001)
	assert_almost(float(d["strength"]), 0.4, 0.0001)
