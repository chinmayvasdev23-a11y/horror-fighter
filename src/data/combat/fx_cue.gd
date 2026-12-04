class_name FxCue
extends Resource
# Cosmetic cue fired when the action clock crosses time. Cues never change
# gameplay state; listeners check the action id before acting (D-12).

enum Kind { SOUND, VFX, CAMERA, HAPTIC, VOICE, CUSTOM }

@export var time: float = 0.0
@export var kind: Kind = Kind.SOUND
@export var cue_id: StringName = &""
@export var data: Dictionary = {}
