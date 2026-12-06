class_name ArenaDeviceDef
extends Resource
# An interactive object in an arena or on a boss (D-31, S3.15): a switch, a
# sword in stone, chains, cover, a slot for a found part, a mounted weapon.
# Devices are small state machines: `states` lists them, initial_state is the
# first. A hidden device is revealed by an action, a hit, a story flag or a
# found item (reveal_key names which). known_to_boss = false means the boss
# ignores it (S3.4) until it is revealed. requires_devices must be in their
# required state ("device_id:state") and requires_items collected before the
# device can be used (combined devices). contestable devices can be
# interrupted by the boss while the player works them. A COVER stops sight and
# attacks until it is in its last state (one state: always); with max_hp above 0
# it can be broken (S3.15c) and needs a second state to break to.

enum Kind { SWITCH, PULL_HOLD, BREAKABLE, COVER, COMBINE_SLOT, MOUNTED_WEAPON }
enum Reveal { NONE, ACTION, HIT, STORY_FLAG, ITEM }

@export var device_id: StringName = &""
@export var kind: Kind = Kind.SWITCH
@export var display_name_key: String = ""
@export var states: PackedStringArray = PackedStringArray(["idle", "used"])
@export var initial_state: StringName = &"idle"
@export var hidden: bool = false
@export var reveal: Reveal = Reveal.NONE
@export var reveal_key: StringName = &""
@export var known_to_boss: bool = true
@export var contestable: bool = false
@export var hold_time: float = 0.0
@export var interruptible: bool = true
@export var prompt_action: StringName = &"interact"
@export var max_hp: float = 0.0
@export var requires_devices: PackedStringArray = PackedStringArray()
@export var requires_items: PackedStringArray = PackedStringArray()
@export var effects: Array[DeviceEffectDef] = []
@export var weapon: MountedWeaponDef
# Owner: empty = the arena; a boss_id = part of that boss's body or kit.
@export var owner_boss_id: StringName = &""


static func split_requirement(req: String) -> PackedStringArray:
	# "device_id:state" -> [device_id, state]; a bare id requires its last state.
	var parts: PackedStringArray = req.split(":", false, 1)
	if parts.size() == 1:
		parts.append("")
	return parts


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, device_id != &"", "device_id is empty")
	DataValidation.check(errors, states.size() >= 2 or kind == Kind.COVER, "a device needs at least 2 states")
	DataValidation.check(errors, states.has(String(initial_state)), "initial_state %s is not in states" % initial_state)
	DataValidation.check(errors, hold_time >= 0.0, "hold_time cannot be negative")
	if kind == Kind.PULL_HOLD:
		DataValidation.check(errors, hold_time > 0.0, "PULL_HOLD needs hold_time above 0")
	if kind == Kind.BREAKABLE:
		DataValidation.check(errors, max_hp > 0.0, "BREAKABLE needs max_hp above 0")
	if kind == Kind.COVER:
		DataValidation.check(errors, max_hp >= 0.0, "max_hp cannot be negative")
		DataValidation.check(errors, max_hp <= 0.0 or states.size() >= 2, "a breakable COVER needs at least 2 states")
	if kind == Kind.MOUNTED_WEAPON:
		DataValidation.check(errors, weapon != null, "MOUNTED_WEAPON needs weapon")
		if weapon != null:
			DataValidation.merge(errors, "weapon", weapon.validate())
	if hidden:
		DataValidation.check(errors, reveal != Reveal.NONE, "a hidden device needs a reveal rule")
		if reveal == Reveal.STORY_FLAG or reveal == Reveal.ITEM:
			DataValidation.check(errors, reveal_key != &"", "reveal by %s needs reveal_key" % Reveal.keys()[reveal])
	for req: String in requires_devices:
		var parts: PackedStringArray = split_requirement(req)
		DataValidation.check(errors, parts[0] != String(device_id), "device requires itself")
	for i: int in effects.size():
		var e: DeviceEffectDef = effects[i]
		if e == null:
			errors.append("effect %d is empty" % i)
			continue
		DataValidation.merge(errors, "effect %d" % i, e.validate())
		DataValidation.check(errors, states.has(String(e.on_state)), "effect %d fires on unknown state %s" % [i, e.on_state])
	return errors
