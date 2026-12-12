extends Node3D
# Plays the placeholder first-person path scene (S5.7) so its walk, look and
# gaze can be judged by hand: run scenes/sandbox/rail_demo.tscn. Look with the
# mouse, right stick or WASD; E or left click selects; Enter skips; Escape frees
# the mouse. It starts again a moment after it ends.

const RESTART_AFTER: float = 2.0

var rail: RailScene = null

var _restart: float = -1.0


func _ready() -> void:
	PlaceholderRail.build_world(self)
	rail = RailScene.new()
	rail.name = "RailScene"
	add_child(rail)
	rail.finished.connect(_on_finished)
	rail.play(PlaceholderRail.definition())


func _process(delta: float) -> void:
	if _restart < 0.0:
		return
	_restart -= delta
	if _restart < 0.0:
		rail.play(PlaceholderRail.definition())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.PAUSE):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_finished(reason: StringName) -> void:
	if reason == Sequencer.COMPLETED:
		_restart = RESTART_AFTER
