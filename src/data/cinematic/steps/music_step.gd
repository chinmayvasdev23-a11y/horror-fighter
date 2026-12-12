class_name MusicStep
extends SequenceStep
# Switches the music state (S5.5), cross-fading over `fade_time` seconds. The
# music stays on after the sequence ends; the next state replaces it. The
# step does not wait for the fade.

@export var music_state: StringName = &""
@export var fade_time: float = 1.0


func _init() -> void:
	wait_for_completion = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, music_state != &"", "music_state is empty")
	DataValidation.check(errors, fade_time >= 0.0, "fade_time must not be negative")
	return errors
