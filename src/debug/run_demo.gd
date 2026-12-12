class_name RunDemo
extends Node3D
# The placeholder run (S5.10, D-54): a run of each length with the story
# between the fights, on placeholder content. The menu starts or continues a
# run; RunFlow says what comes next; comic beats play on a ComicPresenter, the
# halfway path scene in a RailScene and each fight on a FightStage. The sandbox
# opens this scene with F6.
#
# Keys: 1-4 new run, C continue (menu); F4 back to the menu, the run stays
# saved (from the menu, back to the sandbox); F8 count the fight as won (debug);
# F10 settings; Esc frees the mouse.
#
# Nothing here awaits a signal of a node it may free: story and fight move on
# from signals, so leaving for the menu at any point leaves nothing waiting.

enum Screen { MENU, STORY, CHOICE, LOADING, FIGHT, FIGHT_OVER, END }

signal screen_changed(screen: Screen)

const SANDBOX_SCENE: String = "res://scenes/sandbox/sandbox.tscn"
const CHOICE_ID: StringName = &"next_boss"
const ABORT_MENU: StringName = &"menu"
const ABORT_LEFT: StringName = &"left"
# Seconds after a fight before a press goes on, so a press meant for the fight
# does not skip its result.
const RESULT_DELAY: float = 1.0

# Set before starting a run for one that repeats (tests and captures).
var seed_override: int = -1

var flow: RunFlow = null
var codex: Codex = null
var screen: Screen = Screen.MENU
var comic: ComicPresenter = null
var sequencer: Sequencer = Sequencer.new()
var stage: FightStage = null
var rail: RailScene = null
var modes: PresentationModeDirector = null
var facts: StoryFacts = null
var settings_menu: SettingsMenu = null

# The beats still to play, the one playing, and what follows the last.
var _queue: Array[RunBeat] = []
var _beat: RunBeat = null
var _beat_done: bool = false
var _after_queue: Callable = Callable()
var _rail_holder: Node3D = null
var _result_wait: float = 0.0
# The number of the fight on screen, 1 for the run's first.
var _fight_number: int = 0
# Collectibles found since the scene opened; saving them is S6.3's.
var _found: Dictionary = {}

var _menu: CanvasLayer = null
var _buttons: Array[Button] = []
var _continue_button: Button = null
var _overlay: CanvasLayer = null
var _end_backdrop: ColorRect = null
var _big_label: Label = null
var _count_label: Label = null
var _hint_label: Label = null


func _ready() -> void:
	# The sandbox's F2 slow motion must not carry into the run.
	TimeService.release(&"debug_slow")
	var session: RunSession = RunService.session
	codex = Codex.new(session.saves)
	var recorder: CodexRecorder = CodexRecorder.new()
	recorder.name = "CodexRecorder"
	recorder.codex = codex
	add_child(recorder)
	var director: TransitionDirector = TransitionDirector.new(PlaceholderStory.storylets(), PlaceholderStory.templates())
	PlaceholderRoster.register(codex.world, director)
	flow = RunFlow.new(session, codex, director, PlaceholderRoster.ids())
	var distortion: DistortionStack = DistortionStack.new()
	distortion.name = "Distortion"
	add_child(distortion)
	modes = PresentationModeDirector.new()
	modes.name = "PresentationModes"
	modes.distortion_stack = distortion
	add_child(modes)
	facts = StoryFacts.new(codex.world, modes)
	comic = ComicPresenter.new()
	comic.name = "Comic"
	comic.add_page(PlaceholderStory.page())
	for page: ComicPageDef in PlaceholderComic.pages():
		comic.add_page(page)
	add_child(comic)
	_build_menu()
	_build_overlay()
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	add_child(settings_menu)
	sequencer.finished.connect(_on_beat_finished)
	EventBus.collectible_found.connect(_on_collectible_found)
	show_menu()


func _exit_tree() -> void:
	sequencer.abort(ABORT_LEFT)
	if EventBus.collectible_found.is_connected(_on_collectible_found):
		EventBus.collectible_found.disconnect(_on_collectible_found)


func _process(delta: float) -> void:
	_result_wait = maxf(_result_wait - delta, 0.0)
	if screen == Screen.STORY or screen == Screen.CHOICE:
		sequencer.tick(delta)
	# A sequence can finish inside play(), so it is taken up here.
	if _beat_done:
		_beat_done = false
		if screen == Screen.CHOICE:
			_take_choice()
		else:
			_end_beat()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and screen == Screen.FIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if _key(event as InputEventKey):
			return
	if event.is_action_pressed(InputActions.INTERACT) or event.is_action_pressed(&"ui_accept"):
		press_on()


# --- What the player does ---------------------------------------------------

func show_menu() -> void:
	sequencer.abort(ABORT_MENU)
	_queue.clear()
	_beat = null
	_beat_done = false
	_after_queue = Callable()
	_close_rail()
	comic.close()
	_close_stage()
	_result_wait = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_continue_button.visible = flow.has_saved_run()
	_set_screen(Screen.MENU)
	_focus_first.call_deferred()


func start_run(length: int) -> bool:
	if screen != Screen.MENU or not flow.start(length, seed_override):
		return false
	_continue_run()
	return true


func continue_run() -> bool:
	if screen != Screen.MENU or not flow.resume():
		return false
	_continue_run()
	return true


# Goes on from a fight's result or the end screen.
func press_on() -> void:
	if _result_wait > 0.0:
		return
	if screen == Screen.FIGHT_OVER:
		_close_stage()
		_continue_run()
	elif screen == Screen.END:
		show_menu()


# Debug: counts the fight on screen as won.
func debug_win() -> void:
	if screen != Screen.FIGHT:
		return
	stage.world.paused = true
	_on_fight_ended(Encounter.OUTCOME_VICTORY)


func _key(key: InputEventKey) -> bool:
	var code: Key = key.physical_keycode
	if code == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif code == KEY_F10:
		settings_menu.toggle()
	elif code == KEY_F4:
		# A load cannot be cut short from here (see FightSelect).
		if screen == Screen.MENU:
			get_tree().change_scene_to_file.call_deferred(SANDBOX_SCENE)
		elif screen != Screen.LOADING:
			show_menu()
	elif code == KEY_F8:
		debug_win()
	elif screen == Screen.MENU and code == KEY_C:
		continue_run()
	elif screen == Screen.MENU and code >= KEY_1 and code < KEY_1 + flow.session.config.lengths.size():
		start_run(flow.session.config.lengths[int(code - KEY_1)])
	else:
		return false
	return true


# --- The run ----------------------------------------------------------------

func _continue_run() -> void:
	match flow.step():
		RunFlow.Step.AFTERMATH:
			_play(flow.aftermath(), _finish_aftermath)
		RunFlow.Step.CHOOSE:
			_offer_choice()
		RunFlow.Step.APPROACH:
			_play(flow.approach(), _finish_approach)
		RunFlow.Step.FIGHT:
			_start_fight()
		RunFlow.Step.ENDING:
			var beats: Array[RunBeat] = flow.ending()
			_play(beats, _finish_ending.bind(beats))
		_:
			_show_end()


func _finish_aftermath() -> void:
	flow.finish_aftermath()
	_continue_run()


func _finish_approach() -> void:
	flow.finish_approach()
	_continue_run()


func _finish_ending(beats: Array[RunBeat]) -> void:
	flow.finish_ending(beats)
	_show_end()


func _show_end() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_result_wait = RESULT_DELAY
	_set_screen(Screen.END)
	var beaten: int = flow.session.boss_index()
	_big_label.text = "%s\n%s\n%s" % [tr("RUN_COMPLETE"), tr("RUN_END_BEATEN") % beaten, tr("RUN_PRESS_ON")]


# --- Story ------------------------------------------------------------------

func _play(beats: Array[RunBeat], then: Callable) -> void:
	_queue = beats.duplicate()
	_after_queue = then
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_screen(Screen.STORY)
	_next_beat()


func _next_beat() -> void:
	if _queue.is_empty():
		_beat = null
		comic.close()
		var then: Callable = _after_queue
		_after_queue = Callable()
		then.call()
		return
	_beat = _queue.pop_front()
	if _beat.storylet != null and _beat.storylet.id == PlaceholderStory.MIDPOINT:
		_play_rail(_beat)
	else:
		sequencer.play(_beat.sequence, StoryComicStage.new(comic, sequencer, facts, _beat.fill))


func _end_beat() -> void:
	if _beat == null:
		return
	_close_rail()
	flow.beat_played(_beat)
	_next_beat()


func _play_rail(beat: RunBeat) -> void:
	comic.close()
	_rail_holder = Node3D.new()
	_rail_holder.name = "Path"
	add_child(_rail_holder)
	PlaceholderRail.build_world(_rail_holder)
	rail = RailScene.new()
	rail.name = "RailScene"
	rail.stage_factory = _rail_stage
	_rail_holder.add_child(rail)
	rail.finished.connect(_on_beat_finished)
	var def: RailSceneDef = PlaceholderStory.rail_scene()
	def.sequence = beat.sequence
	rail.play(def, _found.keys())


func _rail_stage(view: RailView, driver: Sequencer) -> RailStage:
	return StoryRailStage.new(view, driver, facts)


func _close_rail() -> void:
	if _rail_holder != null and is_instance_valid(_rail_holder):
		remove_child(_rail_holder)
		_rail_holder.queue_free()
	_rail_holder = null
	rail = null


# The next boss: the choice is offered by the clue of each candidate's two
# motifs, never by name (D-54).
func _offer_choice() -> void:
	var offered: Array[BossCandidate] = flow.candidates()
	if offered.size() == 1:
		flow.choose(offered[0].boss_id)
		_continue_run()
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_screen(Screen.CHOICE)
	sequencer.play(_choice_sequence(offered), StoryComicStage.new(comic, sequencer, facts))


func _choice_sequence(offered: Array[BossCandidate]) -> CinematicSequence:
	var panel: PanelStep = PanelStep.new()
	panel.page_id = PlaceholderStory.PAGE
	panel.panel_id = PlaceholderStory.PANEL_BEFORE
	panel.transition = ComicReveal.FADE
	panel.hold = PlaceholderStory.PANEL_HOLD
	var choice: ChoiceStep = ChoiceStep.new()
	choice.choice_id = CHOICE_ID
	choice.prompt_key = "RUN_CHOICE_PROMPT"
	# The choice decides the run: skipping the story must not make it.
	choice.skippable = false
	var options: Array[ChoiceOption] = []
	for candidate: BossCandidate in offered:
		var option: ChoiceOption = ChoiceOption.new()
		option.option_id = candidate.boss_id
		# Already translated; tr() hands unknown text back unchanged.
		option.text_key = clue_text(candidate)
		options.append(option)
	choice.options = options
	var steps: Array[SequenceStep] = [panel, choice]
	var out: CinematicSequence = CinematicSequence.new()
	out.sequence_id = &"run_choice"
	out.steps = steps
	return out


func clue_text(candidate: BossCandidate) -> String:
	var other: String = ""
	for tag: String in PlaceholderRoster.tags_of(candidate.boss_id):
		if tag != candidate.clue_tag:
			other = tag
	return tr("RUN_CLUE").format({"a": StoryFacts.tag_text(candidate.clue_tag), "b": StoryFacts.tag_text(other)})


func _take_choice() -> void:
	var chosen: StringName = sequencer.choice(CHOICE_ID)
	comic.close()
	if not flow.choose(chosen):
		GameLog.error(&"run", "the run refused the chosen boss '%s'" % chosen)
		show_menu()
		return
	_continue_run()


func _on_beat_finished(reason: StringName) -> void:
	if reason != ABORT_MENU and reason != ABORT_LEFT:
		_beat_done = true


func _on_collectible_found(collectible_id: StringName) -> void:
	_found[collectible_id] = true
	comic.set_found([collectible_id])


# --- Fights -----------------------------------------------------------------

func _start_fight() -> void:
	var attempt: int = flow.begin_fight()
	if attempt < 0:
		GameLog.error(&"run", "could not begin the fight with '%s'" % flow.next_boss)
		show_menu()
		return
	var boss: StringName = flow.next_boss
	_fight_number = flow.session.boss_index() + 1
	comic.close()
	_set_screen(Screen.LOADING)
	stage = FightStage.new()
	stage.name = "Fight"
	add_child(stage)
	stage.build(attempt, flow.session.boss_index(), flow.session.plan.run_seed, {boss: PlaceholderRoster.tint_of(boss)})
	var built: FightStage = stage
	await get_tree().process_frame
	# Closed meanwhile: whoever closed it has moved on.
	if stage != built:
		return
	stage.rig.camera.make_current()
	stage.presenter.loaded.connect(_on_fight_loaded)
	stage.presenter.load_failed.connect(_on_fight_load_failed)
	# Not awaited: the signals above report it, and a stage closed while it
	# loads leaves nothing here waiting.
	stage.presenter.load_encounter(PlaceholderRoster.encounter(boss), {boss: PlaceholderRoster.boss(boss)}, stage.world, stage.player)


func _on_fight_loaded() -> void:
	stage.presenter.encounter.ended.connect(_on_fight_ended)
	stage.start_feel()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_screen(Screen.FIGHT)


func _on_fight_load_failed(errors: PackedStringArray) -> void:
	GameLog.error(&"run", "the fight did not load: %s" % str(errors))
	_set_screen(Screen.FIGHT_OVER)
	_result_wait = INF
	_big_label.text = tr("RUN_LOAD_FAILED")


func _on_fight_ended(outcome: StringName) -> void:
	if screen != Screen.FIGHT:
		return
	if not flow.finish_fight(outcome):
		return
	_result_wait = RESULT_DELAY
	_set_screen(Screen.FIGHT_OVER)
	var won: bool = outcome == Encounter.OUTCOME_VICTORY
	_big_label.text = "%s\n%s" % [tr("RUN_VICTORY" if won else "RUN_DEFEAT"), tr("RUN_PRESS_ON")]


# The stage leaves the tree before it is freed, so its CombatWorld and actors
# unregister before the next fight's register (AGENTS.md).
func _close_stage() -> void:
	if stage != null and is_instance_valid(stage):
		remove_child(stage)
		stage.queue_free()
	stage = null


# --- UI ---------------------------------------------------------------------

func _set_screen(next: Screen) -> void:
	screen = next
	_menu.visible = next == Screen.MENU
	_overlay.visible = next != Screen.MENU
	_big_label.text = ""
	_big_label.visible = next == Screen.FIGHT_OVER or next == Screen.END
	_end_backdrop.visible = next == Screen.END
	var fighting: bool = next == Screen.FIGHT or next == Screen.FIGHT_OVER or next == Screen.LOADING
	_count_label.visible = fighting
	if fighting:
		_count_label.text = tr("RUN_COUNT") % [_fight_number, flow.session.plan.length]
	_hint_label.visible = fighting
	screen_changed.emit(next)


func _build_menu() -> void:
	_menu = CanvasLayer.new()
	_menu.name = "Menu"
	_menu.layer = 45
	add_child(_menu)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(0.03, 0.03, 0.04)
	_menu.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var title: Label = Label.new()
	title.text = tr("RUN_TITLE")
	column.add_child(title)
	for length: int in flow.session.config.lengths:
		var button: Button = Button.new()
		button.text = tr("RUN_NEW") % length
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(start_run.bind(length))
		column.add_child(button)
		_buttons.append(button)
	_continue_button = Button.new()
	_continue_button.text = tr("RUN_CONTINUE")
	_continue_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_continue_button.pressed.connect(continue_run)
	column.add_child(_continue_button)
	var hint: Label = Label.new()
	hint.text = tr("RUN_MENU_HINT")
	column.add_child(hint)
	_menu.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


# Deferred: the menu may have left the tree or the screen by then.
func _focus_first() -> void:
	if screen != Screen.MENU:
		return
	var first: Button = _continue_button if _continue_button.visible else _buttons[0]
	if first.is_inside_tree():
		first.grab_focus()


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "RunOverlay"
	_overlay.layer = 40
	add_child(_overlay)
	_end_backdrop = ColorRect.new()
	_end_backdrop.color = Color(0.03, 0.03, 0.04)
	_end_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_end_backdrop)
	_end_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var small: LabelSettings = LabelSettings.new()
	small.font_size = 13
	small.outline_size = 4
	small.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	_hint_label = Label.new()
	_hint_label.text = tr("RUN_FIGHT_HINT")
	_hint_label.label_settings = small
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overlay.add_child(_hint_label)
	# Bottom-right, clear of the HUD's player panel at bottom-left.
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_count_label = Label.new()
	_count_label.label_settings = small
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlay.add_child(_count_label)
	_count_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	var big: LabelSettings = LabelSettings.new()
	big.font_size = 30
	big.outline_size = 6
	big.outline_color = Color(0.0, 0.0, 0.0, 0.9)
	_big_label = Label.new()
	_big_label.label_settings = big
	_big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_big_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_overlay.add_child(_big_label)
	_big_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
