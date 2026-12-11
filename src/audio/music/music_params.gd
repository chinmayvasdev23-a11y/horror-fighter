class_name MusicParams
extends RefCounted
# Names the music layers (S4.4) read from the AudioDirector. The Dread Director
# (S4.1) and the encounter code only call AudioDirector.set_param() and
# AudioDirector.set_state() with these; MusicPlayer follows them.
#
#   music_intensity  parameter, 0 to 1: how many layers are heard (the
#                    "music intensity" channel of technical design §10.1)
#   music_section    state group: the id of the section to play, for example
#                    a boss phase ("calm", "phase_2"); a change waits for the
#                    next bar line and then crossfades

const INTENSITY: StringName = &"music_intensity"
const SECTION_GROUP: StringName = &"music_section"
