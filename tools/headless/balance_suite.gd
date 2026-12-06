class_name BalanceSuite
extends RefCounted
# The parts of the balance simulator that tests can reach without a SceneTree
# script (S3.11): option parsing, picking encounters and running every fight.

const DEFAULT_INDICES := [0, 6, 12, 20, 28]
const SHORT_NAMES: Dictionary = {
	"duelist": &"placeholder_duelist_fight",
	"giant": &"placeholder_giant_fight",
	"trio": &"placeholder_trio_fight",
	"colossus": &"placeholder_colossus_fight",
	"crawler": &"placeholder_crawler_fight",
}


# The boss positions (N of D-10) fought when none are asked for.
static func default_indices() -> Array[int]:
	var out: Array[int] = []
	for n: int in DEFAULT_INDICES:
		out.append(n)
	return out


# Every fight: encounters x indices x seeds. Also used by tests.
static func simulate(encounters: Array[EncounterDefinition], indices: Array[int], seeds: int, first_seed: int, max_seconds: float) -> Array[Dictionary]:
	var roster: Dictionary = PlaceholderBosses.roster()
	var out: Array[Dictionary] = []
	for definition: EncounterDefinition in encounters:
		for index: int in indices:
			for n: int in seeds:
				var one: BalanceFight = BalanceFight.new(definition, roster, index, first_seed + n)
				one.max_seconds = max_seconds
				out.append(one.run())
	return out


static func parse_options(args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for arg: String in args:
		if not arg.begins_with("--"):
			continue
		var body: String = arg.substr(2)
		var cut: int = body.find("=")
		if cut < 0:
			out[body] = "true"
		else:
			out[body.substr(0, cut)] = body.substr(cut + 1)
	return out


static func parse_ints(text: String, fallback: Array[int]) -> Array[int]:
	if text.strip_edges().is_empty():
		return fallback
	var out: Array[int] = []
	for part: String in text.split(",", false):
		out.append(int(part.strip_edges()))
	return out


# The encounters named by `text` (a comma list of ids or short names); all of
# them when it is empty. Unknown names are added to `errors`.
static func pick_encounters(text: String, errors: PackedStringArray) -> Array[EncounterDefinition]:
	var all: Array[EncounterDefinition] = PlaceholderBosses.all_encounters()
	if text.strip_edges().is_empty():
		return all
	var out: Array[EncounterDefinition] = []
	for part: String in text.split(",", false):
		var wanted: StringName = StringName(part.strip_edges())
		if SHORT_NAMES.has(String(wanted)):
			var named: StringName = SHORT_NAMES[String(wanted)]
			wanted = named
		var found: bool = false
		for e: EncounterDefinition in all:
			if e.encounter_id == wanted:
				out.append(e)
				found = true
		if not found:
			errors.append("no encounter named %s" % part.strip_edges())
	return out
