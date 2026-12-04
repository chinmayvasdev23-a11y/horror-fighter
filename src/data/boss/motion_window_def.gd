class_name MotionWindowDef
extends Resource
# A marked stretch of a scripted motion track (D-30, S3.13): when the colossus
# is open to attack, tries to shake a climber off, attacks (with `action`),
# or brings a device within reach of the player.

enum Kind { VULNERABLE, SHAKE_OFF, ATTACK, DEVICE_REACHABLE }

@export var kind: Kind = Kind.VULNERABLE
@export var start: float = 0.0
@export var end: float = 1.0
@export var action: ActionDefinition
@export var device_id: StringName = &""
@export var shake_strength: float = 1.0


func contains(time: float) -> bool:
	return time >= start and time < end


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, end > start, "window ends before it starts")
	DataValidation.check(errors, start >= 0.0, "window starts before 0")
	if kind == Kind.ATTACK:
		DataValidation.check(errors, action != null, "ATTACK window needs an action")
		if action != null:
			DataValidation.merge(errors, String(action.action_id), action.validate())
	if kind == Kind.DEVICE_REACHABLE:
		DataValidation.check(errors, device_id != &"", "DEVICE_REACHABLE window needs device_id")
	if kind == Kind.SHAKE_OFF:
		DataValidation.check(errors, shake_strength > 0.0, "shake_strength must be above 0")
	return errors
