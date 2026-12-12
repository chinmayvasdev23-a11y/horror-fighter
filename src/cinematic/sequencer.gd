class_name Sequencer
extends RefCounted
# Runs a CinematicSequence (S3.6, D-19, technical design §11.3): one runner
# for cutscenes and specials. The owner calls tick(dt) once per step (60 Hz
# in combat, D-03); steps are coroutines that await the `ticked` signal, so
# all timing follows tick() and a whole sequence runs headless in tests.
#
# Timing: every chain of steps keeps a time cursor (a Strand). A wait moves
# the cursor by its length and returns on the first tick at or past it, so a
# step that follows starts on that same tick and lengths never drift.
#
# Skip (skip()): skippable steps end at once but still apply their end state
# (a move places the actor at its goal, damage is dealt); steps marked not
# skippable (prompts, by default) play out. Only skippable sequences skip.
#
# Abort (abort(reason)): stops at once and is idempotent. Time-scale requests
# and the prompt are released, SequenceStage.finish() runs and `finished`
# is emitted exactly once, whether the sequence completes or aborts.
#
# Story steps (S5.5): Line, Panel and WaitForInput wait for press(action) (or
# a timeout, or a skip); Choice waits for choose(index) and jumps to the
# option's label; Branch jumps on a flag or an earlier choice; SetFlag keeps
# its flag for later Branch steps. Presentation modes a sequence turned on are
# turned off when it ends.
# Travel (S5.7) waits for the walk along a first-person path and then puts the
# camera at the mark, whether it arrived or the step was skipped.
#
# Lifetime: waiting steps are connected to `ticked`, which keeps this object
# alive. Abort a sequence before dropping its sequencer; abort wakes every
# waiting step so they all return.

signal ticked
signal finished(reason: StringName)
signal step_started(index: int, step: SequenceStep)

const COMPLETED: StringName = &"completed"
const ABORT_REPLACED: StringName = &"replaced"
const ABORT_BAD_JUMP: StringName = &"bad_jump"
# The result a DamageStep sets when its hit kills.
const LETHAL_RESULT: StringName = &"lethal"
# More jumps than this in one run is a loop in the content.
const MAX_JUMPS: int = 1000
const EPSILON: float = 0.0001


# A chain of steps run one after another, with its time cursor.
class Strand:
	extends RefCounted
	var time: float = 0.0

	func _init(start: float = 0.0) -> void:
		time = start


# Steps running side by side; `done` fires when the last one ends.
class Group:
	extends RefCounted
	signal done
	var count: int = 0
	var latest: float = 0.0

	func finish_one(end_time: float) -> void:
		latest = maxf(latest, end_time)
		count -= 1
		if count == 0:
			done.emit()


var sequence: CinematicSequence = null
var stage: SequenceStage = null
# Seconds since play(), on the clock tick() advances.
var now: float = 0.0

var _running: bool = false
var _generation: int = 0
var _skipping: bool = false
var _in_tick: bool = false
var _wake_pending: bool = false
var _results: Dictionary = {}
var _time_requests: Dictionary = {}
var _open_prompt: StringName = &""
var _prompt_pressed: bool = false
var _open_input: StringName = &""
var _input_pressed: bool = false
var _open_choice: ChoiceStep = null
var _chosen: int = -1
var _choices: Dictionary = {}
var _flags: Dictionary = {}
var _presentations: Dictionary = {}
var _pending_jump: StringName = &""
var _background: Group = Group.new()
var _index: int = -1


func is_running() -> bool:
	return _running


func is_skipping() -> bool:
	return _skipping


# Index of the step the main chain is on (-1 before the first).
func current_index() -> int:
	return _index


# A prompt's result, or LETHAL_RESULT; false when not set.
func result(result_name: StringName) -> bool:
	return bool(_results.get(result_name, false))


# The option id the sequence's answer to `choice_id` was, or &"" before it is made.
func choice(choice_id: StringName) -> StringName:
	return _choices.get(choice_id, &"") as StringName


# Starts `seq` on `on_stage` (null = a stage that does nothing). A sequence
# already running is aborted with ABORT_REPLACED. Steps up to the first wait
# run before this returns.
func play(seq: CinematicSequence, on_stage: SequenceStage = null) -> void:
	if _running:
		abort(ABORT_REPLACED)
	sequence = seq
	stage = on_stage if on_stage != null else SequenceStage.new()
	now = 0.0
	_generation += 1
	_running = true
	_skipping = false
	_results = {}
	_time_requests = {}
	_open_prompt = &""
	_prompt_pressed = false
	_open_input = &""
	_input_pressed = false
	_open_choice = null
	_chosen = -1
	_choices = {}
	_flags = {}
	_presentations = {}
	_pending_jump = &""
	_background = Group.new()
	_index = -1
	stage.begin(seq)
	_run_main(_generation)


# Advances the clock and resumes every step waiting on it.
func tick(dt: float) -> void:
	if not _running or _in_tick:
		return
	_in_tick = true
	now += maxf(dt, 0.0)
	ticked.emit()
	while _wake_pending:
		_wake_pending = false
		ticked.emit()
	_in_tick = false


# Fast-forwards through skippable steps (see the header).
func skip() -> void:
	if not _running or sequence == null or not sequence.skippable:
		return
	_skipping = true
	_wake()


# The input for an open prompt. Presses for any other action, or before the
# prompt opens, are ignored.
func press(action: StringName) -> void:
	if not _running:
		return
	if _open_prompt != &"" and action == _open_prompt:
		_prompt_pressed = true
	if _open_input != &"" and action == _open_input:
		_input_pressed = true


# The answer to an open ChoiceStep: the index of the option. Ignored when no
# choice is open or the index is out of range.
func choose(option_index: int) -> void:
	if _running and _open_choice != null and option_index >= 0 and option_index < _open_choice.options.size():
		_chosen = option_index


# Stops the sequence at once. Safe to call any number of times.
func abort(reason: StringName) -> void:
	if not _running:
		return
	_finish(reason)
	_wake()


func _alive(generation: int) -> bool:
	return _running and generation == _generation


func _wake() -> void:
	if _in_tick:
		_wake_pending = true
	else:
		ticked.emit()


func _finish(reason: StringName) -> void:
	_running = false
	for request_id: StringName in _time_requests.keys():
		stage.clear_time_scale(request_id)
	_time_requests.clear()
	if _open_prompt != &"":
		_open_prompt = &""
		stage.hide_prompt()
	if _open_input != &"":
		_open_input = &""
		stage.hide_input_hint()
	if _open_choice != null:
		_open_choice = null
		stage.hide_choice()
	for mode_id: StringName in _presentations.keys():
		if bool(_presentations[mode_id]):
			stage.set_presentation(mode_id, false, 0.0)
	_presentations.clear()
	stage.finish(reason)
	finished.emit(reason)


func _label_index(target: StringName) -> int:
	for i: int in sequence.steps.size():
		var step: SequenceStep = sequence.steps[i]
		if step != null and step.label == target:
			return i
	return -1


func _run_main(generation: int) -> void:
	if sequence == null:
		_finish(COMPLETED)
		return
	var strand: Strand = Strand.new(now)
	var jumps: int = 0
	_index = 0
	var steps: Array[SequenceStep] = sequence.steps
	while _index < steps.size():
		var step: SequenceStep = steps[_index]
		if step != null:
			step_started.emit(_index, step)
			if step is JumpStep:
				var jump: JumpStep = step as JumpStep
				if jump.if_result == &"" or result(jump.if_result) == jump.expected:
					_pending_jump = jump.target
			elif step.wait_for_completion:
				await _run_step(step, strand, generation)
			else:
				_launch(step, strand.time, generation)
		if not _alive(generation):
			return
		_index += 1
		if _pending_jump != &"":
			var target: StringName = _pending_jump
			_pending_jump = &""
			if target == JumpStep.END:
				break
			_index = _label_index(target)
			jumps += 1
			if _index < 0 or jumps > MAX_JUMPS:
				push_warning("Sequencer: %s: jump to %s failed (unknown label or a loop)" % [sequence.sequence_id, target])
				abort(ABORT_BAD_JUMP)
				return
	if _background.count > 0:
		await _background.done
	if _alive(generation):
		_finish(COMPLETED)


# Runs a step that does not hold up the chain; the sequence still waits for
# it before it completes.
func _launch(step: SequenceStep, start: float, generation: int) -> void:
	_background.count += 1
	_run_into_group(step, start, _background, generation)


func _run_into_group(step: SequenceStep, start: float, group: Group, generation: int) -> void:
	var strand: Strand = Strand.new(start)
	await _run_step(step, strand, generation)
	# Always counted down, even after an abort, so whoever waits returns.
	group.finish_one(strand.time)


func _run_step(step: SequenceStep, strand: Strand, generation: int) -> void:
	var skippable: bool = step.skippable
	if step is WaitStep:
		await _wait(strand, (step as WaitStep).seconds, skippable, generation)
	elif step is CameraShotStep:
		var shot: CameraShotStep = step as CameraShotStep
		stage.camera_shot(shot)
		await _wait(strand, shot.blend_time + shot.hold, skippable, generation)
	elif step is PlayAnimationStep:
		var anim: PlayAnimationStep = step as PlayAnimationStep
		var length: float = stage.play_animation(anim.actor, anim.clip, anim.speed)
		await _wait(strand, length / anim.speed, skippable, generation)
	elif step is MoveActorStep:
		await _move(step as MoveActorStep, strand, generation)
	elif step is DamageStep:
		_damage(step as DamageStep)
	elif step is PromptStep:
		await _prompt(step as PromptStep, strand, generation)
	elif step is TimeScaleStep:
		var slow: TimeScaleStep = step as TimeScaleStep
		stage.set_time_scale(slow.request_id, slow.scale)
		_time_requests[slow.request_id] = true
		if slow.duration > 0.0:
			await _wait(strand, slow.duration, skippable, generation)
			if _alive(generation) and _time_requests.has(slow.request_id):
				_time_requests.erase(slow.request_id)
				stage.clear_time_scale(slow.request_id)
	elif step is ParallelStep:
		await _parallel(step as ParallelStep, strand, generation)
	elif step is DeviceStateStep:
		var device: DeviceStateStep = step as DeviceStateStep
		stage.set_device_state(device.device_id, device.state)
	elif step is MotionTrackStep:
		var track: MotionTrackStep = step as MotionTrackStep
		var track_length: float = stage.play_motion_track(track.actor, track.track_id)
		await _wait(strand, track_length, skippable, generation)
	elif step is ClimbStep:
		var climb: ClimbStep = step as ClimbStep
		if climb.attach:
			stage.attach_climber(climb.actor, climb.carrier, climb.zone_id)
		else:
			stage.detach_climber(climb.actor)
	elif step is WaitForInputStep:
		var wait_step: WaitForInputStep = step as WaitForInputStep
		stage.show_input_hint(wait_step.action)
		await _input(strand, wait_step.action, wait_step.timeout, skippable, generation)
		if _alive(generation):
			stage.hide_input_hint()
	elif step is FaceStep:
		await _face(step as FaceStep, strand, generation)
	elif step is CameraShakeStep:
		var shake: CameraShakeStep = step as CameraShakeStep
		stage.camera_shake(shake.strength, shake.duration)
		await _wait(strand, shake.duration, skippable, generation)
	elif step is PanelStep:
		var panel: PanelStep = step as PanelStep
		stage.show_panel(panel.page_id, panel.panel_id, panel.transition)
		await _input(strand, panel.advance_action, panel.hold, skippable, generation)
	elif step is LineStep:
		var line: LineStep = step as LineStep
		stage.show_line(line.speaker_key, line.text_key, line.voice_cue)
		await _input(strand, line.advance_action, line.hold, skippable, generation)
		if _alive(generation):
			stage.hide_line()
	elif step is ChoiceStep:
		await _choose(step as ChoiceStep, strand, generation)
	elif step is BranchStep:
		_branch(step as BranchStep)
	elif step is SetFlagStep:
		var flag_step: SetFlagStep = step as SetFlagStep
		_flags[flag_step.flag] = flag_step.value
		stage.set_flag(flag_step.flag, flag_step.value, flag_step.persistent)
	elif step is EmitStep:
		var emit: EmitStep = step as EmitStep
		stage.emit_game_event(emit.event_name, emit.data)
	elif step is AudioStep:
		var audio: AudioStep = step as AudioStep
		stage.play_audio(audio.cue_id, audio.bus)
	elif step is MusicStep:
		var music: MusicStep = step as MusicStep
		stage.set_music(music.music_state, music.fade_time)
	elif step is TravelStep:
		var travel: TravelStep = step as TravelStep
		var travel_time: float = stage.travel_to(travel.mark, travel.speed)
		await _wait(strand, travel_time, skippable, generation)
		if _alive(generation):
			stage.end_travel(travel.mark)
	elif step is PresentationStep:
		var presentation: PresentationStep = step as PresentationStep
		_presentations[presentation.mode_id] = presentation.enabled
		stage.set_presentation(presentation.mode_id, presentation.enabled, presentation.fade_time)
	# LabelStep and the base class do nothing.


func _skipped(skippable: bool) -> bool:
	return _skipping and skippable


func _wait(strand: Strand, seconds: float, skippable: bool, generation: int) -> void:
	strand.time += maxf(seconds, 0.0)
	while _alive(generation) and now < strand.time - EPSILON:
		if _skipped(skippable):
			strand.time = now
			return
		await ticked


func _move(step: MoveActorStep, strand: Strand, generation: int) -> void:
	var from: Transform3D = stage.actor_transform(step.actor)
	var goal: Transform3D = stage.anchor(step.anchor) * Transform3D(Basis(Vector3.UP, deg_to_rad(step.facing_deg)), step.offset)
	var begin_time: float = strand.time
	strand.time += step.duration
	while _alive(generation) and now < strand.time - EPSILON:
		if _skipped(step.skippable):
			strand.time = maxf(now, begin_time)
			break
		var t: float = clampf((now - begin_time) / step.duration, 0.0, 1.0)
		stage.place_actor(step.actor, from.interpolate_with(goal, smoothstep(0.0, 1.0, t)))
		await ticked
	if _alive(generation):
		stage.place_actor(step.actor, goal)


func _damage(step: DamageStep) -> void:
	var factor: float = 1.0
	if step.brace_result != &"" and result(step.brace_result):
		factor = 1.0 - step.brace_reduction
	var died: bool = stage.apply_damage(step.source, step.target, step.amount * factor, step.max_hp_share * factor)
	if died:
		_results[LETHAL_RESULT] = true
		_pending_jump = step.lethal_label if step.lethal_label != &"" else JumpStep.END


func _prompt(step: PromptStep, strand: Strand, generation: int) -> void:
	_open_prompt = step.action
	_prompt_pressed = false
	stage.show_prompt(step.action, step.window, step.caption_key)
	var begin_time: float = strand.time
	strand.time += step.window
	var cut_short: bool = false
	while _alive(generation) and now < strand.time - EPSILON:
		if _prompt_pressed or _skipped(step.skippable):
			cut_short = true
			break
		await ticked
	if not _alive(generation):
		return
	var pressed: bool = _prompt_pressed
	_open_prompt = &""
	_prompt_pressed = false
	stage.hide_prompt()
	_results[step.result_name()] = pressed
	if cut_short:
		strand.time = maxf(now, begin_time)


func _parallel(step: ParallelStep, strand: Strand, generation: int) -> void:
	var group: Group = Group.new()
	group.latest = strand.time
	# Count first, so a child that ends at once cannot finish the group early.
	for child: SequenceStep in step.steps:
		if child != null and child.wait_for_completion:
			group.count += 1
	var waiting: bool = group.count > 0
	for child: SequenceStep in step.steps:
		if child == null:
			continue
		if child.wait_for_completion:
			_run_into_group(child, strand.time, group, generation)
		else:
			_launch(child, strand.time, generation)
	if waiting and group.count > 0:
		await group.done
	strand.time = maxf(strand.time, group.latest)


# Waits for press(action), for `timeout` seconds when that is positive, or for
# a skip. Returns true when the action was pressed.
func _input(strand: Strand, action: StringName, timeout: float, skippable: bool, generation: int) -> bool:
	_open_input = action
	_input_pressed = false
	var begin_time: float = strand.time
	var deadline: float = begin_time + timeout if timeout > 0.0 else INF
	var cut_short: bool = timeout <= 0.0
	while _alive(generation) and now < deadline - EPSILON:
		if _input_pressed or _skipped(skippable):
			cut_short = true
			break
		await ticked
	if not _alive(generation):
		return false
	var pressed: bool = _input_pressed
	_open_input = &""
	_input_pressed = false
	strand.time = maxf(now, begin_time) if cut_short or pressed else deadline
	return pressed


func _face(step: FaceStep, strand: Strand, generation: int) -> void:
	var from: Transform3D = stage.actor_transform(step.actor)
	var direction: Vector3 = stage.actor_transform(step.toward).origin - from.origin
	direction.y = 0.0
	var goal: Transform3D = from
	if direction.length_squared() > 0.000001:
		goal = Transform3D(Basis.looking_at(direction.normalized(), Vector3.UP), from.origin)
	var begin_time: float = strand.time
	strand.time += step.duration
	while _alive(generation) and now < strand.time - EPSILON:
		if _skipped(step.skippable):
			strand.time = maxf(now, begin_time)
			break
		var t: float = clampf((now - begin_time) / step.duration, 0.0, 1.0)
		var turned: Basis = from.basis.orthonormalized().slerp(goal.basis, smoothstep(0.0, 1.0, t))
		stage.place_actor(step.actor, Transform3D(turned, from.origin))
		await ticked
	if _alive(generation):
		stage.place_actor(step.actor, goal)


func _choose(step: ChoiceStep, strand: Strand, generation: int) -> void:
	_open_choice = step
	_chosen = -1
	stage.show_choice(step.choice_id, step.prompt_key, step.options, step.default_index, step.timeout)
	var begin_time: float = strand.time
	var deadline: float = begin_time + step.timeout if step.timeout > 0.0 else INF
	var cut_short: bool = false
	while _alive(generation) and now < deadline - EPSILON:
		if _chosen >= 0 or (_skipped(step.skippable) and step.has_default()):
			cut_short = true
			break
		await ticked
	if not _alive(generation):
		return
	var index: int = _chosen
	if index < 0:
		index = step.default_index
	_open_choice = null
	_chosen = -1
	stage.hide_choice()
	strand.time = maxf(now, begin_time) if cut_short else deadline
	if index < 0 or index >= step.options.size():
		return
	var option: ChoiceOption = step.options[index]
	_choices[step.choice_id] = option.option_id
	if option.set_flag != &"":
		_flags[option.set_flag] = true
		stage.set_flag(option.set_flag, true, false)
	stage.record_choice(step.choice_id, option.option_id)
	if option.target != &"":
		_pending_jump = option.target


func _branch(step: BranchStep) -> void:
	var holds: bool = false
	if step.flag != &"":
		var value: bool = bool(_flags[step.flag]) if _flags.has(step.flag) else stage.get_flag(step.flag)
		holds = value == step.expected
	else:
		holds = choice(step.choice_id) == step.option_id
	var next: StringName = step.target if holds else step.else_target
	if next != &"":
		_pending_jump = next
