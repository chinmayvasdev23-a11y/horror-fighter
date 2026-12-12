class_name Predicate
extends Resource
# A yes/no question about the story so far (technical design §11.2). Storylets
# list predicates as their requirements; content authors write them as
# resources, tests and code build them with the static helpers below.
#
# Which fields a kind reads:
#   FLAG                    key                       a flag set (the run value, else the profile)
#   VAR_COMPARE             key, compare, number      the variable (0 when never set) against number
#   BOSS_DEFEATED           boss_id                   the boss is in the defeated list
#   BOSS_OUTCOME            boss_id, outcome          the boss's latest fight ended this way;
#                                                     empty boss_id means the boss just fought
#   CODEX_SEEN              key                       the codex holds this entry
#   TAGS_SHARED             boss_id, other_boss_id,   the two bosses share at least `count` tags
#                           count, tag                (and `tag` is one of them, when given);
#                                                     empty boss_id = the last defeated boss,
#                                                     empty other_boss_id = the current boss
#   PLAYTHROUGH_AT_LEAST    count                     playthrough number >= count
#   PROGRESS_AT_LEAST       number                    run progress (0 to 1) >= number
#   CHOICE_MADE             key, option               the choice was made (any option when empty)
#   DEVICE_FOUND            key                       an arena device was found this run (v2)
#   DEVICE_USED             key                       an arena device was used this run (v2)
#   ALL / ANY / NOT         children                  every / at least one / none of the children
#                                                     (ALL of nothing is true, ANY of nothing is
#                                                     false, NOT takes exactly one child)

enum Kind {
	FLAG,
	VAR_COMPARE,
	BOSS_DEFEATED,
	BOSS_OUTCOME,
	CODEX_SEEN,
	TAGS_SHARED,
	PLAYTHROUGH_AT_LEAST,
	PROGRESS_AT_LEAST,
	CHOICE_MADE,
	DEVICE_FOUND,
	DEVICE_USED,
	ALL,
	ANY,
	NOT,
}

enum Compare { EQ, NE, LT, LE, GT, GE }

# Composites nested deeper than this are treated as false (and fail validate()).
# It also stops a resource that contains itself from recursing forever.
const MAX_DEPTH: int = 12

@export var kind: Kind = Kind.FLAG
@export var key: StringName = &""
@export var compare: Compare = Compare.GE
@export var number: float = 0.0
@export var boss_id: StringName = &""
@export var other_boss_id: StringName = &""
@export var outcome: StringName = &""
@export var option: StringName = &""
@export var tag: String = ""
@export var count: int = 1
# Typed as Resource, not Predicate: a script whose member is a typed array of
# its own class keeps a reference to itself, and Godot 4.7.2 then reports
# "1 resources still in use at exit" (predicate.gd). A child that is not a
# Predicate is false when asked and an error in validate().
@export var children: Array[Resource] = []


# --- Building ---------------------------------------------------------------

static func flag(flag_name: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.FLAG
	made.key = flag_name
	return made


static func var_compare(var_name: StringName, how: Compare, against: float) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.VAR_COMPARE
	made.key = var_name
	made.compare = how
	made.number = against
	return made


static func boss_defeated(id: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.BOSS_DEFEATED
	made.boss_id = id
	return made


static func boss_outcome(id: StringName, outcome_id: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.BOSS_OUTCOME
	made.boss_id = id
	made.outcome = outcome_id
	return made


static func codex_seen(entry_key: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.CODEX_SEEN
	made.key = entry_key
	return made


static func tags_shared(first_boss: StringName, second_boss: StringName, at_least: int = 1, required_tag: String = "") -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.TAGS_SHARED
	made.boss_id = first_boss
	made.other_boss_id = second_boss
	made.count = at_least
	made.tag = required_tag
	return made


static func playthrough_at_least(minimum: int) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.PLAYTHROUGH_AT_LEAST
	made.count = minimum
	return made


static func progress_at_least(fraction: float) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.PROGRESS_AT_LEAST
	made.number = fraction
	return made


static func choice_made(choice_id: StringName, option_id: StringName = &"") -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.CHOICE_MADE
	made.key = choice_id
	made.option = option_id
	return made


static func device_found(device_id: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.DEVICE_FOUND
	made.key = device_id
	return made


static func device_used(device_id: StringName) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.DEVICE_USED
	made.key = device_id
	return made


static func all_of(parts: Array[Predicate]) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.ALL
	made.children.assign(parts)
	return made


static func any_of(parts: Array[Predicate]) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.ANY
	made.children.assign(parts)
	return made


static func negate(part: Predicate) -> Predicate:
	var made: Predicate = Predicate.new()
	made.kind = Kind.NOT
	var parts: Array[Predicate] = [part]
	made.children.assign(parts)
	return made


# --- Asking -----------------------------------------------------------------

func evaluate(world: WorldState) -> bool:
	# A predicate asked without a world is false.
	if world == null:
		return false
	return _evaluate(world, 0)


func complexity() -> int:
	# Number of predicates in this tree, this one included. Storylet salience
	# defaults to the number of requirements, so selection can prefer the more
	# specific storylet (a composite counts for everything inside it).
	return _complexity(0)


func _evaluate(world: WorldState, depth: int) -> bool:
	if depth > MAX_DEPTH:
		return false
	match kind:
		Kind.FLAG:
			return world.has_flag(key)
		Kind.VAR_COMPARE:
			return _compare_numbers(world.var_value(key), compare, number)
		Kind.BOSS_DEFEATED:
			return world.is_defeated(boss_id)
		Kind.BOSS_OUTCOME:
			return _outcome_matches(world)
		Kind.CODEX_SEEN:
			return world.codex_seen(key)
		Kind.TAGS_SHARED:
			return _tags_match(world)
		Kind.PLAYTHROUGH_AT_LEAST:
			return world.playthrough >= count
		Kind.PROGRESS_AT_LEAST:
			return world.progress() >= number
		Kind.CHOICE_MADE:
			return world.choice_made(key, option)
		Kind.DEVICE_FOUND:
			return world.device_found(key)
		Kind.DEVICE_USED:
			return world.device_used(key)
		Kind.ALL:
			for item: Resource in children:
				var part: Predicate = item as Predicate
				if part == null or not part._evaluate(world, depth + 1):
					return false
			return true
		Kind.ANY:
			for item: Resource in children:
				var part: Predicate = item as Predicate
				if part != null and part._evaluate(world, depth + 1):
					return true
			return false
		Kind.NOT:
			if children.size() != 1:
				return false
			var only: Predicate = children[0] as Predicate
			if only == null:
				return false
			return not only._evaluate(world, depth + 1)
	return false


func _outcome_matches(world: WorldState) -> bool:
	if outcome == &"":
		return false
	if boss_id == &"":
		# "The boss just fought": the last outcome the run recorded.
		return world.last_outcome == outcome
	return world.outcome_of(boss_id) == outcome


func _tags_match(world: WorldState) -> bool:
	var first: StringName = boss_id if boss_id != &"" else world.last_defeated()
	var second: StringName = other_boss_id if other_boss_id != &"" else world.current_boss
	if first == &"" or second == &"":
		return false
	var shared: PackedStringArray = world.shared_tags(first, second)
	if not tag.is_empty() and not shared.has(tag):
		return false
	return shared.size() >= count


static func _compare_numbers(left: float, how: Compare, right: float) -> bool:
	match how:
		Compare.EQ:
			return is_equal_approx(left, right)
		Compare.NE:
			return not is_equal_approx(left, right)
		Compare.LT:
			return left < right and not is_equal_approx(left, right)
		Compare.LE:
			return left < right or is_equal_approx(left, right)
		Compare.GT:
			return left > right and not is_equal_approx(left, right)
		Compare.GE:
			return left > right or is_equal_approx(left, right)
	return false


func _complexity(depth: int) -> int:
	if depth > MAX_DEPTH:
		return 0
	var total: int = 1
	for item: Resource in children:
		var part: Predicate = item as Predicate
		if part != null:
			total += part._complexity(depth + 1)
	return total


# --- Checking content -------------------------------------------------------

func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	_validate_into(errors, 0)
	return errors


func _validate_into(errors: PackedStringArray, depth: int) -> void:
	var label: String = Kind.keys()[kind]
	if depth > MAX_DEPTH:
		errors.append("predicates are nested deeper than %d (or contain themselves)" % MAX_DEPTH)
		return
	match kind:
		Kind.FLAG, Kind.VAR_COMPARE, Kind.CODEX_SEEN, Kind.CHOICE_MADE, Kind.DEVICE_FOUND, Kind.DEVICE_USED:
			DataValidation.check(errors, WorldState.valid_name(key), "%s needs a key of 1 to %d characters" % [label, WorldState.MAX_NAME_LENGTH])
		Kind.BOSS_DEFEATED:
			DataValidation.check(errors, boss_id != &"", "BOSS_DEFEATED needs a boss_id")
		Kind.BOSS_OUTCOME:
			DataValidation.check(errors, outcome != &"", "BOSS_OUTCOME needs an outcome")
		Kind.TAGS_SHARED:
			DataValidation.check(errors, count >= 1, "TAGS_SHARED count is %d; it must be at least 1" % count)
			DataValidation.check(errors, boss_id == &"" or other_boss_id == &"" or boss_id != other_boss_id, "TAGS_SHARED compares %s with itself" % boss_id)
		Kind.PLAYTHROUGH_AT_LEAST:
			DataValidation.check(errors, count >= 1, "PLAYTHROUGH_AT_LEAST count is %d; the first playthrough is 1" % count)
		Kind.PROGRESS_AT_LEAST:
			DataValidation.in_range(errors, number, 0.0, 1.0, "PROGRESS_AT_LEAST number")
		Kind.ALL, Kind.ANY:
			DataValidation.check(errors, kind == Kind.ALL or not children.is_empty(), "ANY needs at least one child (it would never hold)")
		Kind.NOT:
			DataValidation.check(errors, children.size() == 1, "NOT needs exactly one child, has %d" % children.size())
	if kind != Kind.ALL and kind != Kind.ANY and kind != Kind.NOT:
		DataValidation.check(errors, children.is_empty(), "%s does not use children" % label)
	var index: int = 0
	for item: Resource in children:
		var part: Predicate = item as Predicate
		if item == null:
			errors.append("%s child %d is empty" % [label, index])
		elif part == null:
			errors.append("%s child %d is not a Predicate" % [label, index])
		else:
			var inner: PackedStringArray = PackedStringArray()
			part._validate_into(inner, depth + 1)
			DataValidation.merge(errors, "%s child %d" % [label, index], inner)
		index += 1
