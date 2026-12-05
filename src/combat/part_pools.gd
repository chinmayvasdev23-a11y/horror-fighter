class_name PartPools
extends RefCounted
# HP pools for a boss's breakable parts (D-34, S2.6): an arm of a many-armed
# boss, a chain, a colossus's plate. Hurt capsules join a part through
# HurtCapsuleDef.part_id. DamageResolver fills the part's pool; main HP gets
# BodyPartDef.main_damage_share of the hit while the part holds, and all of it
# once the part is broken. A part breaks once and emits part_broken.

signal part_broken(part_id: StringName)

var _defs: Dictionary = {}
var _hp: Dictionary = {}
var _broken: Dictionary = {}


func setup(parts: Array[BodyPartDef]) -> void:
	_defs.clear()
	_hp.clear()
	_broken.clear()
	for p: BodyPartDef in parts:
		if p == null or p.part_id == &"":
			continue
		_defs[p.part_id] = p
		_hp[p.part_id] = p.max_hp
		_broken[p.part_id] = false


func reset() -> void:
	for id: Variant in _defs.keys():
		var def: BodyPartDef = _defs[id]
		_hp[id] = def.max_hp
		_broken[id] = false


func is_empty() -> bool:
	return _defs.is_empty()


func has_part(part_id: StringName) -> bool:
	return _defs.has(part_id)


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: Variant in _defs.keys():
		out.append(StringName(str(id)))
	return out


func hp(part_id: StringName) -> float:
	if not _hp.has(part_id):
		return 0.0
	var value: float = _hp[part_id]
	return value


func ratio(part_id: StringName) -> float:
	if not _defs.has(part_id):
		return 0.0
	var def: BodyPartDef = _defs[part_id]
	return hp(part_id) / maxf(def.max_hp, 0.0001)


func is_broken(part_id: StringName) -> bool:
	if not _broken.has(part_id):
		return false
	var b: bool = _broken[part_id]
	return b


# Share of a hit on this part that reaches main HP.
func main_share(part_id: StringName) -> float:
	if not _defs.has(part_id) or is_broken(part_id):
		return 1.0
	var def: BodyPartDef = _defs[part_id]
	return def.main_damage_share


# Applies damage to an unbroken part. Returns true when this hit broke it.
func damage(part_id: StringName, amount: float) -> bool:
	if not _defs.has(part_id) or is_broken(part_id) or amount <= 0.0:
		return false
	var left: float = maxf(hp(part_id) - amount, 0.0)
	_hp[part_id] = left
	if left > 0.0:
		return false
	_broken[part_id] = true
	part_broken.emit(part_id)
	return true


# Puts a part back to saved values (an encounter checkpoint, S3.8). Emits
# nothing: the break already happened.
func restore(part_id: StringName, value: float, broken: bool) -> void:
	if not _defs.has(part_id):
		return
	var def: BodyPartDef = _defs[part_id]
	_broken[part_id] = broken
	_hp[part_id] = 0.0 if broken else clampf(value, 0.0, def.max_hp)


# False for capsules of a broken part whose definition turns them off.
func capsule_enabled(capsule: HurtCapsuleDef) -> bool:
	if capsule == null or capsule.part_id == &"" or not is_broken(capsule.part_id):
		return true
	var def: BodyPartDef = _defs[capsule.part_id]
	return not def.disable_capsules_on_break


func break_effect(part_id: StringName) -> StringName:
	if not _defs.has(part_id):
		return &""
	var def: BodyPartDef = _defs[part_id]
	return def.break_effect_id
