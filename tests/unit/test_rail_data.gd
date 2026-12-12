extends TestCase
# S5.7: the path scene data checks itself, and the sequencer's travel step.


# Records what a travel step asks of the stage.
class TravelLog:
	extends SequenceStage
	var calls: Array = []

	func travel_to(mark: StringName, _speed: float) -> float:
		calls.append("to %s" % mark)
		return 2.0

	func end_travel(mark: StringName) -> void:
		calls.append("end %s" % mark)


func test_the_placeholder_scene_is_valid() -> void:
	assert_eq(PlaceholderRail.definition().validate(), PackedStringArray())


func test_every_placeholder_string_has_an_english_line() -> void:
	var scene: RailSceneDef = PlaceholderRail.definition()
	var keys: Array = ["RAIL_CONTINUE_HINT"]
	for object: RailObjectDef in scene.objects:
		keys.append(object.label_key)
		keys.append(object.line_key)
	for step: SequenceStep in scene.sequence.steps:
		if step is LineStep:
			keys.append((step as LineStep).text_key)
			keys.append((step as LineStep).speaker_key)
		elif step is ChoiceStep:
			keys.append((step as ChoiceStep).prompt_key)
			for option: ChoiceOption in (step as ChoiceStep).options:
				keys.append(option.text_key)
	for key: String in keys:
		if key != "":
			assert_ne(str(TranslationServer.translate(key)), key, "no line for " + key)


func test_bad_scenes_are_reported() -> void:
	var scene: RailSceneDef = PlaceholderRail.definition()
	scene.speed = 9.0
	scene.marks[1].distance = 50.0
	(scene.sequence.steps[0] as TravelStep).mark = &"nowhere"
	scene.find_object(&"left_door").option_id = &"middle"
	scene.find_object(&"portrait").dwell = 0.05
	scene.find_object(&"doll").collectible_id = &""
	scene.find_object(&"doll").line_key = ""
	var found: String = "\n".join(scene.validate())
	for part: String in ["speed", "past the end", "unknown mark nowhere", "does not offer", "dwell", "does nothing"]:
		assert_true(found.contains(part), "expected '%s' in:\n%s" % [part, found])


func test_a_scene_needs_a_path_and_a_sequence() -> void:
	var scene: RailSceneDef = RailSceneDef.new()
	scene.scene_id = &"empty"
	var found: String = "\n".join(scene.validate())
	assert_true(found.contains("path"))
	assert_true(found.contains("sequence is missing"))


func test_a_choice_answer_does_nothing_else() -> void:
	var object: RailObjectDef = RailObjectDef.new()
	object.object_id = &"door"
	object.choice_id = &"which"
	assert_true("\n".join(object.validate()).contains("both"))
	object.option_id = &"left"
	assert_eq(object.validate(), PackedStringArray())
	object.line_key = "RAIL_PORTRAIT"
	assert_false(object.validate().is_empty())


func test_travel_waits_for_the_walk_then_arrives() -> void:
	var stage: TravelLog = TravelLog.new()
	var sequencer: Sequencer = Sequencer.new()
	sequencer.play(_one_travel(), stage)
	for i: int in 110:
		sequencer.tick(1.0 / 60.0)
	assert_eq(stage.calls, ["to a"], "still walking")
	for i: int in 12:
		sequencer.tick(1.0 / 60.0)
	assert_eq(stage.calls, ["to a", "end a"])
	assert_false(sequencer.is_running())


func test_a_skipped_travel_still_ends_at_the_mark() -> void:
	var stage: TravelLog = TravelLog.new()
	var sequencer: Sequencer = Sequencer.new()
	sequencer.play(_one_travel(), stage)
	sequencer.skip()
	assert_eq(stage.calls, ["to a", "end a"])
	assert_false(sequencer.is_running())


func test_an_aborted_travel_does_not_jump_to_the_mark() -> void:
	var stage: TravelLog = TravelLog.new()
	var sequencer: Sequencer = Sequencer.new()
	sequencer.play(_one_travel(), stage)
	sequencer.abort(&"left")
	assert_eq(stage.calls, ["to a"])


func _one_travel() -> CinematicSequence:
	var step: TravelStep = TravelStep.new()
	step.mark = &"a"
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"walk"
	var steps: Array[SequenceStep] = [step]
	sequence.steps = steps
	return sequence
