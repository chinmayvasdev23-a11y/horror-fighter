class_name RunConfig
extends Resource
# Run structure (D-24, revised). The run lengths the player can choose from at
# the start of a run, like a difficulty setting. Difficulty does not depend on
# the length; it depends on the boss's position in the run (see RunScaling).

@export var lengths: PackedInt32Array = PackedInt32Array([13, 17, 23, 29])
@export var default_length: int = 13


func is_valid_length(n: int) -> bool:
	return lengths.has(n)


func longest() -> int:
	var best: int = 0
	for n: int in lengths:
		best = maxi(best, n)
	return best


func minimum_roster() -> int:
	# Every run is a subset, so the roster must be larger than the longest run.
	return longest() + 1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, not lengths.is_empty(), "no run lengths")
	for n: int in lengths:
		DataValidation.check(errors, n >= 2, "run length %d is below 2" % n)
	DataValidation.check(errors, is_valid_length(default_length), "default_length %d is not in lengths" % default_length)
	return errors
