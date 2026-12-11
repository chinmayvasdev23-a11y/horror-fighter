class_name MusicTrackDefinition
extends Resource
# A piece of music: its tempo, its sections and how it moves between them
# (technical design §10.2). Every stem of every section loops after
# loop_bars bars; MusicPlayer starts them all together and keeps them side by
# side, so changing section is a crossfade on a bar line, with no seeking.

@export var track_id: StringName = &""
@export_range(40.0, 240.0, 0.1) var bpm: float = 100.0
@export_range(1, 12) var beats_per_bar: int = 4
# Length of every stem, in bars.
@export_range(1, 64) var loop_bars: int = 4
@export var sections: Array[MusicSectionDefinition] = []
# Seconds a section takes to fade out and the next to fade in.
@export_range(0.05, 10.0, 0.05) var crossfade_seconds: float = 1.5
# Seconds the intensity takes to go from 0 to 1 when it rises, and to fall.
@export_range(0.05, 30.0, 0.05) var intensity_rise_seconds: float = 1.0
@export_range(0.05, 60.0, 0.05) var intensity_fall_seconds: float = 4.0
# Stems whose length is known must be this close to the loop length, seconds.
const LENGTH_TOLERANCE: float = 0.02


func bar_seconds() -> float:
	return 60.0 / bpm * float(beats_per_bar)


func loop_seconds() -> float:
	return bar_seconds() * float(loop_bars)


func section(section_id: StringName) -> MusicSectionDefinition:
	for s: MusicSectionDefinition in sections:
		if s != null and s.section_id == section_id:
			return s
	return null


func section_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for s: MusicSectionDefinition in sections:
		if s != null:
			ids.append(s.section_id)
	return ids


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if track_id == &"":
		errors.append("music track has no track_id")
	if sections.is_empty():
		errors.append("music track %s has no sections" % track_id)
	var seen: Dictionary = {}
	for s: MusicSectionDefinition in sections:
		if s == null:
			errors.append("music track %s has an empty section" % track_id)
			continue
		for e: String in s.validate():
			errors.append("track %s: %s" % [track_id, e])
		if seen.has(s.section_id):
			errors.append("track %s: section %s twice" % [track_id, s.section_id])
		seen[s.section_id] = true
		for l: MusicLayerDefinition in s.layers:
			if l == null or l.stream == null:
				continue
			var length: float = l.stream.get_length()
			# 0 means the stream does not know its length (a generator).
			if length > 0.0 and absf(length - loop_seconds()) > LENGTH_TOLERANCE:
				errors.append("track %s: %s/%s is %.3f s, the loop is %.3f s" % [track_id, s.section_id, l.layer_id, length, loop_seconds()])
	return errors
