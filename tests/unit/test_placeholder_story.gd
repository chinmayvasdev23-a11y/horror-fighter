extends TestCase
# S5.10: the placeholder storylets, bridge templates and page of a run.

var world: WorldState
var director: TransitionDirector


func before_each() -> void:
	world = WorldState.new()
	director = TransitionDirector.new(PlaceholderStory.storylets(), PlaceholderStory.templates())
	PlaceholderRoster.register(world, director)
	world.start_run(13, 1)


func test_storylets_templates_and_page_validate() -> void:
	for entry: Variant in director.storylets:
		var storylet: Storylet = entry as Storylet
		assert_empty(storylet.validate(), "%s" % storylet.id)
	for entry: Variant in director.templates:
		var template: BridgeTemplate = entry as BridgeTemplate
		assert_empty(template.validate(), "%s" % template.id)
	assert_empty(PlaceholderStory.page().validate())
	assert_empty(PlaceholderStory.rail_scene().validate())


func test_every_line_has_english_text() -> void:
	var sequences: Array[CinematicSequence] = []
	for entry: Variant in director.storylets:
		sequences.append((entry as Storylet).sequence)
	for entry: Variant in director.templates:
		sequences.append((entry as BridgeTemplate).sequence)
	var lines: int = 0
	for sequence: CinematicSequence in sequences:
		for step: SequenceStep in sequence.steps:
			if step is LineStep:
				lines += 1
				var key: String = (step as LineStep).text_key
				assert_ne(tr(key), key, "%s in %s" % [key, sequence.sequence_id])
	assert_gt(float(lines), 20.0)


func test_every_pair_gets_a_bridge_with_nothing_left_to_fill() -> void:
	var rng: DeterministicRng = DeterministicRng.new(7)
	var fallbacks: int = 0
	for from: StringName in PlaceholderRoster.ids():
		for to: StringName in PlaceholderRoster.ids():
			if from == to:
				continue
			var plan: TransitionPlan = director.compose(world, from, to, rng)
			if plan.template == null:
				fail("no bridge for %s to %s" % [from, to])
				return
			if plan.template.id == &"motif_none":
				fallbacks += 1
			var line: LineStep = plan.template.sequence.steps[1] as LineStep
			var text: String = tr(line.text_key).format(StoryFacts.translated(plan.fill))
			if text.contains("{") or text.contains("BOSS_") or text.contains("TAG_"):
				fail("%s to %s reads '%s'" % [from, to, text])
				return
	assert_gt(float(fallbacks), 0.0, "stubs with no motif in common use the fallback")


func test_every_stub_has_an_introduction_for_its_body() -> void:
	var rng: DeterministicRng = DeterministicRng.new(3)
	for id: StringName in PlaceholderRoster.ids():
		var intro: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.INTRO, world, rng, id)
		assert_not_null(intro, "%s" % id)
		if intro != null:
			assert_eq(String(intro.id), "intro_" + str(PlaceholderRoster.BODY_NAMES[PlaceholderRoster.body_of(id)]))


func test_the_opening_and_the_halfway_scene_come_at_their_time() -> void:
	var rng: DeterministicRng = DeterministicRng.new(1)
	var opening: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.INTERSTITIAL, world, rng, &"")
	assert_eq(opening.id, PlaceholderStory.OPENING)
	opening.mark_shown(world)
	world.finish_boss(&"stub_01", Encounter.OUTCOME_VICTORY, true)
	assert_null(StoryletSelector.select(director.storylets, Storylet.Kind.INTERSTITIAL, world, rng, &"stub_01"))
	for n: int in range(2, 8):
		world.finish_boss(PlaceholderRoster.id_at(n - 1), Encounter.OUTCOME_VICTORY, true)
	var halfway: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.INTERSTITIAL, world, rng, &"stub_07")
	assert_eq(halfway.id, PlaceholderStory.MIDPOINT)
	halfway.mark_shown(world)
	assert_null(StoryletSelector.select(director.storylets, Storylet.Kind.INTERSTITIAL, world, rng, &"stub_07"), "once a run")


func test_the_ending_changes_from_the_second_playthrough() -> void:
	var rng: DeterministicRng = DeterministicRng.new(1)
	assert_eq(StoryletSelector.select(director.storylets, Storylet.Kind.ENDING, world, rng, &"stub_01").id, PlaceholderStory.ENDING_FIRST)
	world.start_run(13, 2)
	assert_eq(StoryletSelector.select(director.storylets, Storylet.Kind.ENDING, world, rng, &"stub_01").id, PlaceholderStory.ENDING_AGAIN)
