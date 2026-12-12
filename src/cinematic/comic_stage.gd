class_name ComicStage
extends SequenceStage
# The comic pages' side of a running sequence (S5.6): the Sequencer's panel,
# line, hint and choice steps are shown by a ComicPresenter, and the
# presenter's presses, choices and finds go back to the sequencer. The story
# stage (S5.10) extends this and adds audio, music, flags and the rest.
#
# The stage holds the sequencer weakly: the sequencer holds the stage.

var presenter: ComicPresenter = null

var _sequencer: WeakRef = null


func _init(on_presenter: ComicPresenter, driver: Sequencer) -> void:
	presenter = on_presenter
	_sequencer = weakref(driver)


func begin(_sequence: CinematicSequence) -> void:
	_listen(true)


func finish(_reason: StringName) -> void:
	_listen(false)
	if is_instance_valid(presenter):
		presenter.close()


func show_panel(page_id: StringName, panel_id: StringName, transition: StringName) -> void:
	presenter.show_panel(page_id, panel_id, transition)


func show_line(speaker_key: String, text_key: String, _voice_cue: StringName) -> void:
	presenter.show_line(speaker_key, text_key)


func hide_line() -> void:
	presenter.hide_line()


func show_input_hint(action: StringName) -> void:
	presenter.show_input_hint(action)


func hide_input_hint() -> void:
	presenter.hide_input_hint()


func show_choice(_choice_id: StringName, prompt_key: String, options: Array[ChoiceOption], default_index: int, seconds: float) -> void:
	presenter.show_choice(prompt_key, options, default_index, seconds)


func hide_choice() -> void:
	presenter.hide_choice()


func _listen(on: bool) -> void:
	var driver: Sequencer = _sequencer.get_ref() as Sequencer
	if driver == null or not is_instance_valid(presenter):
		return
	var links: Array = [
		[presenter.action_pressed, Callable(driver, &"press")],
		[presenter.skip_requested, Callable(driver, &"skip")],
		[presenter.choice_selected, Callable(driver, &"choose")],
		[presenter.hotspot_found, _on_hotspot_found],
	]
	for link: Array in links:
		var from: Signal = link[0]
		var to: Callable = link[1]
		if on and not from.is_connected(to):
			from.connect(to)
		elif not on and from.is_connected(to):
			from.disconnect(to)


func _on_hotspot_found(collectible_id: StringName) -> void:
	EventBus.collectible_found.emit(collectible_id)
