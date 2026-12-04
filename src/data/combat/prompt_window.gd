class_name PromptWindow
extends Resource
# A timed button prompt inside a special's sequence (D-09).
# BRACE (player is the victim): pressing in time cuts the special's damage by
# effect (0.25-0.30). RESONANCE (player is the attacker): pressing in time adds
# effect (0.10) of the target's max posture.

enum Kind { BRACE, RESONANCE }

@export var kind: Kind = Kind.BRACE
@export var time: float = 0.8
@export var length: float = 0.25
@export var action: StringName = &"guard"
@export var effect: float = 0.28


func contains(t: float) -> bool:
	return t >= time and t < time + length


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, length > 0.0, "prompt length must be above 0")
	DataValidation.check(errors, effect >= 0.0 and effect <= 1.0, "prompt effect must be in [0, 1]")
	return errors
