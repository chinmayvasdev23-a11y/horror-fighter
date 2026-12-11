class_name AudioBusSetup
extends RefCounted
# The project's bus layout (technical design §10.2): Master with Music, SFX,
# Voice, Dread, Ambience and UI under it. default_bus_layout.tres is this
# layout saved by tools/headless/export_audio_bus_layout.gd; ensure() builds
# the same thing on the AudioServer when a bus is missing (a test, a run that
# loaded another layout), so the director never has to check.
#
# Effects (all off until something asks for them):
#   Music, SFX, Voice, Ambience, Dread: a "Muffle" low-pass filter that
#     event bindings and presentation modes drive.
#   Dread also carries Reverb, Distortion and Pitch Shift, for the Dread
#     Director (S4.1) and presentation modes (technical design §10.1).

const MASTER: StringName = &"Master"
# Child buses, in layout order; each sends to Master.
const BUS_NAMES := ["Music", "SFX", "Voice", "Dread", "Ambience", "UI"]
const MUFFLE_BUSES := ["Music", "SFX", "Voice", "Dread", "Ambience"]
const LOWPASS_OPEN_HZ: float = 20500.0
const LOWPASS_FLOOR_HZ: float = 20.0


# Adds what is missing; returns true if anything was added. Safe to call often.
static func ensure() -> bool:
	var added: bool = false
	for bus_name: String in BUS_NAMES:
		if AudioServer.get_bus_index(StringName(bus_name)) < 0:
			var index: int = AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, MASTER)
			added = true
	for bus_name: String in MUFFLE_BUSES:
		var bus: int = AudioServer.get_bus_index(StringName(bus_name))
		if bus >= 0 and muffle_index(bus) < 0:
			var filter: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
			filter.cutoff_hz = LOWPASS_OPEN_HZ
			_add_effect(bus, filter)
			added = true
	var dread: int = AudioServer.get_bus_index(&"Dread")
	if dread >= 0:
		if _effect_of_type(dread, "AudioEffectReverb") < 0:
			var reverb: AudioEffectReverb = AudioEffectReverb.new()
			reverb.wet = 0.2
			_add_effect(dread, reverb)
			added = true
		if _effect_of_type(dread, "AudioEffectDistortion") < 0:
			var distortion: AudioEffectDistortion = AudioEffectDistortion.new()
			distortion.drive = 0.2
			_add_effect(dread, distortion)
			added = true
		if _effect_of_type(dread, "AudioEffectPitchShift") < 0:
			_add_effect(dread, AudioEffectPitchShift.new())
			added = true
	return added


# The slot of the bus's Muffle filter, or -1.
static func muffle_index(bus: int) -> int:
	return _effect_of_type(bus, "AudioEffectLowPassFilter")


# Sets the Muffle filter of a bus: a cutoff at or above LOWPASS_OPEN_HZ turns
# it off. Returns false when the bus has no such filter.
static func set_muffle(bus_name: StringName, cutoff_hz: float) -> bool:
	var bus: int = AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return false
	var slot: int = muffle_index(bus)
	if slot < 0:
		return false
	var filter: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, slot) as AudioEffectLowPassFilter
	filter.cutoff_hz = clampf(cutoff_hz, LOWPASS_FLOOR_HZ, LOWPASS_OPEN_HZ)
	AudioServer.set_bus_effect_enabled(bus, slot, cutoff_hz < LOWPASS_OPEN_HZ)
	return true


static func _effect_of_type(bus: int, type_name: String) -> int:
	for i: int in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i).get_class() == type_name:
			return i
	return -1


# New effects start disabled.
static func _add_effect(bus: int, effect: AudioEffect) -> void:
	AudioServer.add_bus_effect(bus, effect)
	AudioServer.set_bus_effect_enabled(bus, AudioServer.get_bus_effect_count(bus) - 1, false)
