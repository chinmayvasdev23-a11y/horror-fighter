class_name CaptionLine
extends RefCounted
# One caption on its way across the screen (build plan S4.9). Holds keys, not
# text, so the words follow the language and the speaker-name setting at the
# moment they are drawn. Made and timed by CaptionQueue.

const KIND_SPEECH: StringName = &"speech"
const KIND_SOUND: StringName = &"sound"

var kind: StringName = KIND_SOUND
# Translation key of the spoken words, or of the sound ("Growl").
var text_key: String = ""
# Speech: who talks. Sound: what makes it ("the Giant"). May be empty.
var source_key: String = ""
# Sound only: where it comes from, relative to the listener (CaptionQueue.DIR_*),
# or empty when unknown.
var direction: StringName = &""
# Seconds left on screen, and the time it was given.
var remaining: float = 0.0
var total: float = 0.0
# How many times the same caption was posted while it was still showing.
var count: int = 1


func matches(other_kind: StringName, other_text_key: String, other_source_key: String, other_direction: StringName) -> bool:
	return kind == other_kind and text_key == other_text_key and source_key == other_source_key and direction == other_direction


func is_speech() -> bool:
	return kind == KIND_SPEECH
