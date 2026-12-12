extends TestCase
# Comic page data (S5.6): the placeholder pages are valid, and validate()
# catches broken panels, layers, hotspots and duplicates.


func _has_error(errors: PackedStringArray, part: String) -> bool:
	for error: String in errors:
		if error.contains(part):
			return true
	return false


func test_placeholder_pages_and_sequence_are_valid() -> void:
	var pages: Array[ComicPageDef] = PlaceholderComic.pages()
	assert_eq(pages.size(), 2)
	for page: ComicPageDef in pages:
		assert_eq(page.validate().size(), 0, str(page.validate()))
	var sequence: CinematicSequence = PlaceholderComic.sequence()
	assert_eq(sequence.validate().size(), 0, str(sequence.validate()))


func test_every_panel_step_names_a_placeholder_panel() -> void:
	var by_id: Dictionary = {}
	for page: ComicPageDef in PlaceholderComic.pages():
		by_id[page.page_id] = page
	for step: SequenceStep in PlaceholderComic.sequence().steps:
		if step is PanelStep:
			var panel_step: PanelStep = step as PanelStep
			assert_true(by_id.has(panel_step.page_id))
			var page: ComicPageDef = by_id[panel_step.page_id]
			assert_true(page.panel(panel_step.panel_id) != null, String(panel_step.panel_id))
			assert_true(ComicReveal.TRANSITIONS.has(panel_step.transition))


func test_page_rejects_empty_and_duplicates() -> void:
	var page: ComicPageDef = ComicPageDef.new()
	var errors: PackedStringArray = page.validate()
	assert_true(_has_error(errors, "page_id"))
	assert_true(_has_error(errors, "needs a panel"))
	page = PlaceholderComic.page_one()
	var copy: ComicPanelDef = ComicPanelDef.new()
	copy.panel_id = &"corridor"
	var spot: ComicHotspotDef = ComicHotspotDef.new()
	spot.collectible_id = &"placeholder_key"
	var spots: Array[ComicHotspotDef] = [spot]
	copy.hotspots = spots
	page.panels.append(copy)
	errors = page.validate()
	assert_true(_has_error(errors, "duplicate panel_id"))
	assert_true(_has_error(errors, "hidden twice"))


func test_panel_and_parts_reject_bad_values() -> void:
	var panel: ComicPanelDef = ComicPanelDef.new()
	panel.rect = Rect2(0.5, 0.5, 0.8, 0.2)
	panel.frame_width = -1.0
	var layer: ComicLayerDef = ComicLayerDef.new()
	layer.depth = 2.0
	var layers: Array[ComicLayerDef] = [layer]
	panel.layers = layers
	var hotspot: ComicHotspotDef = ComicHotspotDef.new()
	hotspot.rect = Rect2(0.0, 0.0, 0.0, 0.0)
	var hotspots: Array[ComicHotspotDef] = [hotspot]
	panel.hotspots = hotspots
	var lettering: Array[ComicLetteringDef] = [ComicLetteringDef.new()]
	panel.lettering = lettering
	var slot: ComicBalloonSlot = ComicBalloonSlot.new()
	slot.rect = Rect2(0.0, 0.0, 0.0, 0.3)
	var slots: Array[ComicBalloonSlot] = [slot]
	panel.balloons = slots
	var errors: PackedStringArray = panel.validate()
	for part: String in ["panel_id", "inside the page", "frame_width", "depth", "texture or a shape", "collectible_id", "inside the panel", "text_key", "balloon 0"]:
		assert_true(_has_error(errors, part), part)


func test_balloon_slot_is_the_speakers_own_or_the_anybody_slot() -> void:
	var panel: ComicPanelDef = ComicPanelDef.new()
	assert_null(panel.slot_for("A"))
	var anybody: ComicBalloonSlot = ComicBalloonSlot.new()
	var theirs: ComicBalloonSlot = ComicBalloonSlot.new()
	theirs.speaker_key = "A"
	var slots: Array[ComicBalloonSlot] = [anybody, theirs]
	panel.balloons = slots
	assert_true(panel.slot_for("A") == theirs)
	assert_true(panel.slot_for("B") == anybody)
	assert_true(panel.slot_for("") == anybody)
