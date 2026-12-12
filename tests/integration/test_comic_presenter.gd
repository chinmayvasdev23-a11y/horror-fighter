extends TestCase
# ComicPresenter in the tree (S5.6): panels, pages, transitions, balloons,
# choices, hidden collectibles, comfort settings, and a whole sequence played
# through ComicStage.

const SETTINGS: Array[String] = ["comfort/distortion", "comfort/warp", "comfort/camera_shake", "captions/size", "captions/speaker_names"]

var _saved: Dictionary = {}
var _presses: Array[StringName] = []
var _skips: int = 0
var _picked: Array[int] = []
var _finds: Array[StringName] = []
var _collected: Array[StringName] = []


func before_each() -> void:
	for key: String in SETTINGS:
		_saved[key] = SettingsService.get_value(key)
	SettingsService.reset_section("comfort")
	SettingsService.reset_section("captions")


func after_each() -> void:
	for key: String in _saved.keys():
		SettingsService.set_value(key, _saved[key])
	SettingsService.save_now()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _open() -> ComicPresenter:
	var presenter: ComicPresenter = ComicPresenter.new()
	for page: ComicPageDef in PlaceholderComic.pages():
		presenter.add_page(page)
	_tree().root.add_child(presenter)
	# Time is advanced by hand.
	presenter.set_process(false)
	presenter.action_pressed.connect(_on_action)
	presenter.skip_requested.connect(_on_skip)
	presenter.choice_selected.connect(_on_choice)
	presenter.hotspot_found.connect(_on_found)
	return presenter


func _close(presenter: ComicPresenter) -> void:
	presenter.get_parent().remove_child(presenter)
	presenter.queue_free()
	await _tree().process_frame


func _on_action(action: StringName) -> void:
	_presses.append(action)


func _on_skip() -> void:
	_skips += 1


func _on_choice(index: int) -> void:
	_picked.append(index)


func _on_found(id: StringName) -> void:
	_finds.append(id)


func _on_collected(id: StringName) -> void:
	_collected.append(id)


# The screen point in the middle of a panel's hotspot.
func _spot(presenter: ComicPresenter, panel_id: StringName) -> Vector2:
	var view: ComicPanelView = presenter.panel_view(panel_id)
	var hotspot: ComicHotspotDef = view.def.hotspots[0]
	return view.position + hotspot.rect.get_center() * view.size


func test_panels_reveal_and_stay_on_the_page() -> void:
	var presenter: ComicPresenter = _open()
	assert_false(presenter.is_open())
	assert_true(presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE))
	assert_true(presenter.is_open())
	assert_true(presenter.is_revealing())
	var view: ComicPanelView = presenter.panel_view(&"corridor")
	assert_almost(view.modulate.a, 0.0)
	presenter.advance(ComicReveal.duration(ComicReveal.FADE) + 0.01)
	assert_false(presenter.is_revealing())
	assert_almost(view.modulate.a, 1.0)
	var page: Rect2 = presenter.page_rect()
	assert_true(view.position.is_equal_approx(page.position + view.def.rect.position * page.size))
	assert_true(view.size.is_equal_approx(view.def.rect.size * page.size))
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"keeper", ComicReveal.SLIDE)
	presenter.complete_reveals()
	var shown: Array[StringName] = [&"corridor", &"keeper"]
	assert_eq(presenter.revealed_panels(), shown)
	assert_eq(presenter.current_panel_id(), &"keeper")
	# The panel already read is dimmed.
	assert_lt(view.modulate.r, 1.0)
	assert_almost(presenter.panel_view(&"keeper").modulate.r, 1.0)
	# Showing it again only makes it current.
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.SLIDE)
	assert_eq(presenter.revealed_panels().size(), 2)
	assert_false(presenter.is_revealing())
	assert_almost(view.modulate.r, 1.0)
	await _close(presenter)


func test_unknown_page_or_panel_is_refused() -> void:
	var presenter: ComicPresenter = _open()
	assert_false(presenter.show_panel(&"nowhere", &"corridor", ComicReveal.FADE))
	assert_false(presenter.show_panel(PlaceholderComic.PAGE_ONE, &"nothing", ComicReveal.FADE))
	assert_false(presenter.is_open())
	await _close(presenter)


func test_a_new_page_turns_the_old_one_away() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter.show_panel(PlaceholderComic.PAGE_TWO, &"splash", ComicReveal.PAGE_TURN)
	assert_eq(presenter.current_page_id(), PlaceholderComic.PAGE_TWO)
	var shown: Array[StringName] = [&"splash"]
	assert_eq(presenter.revealed_panels(), shown)
	assert_true(presenter.is_revealing())
	for i: int in 60:
		presenter.advance(1.0 / 60.0)
	assert_false(presenter.is_revealing())
	# The old page's panel is gone with it.
	var views: int = 0
	for node: Node in presenter.find_children("*", "Control", true, false):
		if node is ComicPanelView:
			views += 1
	assert_eq(views, 1)
	await _close(presenter)


func test_bleed_fills_the_page_and_live_panel_has_its_own_world() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"keeper", ComicReveal.SLIDE)
	presenter.complete_reveals()
	var live: SubViewport = presenter.panel_view(&"keeper").live_viewport()
	assert_true(live != null)
	assert_true(live.own_world_3d)
	assert_eq(live.get_child_count(), 1)
	assert_gt(float(live.size.x), 2.0)
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"eye", ComicReveal.BLEED)
	presenter.complete_reveals()
	assert_true(presenter.panel_rect(&"eye").is_equal_approx(presenter.page_rect()))
	assert_true(presenter.panel_view(&"eye").size.is_equal_approx(presenter.page_rect().size))
	await _close(presenter)


func test_lines_go_into_the_speakers_balloon() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"keeper", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_WHO")
	var balloon: ComicBalloon = presenter.balloon()
	assert_true(balloon.visible)
	assert_eq(balloon.words, "Who let you in?")
	assert_eq(balloon.speaker, "Keeper")
	assert_eq(balloon.balloon_style, ComicBalloonSlot.BalloonStyle.SPEECH)
	assert_eq(balloon.tail.size(), 3)
	assert_true(presenter.page_rect().grow(1.0).encloses(balloon.body))
	var small: int = balloon.fitted.font_size
	SettingsService.set_value("captions/size", 1.5)
	assert_gt(float(balloon.fitted.font_size), float(small))
	SettingsService.set_value("captions/speaker_names", false)
	assert_eq(balloon.speaker, "")
	presenter.hide_line()
	assert_false(balloon.visible)
	# A panel with no slot for the speaker: the default place, no tail.
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"eye", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_LONG")
	assert_eq(balloon.tail.size(), 0)
	assert_true(presenter.page_rect().grow(1.0).encloses(balloon.body))
	await _close(presenter)


# D-49: the caption size is the floor, not a size below it.
func test_a_long_line_never_reads_smaller_than_the_captions() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"keeper", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_LONG")
	var balloon: ComicBalloon = presenter.balloon()
	for caption_scale: float in [1.0, 0.75, 1.5, 2.0]:
		SettingsService.set_value("captions/size", caption_scale)
		var caption: int = roundi(float(CaptionView.BASE_FONT_SIZE) * caption_scale)
		assert_true(balloon.fitted.font_size >= caption, "size %s: balloon %d below captions %d" % [caption_scale, balloon.fitted.font_size, caption])
		assert_true(presenter.page_rect().grow(1.0).encloses(balloon.body), "size %s: balloon leaves the page" % caption_scale)
		assert_gt(balloon.speaker_tag_size().y, 0.0)
		assert_true(balloon.body.position.y - balloon.speaker_tag_size().y >= presenter.page_rect().position.y - 1.0, "size %s: the speaker's name leaves the page" % caption_scale)
	await _close(presenter)


func test_choices_answer_and_the_timer_runs_down() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"eye", ComicReveal.FADE)
	presenter.complete_reveals()
	var open: ChoiceOption = ChoiceOption.new()
	open.option_id = &"open"
	open.text_key = "COMIC_DEMO_OPEN"
	var leave: ChoiceOption = ChoiceOption.new()
	leave.option_id = &"leave"
	leave.text_key = "COMIC_DEMO_LEAVE"
	var options: Array[ChoiceOption] = [open, leave]
	presenter.show_choice("COMIC_DEMO_PROMPT", options, 1, 4.0)
	var buttons: Array[Button] = presenter.choice_buttons()
	assert_eq(buttons.size(), 2)
	assert_eq(buttons[0].text, "Open it")
	assert_true(buttons[1].has_focus(), "the default is focused")
	assert_almost(presenter.choice_time_left(), 1.0)
	presenter.advance(1.0)
	assert_almost(presenter.choice_time_left(), 0.75)
	buttons[0].pressed.emit()
	var expected: Array[int] = [0]
	assert_eq(_picked, expected)
	presenter.hide_choice()
	assert_eq(presenter.choice_buttons().size(), 0)
	await _close(presenter)


func test_hidden_collectibles_are_found_once_after_the_reveal() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	var point: Vector2 = _spot(presenter, &"corridor")
	assert_eq(presenter.examine_at(point), &"", "not while revealing")
	presenter.complete_reveals()
	assert_eq(presenter.examine_at(presenter.panel_view(&"corridor").position + Vector2(4.0, 4.0)), &"")
	assert_eq(presenter.examine_at(point), &"placeholder_key")
	assert_true(presenter.is_found(&"placeholder_key"))
	assert_eq(presenter.examine_at(point), &"", "only once")
	var expected: Array[StringName] = [&"placeholder_key"]
	assert_eq(_finds, expected)
	# What the save already has stays quiet; a bleeding panel hides the ones under it.
	presenter.set_found(["placeholder_tooth"])
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"eye", ComicReveal.BLEED)
	presenter.complete_reveals()
	assert_eq(presenter.examine_at(_spot(presenter, &"eye")), &"")
	assert_eq(_finds.size(), 1)
	await _close(presenter)


func test_clicks_and_presses_are_passed_on() -> void:
	var presenter: ComicPresenter = _open()
	var press: InputEventAction = InputEventAction.new()
	press.action = InputActions.INTERACT
	press.pressed = true
	presenter._unhandled_input(press)
	assert_eq(_presses.size(), 0, "closed pages pass nothing on")
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter._unhandled_input(press)
	assert_true(_presses.has(InputActions.INTERACT))
	var skip: InputEventAction = InputEventAction.new()
	skip.action = InputActions.SKIP
	skip.pressed = true
	presenter._unhandled_input(skip)
	assert_eq(_skips, 1)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = _spot(presenter, &"corridor")
	presenter._unhandled_input(click)
	assert_eq(_finds.size(), 1)
	await _close(presenter)


func test_a_held_trigger_presses_once() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	var pull: InputEventJoypadMotion = InputEventJoypadMotion.new()
	pull.axis = JOY_AXIS_TRIGGER_RIGHT
	pull.axis_value = 0.8
	presenter._unhandled_input(pull)
	pull.axis_value = 1.0
	presenter._unhandled_input(pull)
	assert_eq(_presses.count(InputActions.ATTACK_HEAVY), 1)
	pull.axis_value = 0.0
	presenter._unhandled_input(pull)
	pull.axis_value = 0.9
	presenter._unhandled_input(pull)
	assert_eq(_presses.count(InputActions.ATTACK_HEAVY), 2)
	await _close(presenter)


func test_hint_names_the_bound_inputs() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_input_hint(InputActions.INTERACT)
	assert_true(presenter.hint_text().contains("continue"), presenter.hint_text())
	assert_true(presenter.hint_text().contains("E"), presenter.hint_text())
	presenter.hide_input_hint()
	assert_eq(presenter.hint_text(), "")
	await _close(presenter)


func test_comfort_settings_still_the_boil_and_the_parallax() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	presenter.complete_reveals()
	var view: ComicPanelView = presenter.panel_view(&"corridor")
	assert_gt(view.boil_pixels(), 0.0)
	for i: int in 120:
		presenter.advance(1.0 / 60.0)
	assert_gt(view.parallax.length(), 0.0)
	var offsets: Array[Vector2] = view.layer_positions()
	# The far wall and the near post move opposite ways.
	assert_lt(offsets[0].x * offsets[offsets.size() - 1].x, 0.0)
	SettingsService.set_value("comfort/warp", 0.0)
	assert_almost(view.boil_pixels(), 0.0)
	SettingsService.set_value("comfort/camera_shake", 0.0)
	presenter.advance(1.0 / 60.0)
	assert_almost(view.parallax.length(), 0.0)
	await _close(presenter)


func test_a_texture_layer_fills_the_panel_and_overscans_its_parallax() -> void:
	var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var layer: ComicLayerDef = ComicLayerDef.new()
	layer.texture = ImageTexture.create_from_image(image)
	layer.depth = 1.0
	var panel: ComicPanelDef = ComicPanelDef.new()
	panel.panel_id = &"picture"
	var layers: Array[ComicLayerDef] = [layer]
	panel.layers = layers
	var page: ComicPageDef = ComicPageDef.new()
	page.page_id = &"textured"
	var panels: Array[ComicPanelDef] = [panel]
	page.panels = panels
	assert_eq(page.validate().size(), 0, str(page.validate()))
	var presenter: ComicPresenter = _open()
	presenter.add_page(page)
	presenter.show_panel(&"textured", &"picture", ComicReveal.FADE)
	presenter.complete_reveals()
	for i: int in 120:
		presenter.advance(1.0 / 60.0)
	var view: ComicPanelView = presenter.panel_view(&"picture")
	var pictures: Array[Node] = view.find_children("*", "TextureRect", true, false)
	assert_eq(pictures.size(), 1)
	var picture: TextureRect = pictures[0] as TextureRect
	# However far it moved, the picture still covers the whole panel.
	assert_true(Rect2(picture.position, picture.size).grow(0.01).encloses(Rect2(Vector2.ZERO, view.size)))
	assert_gt(picture.size.x, view.size.x)
	await _close(presenter)


func test_close_clears_the_page_but_keeps_finds() -> void:
	var presenter: ComicPresenter = _open()
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	presenter.complete_reveals()
	presenter.examine_at(_spot(presenter, &"corridor"))
	presenter.show_line("", "COMIC_DEMO_DOOR")
	presenter.close()
	assert_false(presenter.is_open())
	assert_eq(presenter.revealed_panels().size(), 0)
	assert_eq(presenter.current_page_id(), &"")
	assert_false(presenter.balloon().visible)
	assert_true(presenter.is_found(&"placeholder_key"))
	await _close(presenter)


func test_a_sequence_plays_through_the_comic_stage() -> void:
	var presenter: ComicPresenter = _open()
	var sequencer: Sequencer = Sequencer.new()
	var stage: ComicStage = ComicStage.new(presenter, sequencer)
	EventBus.collectible_found.connect(_on_collected)
	sequencer.play(PlaceholderComic.sequence(), stage)
	assert_eq(presenter.current_panel_id(), &"corridor")
	presenter.complete_reveals()
	presenter.examine_at(_spot(presenter, &"corridor"))
	var expected_found: Array[StringName] = [&"placeholder_key"]
	assert_eq(_collected, expected_found)
	var press: InputEventAction = InputEventAction.new()
	press.action = InputActions.INTERACT
	press.pressed = true
	var seen: Array[String] = []
	for i: int in 4:
		presenter._unhandled_input(press)
		sequencer.tick(1.0 / 60.0)
		seen.append(presenter.balloon().words if presenter.balloon().visible else String(presenter.current_panel_id()))
	var expected_seen: Array[String] = [tr("COMIC_DEMO_DOOR"), "keeper", tr("COMIC_DEMO_WHO"), "eye"]
	assert_eq(seen, expected_seen)
	presenter._unhandled_input(press)
	sequencer.tick(1.0 / 60.0)
	assert_eq(presenter.choice_buttons().size(), 2)
	presenter.choice_buttons()[1].pressed.emit()
	sequencer.tick(1.0 / 60.0)
	assert_eq(sequencer.choice(PlaceholderComic.CHOICE), &"leave")
	assert_eq(presenter.choice_buttons().size(), 0)
	assert_eq(presenter.current_page_id(), PlaceholderComic.PAGE_TWO)
	presenter._unhandled_input(press)
	sequencer.tick(1.0 / 60.0)
	assert_false(sequencer.is_running())
	assert_false(presenter.is_open())
	# The stage let go of the presenter.
	assert_eq(presenter.action_pressed.get_connections().size(), 1)
	assert_eq(presenter.hotspot_found.get_connections().size(), 1)
	EventBus.collectible_found.disconnect(_on_collected)
	await _close(presenter)


func test_skip_runs_to_the_choice_and_close_on_abort() -> void:
	var presenter: ComicPresenter = _open()
	var sequencer: Sequencer = Sequencer.new()
	sequencer.play(PlaceholderComic.sequence(), ComicStage.new(presenter, sequencer))
	var skip: InputEventAction = InputEventAction.new()
	skip.action = InputActions.SKIP
	skip.pressed = true
	presenter._unhandled_input(skip)
	for i: int in 4:
		sequencer.tick(1.0 / 60.0)
	assert_eq(presenter.choice_buttons().size(), 2, "a choice with no default waits")
	assert_eq(presenter.revealed_panels().size(), 3)
	sequencer.abort(&"test")
	assert_false(presenter.is_open())
	await _close(presenter)
