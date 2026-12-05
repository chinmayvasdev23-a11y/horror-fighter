class_name ArenaSwapSpec
extends Resource
# How a phase moves the fight somewhere else (D-18).
# IN_PLACE toggles node groups in the current arena with no loading.
# STREAMED preloads target_scene once boss HP drops below preload_hp_pct and
# travels through a cutscene or a traversal segment (with collectible slots).

enum Kind { NONE, IN_PLACE, STREAMED }
enum Transit { CUTSCENE, TRAVERSAL }

@export var kind: Kind = Kind.NONE
@export_file("*.tscn") var target_scene: String = ""
@export_range(0.0, 1.0, 0.01) var preload_hp_pct: float = 0.65
@export var transit: Transit = Transit.CUTSCENE
@export var transit_sequence: CinematicSequence
@export_file("*.tscn") var traversal_scene: String = ""
@export var groups_on: PackedStringArray = PackedStringArray()
@export var groups_off: PackedStringArray = PackedStringArray()
@export var checkpoint: bool = true


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if kind == Kind.STREAMED:
		DataValidation.check(errors, not target_scene.is_empty(), "STREAMED swap needs target_scene")
		if transit == Transit.TRAVERSAL:
			DataValidation.check(errors, not traversal_scene.is_empty(), "TRAVERSAL transit needs traversal_scene")
		else:
			DataValidation.check(errors, transit_sequence != null, "CUTSCENE transit needs transit_sequence")
	if kind == Kind.IN_PLACE:
		DataValidation.check(errors, not (groups_on.is_empty() and groups_off.is_empty()), "IN_PLACE swap changes no groups")
	for group: String in groups_on:
		DataValidation.check(errors, not groups_off.has(group), "group %s is in both groups_on and groups_off" % group)
	return errors
