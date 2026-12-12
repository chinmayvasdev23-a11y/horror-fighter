extends SceneTree
# Saves the code-built placeholder content (src/placeholder/) as editable
# .tres files under res://content/placeholder, so moves can be tuned in the
# editor's inspector. Existing files are overwritten.
#
#   godot --headless --path . -s res://tools/headless/export_placeholders.gd

const ROOT: String = "res://content/placeholder"


func _initialize() -> void:
	var failures: int = 0
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("player"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("dummy"))
	var moveset: MovesetDefinition = PlaceholderMoves.player_moveset()
	for a: ActionDefinition in moveset.light_chain:
		failures += _save(a, ROOT.path_join("player/%s.tres" % a.action_id))
	failures += _save(moveset.heavy, ROOT.path_join("player/player_heavy.tres"))
	failures += _save(moveset.heal, ROOT.path_join("player/player_heal.tres"))
	failures += _save(moveset.special.opener, ROOT.path_join("player/player_special_opener.tres"))
	failures += _save(moveset.special, ROOT.path_join("player/player_special.tres"))
	failures += _save(moveset, ROOT.path_join("player/player_moveset.tres"))
	failures += _save(PlaceholderMoves.player_stats(), ROOT.path_join("player/player_stats.tres"))
	for a: ActionDefinition in PlaceholderMoves.dummy_moves():
		failures += _save(a, ROOT.path_join("dummy/%s.tres" % a.action_id))
	failures += _save(PlaceholderMoves.dummy_stats(), ROOT.path_join("dummy/dummy_stats.tres"))
	failures += _export_bosses()
	failures += _export_arenas()
	failures += _export_presentation_modes()
	print("export_placeholders: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


# The five placeholder bosses and their encounters (S3.10).
func _export_bosses() -> int:
	var failures: int = 0
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("bosses"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("encounters"))
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		failures += _save(boss, ROOT.path_join("bosses/%s.tres" % boss.boss_id))
	for encounter: EncounterDefinition in PlaceholderBosses.all_encounters():
		failures += _save(encounter, ROOT.path_join("encounters/%s.tres" % encounter.encounter_id))
	return failures


# The arena scenes the bosses name. Unlike the .tres files these are
# committed (res://scenes/arenas), because boss data refers to them by path.
func _export_arenas() -> int:
	var failures: int = 0
	DirAccess.make_dir_recursive_absolute(PlaceholderArenas.DIR)
	for id: StringName in PlaceholderArenas.ids():
		failures += _save(PlaceholderArenas.pack(id), PlaceholderArenas.path_of(id))
	return failures


# The four presentation mode presets (S5.8), under res://content/presentation.
func _export_presentation_modes() -> int:
	var failures: int = 0
	DirAccess.make_dir_recursive_absolute(PlaceholderPresentationModes.DIR)
	for mode: PresentationMode in PlaceholderPresentationModes.all_modes():
		failures += _save(mode, PlaceholderPresentationModes.path_of(mode.mode_id))
	return failures


func _save(res: Resource, path: String) -> int:
	var err: Error = ResourceSaver.save(res, path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		print("  could not save %s: %s" % [path, error_string(err)])
		return 1
	print("  saved %s" % path)
	return 0
