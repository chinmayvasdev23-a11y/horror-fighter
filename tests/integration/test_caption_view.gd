extends TestCase
# CaptionView in the tree: lines appear, follow the captions/* settings from
# SettingsService, expire, and a sound at a world position gets its direction
# from the 3D camera.

var _saved: Dictionary = {}


func before_each() -> void:
	for key: String in ["captions/enabled", "captions/sound_captions", "captions/speaker_names", "captions/size", "captions/background_opacity"]:
		_saved[key] = SettingsService.get_value(key)
	# Defaults, whatever an earlier run left in the saved settings.
	SettingsService.reset_section("captions")


func after_each() -> void:
	for key: String in _saved.keys():
		SettingsService.set_value(key, _saved[key])
	SettingsService.save_now()


func _open() -> CaptionView:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: CaptionView = CaptionView.new()
	tree.root.add_child(view)
	return view


func _close(view: CaptionView) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	view.get_parent().remove_child(view)
	view.queue_free()
	await tree.process_frame


func test_lines_show_and_follow_settings() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: CaptionView = _open()
	await tree.process_frame
	assert_eq(view.snapshot().size(), 0)
	view.post_speech("CAPTION_SAMPLE_SPEECH", "CAPTION_SAMPLE_SPEAKER", 5.0)
	view.post_sound("CAPTION_SAMPLE_GROWL", CaptionQueue.DIR_LEFT, 5.0)
	await tree.process_frame
	var shown: Array[Dictionary] = view.snapshot()
	assert_eq(shown.size(), 2)
	if shown.size() == 2:
		var first_text: String = shown[0]["text"]
		var second_text: String = shown[1]["text"]
		assert_true(first_text.contains("Keeper"))
		assert_true(second_text.contains("Low growl") and second_text.contains("left"))
		assert_false(bool(shown[0]["sound"]))
		assert_true(bool(shown[1]["sound"]))
		var base_size: int = shown[0]["font_size"]
		assert_eq(base_size, CaptionView.BASE_FONT_SIZE)
		var alpha: float = shown[0]["background_alpha"]
		assert_almost(alpha, 0.6)

	SettingsService.set_value("captions/size", 2.0)
	SettingsService.set_value("captions/background_opacity", 0.0)
	SettingsService.set_value("captions/speaker_names", false)
	await tree.process_frame
	shown = view.snapshot()
	if shown.size() == 2:
		var big: int = shown[0]["font_size"]
		assert_eq(big, CaptionView.BASE_FONT_SIZE * 2)
		var clear: float = shown[0]["background_alpha"]
		assert_almost(clear, 0.0)
		var text: String = shown[0]["text"]
		assert_false(text.contains("Keeper"))

	SettingsService.set_value("captions/sound_captions", false)
	await tree.process_frame
	assert_eq(view.snapshot().size(), 1, "the sound is hidden, the speech stays")
	SettingsService.set_value("captions/enabled", false)
	await tree.process_frame
	assert_eq(view.snapshot().size(), 0)
	await _close(view)


func test_lines_expire_in_real_time() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var view: CaptionView = _open()
	await tree.process_frame
	view.post_sound("CAPTION_SAMPLE_SKITTER", &"", 0.15)
	await tree.process_frame
	assert_eq(view.snapshot().size(), 1)
	await tree.create_timer(0.3).timeout
	await tree.process_frame
	assert_eq(view.snapshot().size(), 0)
	await _close(view)


func test_sound_at_a_position_uses_the_camera() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var holder: Node3D = Node3D.new()
	tree.root.add_child(holder)
	var camera: Camera3D = Camera3D.new()
	holder.add_child(camera)
	camera.current = true
	await tree.process_frame
	var view: CaptionView = _open()
	await tree.process_frame
	# A fresh camera looks along -Z from the origin: +X is on its right.
	assert_true(view.post_sound_at("CAPTION_SAMPLE_FOOTSTEPS", Vector3(6.0, 0.0, 0.0), "CAPTION_SAMPLE_SOURCE", 5.0))
	await tree.process_frame
	var shown: Array[Dictionary] = view.snapshot()
	assert_eq(shown.size(), 1)
	if shown.size() == 1:
		var text: String = shown[0]["text"]
		assert_true(text.contains("right"), text)
		assert_true(text.contains("Giant"), text)
	await _close(view)
	holder.get_parent().remove_child(holder)
	holder.queue_free()
	await tree.process_frame
