class_name DeviceEffectDef
extends Resource
# What happens when a device enters a state (D-31, S3.15).

enum Kind { START_PHASE, DAMAGE_PART, OPEN_PATH, LIGHTING, SEQUENCE, REVEAL_DEVICE, SET_FLAG }

@export var on_state: StringName = &""
@export var kind: Kind = Kind.START_PHASE
# Phase index, part id, path or light group, device id or flag name.
@export var target: StringName = &""
@export var phase_index: int = -1
@export var amount: float = 0.0
@export var sequence: CinematicSequence


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, on_state != &"", "on_state is empty")
	match kind:
		Kind.START_PHASE:
			DataValidation.check(errors, phase_index >= 0, "START_PHASE needs phase_index")
		Kind.DAMAGE_PART:
			DataValidation.check(errors, target != &"" and amount > 0.0, "DAMAGE_PART needs a target part and an amount")
		Kind.SEQUENCE:
			DataValidation.check(errors, sequence != null, "SEQUENCE needs a sequence")
		_:
			DataValidation.check(errors, target != &"", "%s needs a target" % Kind.keys()[kind])
	return errors
