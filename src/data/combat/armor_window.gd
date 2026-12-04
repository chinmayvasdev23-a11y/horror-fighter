class_name ArmorWindow
extends TimedWindow
# Hyper-armour or a guard point. Hits whose poise damage does not exceed
# poise_bonus cause no hitstun; damage is reduced by damage_reduction (0-1).

enum Kind { HYPER_ARMOR, GUARD_POINT }

@export var kind: Kind = Kind.HYPER_ARMOR
@export var poise_bonus: float = 50.0
@export_range(0.0, 1.0, 0.01) var damage_reduction: float = 0.0
