class_name TelegraphCue
extends Resource
# How an attack announces itself (D-17, D-22). While a telegraph is open
# (lead_time before the first active frame) the Dread Director keeps the image
# readable, and telegraph highlights draw above the distortion layer.
# Rules checked by validate(): a static hold of the wind-up may not exceed
# 0.9 s unless the charge visibly escalates, and at least 0.12 s of visible
# forward swing must precede the first active frame.
# Readability (D-33): wind-ups need not be obvious every time. glow turns on
# the emissive highlight and the telegraph overlay for this move (off by
# default). strength (0-1) is how readable the wind-up is meant to be: below 1
# the uncanny layers fade out less before the hit and the Dread Director may
# keep more distortion. Neither ever changes the timing rules above.

enum Danger { NORMAL, HEAVY, PERILOUS, SPECIAL }

@export var danger: Danger = Danger.NORMAL
@export var lead_time: float = 0.45
@export var static_hold: float = 0.0
@export var forward_swing: float = 0.15
@export var glint_time: float = -1.0
@export var escalating_charge: bool = false
@export var keep_clear: bool = true
@export var audio_event: StringName = &""
@export var glow: bool = false
@export_range(0.0, 1.0, 0.01) var strength: float = 1.0


func validate(first_active_time: float) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, static_hold <= 0.9 or escalating_charge, "static wind-up hold %.2f s exceeds 0.9 s without an escalating charge" % static_hold)
	DataValidation.check(errors, forward_swing >= 0.12, "forward swing %.3f s is below the 0.12 s minimum" % forward_swing)
	DataValidation.in_range(errors, strength, 0.0, 1.0, "strength")
	if first_active_time >= 0.0:
		DataValidation.check(errors, lead_time <= first_active_time + 0.0001, "lead_time %.3f s is longer than the time to the first active frame %.3f s" % [lead_time, first_active_time])
	return errors
