extends Node
# Entry scene. Applies render settings, then opens the first playable scene.
# Until the sandbox exists (build plan P1.17) it shows a short status screen.

const FIRST_SCENES := [
	"res://scenes/sandbox/sandbox.tscn",
]


func _ready() -> void:
	RenderSettings.apply_to(get_viewport())
	for path: String in FIRST_SCENES:
		if ResourceLoader.exists(path):
			get_tree().change_scene_to_file.call_deferred(path)
			return
	_show_status()


func _show_status() -> void:
	var label: Label = Label.new()
	label.text = "Horror Boss Fighter: core build.\nRun the tests with tools/run_tests.sh (see README.md)."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(label)
