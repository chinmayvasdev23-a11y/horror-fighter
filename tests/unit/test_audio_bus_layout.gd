extends TestCase
# The bus layout: the committed default_bus_layout.tres and AudioBusSetup.ensure()
# both give Master -> Music, SFX, Voice, Dread, Ambience, UI with the effects
# the director and the Dread Director drive. The AudioServer is restored after
# each test.

var _saved: AudioBusLayout


func before_each() -> void:
	_saved = AudioServer.generate_bus_layout()


func after_each() -> void:
	AudioServer.set_bus_layout(_saved)


func _check_layout(label: String) -> void:
	for bus_name: String in AudioBusSetup.BUS_NAMES:
		var bus: int = AudioServer.get_bus_index(StringName(bus_name))
		assert_gt(float(bus), 0.0, "%s: bus %s exists after Master" % [label, bus_name])
		if bus < 0:
			continue
		assert_eq(AudioServer.get_bus_send(bus), &"Master", "%s: %s sends to Master" % [label, bus_name])
	for bus_name: String in AudioBusSetup.MUFFLE_BUSES:
		var bus: int = AudioServer.get_bus_index(StringName(bus_name))
		var slot: int = AudioBusSetup.muffle_index(bus)
		assert_gt(float(slot) + 1.0, 0.0, "%s: %s has a Muffle filter" % [label, bus_name])
		if slot >= 0:
			assert_false(AudioServer.is_bus_effect_enabled(bus, slot), "%s: %s Muffle starts off" % [label, bus_name])
	var dread: int = AudioServer.get_bus_index(&"Dread")
	var kinds: PackedStringArray = PackedStringArray()
	for i: int in AudioServer.get_bus_effect_count(dread):
		kinds.append(AudioServer.get_bus_effect(dread, i).get_class())
		assert_false(AudioServer.is_bus_effect_enabled(dread, i), "%s: Dread effect %d starts off" % [label, i])
	for kind: String in ["AudioEffectLowPassFilter", "AudioEffectReverb", "AudioEffectDistortion", "AudioEffectPitchShift"]:
		assert_true(kinds.has(kind), "%s: Dread has %s" % [label, kind])


func test_the_saved_layout_file() -> void:
	var layout: AudioBusLayout = load("res://default_bus_layout.tres") as AudioBusLayout
	assert_not_null(layout)
	if layout == null:
		return
	AudioServer.set_bus_layout(layout)
	assert_eq(AudioServer.bus_count, 1 + AudioBusSetup.BUS_NAMES.size())
	_check_layout("file")
	# The file is already complete: nothing is left for ensure() to add.
	assert_false(AudioBusSetup.ensure())


func test_ensure_builds_the_same_layout_from_a_bare_server() -> void:
	AudioServer.set_bus_layout(AudioBusLayout.new())
	assert_eq(AudioServer.bus_count, 1, "only Master")
	assert_true(AudioBusSetup.ensure())
	_check_layout("ensure")
	assert_false(AudioBusSetup.ensure(), "a second call adds nothing")


func test_set_muffle_switches_the_filter() -> void:
	AudioBusSetup.ensure()
	var bus: int = AudioServer.get_bus_index(&"Dread")
	var slot: int = AudioBusSetup.muffle_index(bus)
	assert_true(AudioBusSetup.set_muffle(&"Dread", 800.0))
	assert_true(AudioServer.is_bus_effect_enabled(bus, slot))
	var filter: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, slot) as AudioEffectLowPassFilter
	assert_almost(filter.cutoff_hz, 800.0)
	assert_true(AudioBusSetup.set_muffle(&"Dread", AudioBusSetup.LOWPASS_OPEN_HZ))
	assert_false(AudioServer.is_bus_effect_enabled(bus, slot))
	assert_false(AudioBusSetup.set_muffle(&"UI", 800.0), "UI has no Muffle filter")
	assert_false(AudioBusSetup.set_muffle(&"Nope", 800.0))
