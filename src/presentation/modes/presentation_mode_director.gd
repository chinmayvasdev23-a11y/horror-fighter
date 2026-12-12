class_name PresentationModeDirector
extends Node
# The presentation mode node (technical design 11.6, S5.8): a thin wrapper
# round `PresentationModeController`. Not an autoload: the scene that plays
# story sequences adds one, and its `SequenceStage.set_presentation()` calls
# `set_mode()` (the story stage, S5.10, does the forwarding).
#
# Every frame it advances the fades in real seconds (hit-stop and slow motion
# do not stretch them) and sends the blended look on:
# - `look.image` to the distortion stack's overlay, so comfort settings and the
#   telegraph mask (D-22) apply to it as to the Dread Director's channels;
# - `look.bus_muffle` to the audio director's low-pass floors;
# - `look_changed` for everything else (comic panels, the UI) to read.
# Leaving the tree puts the stack and the audio back as they were.

signal look_changed(look: PresentationLook)

const MODE_DIR: String = "res://content/presentation"

var controller: PresentationModeController = PresentationModeController.new()
var distortion_stack: DistortionStack = null
# False in a test that has no audio director to send to.
var drive_audio: bool = true
# The look sent last.
var look: PresentationLook = PresentationLook.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_modes(MODE_DIR)


func _exit_tree() -> void:
	controller.clear(0.0)
	look = PresentationLook.new()
	_apply()


# Loads every PresentationMode .tres in a folder. Returns how many were added.
func load_modes(dir: String) -> int:
	var added: int = 0
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".tres"):
			continue
		var mode: PresentationMode = load(dir.path_join(file)) as PresentationMode
		if mode != null and controller.add_mode(mode):
			added += 1
	return added


# Switches a mode on or off over `fade` seconds (negative: the mode's default).
func set_mode(mode_id: StringName, enabled: bool, fade: float = -1.0) -> bool:
	var found: bool = controller.set_mode(mode_id, enabled, fade)
	if found:
		step(0.0)
	return found


func _process(delta: float) -> void:
	# Real seconds: undo the global time scale that slow motion may set.
	step(delta / maxf(Engine.time_scale, 0.001))


# One frame of `delta` real seconds. _process calls it; tests call it directly.
func step(delta: float) -> void:
	if controller.is_idle() and look.is_neutral():
		return
	controller.advance(delta)
	look = controller.look()
	_apply()
	look_changed.emit(look)


func _apply() -> void:
	if distortion_stack != null:
		distortion_stack.set_overlay(look.image)
	if drive_audio and AudioDirector.core != null:
		AudioDirector.set_muffle_floors(look.bus_muffle)
