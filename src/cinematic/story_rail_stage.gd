class_name StoryRailStage
extends RailStage
# A path scene's story stage (S5.10): a RailStage whose flags, choices, events,
# sound and presentation modes reach the game through StoryFacts.

var facts: StoryFacts = null


func _init(on_view: RailView, driver: Sequencer, story_facts: StoryFacts) -> void:
	super._init(on_view, driver)
	facts = story_facts


func set_flag(flag: StringName, value: bool, persistent: bool) -> void:
	super.set_flag(flag, value, persistent)
	facts.set_flag(flag, value, persistent)


func get_flag(flag: StringName) -> bool:
	return super.get_flag(flag) or facts.get_flag(flag)


func record_choice(choice_id: StringName, option_id: StringName) -> void:
	facts.record_choice(choice_id, option_id)


func emit_game_event(event_name: StringName, data: Dictionary) -> void:
	facts.emit_game_event(event_name, data)


func play_audio(cue_id: StringName, _bus: StringName) -> void:
	facts.play_audio(cue_id)


func set_music(music_state: StringName, _fade_time: float) -> void:
	facts.set_music(music_state)


func set_presentation(mode_id: StringName, enabled: bool, fade_time: float) -> void:
	facts.set_presentation(mode_id, enabled, fade_time)


func _on_object_activated(object_id: StringName) -> void:
	super._on_object_activated(object_id)
	var object: RailObjectDef = view.def.find_object(object_id)
	if object != null and object.set_flag != &"":
		facts.set_flag(object.set_flag, true, false)
