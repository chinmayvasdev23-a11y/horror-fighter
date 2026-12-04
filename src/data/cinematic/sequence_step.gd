class_name SequenceStep
extends Resource
# Base class for one step of a CinematicSequence (D-19). Concrete steps
# (camera shot, play animation, damage, prompt, panel, line, choice...) extend
# this class and are run by the Sequencer (technical design §11.3).

@export var label: StringName = &""
@export var skippable: bool = true
@export var wait_for_completion: bool = true


func validate() -> PackedStringArray:
	return PackedStringArray()
