class_name RailSceneDef
extends Resource
# One first-person path scene (S5.7, technical design 11.5): the line the
# player is carried along, the stops on it, the things to look at, how far the
# player may look, and the sequence that drives it all (D-19).

# Metres per second the camera never goes over, for comfort.
const MAX_SPEED: float = 2.5
# Look limits stay inside these, so the view never turns right round.
const MAX_YAW_LIMIT: float = 150.0
const MAX_PITCH_LIMIT: float = 75.0

@export var scene_id: StringName = &""
# The walked line, on the floor; the eye is `eye_height` above it.
@export var path: Curve3D = null
@export var eye_height: float = 1.6
# Walking speed (the fastest point of each travel).
@export var speed: float = 1.4
# How far the player may look either side of, above and below the resting view.
@export var yaw_limit_deg: float = 70.0
@export var pitch_up_deg: float = 40.0
@export var pitch_down_deg: float = 35.0
@export var marks: Array[RailMarkDef] = []
@export var objects: Array[RailObjectDef] = []
@export var sequence: CinematicSequence = null


func length() -> float:
	return path.get_baked_length() if path != null else 0.0


func mark(mark_id: StringName) -> RailMarkDef:
	for m: RailMarkDef in marks:
		if m != null and m.mark_id == mark_id:
			return m
	return null


func find_object(object_id: StringName) -> RailObjectDef:
	for o: RailObjectDef in objects:
		if o != null and o.object_id == object_id:
			return o
	return null


# The object that answers `option_id` of `choice_id`, or null.
func choice_object(choice_id: StringName, option_id: StringName) -> RailObjectDef:
	for o: RailObjectDef in objects:
		if o != null and o.choice_id == choice_id and o.option_id == option_id:
			return o
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, scene_id != &"", "scene_id is empty")
	DataValidation.check(errors, path != null and path.point_count >= 2 and length() > 0.0, "path needs at least two points apart")
	DataValidation.check(errors, eye_height > 0.0, "eye_height must be positive")
	DataValidation.check(errors, speed > 0.0 and speed <= MAX_SPEED, "speed must be above 0 and at most %s" % str(MAX_SPEED))
	DataValidation.in_range(errors, yaw_limit_deg, 0.0, MAX_YAW_LIMIT, "yaw_limit_deg")
	DataValidation.in_range(errors, pitch_up_deg, 0.0, MAX_PITCH_LIMIT, "pitch_up_deg")
	DataValidation.in_range(errors, pitch_down_deg, 0.0, MAX_PITCH_LIMIT, "pitch_down_deg")
	_validate_marks(errors)
	_validate_objects(errors)
	if sequence == null:
		errors.append("sequence is missing")
		return errors
	DataValidation.merge(errors, "sequence", sequence.validate())
	_validate_links(errors)
	return errors


func _validate_marks(errors: PackedStringArray) -> void:
	var ids: Dictionary = {}
	for i: int in marks.size():
		var m: RailMarkDef = marks[i]
		if m == null:
			errors.append("mark %d is empty" % i)
			continue
		DataValidation.merge(errors, "mark %s" % m.mark_id, m.validate())
		DataValidation.check(errors, not ids.has(m.mark_id), "duplicate mark_id %s" % m.mark_id)
		ids[m.mark_id] = true
		DataValidation.check(errors, path == null or m.distance <= length() + 0.01, "mark %s is past the end of the path" % m.mark_id)


func _validate_objects(errors: PackedStringArray) -> void:
	var ids: Dictionary = {}
	for i: int in objects.size():
		var o: RailObjectDef = objects[i]
		if o == null:
			errors.append("object %d is empty" % i)
			continue
		DataValidation.merge(errors, "object %s" % o.object_id, o.validate())
		DataValidation.check(errors, not ids.has(o.object_id), "duplicate object_id %s" % o.object_id)
		ids[o.object_id] = true


# Every travel step names a mark, and every choice answer names an option.
func _validate_links(errors: PackedStringArray) -> void:
	var options: Dictionary = {}
	var pending: Array[SequenceStep] = []
	pending.append_array(sequence.steps)
	while not pending.is_empty():
		var step: SequenceStep = pending.pop_back()
		if step is TravelStep:
			var travel: TravelStep = step as TravelStep
			DataValidation.check(errors, mark(travel.mark) != null, "a travel step goes to unknown mark %s" % travel.mark)
		elif step is ParallelStep:
			pending.append_array((step as ParallelStep).steps)
		elif step is ChoiceStep:
			var choice: ChoiceStep = step as ChoiceStep
			for option: ChoiceOption in choice.options:
				if option != null:
					options["%s:%s" % [choice.choice_id, option.option_id]] = true
	for o: RailObjectDef in objects:
		if o != null and o.is_choice():
			DataValidation.check(errors, options.has("%s:%s" % [o.choice_id, o.option_id]), "object %s answers %s of choice %s, which the sequence does not offer" % [o.object_id, o.option_id, o.choice_id])
