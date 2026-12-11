class_name MusicLayerDefinition
extends Resource
# One stem of a music section (technical design §10.2). The stem is silent
# below fade_in_start, reaches max_db at fade_in_end and stays there, as the
# music intensity (0 to 1) rises. Every stem of a section has the same length.

@export var layer_id: StringName = &""
@export var stream: AudioStream = null
# Music intensity where the stem starts to be heard, and where it is full.
@export_range(0.0, 1.0, 0.01) var fade_in_start: float = 0.0
@export_range(0.0, 1.0, 0.01) var fade_in_end: float = 0.0
# Level of the stem when it is full, in dB (0 = as authored).
@export var max_db: float = 0.0


# Linear gain of the stem (0 to 1) at a music intensity.
func gain_at(intensity: float) -> float:
	if fade_in_end <= fade_in_start:
		return 1.0 if intensity >= fade_in_start else 0.0
	return clampf((intensity - fade_in_start) / (fade_in_end - fade_in_start), 0.0, 1.0)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if layer_id == &"":
		errors.append("music layer has no layer_id")
	if stream == null:
		errors.append("music layer %s has no stream" % layer_id)
	if fade_in_end < fade_in_start:
		errors.append("music layer %s: fade_in_end is before fade_in_start" % layer_id)
	if max_db > 6.0:
		errors.append("music layer %s: max_db above +6 dB" % layer_id)
	return errors
