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
	print("export_placeholders: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


func _save(res: Resource, path: String) -> int:
	var err: Error = ResourceSaver.save(res, path, ResourceSaver.FLAG_CHANGE_PATH)
	if err != OK:
		print("  could not save %s: %s" % [path, error_string(err)])
		return 1
	print("  saved %s" % path)
	return 0
