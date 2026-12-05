extends TestCase
# The sequencer and its combat step library (S3.6): timing on a 60 Hz tick,
# moves, prompts and brace, lethality, jumps, parallel and background steps,
# skip, idempotent abort, and the v2 steps. A recording stage stands in for
# actors, camera and services.

const TICK: float = 1.0 / 60.0


# Records every call with the sequencer time it came at.
class RecordingStage:
	extends SequenceStage

	var calls: Array[String] = []
	var times: Dictionary = {}
	var placed: Dictionary = {}
	var anchors: Dictionary = {}
	var clip_length: float = 1.0
	var track_length: float = 2.0
	var lethal_targets: Dictionary = {}
	var abort_on_damage: bool = false
	var damage: Array[float] = []
	var scales: Dictionary = {}
	var finishes: Array[StringName] = []
	var prompt_open: bool = false
	var clock: Sequencer = null

	func _mark(entry: String) -> void:
		calls.append(entry)
		if clock != null and not times.has(entry):
			times[entry] = clock.now

	func begin(_sequence: CinematicSequence) -> void:
		_mark("begin")

	func finish(reason: StringName) -> void:
		finishes.append(reason)
		_mark("finish:%s" % reason)

	func actor_transform(actor: StringName) -> Transform3D:
		var xform: Transform3D = placed.get(actor, Transform3D.IDENTITY)
		return xform

	func anchor(anchor_name: StringName) -> Transform3D:
		var xform: Transform3D = anchors.get(anchor_name, Transform3D.IDENTITY)
		return xform

	func place_actor(actor: StringName, xform: Transform3D) -> void:
		placed[actor] = xform

	func play_animation(actor: StringName, clip: StringName, _speed: float) -> float:
		_mark("anim:%s:%s" % [actor, clip])
		return clip_length

	func camera_shot(step: CameraShotStep) -> void:
		_mark("shot:%s" % step.label)

	func show_prompt(action: StringName, _seconds: float, _caption_key: String) -> void:
		prompt_open = true
		_mark("prompt:%s" % action)

	func hide_prompt() -> void:
		prompt_open = false
		_mark("hide_prompt")

	func set_time_scale(request_id: StringName, scale: float) -> void:
		scales[request_id] = scale
		_mark("scale:%s" % request_id)

	func clear_time_scale(request_id: StringName) -> void:
		scales.erase(request_id)
		_mark("unscale:%s" % request_id)

	func apply_damage(_source: StringName, target: StringName, amount: float, max_hp_share: float) -> bool:
		damage.append(amount + max_hp_share * 100.0)
		_mark("damage:%s:%d" % [target, damage.size()])
		if abort_on_damage and clock != null:
			clock.abort(&"lock_lost")
		return bool(lethal_targets.get(target, false))

	func set_device_state(device_id: StringName, state: StringName) -> void:
		_mark("device:%s:%s" % [device_id, state])

	func play_motion_track(actor: StringName, track_id: StringName) -> float:
		_mark("track:%s:%s" % [actor, track_id])
		return track_length

	func attach_climber(actor: StringName, carrier: StringName, zone_id: StringName) -> void:
		_mark("attach:%s:%s:%s" % [actor, carrier, zone_id])

	func detach_climber(actor: StringName) -> void:
		_mark("detach:%s" % actor)


var seq: Sequencer
var stage: RecordingStage
var finished_reasons: Array[StringName] = []


func before_each() -> void:
	seq = Sequencer.new()
	stage = RecordingStage.new()
	stage.clock = seq
	finished_reasons = []
	seq.finished.connect(_on_finished)


func after_each() -> void:
	# Wakes and unwinds any step still waiting, so nothing is left connected.
	seq.abort(&"test_end")
	stage.clock = null


func _on_finished(reason: StringName) -> void:
	finished_reasons.append(reason)


func make(steps: Array, skippable: bool = true) -> CinematicSequence:
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"test"
	sequence.skippable = skippable
	for step: Variant in steps:
		var typed: SequenceStep = step as SequenceStep
		sequence.steps.append(typed)
	return sequence


func wait(seconds: float, label: StringName = &"") -> WaitStep:
	var step: WaitStep = WaitStep.new()
	step.seconds = seconds
	step.label = label
	return step


func hit(target: StringName = &"player", amount: float = 10.0) -> DamageStep:
	var step: DamageStep = DamageStep.new()
	step.source = &"boss"
	step.target = target
	step.amount = amount
	return step


func prompt(seconds: float, result_id: StringName) -> PromptStep:
	var step: PromptStep = PromptStep.new()
	step.action = &"dodge"
	step.window = seconds
	step.result_id = result_id
	return step


func run_ticks(count: int) -> void:
	for i: int in count:
		seq.tick(TICK)


func run_until_done(limit: int = 2000) -> int:
	var ticks: int = 0
	while seq.is_running() and ticks < limit:
		seq.tick(TICK)
		ticks += 1
	return ticks


func test_waits_keep_exact_time_on_a_60_hz_tick() -> void:
	seq.play(make([wait(0.5), hit(&"a"), wait(0.25), hit(&"b"), wait(1.0 / 6.0), hit(&"c")]), stage)
	assert_true(seq.is_running())
	var ticks: int = run_until_done()
	assert_eq(ticks, 55, "0.5 + 0.25 + 1/6 s is 55 ticks")
	assert_almost(float(stage.times["damage:a:1"]), 0.5, 0.0001)
	assert_almost(float(stage.times["damage:b:2"]), 0.75, 0.0001)
	assert_almost(float(stage.times["damage:c:3"]), 55.0 / 60.0, 0.0001)
	assert_eq(finished_reasons, [Sequencer.COMPLETED] as Array[StringName])
	assert_eq(stage.finishes.size(), 1)


func test_steps_without_waits_run_inside_play() -> void:
	var device: DeviceStateStep = DeviceStateStep.new()
	device.device_id = &"sword"
	device.state = &"pulled"
	seq.play(make([hit(), device]), stage)
	assert_false(seq.is_running())
	assert_eq(stage.calls, ["begin", "damage:player:1", "device:sword:pulled", "finish:completed"] as Array[String])


func test_animation_and_camera_wait_their_length() -> void:
	var anim: PlayAnimationStep = PlayAnimationStep.new()
	anim.actor = &"boss"
	anim.clip = &"roar"
	anim.speed = 2.0
	var shot: CameraShotStep = CameraShotStep.new()
	shot.label = &"wide"
	shot.blend_time = 0.25
	shot.hold = 0.5
	stage.clip_length = 1.0
	seq.play(make([anim, shot, hit()]), stage)
	run_until_done()
	assert_almost(float(stage.times["shot:wide"]), 0.5, 0.0001, "a 1 s clip at speed 2")
	assert_almost(float(stage.times["damage:player:1"]), 1.25, 0.0001)


func test_move_eases_to_the_anchor_offset() -> void:
	stage.anchors[&"combat_anchor"] = Transform3D(Basis.IDENTITY, Vector3(10, 0, 0))
	stage.placed[&"boss"] = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var move: MoveActorStep = MoveActorStep.new()
	move.actor = &"boss"
	move.offset = Vector3(0, 0, -2)
	move.facing_deg = 180.0
	move.duration = 1.0
	seq.play(make([move]), stage)
	run_ticks(30)
	var middle: Transform3D = stage.placed[&"boss"]
	assert_vec_almost(middle.origin, Vector3(5, 0, -1), 0.2, "half way at half time (ease in and out)")
	run_until_done()
	var last: Transform3D = stage.placed[&"boss"]
	assert_vec_almost(last.origin, Vector3(10, 0, -2), 0.0001)
	assert_vec_almost(-last.basis.z, Vector3(0, 0, 1), 0.0001, "turned 180 degrees")


func test_brace_prompt_pressed_reduces_damage() -> void:
	var brace: DamageStep = hit(&"player", 100.0)
	brace.brace_result = &"brace_1"
	brace.brace_reduction = 0.3
	seq.play(make([prompt(0.5, &"brace_1"), wait(0.1), brace]), stage)
	run_ticks(10)
	assert_true(stage.prompt_open)
	seq.press(&"guard")
	run_ticks(1)
	assert_true(stage.prompt_open, "another action does not answer the prompt")
	seq.press(&"dodge")
	run_ticks(1)
	assert_false(stage.prompt_open, "a press closes the prompt early")
	run_until_done()
	assert_true(seq.result(&"brace_1"))
	assert_almost(stage.damage[0], 70.0, 0.0001)
	# The prompt ended on the press (tick 12), so the hit comes 0.1 s later.
	assert_almost(float(stage.times["damage:player:1"]), 0.3, 0.0001)


func test_missed_prompt_gives_full_damage_and_early_press_does_not_count() -> void:
	var brace: DamageStep = hit(&"player", 100.0)
	brace.brace_result = &"brace_1"
	seq.press(&"dodge")
	seq.play(make([wait(0.2), prompt(0.5, &"brace_1"), brace]), stage)
	seq.press(&"dodge")
	run_until_done()
	assert_false(seq.result(&"brace_1"))
	assert_almost(stage.damage[0], 100.0, 0.0001)
	assert_almost(float(stage.times["damage:player:1"]), 0.7, 0.0001, "the full window ran")
	assert_true(stage.calls.has("hide_prompt"))


func test_lethal_hit_jumps_to_the_finisher() -> void:
	var first: DamageStep = hit(&"boss", 20.0)
	first.lethal_label = &"finisher"
	var finisher: CameraShotStep = CameraShotStep.new()
	finisher.label = &"finisher"
	stage.lethal_targets[&"boss"] = true
	var climax: DamageStep = hit(&"boss", 80.0)
	seq.play(make([first, wait(1.0), climax, wait(0.5, &"skipped_end"), finisher, wait(0.5)]), stage)
	run_until_done()
	assert_true(seq.result(Sequencer.LETHAL_RESULT))
	assert_eq(stage.damage.size(), 1, "the climax hit never runs")
	assert_true(stage.calls.has("shot:finisher"))
	assert_almost(float(stage.times["finish:completed"]), 0.5, 0.0001)


func test_lethal_hit_without_label_ends_the_sequence() -> void:
	stage.lethal_targets[&"player"] = true
	seq.play(make([wait(0.1), hit(), wait(1.0), hit()]), stage)
	var ticks: int = run_until_done()
	assert_eq(ticks, 6)
	assert_eq(stage.damage.size(), 1)
	assert_eq(finished_reasons, [Sequencer.COMPLETED] as Array[StringName])


func test_conditional_jump_and_label() -> void:
	var jump: JumpStep = JumpStep.new()
	jump.target = &"after"
	jump.if_result = &"resonance"
	jump.expected = false
	var marker: LabelStep = LabelStep.new()
	marker.label = &"after"
	# Missed resonance: skip the bonus hit.
	seq.play(make([prompt(0.1, &"resonance"), jump, hit(&"bonus"), marker, hit(&"main")]), stage)
	run_until_done()
	assert_false(stage.calls.has("damage:bonus:1"))
	assert_true(stage.calls.has("damage:main:1"))
	# Pressed: falls through to the bonus hit.
	stage.calls.clear()
	stage.damage.clear()
	seq.play(make([prompt(0.1, &"resonance"), jump, hit(&"bonus"), marker, hit(&"main")]), stage)
	run_ticks(1)
	seq.press(&"dodge")
	run_until_done()
	assert_true(stage.calls.has("damage:bonus:1"))
	assert_true(stage.calls.has("damage:main:2"))


func test_jump_to_end_and_unknown_label() -> void:
	var to_end: JumpStep = JumpStep.new()
	to_end.target = JumpStep.END
	seq.play(make([hit(&"a"), to_end, hit(&"b")]), stage)
	assert_false(stage.calls.has("damage:b:2"))
	assert_eq(finished_reasons, [Sequencer.COMPLETED] as Array[StringName])
	var lost: JumpStep = JumpStep.new()
	lost.target = &"nowhere"
	seq.play(make([lost]), stage)
	assert_eq(finished_reasons.back(), Sequencer.ABORT_BAD_JUMP)


func test_parallel_waits_for_its_longest_step() -> void:
	var group: ParallelStep = ParallelStep.new()
	var short_hit: DamageStep = hit(&"early")
	var track: MotionTrackStep = MotionTrackStep.new()
	track.actor = &"colossus"
	track.track_id = &"stomp"
	stage.track_length = 0.5
	var side: ParallelStep = ParallelStep.new()
	var shot: CameraShotStep = CameraShotStep.new()
	shot.label = &"close"
	shot.hold = 0.75
	side.steps.append(shot)
	side.steps.append(short_hit)
	group.steps.append(track)
	group.steps.append(wait(0.25))
	group.steps.append(side)
	seq.play(make([group, hit(&"after")]), stage)
	assert_true(stage.calls.has("damage:early:1"), "parallel steps start together")
	assert_true(stage.calls.has("track:colossus:stomp"))
	run_until_done()
	assert_almost(float(stage.times["damage:after:2"]), 0.75, 0.0001)


func test_background_step_does_not_hold_the_chain_but_holds_the_end() -> void:
	var slow: TimeScaleStep = TimeScaleStep.new()
	slow.request_id = &"bystanders"
	slow.scale = 0.05
	slow.duration = 1.0
	slow.wait_for_completion = false
	seq.play(make([slow, wait(0.25), hit()]), stage)
	assert_almost(float(stage.scales[&"bystanders"]), 0.05, 0.0001)
	var ticks: int = run_until_done()
	assert_almost(float(stage.times["damage:player:1"]), 0.25, 0.0001)
	assert_almost(float(stage.times["unscale:bystanders"]), 1.0, 0.0001)
	assert_eq(ticks, 60, "the sequence ends with its background step")


func test_held_time_scale_is_released_at_the_end() -> void:
	var slow: TimeScaleStep = TimeScaleStep.new()
	slow.request_id = &"special"
	slow.scale = 0.5
	seq.play(make([slow, wait(0.5)]), stage)
	run_ticks(10)
	assert_true(stage.scales.has(&"special"))
	run_until_done()
	assert_false(stage.scales.has(&"special"))
	assert_eq(stage.calls.find("unscale:special"), stage.calls.find("finish:completed") - 1, "released before finish()")


func test_skip_fast_forwards_but_still_applies_end_state() -> void:
	stage.anchors[&"combat_anchor"] = Transform3D(Basis.IDENTITY, Vector3(4, 0, 0))
	var move: MoveActorStep = MoveActorStep.new()
	move.actor = &"player"
	move.duration = 2.0
	seq.play(make([wait(3.0), move, hit(), wait(1.0)]), stage)
	run_ticks(5)
	seq.skip()
	assert_false(seq.is_running(), "every step was skippable")
	var placed: Transform3D = stage.placed[&"player"]
	assert_vec_almost(placed.origin, Vector3(4, 0, 0), 0.0001)
	assert_eq(stage.damage.size(), 1, "damage is still dealt")
	assert_eq(finished_reasons, [Sequencer.COMPLETED] as Array[StringName])


func test_skip_waits_for_steps_that_cannot_be_skipped() -> void:
	var cutscene_hit: DamageStep = hit()
	seq.play(make([wait(2.0), prompt(0.5, &"brace"), cutscene_hit, wait(2.0)]), stage)
	seq.skip()
	assert_true(seq.is_running())
	assert_true(stage.prompt_open, "the prompt still plays")
	run_until_done()
	assert_almost(float(stage.times["finish:completed"]), 0.5, 0.0001)


func test_unskippable_sequence_ignores_skip() -> void:
	seq.play(make([wait(1.0)], false), stage)
	seq.skip()
	assert_false(seq.is_skipping())
	assert_eq(run_until_done(), 60)


func test_abort_is_immediate_and_idempotent() -> void:
	var slow: TimeScaleStep = TimeScaleStep.new()
	slow.request_id = &"special"
	var group: ParallelStep = ParallelStep.new()
	group.steps.append(wait(1.0))
	group.steps.append(prompt(1.0, &"brace"))
	seq.play(make([slow, group, hit()]), stage)
	run_ticks(10)
	seq.abort(&"interrupted")
	seq.abort(&"again")
	assert_false(seq.is_running())
	assert_eq(finished_reasons, [&"interrupted"] as Array[StringName])
	assert_eq(stage.finishes, [&"interrupted"] as Array[StringName])
	assert_false(stage.scales.has(&"special"), "time scale released")
	assert_false(stage.prompt_open, "prompt hidden")
	run_ticks(120)
	assert_eq(stage.damage.size(), 0, "nothing after the abort runs")
	assert_eq(seq.ticked.get_connections().size(), 0, "every waiting step returned")


func test_abort_from_inside_a_step_during_tick() -> void:
	# A stage callback that aborts mid-tick (a cinematic lock lost) unwinds
	# every step, including a background one.
	stage.abort_on_damage = true
	var background: WaitStep = wait(2.0)
	background.wait_for_completion = false
	seq.play(make([background, wait(0.1), hit(&"aborter"), wait(1.0), hit(&"never")]), stage)
	run_ticks(6)
	assert_false(seq.is_running())
	assert_eq(finished_reasons, [&"lock_lost"] as Array[StringName])
	assert_eq(seq.ticked.get_connections().size(), 0, "every waiting step returned")
	run_ticks(120)
	assert_eq(stage.damage.size(), 1)


func test_play_while_running_replaces() -> void:
	seq.play(make([wait(1.0), hit(&"old")]), stage)
	run_ticks(5)
	seq.play(make([wait(0.1), hit(&"new")]), stage)
	run_until_done()
	assert_eq(finished_reasons, [Sequencer.ABORT_REPLACED, Sequencer.COMPLETED] as Array[StringName])
	assert_false(stage.calls.has("damage:old:1"))
	assert_true(stage.calls.has("damage:new:1"))
	run_ticks(120)
	assert_eq(stage.damage.size(), 1, "the replaced sequence's steps never resume")


func test_v2_steps_reach_the_stage() -> void:
	var grab: ClimbStep = ClimbStep.new()
	grab.carrier = &"colossus"
	grab.zone_id = &"left_arm"
	var track: MotionTrackStep = MotionTrackStep.new()
	track.actor = &"colossus"
	track.track_id = &"lift"
	stage.track_length = 2.0
	var drop: ClimbStep = ClimbStep.new()
	drop.attach = false
	var device: DeviceStateStep = DeviceStateStep.new()
	device.device_id = &"gate"
	device.state = &"open"
	seq.play(make([grab, track, drop, device]), stage)
	run_until_done()
	assert_true(stage.calls.has("attach:player:colossus:left_arm"))
	assert_almost(float(stage.times["detach:player"]), 2.0, 0.0001, "the track is waited for")
	assert_almost(float(stage.times["device:gate:open"]), 2.0, 0.0001)


func test_validation() -> void:
	var good: CinematicSequence = make([prompt(0.5, &"brace"), hit(), wait(0.5, &"end_beat")])
	assert_empty(good.validate())
	var jump: JumpStep = JumpStep.new()
	jump.target = &"missing"
	var lethal: DamageStep = hit()
	lethal.lethal_label = &"also_missing"
	var bad_group: ParallelStep = ParallelStep.new()
	var marker: LabelStep = LabelStep.new()
	marker.label = &"inside"
	bad_group.steps.append(marker)
	var no_damage: DamageStep = DamageStep.new()
	no_damage.target = &"player"
	var errors: PackedStringArray = make([jump, lethal, bad_group, no_damage]).validate()
	assert_eq(errors.size(), 4, str(errors))
	var to_end: JumpStep = JumpStep.new()
	to_end.target = JumpStep.END
	assert_empty(make([to_end]).validate())
