extends SceneTree
# Saves the project's audio bus layout (src/audio/audio_bus_setup.gd) as
# res://default_bus_layout.tres, the file Godot loads at start-up. Run it
# after changing AudioBusSetup.
#
#   godot --headless --path . -s res://tools/headless/export_audio_bus_layout.gd

const PATH: String = "res://default_bus_layout.tres"


func _initialize() -> void:
	# Start from a clean server: keep only Master, then build the rest.
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	for i: int in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		AudioServer.remove_bus_effect(0, i)
	AudioBusSetup.ensure()
	var layout: AudioBusLayout = AudioServer.generate_bus_layout()
	var err: Error = ResourceSaver.save(layout, PATH)
	print("export_audio_bus_layout: %s (%d buses)" % [error_string(err), AudioServer.bus_count])
	quit(0 if err == OK else 1)
