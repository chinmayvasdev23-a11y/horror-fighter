class_name MusicSectionDefinition
extends Resource
# A section of a track: the stems that play together while one phase of a
# fight lasts (technical design §10.2). Sections of a track all loop at the
# same length, so they can run side by side and be crossfaded on a bar line.

@export var section_id: StringName = &""
@export var layers: Array[MusicLayerDefinition] = []


func layer(layer_id: StringName) -> MusicLayerDefinition:
	for l: MusicLayerDefinition in layers:
		if l != null and l.layer_id == layer_id:
			return l
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if section_id == &"":
		errors.append("music section has no section_id")
	if layers.is_empty():
		errors.append("music section %s has no layers" % section_id)
	if layers.size() > AudioStreamSynchronized.MAX_STREAMS:
		errors.append("music section %s has more than %d layers" % [section_id, AudioStreamSynchronized.MAX_STREAMS])
	var seen: Dictionary = {}
	for l: MusicLayerDefinition in layers:
		if l == null:
			errors.append("music section %s has an empty layer" % section_id)
			continue
		for e: String in l.validate():
			errors.append("section %s: %s" % [section_id, e])
		if seen.has(l.layer_id):
			errors.append("section %s: layer %s twice" % [section_id, l.layer_id])
		seen[l.layer_id] = true
	return errors
