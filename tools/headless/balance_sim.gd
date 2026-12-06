extends Node
# Balance simulator (S3.11): headless fights of the scripted player bot against
# the placeholder bosses, by boss and boss index.
#
#   tools/balance_sim.sh [options]
#   godot --headless --path . res://tools/headless/balance_sim.tscn -- [options]
#
# It is a scene, not a -s script, so the autoloads exist when the simulation
# scripts compile (a -s script is compiled before them).
#
# Options (all optional):
#   --bosses=a,b       encounter ids, or the short names duelist, giant, trio,
#                      colossus, crawler (default: all five)
#   --indices=0,8,16   boss positions in the run, N of D-10 (default 0,6,12,20,28)
#   --seeds=3          fights per boss and index (default 3)
#   --seed=1           the first run seed; the others follow it (default 1)
#   --max-seconds=240  game seconds before a fight counts as a timeout
#   --out=PATH         where the JSON goes (default user://balance.json); the
#                      table is always printed
#
# Exit code 0 when every fight ran, 1 when an option is wrong. Results are
# data for the balance work, not pass or fail.


func _ready() -> void:
	var code: int = run()
	get_tree().quit(code)


func run() -> int:
	var options: Dictionary = BalanceSuite.parse_options(OS.get_cmdline_user_args())
	var errors: PackedStringArray = PackedStringArray()
	var encounters: Array[EncounterDefinition] = BalanceSuite.pick_encounters(String(options.get("bosses", "")), errors)
	if not errors.is_empty():
		for e: String in errors:
			print("balance_sim: %s" % e)
		return 1
	var indices: Array[int] = BalanceSuite.parse_ints(String(options.get("indices", "")), BalanceSuite.default_indices())
	var seeds: int = maxi(1, int(String(options.get("seeds", "3"))))
	var first_seed: int = int(String(options.get("seed", "1")))
	var max_seconds: float = float(String(options.get("max-seconds", "240")))
	var runs: Array[Dictionary] = BalanceSuite.simulate(encounters, indices, seeds, first_seed, max_seconds)
	var rows: Array[Dictionary] = BalanceReport.aggregate(runs)
	print(BalanceReport.table(rows))
	var path: String = String(options.get("out", "user://balance.json"))
	var document: Dictionary = {"schema": BalanceFight.SCHEMA_VERSION, "rows": rows, "runs": runs}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("balance_sim: cannot write %s" % path)
		return 1
	file.store_string(JSON.stringify(document, "  "))
	file.close()
	print("balance_sim: %d fights, written to %s" % [runs.size(), ProjectSettings.globalize_path(path)])
	return 0
