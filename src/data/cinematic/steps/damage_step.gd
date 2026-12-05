class_name DamageStep
extends SequenceStep
# Deals damage at an impact beat (S3.6, D-09): `amount` HP plus
# `max_hp_share` of the target's maximum HP. When `brace_result` names a
# prompt result that came out true, the damage is multiplied by
# (1 - brace_reduction). Every damage step checks lethality: when the hit
# kills, the sequence jumps to `lethal_label` (empty = it ends there).
# Damage is never skipped: a skip applies it at once.

@export var source: StringName = &""
@export var target: StringName = &""
@export var amount: float = 0.0
@export var max_hp_share: float = 0.0
@export var brace_result: StringName = &""
@export var brace_reduction: float = 0.3
@export var lethal_label: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, target != &"", "target is empty")
	DataValidation.check(errors, amount >= 0.0 and max_hp_share >= 0.0, "damage must not be negative")
	DataValidation.check(errors, amount > 0.0 or max_hp_share > 0.0, "deals no damage")
	DataValidation.in_range(errors, max_hp_share, 0.0, 1.0, "max_hp_share")
	DataValidation.in_range(errors, brace_reduction, 0.0, 1.0, "brace_reduction")
	return errors
