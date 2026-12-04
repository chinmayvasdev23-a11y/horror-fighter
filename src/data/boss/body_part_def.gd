class_name BodyPartDef
extends Resource
# A breakable part of a boss (D-30, D-34): an arm of a many-armed boss, a
# chain, a colossus's plate. Hurt capsules join a part through
# HurtCapsuleDef.part_id. Damage dealt to those capsules fills the part's own
# pool; main_damage_share of it still reaches the boss's main HP.
# When the pool empties the part breaks once: a part_broken event fires, the
# hit counts as data-marked for XL reactions (S2.7), and, if
# disable_capsules_on_break is set, the part's capsules stop taking hits.

@export var part_id: StringName = &""
@export var display_name_key: String = ""
@export var max_hp: float = 100.0
@export_range(0.0, 1.0, 0.01) var main_damage_share: float = 1.0
@export var disable_capsules_on_break: bool = false
# Optional gameplay effect posted on break (phase change, dropped weapon...).
@export var break_effect_id: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, part_id != &"", "part_id is empty")
	DataValidation.check(errors, max_hp > 0.0, "max_hp must be above 0")
	return errors
