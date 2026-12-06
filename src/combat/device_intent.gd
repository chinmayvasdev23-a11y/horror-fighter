class_name DeviceIntent
extends RefCounted
# One step of device input and state shared between a fighter's brain and the
# fight's ArenaDevices (S3.15), the way ClimbIntent works for climbing. The
# brain writes the requests from its input each think(); ArenaDevices answers
# after the combat step. Plain data, so the brain needs no device rules.

# Requests, written by the brain.
# Interact was pressed this step: start using the device in reach.
var press: bool = false
# Interact is held: keep working a hold device. Letting go ends the use. A
# mounted weapon does not need it: a second press leaves the weapon (S3.15d).
var hold: bool = false
# On a mounted weapon: the aim stick (x = right, y = up, at most length 1),
# read every step.
var aim: Vector2 = Vector2.ZERO
# On a mounted weapon: attack was pressed this step.
var fire: bool = false

# State, written by ArenaDevices.
# The usable device within reach, empty when none (the brain lets a climb grab
# through only when this is empty: a device in reach wins over a climb zone).
var in_reach: StringName = &""
# The device being used, empty when none.
var using: StringName = &""
# Hold progress of that device, 0 to 1 (1 for instant devices and weapons).
var progress: float = 0.0


func clear_requests() -> void:
	press = false
	fire = false
