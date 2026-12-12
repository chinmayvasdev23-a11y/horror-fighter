class_name RunBeat
extends RefCounted
# One thing to play between two fights (S5.10): a sequence, what it came from
# (a storylet or a bridge template, so it can be recorded once played) and the
# values for the placeholders in its text. RunFlow makes them.

var sequence: CinematicSequence = null
var storylet: Storylet = null
var template: BridgeTemplate = null
# Placeholder -> value. from_name and to_name are translation keys, shared a
# motif tag; the stage translates them before it formats a line (D-53).
var fill: Dictionary = {}


static func of_storylet(source: Storylet, values: Dictionary) -> RunBeat:
	var out: RunBeat = RunBeat.new()
	out.storylet = source
	out.sequence = source.sequence
	out.fill = values
	return out


static func of_template(source: BridgeTemplate, values: Dictionary) -> RunBeat:
	var out: RunBeat = RunBeat.new()
	out.template = source
	out.sequence = source.sequence
	out.fill = values
	return out
