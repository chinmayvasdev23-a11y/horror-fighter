extends TestCase
# CaptionQueue: settings, timing, merging, room for lines, and directions.

var settings: GameSettings = null
var queue: CaptionQueue = null


func before_each() -> void:
	settings = GameSettings.new()
	queue = CaptionQueue.new(settings)


func test_speech_shows_and_expires() -> void:
	assert_true(queue.post_speech("CAPTION_SAMPLE_SPEECH", "CAPTION_SAMPLE_SPEAKER", 2.0))
	assert_eq(queue.visible_lines().size(), 1)
	queue.tick(1.9)
	assert_eq(queue.visible_lines().size(), 1)
	queue.tick(0.2)
	assert_eq(queue.visible_lines().size(), 0)


func test_disabled_accepts_nothing() -> void:
	settings.set_value("captions/enabled", false)
	assert_false(queue.post_speech("CAPTION_SAMPLE_SPEECH"))
	assert_false(queue.post_sound("CAPTION_SAMPLE_GROWL"))
	assert_eq(queue.visible_lines().size(), 0)


func test_turning_captions_off_hides_what_is_showing() -> void:
	queue.post_speech("CAPTION_SAMPLE_SPEECH", "", 5.0)
	settings.set_value("captions/enabled", false)
	assert_eq(queue.visible_lines().size(), 0)
	settings.set_value("captions/enabled", true)
	assert_eq(queue.visible_lines().size(), 1)


func test_sound_captions_off_keeps_speech() -> void:
	settings.set_value("captions/sound_captions", false)
	assert_false(queue.post_sound("CAPTION_SAMPLE_GROWL"))
	assert_true(queue.post_speech("CAPTION_SAMPLE_SPEECH", "", 5.0))
	assert_eq(queue.visible_lines().size(), 1)


func test_sound_captions_off_hides_sounds_already_showing() -> void:
	queue.post_sound("CAPTION_SAMPLE_GROWL", CaptionQueue.DIR_LEFT, 5.0)
	queue.post_speech("CAPTION_SAMPLE_SPEECH", "", 5.0)
	assert_eq(queue.visible_lines().size(), 2)
	settings.set_value("captions/sound_captions", false)
	var shown: Array[CaptionLine] = queue.visible_lines()
	assert_eq(shown.size(), 1)
	assert_true(shown[0].is_speech())


func test_speaker_name_follows_setting() -> void:
	queue.post_speech("CAPTION_SAMPLE_SPEECH", "CAPTION_SAMPLE_SPEAKER", 5.0)
	var line: CaptionLine = queue.visible_lines()[0]
	assert_true(queue.line_text(line).contains("Keeper"), "speaker shown by default")
	settings.set_value("captions/speaker_names", false)
	assert_false(queue.line_text(line).contains("Keeper"), "speaker left out")
	assert_true(queue.line_text(line).contains("should not have come"), "words stay")


func test_sound_text_has_direction_and_source() -> void:
	queue.post_sound("CAPTION_SAMPLE_GROWL", CaptionQueue.DIR_BEHIND, 5.0, "CAPTION_SAMPLE_SOURCE")
	var text: String = queue.line_text(queue.visible_lines()[0])
	assert_true(text.contains("Low growl"))
	assert_true(text.contains("behind"))
	assert_true(text.contains("Giant"))


func test_sound_without_direction_has_none() -> void:
	queue.post_sound("CAPTION_SAMPLE_GROWL", &"", 5.0)
	var text: String = queue.line_text(queue.visible_lines()[0])
	assert_true(text.contains("Low growl"))
	assert_false(text.contains("ahead") or text.contains("left") or text.contains("behind"))


func test_same_sound_while_showing_renews_and_counts() -> void:
	queue.post_sound("CAPTION_SAMPLE_FOOTSTEPS", CaptionQueue.DIR_AHEAD, 2.0)
	queue.tick(1.5)
	queue.post_sound("CAPTION_SAMPLE_FOOTSTEPS", CaptionQueue.DIR_AHEAD, 2.0)
	assert_eq(queue.visible_lines().size(), 1, "merged into one line")
	assert_eq(queue.visible_lines()[0].count, 2)
	queue.tick(1.5)
	assert_eq(queue.visible_lines().size(), 1, "the timer was renewed")
	assert_true(queue.line_text(queue.visible_lines()[0]).contains("×2"))


func test_same_sound_from_another_direction_is_a_new_line() -> void:
	queue.post_sound("CAPTION_SAMPLE_FOOTSTEPS", CaptionQueue.DIR_AHEAD, 2.0)
	queue.post_sound("CAPTION_SAMPLE_FOOTSTEPS", CaptionQueue.DIR_LEFT, 2.0)
	assert_eq(queue.visible_lines().size(), 2)


func test_new_sound_replaces_oldest_sound_when_full() -> void:
	queue.post_sound("CAPTION_SAMPLE_GROWL", &"", 5.0)
	queue.post_speech("CAPTION_SAMPLE_SPEECH", "", 5.0)
	queue.post_sound("CAPTION_SAMPLE_SKITTER", &"", 5.0)
	assert_eq(queue.visible_lines().size(), CaptionQueue.MAX_LINES)
	assert_true(queue.post_sound("CAPTION_SAMPLE_FOOTSTEPS", &"", 5.0))
	var keys: PackedStringArray = PackedStringArray()
	for line: CaptionLine in queue.visible_lines():
		keys.append(line.text_key)
	assert_eq(queue.visible_lines().size(), CaptionQueue.MAX_LINES)
	assert_false(keys.has("CAPTION_SAMPLE_GROWL"), "the oldest sound went")
	assert_true(keys.has("CAPTION_SAMPLE_SPEECH"), "speech stayed")
	assert_true(keys.has("CAPTION_SAMPLE_FOOTSTEPS"), "the new sound is in")


func test_sound_is_dropped_when_only_speech_shows() -> void:
	for i: int in CaptionQueue.MAX_LINES:
		queue.post_speech("CAPTION_SAMPLE_SPEECH_LONG", "SPEAKER_%d" % i, 5.0)
	assert_false(queue.post_sound("CAPTION_SAMPLE_GROWL", &"", 5.0))
	assert_eq(queue.visible_lines().size(), CaptionQueue.MAX_LINES)
	for line: CaptionLine in queue.visible_lines():
		assert_true(line.is_speech())


func test_speech_waits_for_room_and_keeps_order() -> void:
	for i: int in CaptionQueue.MAX_LINES:
		queue.post_speech("CAPTION_SAMPLE_SPEECH", "SPEAKER_%d" % i, 1.0)
	assert_true(queue.post_speech("CAPTION_SAMPLE_SPEECH_LONG", "SPEAKER_LATE", 1.0))
	assert_eq(queue.pending_count(), 1)
	assert_eq(queue.visible_lines().size(), CaptionQueue.MAX_LINES)
	queue.tick(1.1)
	assert_eq(queue.pending_count(), 0)
	var shown: Array[CaptionLine] = queue.visible_lines()
	assert_eq(shown.size(), 1)
	assert_eq(shown[0].source_key, "SPEAKER_LATE")


func test_pending_speech_is_limited() -> void:
	for i: int in CaptionQueue.MAX_LINES:
		queue.post_speech("CAPTION_SAMPLE_SPEECH", "SPEAKER_%d" % i, 5.0)
	var accepted: int = 0
	for i: int in CaptionQueue.MAX_PENDING + 3:
		if queue.post_speech("CAPTION_SAMPLE_SPEECH_LONG", "WAITING_%d" % i, 5.0):
			accepted += 1
	assert_eq(accepted, CaptionQueue.MAX_PENDING)
	assert_eq(queue.pending_count(), CaptionQueue.MAX_PENDING)


func test_clear_empties_everything() -> void:
	for i: int in CaptionQueue.MAX_LINES + 2:
		queue.post_speech("CAPTION_SAMPLE_SPEECH", "SPEAKER_%d" % i, 5.0)
	queue.clear()
	assert_eq(queue.visible_lines().size(), 0)
	assert_eq(queue.pending_count(), 0)


func test_reading_time_grows_with_text_and_is_clamped() -> void:
	assert_almost(CaptionQueue.reading_seconds(""), CaptionQueue.MIN_SECONDS)
	var short_time: float = CaptionQueue.reading_seconds("Run.")
	var long_time: float = CaptionQueue.reading_seconds("x".repeat(60))
	assert_true(long_time > short_time)
	assert_almost(CaptionQueue.reading_seconds("x".repeat(1000)), CaptionQueue.MAX_SECONDS)


func test_font_scale_and_background_follow_settings() -> void:
	assert_almost(queue.font_scale(), 1.0)
	assert_almost(queue.background_alpha(), 0.6)
	settings.set_value("captions/size", 1.5)
	settings.set_value("captions/background_opacity", 0.0)
	assert_almost(queue.font_scale(), 1.5)
	assert_almost(queue.background_alpha(), 0.0)
	settings.set_value("captions/size", 9.0)
	assert_almost(queue.font_scale(), 2.0, 0.0001, "clamped by the setting's range")


# Directions: the listener is at the origin looking along -Z, as a camera does.
func test_direction_ahead_behind_left_right() -> void:
	var forward: Vector3 = Vector3(0.0, 0.0, -1.0)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, 0.0, -5.0)), CaptionQueue.DIR_AHEAD)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, 0.0, 5.0)), CaptionQueue.DIR_BEHIND)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(-5.0, 0.0, 0.0)), CaptionQueue.DIR_LEFT)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(5.0, 0.0, 0.0)), CaptionQueue.DIR_RIGHT)


func test_direction_follows_the_listener_facing() -> void:
	# Facing +X: a source at +Z is on the right, one at -Z on the left.
	var forward: Vector3 = Vector3(1.0, 0.0, 0.0)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(5.0, 0.0, 0.0)), CaptionQueue.DIR_AHEAD)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, 0.0, 5.0)), CaptionQueue.DIR_RIGHT)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, 0.0, -5.0)), CaptionQueue.DIR_LEFT)


func test_direction_cones_have_edges() -> void:
	var forward: Vector3 = Vector3(0.0, 0.0, -1.0)
	# 30 degrees off the facing is still ahead; 60 degrees is a side.
	var thirty: Vector3 = Vector3(-sin(deg_to_rad(30.0)), 0.0, -cos(deg_to_rad(30.0))) * 5.0
	var sixty: Vector3 = Vector3(-sin(deg_to_rad(60.0)), 0.0, -cos(deg_to_rad(60.0))) * 5.0
	var back_sixty: Vector3 = Vector3(-sin(deg_to_rad(120.0)), 0.0, -cos(deg_to_rad(120.0))) * 5.0
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, thirty), CaptionQueue.DIR_AHEAD)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, sixty), CaptionQueue.DIR_LEFT)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, back_sixty), CaptionQueue.DIR_LEFT)
	var back_thirty: Vector3 = Vector3(-sin(deg_to_rad(150.0)), 0.0, -cos(deg_to_rad(150.0))) * 5.0
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, back_thirty), CaptionQueue.DIR_BEHIND)


func test_direction_above_below_and_near() -> void:
	var forward: Vector3 = Vector3(0.0, 0.0, -1.0)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, 8.0, -1.0)), CaptionQueue.DIR_ABOVE)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.0, -6.0, 1.0)), CaptionQueue.DIR_BELOW)
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(0.3, 0.5, 0.2)), CaptionQueue.DIR_NEAR)
	# High but far to the side: still a side, not "above".
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, forward, Vector3(-10.0, 3.0, 0.0)), CaptionQueue.DIR_LEFT)


func test_direction_when_looking_straight_down_is_near() -> void:
	assert_eq(CaptionQueue.direction_of(Vector3.ZERO, Vector3.DOWN, Vector3(5.0, 0.0, 0.0)), CaptionQueue.DIR_NEAR)
