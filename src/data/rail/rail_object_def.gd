class_name RailObjectDef
extends Resource
# Something in a first-person path scene the player can look at (S5.7,
# technical design 11.5). It is picked by a ray from the eye through a sphere
# of `radius` at `position`, and acts after being looked at for `dwell`
# seconds, or at once when the player selects it. One of three kinds:
# - a choice answer: `choice_id` and `option_id` name an option of a ChoiceStep
#   in the scene's sequence; it only reacts while that choice is open.
# - a hidden collectible: `collectible_id`; nothing marks it until it is looked at.
# - something to examine: `line_key` is shown and/or `set_flag` is set, once.

# Shorter than this is picked by accident while looking around.
const MIN_DWELL: float = 0.3
const MAX_DWELL: float = 5.0

@export var object_id: StringName = &""
@export var position: Vector3 = Vector3.ZERO
@export var radius: float = 0.35
@export var max_distance: float = 6.0
@export var dwell: float = 1.0
# Translation key of the name shown under the reticle; may be empty.
@export var label_key: String = ""
@export var line_key: String = ""
@export var set_flag: StringName = &""
@export var collectible_id: StringName = &""
@export var choice_id: StringName = &""
@export var option_id: StringName = &""


func is_choice() -> bool:
	return choice_id != &""


func is_collectible() -> bool:
	return collectible_id != &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, object_id != &"", "object_id is empty")
	DataValidation.check(errors, radius > 0.0, "radius must be positive")
	DataValidation.check(errors, max_distance > 0.0, "max_distance must be positive")
	DataValidation.in_range(errors, dwell, MIN_DWELL, MAX_DWELL, "dwell")
	DataValidation.check(errors, (choice_id == &"") == (option_id == &""), "a choice answer needs both choice_id and option_id")
	if is_choice():
		DataValidation.check(errors, line_key == "" and set_flag == &"" and collectible_id == &"", "a choice answer does nothing else (the option sets flags)")
	else:
		DataValidation.check(errors, line_key != "" or set_flag != &"" or collectible_id != &"", "the object does nothing when looked at")
	return errors
