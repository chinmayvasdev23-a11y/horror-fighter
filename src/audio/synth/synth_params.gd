class_name SynthParams
extends RefCounted
# Names of the AudioDirector parameters that drive the synthesised sounds
# (S4.3). The Dread Director (S4.1) sets them with AudioDirector.set_param();
# SynthBed reads them every frame. Values are plain numbers, never dB.
#
#   heartbeat_rate     beats per minute, 40 to 180
#   heartbeat_gain     0 to 1
#   drone_gain         0 to 1
#   drone_depth        0 to 1: how far the pitch wanders and how much the level swells
#   riser_gain         0 to 1
#   riser_speed        octaves per second (0.05 to 0.5; negative falls)
#   wind_gain          0 to 1
#   wind_amount        0 to 1: how fast and how bright the gusts are
#   whisper_gain       0 to 1
#   whisper_density    bursts per second (0 to 3)

const HEARTBEAT_RATE: StringName = &"synth_heartbeat_rate"
const HEARTBEAT_GAIN: StringName = &"synth_heartbeat_gain"
const DRONE_GAIN: StringName = &"synth_drone_gain"
const DRONE_DEPTH: StringName = &"synth_drone_depth"
const RISER_GAIN: StringName = &"synth_riser_gain"
const RISER_SPEED: StringName = &"synth_riser_speed"
const WIND_GAIN: StringName = &"synth_wind_gain"
const WIND_AMOUNT: StringName = &"synth_wind_amount"
const WHISPER_GAIN: StringName = &"synth_whisper_gain"
const WHISPER_DENSITY: StringName = &"synth_whisper_density"
