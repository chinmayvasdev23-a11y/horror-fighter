extends TestCase
# AudioEventDefinition validation.


func _stream() -> AudioStream:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = PackedByteArray([0, 0, 0, 0])
	return wav


func _event() -> AudioEventDefinition:
	var def: AudioEventDefinition = AudioEventDefinition.new()
	def.event_id = &"thud"
	def.streams.append(_stream())
	return def


func test_a_minimal_event_is_valid() -> void:
	assert_empty(_event().validate())


func test_missing_pieces_are_reported() -> void:
	var no_id: AudioEventDefinition = _event()
	no_id.event_id = &""
	assert_not_empty(no_id.validate())
	var no_streams: AudioEventDefinition = _event()
	no_streams.streams.clear()
	assert_not_empty(no_streams.validate())
	var empty_slot: AudioEventDefinition = _event()
	empty_slot.streams.append(null)
	assert_not_empty(empty_slot.validate())


func test_bus_must_exist_in_the_layout() -> void:
	var def: AudioEventDefinition = _event()
	for bus_name: String in AudioBusSetup.BUS_NAMES:
		def.bus = StringName(bus_name)
		assert_empty(def.validate(), bus_name)
	def.bus = &"Reverb Room"
	assert_not_empty(def.validate())


func test_numbers_are_range_checked() -> void:
	var def: AudioEventDefinition = _event()
	def.base_pitch = 0.0
	assert_not_empty(def.validate())
	def = _event()
	def.max_instances = -1
	assert_not_empty(def.validate())
	def = _event()
	def.cooldown = -0.1
	assert_not_empty(def.validate())
	def = _event()
	def.max_distance = -5.0
	assert_not_empty(def.validate())


func test_binding_errors_are_reported_with_the_event_id() -> void:
	var def: AudioEventDefinition = _event()
	var b: AudioParamBinding = AudioParamBinding.new()
	def.bindings.append(b)
	var errors: PackedStringArray = def.validate()
	assert_not_empty(errors)
	assert_true(errors[0].contains("thud"), errors[0])
