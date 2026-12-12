class_name RailStage
extends SequenceStage
# A first-person path scene's side of a running sequence (S5.7): the
# Sequencer's travel, line, hint, choice and shake steps are carried out by a
# RailView, and the view's presses, choices and finds go back to the sequencer.
# Flags are kept here until the story stage (S5.10) puts them in the world
# state, and the rest (audio, music, presentation) is for it to add.
#
# The stage holds the sequencer weakly: the sequencer holds the stage.

const EVENT_EXAMINED: StringName = &"rail_object_examined"

var view: RailView = null
# flag -> bool, from the sequence and from things looked at.
var flags: Dictionary = {}

var _sequencer: WeakRef = null


func _init(on_view: RailView, driver: Sequencer) -> void:
	view = on_view
	_sequencer = weakref(driver)


func begin(_sequence: CinematicSequence) -> void:
	_listen(true)


func finish(_reason: StringName) -> void:
	_listen(false)
	if is_instance_valid(view):
		view.close()


func travel_to(mark: StringName, speed: float) -> float:
	return view.travel_to(mark, speed)


func end_travel(mark: StringName) -> void:
	view.end_travel(mark)


func camera_shake(strength: float, duration: float) -> void:
	view.add_shake(strength, duration)


func show_line(speaker_key: String, text_key: String, _voice_cue: StringName) -> void:
	view.show_line(speaker_key, text_key)


func hide_line() -> void:
	view.hide_line()


func show_input_hint(action: StringName) -> void:
	view.show_input_hint(action)


func hide_input_hint() -> void:
	view.hide_input_hint()


# The default answer is the sequencer's business (a timeout or a skip).
func show_choice(choice_id: StringName, prompt_key: String, options: Array[ChoiceOption], _default_index: int, seconds: float) -> void:
	view.show_choice(choice_id, prompt_key, options, seconds)


func hide_choice() -> void:
	view.hide_choice()


func set_flag(flag: StringName, value: bool, _persistent: bool) -> void:
	flags[flag] = value


func get_flag(flag: StringName) -> bool:
	return bool(flags.get(flag, false))


func emit_game_event(event_name: StringName, data: Dictionary) -> void:
	EventBus.post(event_name, data)


func _listen(on: bool) -> void:
	var driver: Sequencer = _sequencer.get_ref() as Sequencer
	if driver == null or not is_instance_valid(view):
		return
	var links: Array = [
		[view.action_pressed, Callable(driver, &"press")],
		[view.skip_requested, Callable(driver, &"skip")],
		[view.choice_selected, Callable(driver, &"choose")],
		[view.object_activated, _on_object_activated],
		[view.hotspot_found, _on_hotspot_found],
	]
	for link: Array in links:
		var from: Signal = link[0]
		var to: Callable = link[1]
		if on and not from.is_connected(to):
			from.connect(to)
		elif not on and from.is_connected(to):
			from.disconnect(to)


func _on_object_activated(object_id: StringName) -> void:
	var object: RailObjectDef = view.def.find_object(object_id)
	if object == null:
		return
	if object.set_flag != &"":
		flags[object.set_flag] = true
	EventBus.post(EVENT_EXAMINED, {"scene_id": view.def.scene_id, "object_id": object_id})


func _on_hotspot_found(collectible_id: StringName) -> void:
	EventBus.collectible_found.emit(collectible_id)
