class_name CodexRecorder
extends Node
# Writes the codex from EventBus (D-52). Not an autoload: whoever runs the
# story (S5.10) adds one before the run starts and gives the sequencer and
# StoryletSelector its `codex.world`. It records:
#
#   run_started, run_ended    the history entry of a run;
#   transition_started        the pair seen;
#   storylet_played           the storylet seen;
#   choice_made               the option taken;
#   game_event ending_reached ({"ending_id": ...}), posted by whoever plays an
#                             ending.
#
# The save is written once, later in the same frame, so everything one event
# sets off (a storylet's effects on profile variables) goes in together.
# Leaving the tree, as on quit, writes at once: a call deferred from there
# would never run.

const EVENT_ENDING_REACHED: StringName = &"ending_reached"

# Set before adding the node to use another save store or world (tests do);
# otherwise the game's profile.
var codex: Codex = null

var _save_queued: bool = false


func _enter_tree() -> void:
	if codex == null:
		codex = Codex.new(SaveService.store)
	if not codex.is_loaded():
		codex.load_profile()
	EventBus.run_started.connect(_on_run_started)
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.transition_started.connect(_on_transition_started)
	EventBus.storylet_played.connect(_on_storylet_played)
	EventBus.choice_made.connect(_on_choice_made)
	EventBus.game_event.connect(_on_game_event)


func _exit_tree() -> void:
	EventBus.run_started.disconnect(_on_run_started)
	EventBus.run_ended.disconnect(_on_run_ended)
	EventBus.transition_started.disconnect(_on_transition_started)
	EventBus.storylet_played.disconnect(_on_storylet_played)
	EventBus.choice_made.disconnect(_on_choice_made)
	EventBus.game_event.disconnect(_on_game_event)
	flush()


func flush() -> void:
	# Writes a waiting save now; does nothing when there is none.
	if not _save_queued:
		return
	_save_queued = false
	codex.save_profile()


func _queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	flush.call_deferred()


func _on_run_started(playthrough: int, length: int) -> void:
	codex.begin_run(playthrough, length)
	_queue_save()


func _on_run_ended(outcome: StringName) -> void:
	codex.end_run(outcome)
	_queue_save()


func _on_transition_started(from_id: StringName, to_id: StringName) -> void:
	# The first fight of a run has no boss to come from, so records nothing.
	if codex.record_pair(from_id, to_id):
		_queue_save()


func _on_storylet_played(storylet_id: StringName) -> void:
	if codex.record_storylet(storylet_id):
		_queue_save()


func _on_choice_made(choice_id: StringName, option_id: StringName) -> void:
	if codex.record_choice(choice_id, option_id):
		_queue_save()


func _on_game_event(event_name: StringName, data: Dictionary) -> void:
	if event_name != EVENT_ENDING_REACHED:
		return
	if codex.record_ending(StringName(str(data.get("ending_id", "")))):
		_queue_save()
