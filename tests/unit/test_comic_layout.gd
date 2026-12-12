extends TestCase
# The pure parts of the comic presenter (S5.6): reveal transitions, balloon
# auto-fit and balloon and ink shapes.

const PAGE: Rect2 = Rect2(0.0, 0.0, 1000.0, 600.0)
const PANEL: Rect2 = Rect2(100.0, 50.0, 300.0, 200.0)


func test_every_transition_ends_flat_in_place() -> void:
	for transition: StringName in [ComicReveal.FADE, ComicReveal.SLIDE, ComicReveal.PAGE_TURN]:
		var done: ComicReveal = ComicReveal.sample(transition, 1.0, PANEL, PAGE)
		assert_true(done.rect.is_equal_approx(PANEL), String(transition))
		assert_almost(done.alpha, 1.0)
		assert_almost(done.turn, 1.0)
		assert_almost(done.shade, 0.0)
		assert_almost(done.frame_alpha, 1.0)


func test_transitions_start_hidden_their_own_way() -> void:
	assert_almost(ComicReveal.sample(ComicReveal.FADE, 0.0, PANEL, PAGE).alpha, 0.0)
	var slide: ComicReveal = ComicReveal.sample(ComicReveal.SLIDE, 0.0, PANEL, PAGE)
	assert_almost(slide.rect.position.x, PANEL.position.x + PAGE.size.x * ComicReveal.SLIDE_SHARE, 0.01)
	var turn: ComicReveal = ComicReveal.sample(ComicReveal.PAGE_TURN, 0.0, PANEL, PAGE)
	assert_almost(turn.turn, 0.0)
	assert_almost(turn.shade, ComicReveal.TURN_SHADE)


func test_bleed_grows_from_its_frame_to_the_whole_page() -> void:
	var start: ComicReveal = ComicReveal.sample(ComicReveal.BLEED, 0.0, PANEL, PAGE)
	assert_true(start.rect.is_equal_approx(PANEL))
	assert_almost(start.frame_alpha, 1.0)
	var middle: ComicReveal = ComicReveal.sample(ComicReveal.BLEED, 0.5, PANEL, PAGE)
	assert_true(middle.rect.size.x > PANEL.size.x and middle.rect.size.x < PAGE.size.x)
	var done: ComicReveal = ComicReveal.sample(ComicReveal.BLEED, 1.0, PANEL, PAGE)
	assert_true(done.rect.is_equal_approx(PAGE))
	assert_almost(done.frame_alpha, 0.0)


func test_an_unknown_transition_fades() -> void:
	assert_eq(ComicReveal.resolved(&"wobble"), ComicReveal.FADE)
	assert_almost(ComicReveal.duration(&"wobble"), ComicReveal.duration(ComicReveal.FADE))
	assert_almost(ComicReveal.sample(&"wobble", 0.0, PANEL, PAGE).alpha, 0.0)


func test_short_text_keeps_the_largest_font() -> void:
	var fit: ComicTextFit = ComicTextFit.fit(ThemeDB.fallback_font, "Who?", Vector2(300.0, 100.0), 24, 12)
	assert_true(fit.fits)
	assert_eq(fit.font_size, 24)
	assert_lt(fit.text_size.x, 300.0)


func test_long_text_shrinks_until_it_fits() -> void:
	var text: String = tr("COMIC_DEMO_LONG")
	var room: Vector2 = Vector2(280.0, 120.0)
	var fit: ComicTextFit = ComicTextFit.fit(ThemeDB.fallback_font, text, room, 24, 8)
	assert_true(fit.fits)
	assert_lt(float(fit.font_size), 24.0)
	assert_lt(fit.text_size.x, room.x + 1.0)
	assert_lt(fit.text_size.y, room.y + 1.0)


func test_text_that_cannot_fit_stops_at_the_smallest_font() -> void:
	var fit: ComicTextFit = ComicTextFit.fit(ThemeDB.fallback_font, tr("COMIC_DEMO_LONG"), Vector2(120.0, 30.0), 24, 14)
	assert_false(fit.fits)
	assert_eq(fit.font_size, 14)


func test_every_balloon_shape_holds_its_text_block() -> void:
	var bounds: Rect2 = Rect2(0.0, 0.0, 1280.0, 720.0)
	for shape: ComicBalloonSlot.BalloonStyle in [ComicBalloonSlot.BalloonStyle.SPEECH, ComicBalloonSlot.BalloonStyle.THOUGHT, ComicBalloonSlot.BalloonStyle.SHOUT, ComicBalloonSlot.BalloonStyle.NARRATION]:
		var balloon: ComicBalloon = ComicBalloon.new()
		balloon.balloon_style = shape
		balloon.words = tr("COMIC_DEMO_LONG")
		balloon.layout(Rect2(300.0, 100.0, 420.0, 220.0), Vector2(640.0, 500.0), bounds, ThemeDB.fallback_font, 24, 12, 1.0)
		var block: Rect2 = balloon.text_rect
		for corner: Vector2 in ComicInk.rect_corners(block):
			var inside: bool = Geometry2D.is_point_in_polygon(corner, balloon.outline)
			if shape == ComicBalloonSlot.BalloonStyle.NARRATION:
				inside = balloon.body.grow(0.01).has_point(corner)
			assert_true(inside, "shape %d corner %s" % [shape, str(corner)])
		# A shape that does not triangulate is not drawn.
		assert_false(Geometry2D.triangulate_polygon(balloon.outline).is_empty(), "shape %d" % shape)
		balloon.free()


func test_bumps_and_spikes_are_even_and_stay_outside_the_body() -> void:
	var area: Rect2 = Rect2(0.0, 0.0, 400.0, 80.0)
	for shape: ComicBalloonSlot.BalloonStyle in [ComicBalloonSlot.BalloonStyle.THOUGHT, ComicBalloonSlot.BalloonStyle.SHOUT]:
		var outline: PackedVector2Array = ComicBalloon.body_outline(area, shape)
		var smooth: PackedVector2Array = ComicBalloon.body_outline(area, ComicBalloonSlot.BalloonStyle.SPEECH)
		var furthest: float = 0.0
		var longest: float = 0.0
		for i: int in outline.size():
			longest = maxf(longest, outline[i].distance_to(outline[(i + 1) % outline.size()]))
			furthest = maxf(furthest, maxf(area.position.y - outline[i].y, outline[i].y - area.end.y))
			assert_false(Geometry2D.is_point_in_polygon(area.get_center() + (outline[i] - area.get_center()) * 1.02, smooth), str(outline[i]))
		assert_gt(furthest, 5.0)
		assert_lt(longest, ComicBalloon.SPIKE_LENGTH)


func test_a_line_too_long_for_its_area_widens_the_balloon() -> void:
	var bounds: Rect2 = Rect2(0.0, 0.0, 1280.0, 720.0)
	var balloon: ComicBalloon = ComicBalloon.new()
	balloon.words = tr("COMIC_DEMO_LONG")
	balloon.layout(Rect2(500.0, 100.0, 260.0, 120.0), Vector2(640.0, 500.0), bounds, ThemeDB.fallback_font, 36, 22, 1.0)
	assert_gt(balloon.body.size.x, 260.0)
	assert_lt(balloon.body.size.x, bounds.size.x * ComicBalloon.WIDE_SHARE + 1.0)
	assert_true(balloon.fitted.font_size >= 22)
	balloon.free()


func test_a_large_balloon_steps_aside_from_its_speaker() -> void:
	var bounds: Rect2 = Rect2(0.0, 0.0, 1280.0, 720.0)
	var mouth: Vector2 = Vector2(900.0, 120.0)
	var balloon: ComicBalloon = ComicBalloon.new()
	balloon.words = tr("COMIC_DEMO_LONG")
	balloon.layout(Rect2(700.0, 20.0, 260.0, 130.0), mouth, bounds, ThemeDB.fallback_font, 36, 22, 1.0)
	assert_false(balloon.body.has_point(mouth), str(balloon.body))
	assert_eq(balloon.tail.size(), 3)
	assert_true(bounds.encloses(balloon.body))
	balloon.free()
	# Already clear, or nowhere to go: left where it is.
	var center: Vector2 = Vector2(300.0, 300.0)
	assert_eq(ComicBalloon.clear_of(center, Vector2(100.0, 50.0), Vector2(600.0, 300.0), 20.0, bounds), center)
	assert_eq(ComicBalloon.clear_of(Vector2(640.0, 360.0), Vector2(630.0, 350.0), Vector2(640.0, 360.0), 20.0, bounds), Vector2(640.0, 360.0))


func test_balloon_stays_on_screen() -> void:
	var bounds: Rect2 = Rect2(0.0, 0.0, 800.0, 450.0)
	var balloon: ComicBalloon = ComicBalloon.new()
	balloon.balloon_style = ComicBalloonSlot.BalloonStyle.SHOUT
	balloon.words = tr("COMIC_DEMO_SHOUT")
	balloon.layout(Rect2(-200.0, -100.0, 400.0, 160.0), Vector2(400.0, 300.0), bounds, ThemeDB.fallback_font, 24, 12, 1.0)
	for point: Vector2 in balloon.outline:
		assert_true(bounds.grow(1.0).has_point(point), str(point))
	balloon.free()


func test_tail_points_at_the_speaker_and_vanishes_inside_the_body() -> void:
	var body: Rect2 = Rect2(100.0, 100.0, 200.0, 100.0)
	var tail: PackedVector2Array = ComicBalloon.tail_outline(body, Vector2(200.0, 280.0), 16.0, 150.0)
	assert_eq(tail.size(), 3)
	if tail.size() == 3:
		assert_almost(tail[1].x, 200.0, 0.01)
		assert_almost(tail[1].y, 280.0, 0.01)
		assert_false(Geometry2D.triangulate_polygon(tail).is_empty())
	var far: PackedVector2Array = ComicBalloon.tail_outline(body, Vector2(200.0, 900.0), 16.0, 80.0)
	assert_almost(far[1].y, 280.0, 0.01)
	assert_eq(ComicBalloon.tail_outline(body, Vector2(220.0, 160.0), 16.0, 150.0).size(), 0)
	assert_eq(ComicBalloon.tail_outline(body, body.get_center(), 16.0, 150.0).size(), 0)


func test_subdivided_loop_keeps_corners_and_adds_points() -> void:
	var corners: PackedVector2Array = ComicInk.rect_corners(Rect2(0.0, 0.0, 100.0, 50.0))
	var loop: PackedVector2Array = ComicInk.subdivide(corners, 20.0)
	assert_eq(loop.size(), 16)
	for corner: Vector2 in corners:
		assert_true(loop.has(corner), str(corner))
	for i: int in loop.size():
		assert_lt(loop[i].distance_to(loop[(i + 1) % loop.size()]), 20.001)
