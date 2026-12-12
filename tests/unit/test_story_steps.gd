extends TestCase
# The story steps of the sequencer (S5.5): input waits (Line, Panel,
# WaitForInput), Choice, Branch, SetFlag, Face, CameraShake, Emit, Audio,
# Music and Presentation. A recording stage stands in for the presenters.

const TICK: float = 1.0 / 60.0


class StoryStage:
	extends SequenceStage

	var calls: Array[String] = []
	var times: Dictionary = {}
	var flags: Dictionary = {}
	var persistent_flags: Dictionary = {}
	var placed: Dictionary = {}
	var transforms: Dictionary = {}
	var choice_options: Array[ChoiceOption] = []
	var choice_open: bool = false
	var line_open: bool = false
	var hint_action: StringName = &""
	var presentations: Dictionary = {}
	var events: Array[Dictionary] = []
	var finishes: Array[StringName] = []
	var clock: Sequencer = null

	func _mark(entry: String) -> void:
		calls.append(entry)
		if clock != null and not times.has(entry):
			times[entry] = clock.now

	func finish(reason: StringName) -> void:
		finishes.append(reason)
		_mark("finish:%s" % reason)

	func actor_transform(actor: StringName) -> Transform3D:
		var xform: Transform3D = transforms.get(actor, Transform3D.IDENTITY)
		return xform

	func place_actor(actor: StringName, xform: Transform3D) -> void:
		placed[actor] = xform

	func camera_shake(strength: float, duration: float) -> void:
		_mark("shake:%.1f:%.1f" % [strength, duration])

	func show_panel(page_id: StringName, panel_id: StringName, transition: StringName) -> void:
		_mark("panel:%s:%s:%s" % [page_id, panel_id, transition])

	func show_line(speaker_key: String, text_key: String, _voice_cue: StringName) -> void:
		line_open = true
		_mark("line:%s:%s" % [speaker_key, text_key])

	func hide_line() -> void:
		line_open = false
		_mark("hide_line")

	func show_input_hint(action: StringName) -> void:
		hint_action = action
		_mark("hint:%s" % action)

	func hide_input_hint() -> void:
		hint_action = &""
		_mark("hide_hint")

	func show_choice(choice_id: StringName, _prompt_key: String, options: Array[ChoiceOption], _default_index: int, _seconds: float) -> void:
		choice_open = true
		choice_options = options
		_mark("choice:%s" % choice_id)

	func hide_choice() -> void:
		choice_open = false
		_mark("hide_choice")

	func record_choice(choice_id: StringName, option_id: StringName) -> void:
		_mark("chose:%s:%s" % [choice_id, option_id])

	func set_flag(flag: StringName, value: bool, persistent: bool) -> void:
		flags[flag] = value
		persistent_flags[flag] = persistent
		_mark("flag:%s:%s" % [flag, value])

	func get_flag(flag: StringName) -> bool:
		return bool(flags.get(flag, false))

	func emit_game_event(event_name: StringName, data: Dictionary) -> void:
		events.append(data)
		_mark("event:%s" % event_name)

	func play_audio(cue_id: StringName, bus: StringName) -> void:
		_mark("audio:%s:%s" % [cue_id, bus])

	func set_music(music_state: StringName, _fade_time: float) -> void:
		_mark("music:%s" % music_state)

	func set_presentation(mode_id: StringName, enabled: bool, _fade_time: float) -> void:
		presentations[mode_id] = enabled
		_mark("presentation:%s:%s" % [mode_id, enabled])


var seq: Sequencer
var stage: StoryStage
var finished_reasons: Array[StringName] = []


func before_each() -> void:
	seq = Sequencer.new()
	stage = StoryStage.new()
	stage.clock = seq
	finished_reasons = []
	seq.finished.connect(_on_finished)


func after_each() -> void:
	seq.abort(&"test_end")
	stage.clock = null


func _on_finished(reason: StringName) -> void:
	finished_reasons.append(reason)


func make(steps: Array, skippable: bool = true) -> CinematicSequence:
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"story_test"
	sequence.skippable = skippable
	for step: Variant in steps:
		var typed: SequenceStep = step as SequenceStep
		sequence.steps.append(typed)
	return sequence


func line(text_key: String, hold: float = 0.0) -> LineStep:
	var step: LineStep = LineStep.new()
	step.speaker_key = "speaker"
	step.text_key = text_key
	step.hold = hold
	return step


func marker(label: StringName) -> LabelStep:
	var step: LabelStep = LabelStep.new()
	step.label = label
	return step


func flag_step(flag: StringName, value: bool = true, persistent: bool = false) -> SetFlagStep:
	var step: SetFlagStep = SetFlagStep.new()
	step.flag = flag
	step.value = value
	step.persistent = persistent
	return step


func option(option_id: StringName, target: StringName = &"", set_flag: StringName = &"") -> ChoiceOption:
	var result: ChoiceOption = ChoiceOption.new()
	result.option_id = option_id
	result.text_key = "text_%s" % option_id
	result.target = target
	result.set_flag = set_flag
	return result


func choice_step(choice_id: StringName, options: Array) -> ChoiceStep:
	var step: ChoiceStep = ChoiceStep.new()
	step.choice_id = choice_id
	step.prompt_key = "prompt"
	for entry: Variant in options:
		step.options.append(entry as ChoiceOption)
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


func test_line_waits_for_the_advance_press() -> void:
	seq.play(make([line("a"), line("b")]), stage)
	assert_true(stage.line_open)
	run_ticks(30)
	assert_true(seq.is_running(), "a line does not time out by itself")
	seq.press(&"dodge")
	run_ticks(1)
	assert_true(seq.is_running(), "another action does not advance it")
	seq.press(&"interact")
	run_ticks(1)
	assert_true(stage.calls.has("line:speaker:b"), "the second line follows the press")
	seq.press(&"interact")
	run_ticks(1)
	assert_false(seq.is_running())
	assert_false(stage.line_open)
	assert_eq(finished_reasons, [Sequencer.COMPLETED] as Array[StringName])


func test_a_press_before_the_line_opens_does_not_count() -> void:
	var pause: WaitStep = WaitStep.new()
	pause.seconds = 0.25
	seq.play(make([pause, line("a")]), stage)
	seq.press(&"interact")
	run_until_done(14)
	assert_false(stage.calls.has("line:speaker:a"), "the line is not open yet")
	run_ticks(1)
	assert_true(stage.line_open, "it opens at 0.25 s")
	run_ticks(5)
	assert_true(seq.is_running(), "the early press was not kept for it")


func test_timed_line_moves_on_by_itself_and_keeps_time() -> void:
	seq.play(make([line("a", 0.5), flag_step(&"after")]), stage)
	var ticks: int = run_until_done()
	assert_eq(ticks, 30, "0.5 s is 30 ticks")
	assert_almost(float(stage.times["flag:after:true"]), 0.5, 0.0001)


func test_early_press_ends_a_timed_line_early() -> void:
	seq.play(make([line("a", 2.0), flag_step(&"after")]), stage)
	run_ticks(12)
	seq.press(&"interact")
	run_ticks(1)
	assert_false(seq.is_running())
	assert_almost(float(stage.times["flag:after:true"]), 13.0 / 60.0, 0.0001, "the next step starts on the press tick")


func test_panel_shows_then_waits() -> void:
	var panel: PanelStep = PanelStep.new()
	panel.page_id = &"page_1"
	panel.panel_id = &"p1"
	panel.transition = &"slide"
	seq.play(make([panel, flag_step(&"done")]), stage)
	assert_true(stage.calls.has("panel:page_1:p1:slide"))
	run_ticks(5)
	assert_false(stage.calls.has("flag:done:true"))
	seq.press(&"interact")
	run_ticks(1)
	assert_true(stage.flags.has(&"done"))


func test_wait_for_input_shows_the_hint_and_honours_the_timeout() -> void:
	var wait_step: WaitForInputStep = WaitForInputStep.new()
	wait_step.timeout = 0.25
	seq.play(make([wait_step, flag_step(&"after")]), stage)
	assert_eq(stage.hint_action, &"interact")
	var ticks: int = run_until_done()
	assert_eq(ticks, 15, "a 0.25 s timeout is 15 ticks")
	assert_eq(stage.hint_action, &"", "the hint is hidden afterwards")


func test_skip_ends_input_waits_but_not_a_choice_without_default() -> void:
	var choice: ChoiceStep = choice_step(&"fork", [option(&"a"), option(&"b")])
	seq.play(make([line("a"), flag_step(&"mid"), choice, flag_step(&"end")]), stage)
	seq.skip()
	run_ticks(2)
	assert_true(stage.flags.has(&"mid"), "skip passes the line")
	assert_true(stage.choice_open, "a choice without a default stays open")
	assert_false(stage.flags.has(&"end"))
	seq.choose(1)
	run_ticks(1)
	assert_true(stage.flags.has(&"end"))


func test_choice_stores_the_answer_sets_its_flag_and_jumps() -> void:
	var choice: ChoiceStep = choice_step(&"door", [option(&"left", &"left_path", &"went_left"), option(&"right", &"right_path")])
	var skip_over: JumpStep = JumpStep.new()
	skip_over.target = JumpStep.END
	seq.play(make([choice, marker(&"left_path"), flag_step(&"on_left"), skip_over, marker(&"right_path"), flag_step(&"on_right")]), stage)
	assert_true(stage.choice_open)
	assert_eq(stage.choice_options.size(), 2)
	assert_eq(seq.choice(&"door"), &"", "no answer yet")
	seq.choose(7)
	run_ticks(2)
	assert_true(stage.choice_open, "an out-of-range index is ignored")
	seq.choose(0)
	run_ticks(1)
	assert_false(seq.is_running())
	assert_eq(seq.choice(&"door"), &"left")
	assert_true(stage.flags.has(&"went_left"))
	assert_true(stage.flags.has(&"on_left"))
	assert_false(stage.flags.has(&"on_right"))
	assert_true(stage.calls.has("chose:door:left"))
	assert_false(stage.choice_open)


func test_choice_without_target_carries_on() -> void:
	var choice: ChoiceStep = choice_step(&"fork", [option(&"a"), option(&"b")])
	seq.play(make([choice, flag_step(&"next")]), stage)
	seq.choose(1)
	run_ticks(1)
	assert_true(stage.flags.has(&"next"))
	assert_eq(seq.choice(&"fork"), &"b")


func test_choice_timeout_and_skip_pick_the_default() -> void:
	var timed: ChoiceStep = choice_step(&"timed", [option(&"a"), option(&"b")])
	timed.timeout = 0.5
	timed.default_index = 1
	seq.play(make([timed, flag_step(&"next")]), stage)
	var ticks: int = run_until_done()
	assert_eq(ticks, 30)
	assert_eq(seq.choice(&"timed"), &"b")
	var skippable: ChoiceStep = choice_step(&"skippable", [option(&"a"), option(&"b")])
	skippable.skippable = true
	skippable.default_index = 0
	seq.play(make([skippable, flag_step(&"after_skip")]), stage)
	seq.skip()
	run_ticks(2)
	assert_eq(seq.choice(&"skippable"), &"a")
	assert_true(stage.flags.has(&"after_skip"))


func test_abort_closes_an_open_choice_and_input() -> void:
	var choice: ChoiceStep = choice_step(&"fork", [option(&"a"), option(&"b")])
	seq.play(make([choice]), stage)
	seq.abort(&"cancelled")
	assert_false(stage.choice_open)
	assert_eq(finished_reasons, [&"cancelled"] as Array[StringName])
	var wait_step: WaitForInputStep = WaitForInputStep.new()
	seq.play(make([wait_step]), stage)
	assert_eq(stage.hint_action, &"interact")
	seq.abort(&"cancelled")
	assert_eq(stage.hint_action, &"")
	seq.choose(0)
	seq.press(&"interact")


func test_branch_on_a_flag_from_the_sequence_or_the_stage() -> void:
	var branch: BranchStep = BranchStep.new()
	branch.flag = &"trusted"
	branch.target = &"yes"
	branch.else_target = &"no"
	var to_end: JumpStep = JumpStep.new()
	to_end.target = JumpStep.END
	var steps: Array = [branch, marker(&"no"), flag_step(&"said_no"), to_end, marker(&"yes"), flag_step(&"said_yes")]
	seq.play(make(steps), stage)
	assert_true(stage.flags.has(&"said_no"), "unset flag: else target")
	assert_false(stage.flags.has(&"said_yes"))
	stage.flags = {&"trusted": true}
	seq.play(make(steps), stage)
	assert_true(stage.flags.has(&"said_yes"), "a flag the stage holds is read")
	stage.flags = {&"trusted": true, &"said_no": false}
	seq.play(make([flag_step(&"trusted", false), branch, marker(&"no"), flag_step(&"late_no"), to_end, marker(&"yes"), flag_step(&"late_yes")]), stage)
	assert_true(stage.flags.has(&"late_no"), "the sequence's own SetFlag wins over the stage")


func test_branch_on_a_choice() -> void:
	var branch: BranchStep = BranchStep.new()
	branch.choice_id = &"door"
	branch.option_id = &"left"
	branch.target = &"was_left"
	var to_end: JumpStep = JumpStep.new()
	to_end.target = JumpStep.END
	var choice: ChoiceStep = choice_step(&"door", [option(&"left"), option(&"right")])
	seq.play(make([choice, branch, flag_step(&"not_left"), to_end, marker(&"was_left"), flag_step(&"left_seen")]), stage)
	seq.choose(0)
	run_ticks(1)
	assert_true(stage.flags.has(&"left_seen"))
	assert_false(stage.flags.has(&"not_left"))
	seq.play(make([choice, branch, flag_step(&"not_left"), to_end, marker(&"was_left"), flag_step(&"left_seen")]), stage)
	seq.choose(1)
	run_ticks(1)
	assert_true(stage.flags.has(&"not_left"), "without a match it falls through")


func test_branch_to_end_ends_the_sequence() -> void:
	var branch: BranchStep = BranchStep.new()
	branch.flag = &"stop"
	branch.target = JumpStep.END
	stage.flags = {&"stop": true}
	seq.play(make([branch, flag_step(&"never")]), stage)
	assert_false(seq.is_running())
	assert_false(stage.flags.has(&"never"))


func test_set_flag_reaches_the_stage_with_its_scope() -> void:
	seq.play(make([flag_step(&"run_flag", true, false), flag_step(&"profile_flag", true, true)]), stage)
	assert_eq(stage.persistent_flags[&"run_flag"], false)
	assert_eq(stage.persistent_flags[&"profile_flag"], true)


func test_face_turns_to_the_target_and_lands_exactly() -> void:
	var face: FaceStep = FaceStep.new()
	face.actor = &"hero"
	face.toward = &"boss"
	face.duration = 0.5
	stage.transforms[&"hero"] = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	stage.transforms[&"boss"] = Transform3D(Basis.IDENTITY, Vector3(5.0, 2.0, 0.0))
	seq.play(make([face, flag_step(&"after")]), stage)
	run_ticks(15)
	var mid: Transform3D = stage.placed[&"hero"]
	assert_true(mid.basis.get_euler().y != 0.0, "turning at the half way point")
	var ticks: int = run_until_done()
	assert_eq(ticks, 15)
	var done: Transform3D = stage.placed[&"hero"]
	var forward: Vector3 = -done.basis.z
	assert_almost(forward.x, 1.0, 0.001, "faces +X, ignoring height")
	assert_almost(forward.y, 0.0, 0.001)
	assert_almost(float(stage.times["flag:after:true"]), 0.5, 0.0001)


func test_skipped_face_still_ends_facing() -> void:
	var face: FaceStep = FaceStep.new()
	face.actor = &"hero"
	face.toward = &"boss"
	face.duration = 5.0
	stage.transforms[&"boss"] = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 4.0))
	seq.play(make([face]), stage)
	seq.skip()
	run_ticks(1)
	assert_false(seq.is_running())
	var done: Transform3D = stage.placed[&"hero"]
	assert_almost((-done.basis.z).z, 1.0, 0.001)


func test_camera_shake_runs_beside_the_chain_unless_asked_to_wait() -> void:
	var shake: CameraShakeStep = CameraShakeStep.new()
	shake.strength = 0.5
	shake.duration = 1.0
	seq.play(make([shake, flag_step(&"during")]), stage)
	assert_eq(float(stage.times["flag:during:true"]), 0.0, "the chain does not wait")
	assert_true(seq.is_running(), "but the sequence ends only when the shake does")
	var ticks: int = run_until_done()
	assert_eq(ticks, 60)
	shake.wait_for_completion = true
	stage.times = {}
	seq.play(make([shake, flag_step(&"after")]), stage)
	run_until_done()
	assert_almost(float(stage.times["flag:after:true"]), 1.0, 0.0001)


func test_emit_audio_and_music_reach_the_stage() -> void:
	var emit: EmitStep = EmitStep.new()
	emit.event_name = &"story_beat"
	emit.data = {"beat": 3}
	var audio: AudioStep = AudioStep.new()
	audio.cue_id = &"door_creak"
	var music: MusicStep = MusicStep.new()
	music.music_state = &"calm"
	seq.play(make([emit, audio, music]), stage)
	assert_false(seq.is_running(), "none of them waits")
	assert_true(stage.calls.has("event:story_beat"))
	assert_eq(int(stage.events[0]["beat"]), 3)
	assert_true(stage.calls.has("audio:door_creak:sfx"))
	assert_true(stage.calls.has("music:calm"))


func test_presentation_mode_is_switched_off_when_the_sequence_ends() -> void:
	var dream: PresentationStep = PresentationStep.new()
	dream.mode_id = &"dream"
	seq.play(make([dream, line("a")]), stage)
	assert_eq(stage.presentations[&"dream"], true)
	seq.abort(&"skipped_away")
	assert_eq(stage.presentations[&"dream"], false, "an abort leaves no dream behind")
	var off: PresentationStep = PresentationStep.new()
	off.mode_id = &"dream"
	off.enabled = false
	stage.calls = []
	seq.play(make([dream, off]), stage)
	assert_eq(stage.calls.count("presentation:dream:false"), 1, "a mode turned off by the sequence is not switched off twice")


func test_validation() -> void:
	var branch: BranchStep = BranchStep.new()
	branch.flag = &"f"
	branch.target = &"x"
	var choice: ChoiceStep = choice_step(&"c", [option(&"a", &"x"), option(&"b")])
	var good: CinematicSequence = make([line("a"), choice, branch, marker(&"x"), flag_step(&"f")])
	assert_empty(good.validate())
	var bad_branch: BranchStep = BranchStep.new()
	var bad_choice: ChoiceStep = choice_step(&"c", [option(&"a", &"nowhere"), option(&"a")])
	var bad_line: LineStep = LineStep.new()
	var bad_flag: SetFlagStep = SetFlagStep.new()
	var bad_shake: CameraShakeStep = CameraShakeStep.new()
	bad_shake.strength = 2.0
	var errors: PackedStringArray = make([bad_branch, bad_choice, bad_line, bad_flag, bad_shake]).validate()
	var text: String = "\n".join(errors)
	assert_true(text.contains("set either flag"), text)
	assert_true(text.contains("target is empty"), text)
	assert_true(text.contains("unknown label nowhere"), text)
	assert_true(text.contains("duplicate option_id"), text)
	assert_true(text.contains("text_key is empty"), text)
	assert_true(text.contains("flag is empty"), text)
	assert_true(text.contains("strength"), text)


func test_choice_validation_rules() -> void:
	var one: ChoiceStep = choice_step(&"c", [option(&"a")])
	assert_false(one.validate().is_empty(), "one option is not a choice")
	var timed: ChoiceStep = choice_step(&"c", [option(&"a"), option(&"b")])
	timed.timeout = 1.0
	assert_false(timed.validate().is_empty(), "a timeout needs a default")
	timed.default_index = 0
	assert_empty(timed.validate())
	var skippable: ChoiceStep = choice_step(&"c", [option(&"a"), option(&"b")])
	skippable.skippable = true
	assert_false(skippable.validate().is_empty(), "skippable needs a default")
	var background: ChoiceStep = choice_step(&"c", [option(&"a"), option(&"b")])
	background.wait_for_completion = false
	assert_false(background.validate().is_empty())


func test_choices_and_branches_are_not_allowed_inside_a_parallel_step() -> void:
	var group: ParallelStep = ParallelStep.new()
	group.steps.append(choice_step(&"c", [option(&"a"), option(&"b")]))
	assert_false(group.validate().is_empty())
	var branch_group: ParallelStep = ParallelStep.new()
	var branch: BranchStep = BranchStep.new()
	branch.flag = &"f"
	branch.target = &"x"
	branch_group.steps.append(branch)
	assert_false(branch_group.validate().is_empty())
