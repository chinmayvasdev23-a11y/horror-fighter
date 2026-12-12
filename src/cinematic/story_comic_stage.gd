class_name StoryComicStage
extends ComicStage
# The story stage of a run (S5.10): a ComicStage that also shows the "press to
# continue" hint under panels and lines, fills the placeholders of a beat's
# text and forwards flags, choices, events, sound and presentation modes.
# Finishing a sequence leaves the pages up, so the next beat plays on the same
# page; whoever queues the beats closes the presenter after the last.

var facts: StoryFacts = null


func _init(on_presenter: ComicPresenter, driver: Sequencer, story_facts: StoryFacts, fill: Dictionary = {}) -> void:
	super._init(on_presenter, driver)
	facts = story_facts
	presenter.text_fill = StoryFacts.translated(fill)


func finish(_reason: StringName) -> void:
	_listen(false)
	if is_instance_valid(presenter):
		presenter.hide_line()
		presenter.hide_input_hint()
		presenter.hide_choice()


func show_panel(page_id: StringName, panel_id: StringName, transition: StringName) -> void:
	super.show_panel(page_id, panel_id, transition)
	presenter.show_input_hint(InputActions.INTERACT)


func show_line(speaker_key: String, text_key: String, voice_cue: StringName) -> void:
	super.show_line(speaker_key, text_key, voice_cue)
	presenter.show_input_hint(InputActions.INTERACT)


func hide_line() -> void:
	super.hide_line()
	presenter.hide_input_hint()


func show_choice(choice_id: StringName, prompt_key: String, options: Array[ChoiceOption], default_index: int, seconds: float) -> void:
	presenter.hide_input_hint()
	super.show_choice(choice_id, prompt_key, options, default_index, seconds)


func record_choice(choice_id: StringName, option_id: StringName) -> void:
	facts.record_choice(choice_id, option_id)


func set_flag(flag: StringName, value: bool, persistent: bool) -> void:
	facts.set_flag(flag, value, persistent)


func get_flag(flag: StringName) -> bool:
	return facts.get_flag(flag)


func emit_game_event(event_name: StringName, data: Dictionary) -> void:
	facts.emit_game_event(event_name, data)


func play_audio(cue_id: StringName, _bus: StringName) -> void:
	facts.play_audio(cue_id)


func set_music(music_state: StringName, _fade_time: float) -> void:
	facts.set_music(music_state)


func set_presentation(mode_id: StringName, enabled: bool, fade_time: float) -> void:
	facts.set_presentation(mode_id, enabled, fade_time)
