class_name StoryFacts
extends RefCounted
# What the story steps of a sequence change outside the presenter showing it
# (S5.10): flags and choices go to the world state, events to EventBus, sound
# and music to the audio director and presentation modes to their director.
# StoryComicStage (comic pages) and StoryRailStage (path scenes) forward to one.

var world: WorldState = null
# Null in a scene with no presentation modes.
var modes: PresentationModeDirector = null


func _init(world_state: WorldState, mode_director: PresentationModeDirector = null) -> void:
	world = world_state
	modes = mode_director


# A persistent flag goes to the profile, any other to the run (D-51).
func set_flag(flag: StringName, value: bool, persistent: bool) -> void:
	world.set_var(flag, value, WorldState.Scope.PROFILE if persistent else WorldState.Scope.RUN)


func get_flag(flag: StringName) -> bool:
	return world.has_flag(flag)


func record_choice(choice_id: StringName, option_id: StringName) -> void:
	world.record_choice(choice_id, option_id)
	EventBus.choice_made.emit(choice_id, option_id)


func emit_game_event(event_name: StringName, data: Dictionary) -> void:
	EventBus.post(event_name, data)


func play_audio(cue_id: StringName) -> void:
	AudioDirector.post(cue_id)


func set_music(music_state: StringName) -> void:
	AudioDirector.set_state(MusicParams.SECTION_GROUP, music_state)


func set_presentation(mode_id: StringName, enabled: bool, fade: float) -> void:
	if modes != null and is_instance_valid(modes):
		modes.set_mode(mode_id, enabled, fade)


# A beat's placeholder values ready to format a line with (D-53): from_name and
# to_name are translation keys and shared a motif tag.
static func translated(fill: Dictionary) -> Dictionary:
	var out: Dictionary = fill.duplicate()
	for key: String in ["from_name", "to_name"]:
		if out.has(key):
			out[key] = String(TranslationServer.translate(StringName(str(out[key]))))
	var shared: String = str(out.get("shared", ""))
	if shared != "":
		out["shared"] = tag_text(shared)
	return out


# A motif tag as the player reads it.
static func tag_text(tag: String) -> String:
	return String(TranslationServer.translate(StringName("TAG_" + tag.to_upper())))
