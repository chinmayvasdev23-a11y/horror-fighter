class_name TelegraphGuard
extends RefCounted
# Keeps attacks readable through the uncanny layers (D-14, D-17):
# - during a wind-up, uncanny layers leave the weapon bones alone;
# - over fade_time before the first active frame of an action whose
#   telegraph keeps the image clear, every layer fades to 0;
# - it stays 0 through the active windows, and returns over recover_time
#   after the last one.
# Call update() once per frame with the fighter's running action and time,
# then apply_to() the fighter's uncanny modifiers.
# A telegraph with strength below 1 (a deliberately hard-to-read move, D-33)
# fades less: the layers keep a floor of (1 - strength). Timing never changes.

const DEFAULT_WEAPON_BONES := ["shoulder_r", "upper_arm_r", "forearm_r", "hand_r", "weapon_base", "weapon_tip"]

var fade_time: float = 0.1
var recover_time: float = 0.2
var weapon_bones: PackedStringArray = PackedStringArray(DEFAULT_WEAPON_BONES)
var weight: float = 1.0
var in_wind_up: bool = false


static func target_weight(action: ActionDefinition, time: float, fade_length: float, recover_length: float) -> float:
	if action == null:
		return 1.0
	var first: float = action.first_active_time()
	if first < 0.0:
		return 1.0
	if action.telegraph != null and not action.telegraph.keep_clear:
		return 1.0
	var floor_weight: float = 0.0
	if action.telegraph != null:
		floor_weight = 1.0 - clampf(action.telegraph.strength, 0.0, 1.0)
	var blend: float = 0.0
	if time < first:
		blend = clampf((first - time) / maxf(fade_length, 0.0001), 0.0, 1.0)
	else:
		var last_end: float = last_active_end(action)
		if time > last_end:
			blend = clampf((time - last_end) / maxf(recover_length, 0.0001), 0.0, 1.0)
	return lerpf(floor_weight, 1.0, blend)


static func last_active_end(action: ActionDefinition) -> float:
	var end: float = -1.0
	for w: ActiveWindow in action.active_windows:
		end = maxf(end, w.end)
	return end


func update(action: ActionDefinition, time: float) -> void:
	weight = target_weight(action, time, fade_time, recover_time)
	in_wind_up = action != null and action.first_active_time() >= 0.0 and time < action.first_active_time()


func apply_to(modifiers: Array[UncannyModifier]) -> void:
	for m: UncannyModifier in modifiers:
		m.guard_weight = weight
		m.weapon_bones = weapon_bones
		m.exclude_weapon_bones = in_wind_up
