extends TestCase


func test_defaults_exist_for_every_key() -> void:
	var s: GameSettings = GameSettings.new()
	for key: String in GameSettings.SPEC.keys():
		assert_not_null(s.get_value(key), key)


func test_numbers_are_clamped() -> void:
	var s: GameSettings = GameSettings.new()
	assert_true(s.set_value("audio/music", 3.0))
	assert_almost(s.get_float("audio/music"), 1.0)
	assert_true(s.set_value("display/max_fps", 1000.0))
	assert_eq(s.get_value("display/max_fps"), 360)


func test_wrong_types_and_unknown_keys_are_rejected() -> void:
	var s: GameSettings = GameSettings.new()
	assert_false(s.set_value("audio/music", "loud"))
	assert_false(s.set_value("nope/key", 1.0))
	assert_false(s.set_value("gameplay/boss_vitals", "sometimes"))
	assert_true(s.set_value("gameplay/boss_vitals", "hidden"))


func test_json_round_trip() -> void:
	var s: GameSettings = GameSettings.new()
	s.set_value("comfort/camera_shake", 0.25)
	s.set_value("display/max_fps", 144)
	s.set_value("controls/remaps", {"dodge": [{"type": "key", "code": 32}]})
	var parsed: Variant = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t: GameSettings = GameSettings.new()
	var skipped: PackedStringArray = t.load_dict(parsed)
	assert_empty(skipped)
	assert_almost(t.get_float("comfort/camera_shake"), 0.25)
	assert_eq(t.get_value("display/max_fps"), 144)
	var remaps: Dictionary = t.get_value("controls/remaps")
	assert_has(remaps, "dodge")


func test_invalid_stored_values_are_skipped() -> void:
	var t: GameSettings = GameSettings.new()
	var skipped: PackedStringArray = t.load_dict({"audio/music": "x", "removed/key": 1, "schema_version": 1})
	assert_eq(skipped.size(), 2)
	assert_almost(t.get_float("audio/music"), 0.8)


func test_reset_section() -> void:
	var s: GameSettings = GameSettings.new()
	s.set_value("comfort/grain", 0.0)
	s.set_value("audio/music", 0.1)
	s.reset_section("comfort")
	assert_almost(s.get_float("comfort/grain"), 1.0)
	assert_almost(s.get_float("audio/music"), 0.1)


func test_service_is_loaded() -> void:
	assert_not_null(SettingsService.settings)
	assert_true(GameSettings.has_key("comfort/distortion"))


func test_translation_keys_have_english_text() -> void:
	TranslationServer.set_locale("en")
	for key: String in ["HUD_HEAL_CHARGES", "BOSS_TRAINING_DUMMY", "SPECIAL_PLACEHOLDER"]:
		assert_ne(TranslationServer.translate(key), StringName(key), "%s has English text" % key)
