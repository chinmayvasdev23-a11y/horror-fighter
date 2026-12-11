class_name AudioEventDefinition
extends Resource
# One sound event the AudioDirector can post (technical design §10.2): which
# streams it may play, on which bus, how loud, how varied, how many at once.
# Authored in code or as a .tres under res://content/audio/events, which the
# AudioDirector loads at start-up.

# What happens when the event is posted while max_instances are playing.
enum LimitMode { DROP_NEW, STOP_OLDEST }

@export var event_id: StringName = &""
# One is picked at random each time, never the same one twice in a row when
# there are several.
@export var streams: Array[AudioStream] = []
@export var bus: StringName = &"SFX"
@export var volume_db: float = 0.0
# Random pitch spread as a fraction: 0.07 = +/-7% (impacts use 0.05 to 0.10).
@export_range(0.0, 0.5, 0.01) var pitch_variation: float = 0.0
@export var base_pitch: float = 1.0
# Played at the emitter's position when the post names one.
@export var spatial: bool = false
# Where the sound is audible from in 3D, in metres; 0 = the engine default.
@export var max_distance: float = 0.0
# 0 = no limit.
@export var max_instances: int = 0
@export var limit_mode: LimitMode = LimitMode.DROP_NEW
# Seconds (real time) before the event may start again; 0 = no cooldown.
@export var cooldown: float = 0.0
@export var bindings: Array[AudioParamBinding] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if event_id == &"":
		errors.append("event has no event_id")
	if streams.is_empty():
		errors.append("event %s has no streams" % event_id)
	for i: int in streams.size():
		if streams[i] == null:
			errors.append("event %s: stream %d is empty" % [event_id, i])
	if not AudioBusSetup.BUS_NAMES.has(String(bus)):
		errors.append("event %s: unknown bus %s" % [event_id, bus])
	if base_pitch <= 0.0:
		errors.append("event %s: base_pitch must be above 0" % event_id)
	if max_instances < 0:
		errors.append("event %s: max_instances is negative" % event_id)
	if cooldown < 0.0:
		errors.append("event %s: cooldown is negative" % event_id)
	if max_distance < 0.0:
		errors.append("event %s: max_distance is negative" % event_id)
	for b: AudioParamBinding in bindings:
		if b == null:
			errors.append("event %s has an empty binding" % event_id)
			continue
		for e: String in b.validate():
			errors.append("event %s: %s" % [event_id, e])
	return errors
