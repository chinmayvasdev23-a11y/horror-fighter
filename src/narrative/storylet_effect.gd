class_name StoryletEffect
extends Resource
# One change a storylet makes to the story state when it is shown (technical
# design §11.2, D-50). Effects only touch `WorldState`; anything that has to
# happen on screen belongs in the storylet's sequence.
#
# Which fields a kind reads:
#   SET_FLAG     key, scope            the flag becomes true
#   CLEAR_FLAG   key, scope            the flag is removed
#   SET_VAR      key, number, scope    the variable becomes number
#   ADD_VAR      key, number, scope    number is added to the variable
#   MARK_CODEX   key                   the codex (always kept) gains the entry

enum Kind { SET_FLAG, CLEAR_FLAG, SET_VAR, ADD_VAR, MARK_CODEX }

@export var kind: Kind = Kind.SET_FLAG
@export var key: StringName = &""
@export var number: float = 0.0
@export var scope: WorldState.Scope = WorldState.Scope.RUN


static func set_flag(flag_name: StringName, in_scope: WorldState.Scope = WorldState.Scope.RUN) -> StoryletEffect:
	return _make(Kind.SET_FLAG, flag_name, 0.0, in_scope)


static func clear_flag(flag_name: StringName, in_scope: WorldState.Scope = WorldState.Scope.RUN) -> StoryletEffect:
	return _make(Kind.CLEAR_FLAG, flag_name, 0.0, in_scope)


static func set_var(var_name: StringName, amount: float, in_scope: WorldState.Scope = WorldState.Scope.RUN) -> StoryletEffect:
	return _make(Kind.SET_VAR, var_name, amount, in_scope)


static func add_var(var_name: StringName, delta: float, in_scope: WorldState.Scope = WorldState.Scope.RUN) -> StoryletEffect:
	return _make(Kind.ADD_VAR, var_name, delta, in_scope)


static func mark_codex(entry_key: StringName) -> StoryletEffect:
	return _make(Kind.MARK_CODEX, entry_key, 0.0, WorldState.Scope.PROFILE)


static func _make(effect_kind: Kind, name_id: StringName, amount: float, in_scope: WorldState.Scope) -> StoryletEffect:
	var effect: StoryletEffect = StoryletEffect.new()
	effect.kind = effect_kind
	effect.key = name_id
	effect.number = amount
	effect.scope = in_scope
	return effect


# Applies the effect; false when nothing changed because the effect is malformed
# (the world refuses a bad name) or there is no world.
func apply(world: WorldState) -> bool:
	if world == null or not WorldState.valid_name(key):
		return false
	match kind:
		Kind.SET_FLAG:
			return world.set_flag(key, scope)
		Kind.CLEAR_FLAG:
			world.clear_flag(key, scope)
			return true
		Kind.SET_VAR:
			# A whole number is stored as an int, like add_to_var does.
			if is_equal_approx(number, roundf(number)):
				return world.set_var(key, int(roundf(number)), scope)
			return world.set_var(key, number, scope)
		Kind.ADD_VAR:
			return world.add_to_var(key, number, scope)
		Kind.MARK_CODEX:
			return world.mark_codex_seen(key)
	return false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var label: String = Kind.keys()[kind]
	if not WorldState.valid_name(key):
		errors.append("%s needs a key of 1 to %d characters" % [label, WorldState.MAX_NAME_LENGTH])
	if not is_finite(number):
		errors.append("%s has a number that is not finite" % label)
	return errors
