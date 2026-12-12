extends SceneTree
# Content validator (technical design §15). Loads every .tres under
# res://content and runs its validate() method, then checks cross-references
# that a single resource cannot see (duplicate ids, run length against the
# roster size, encounter actors that name a boss with no definition).
#
#   godot --headless --path . -s res://tools/headless/validate_content.gd
#
# Exit code 0 when everything validates, 1 otherwise.

const CONTENT_ROOT: String = "res://content"


func _initialize() -> void:
	var files: PackedStringArray = PackedStringArray()
	_collect(CONTENT_ROOT, files)
	var problems: int = 0
	var ids: Dictionary = {}
	var bosses: int = 0
	var run_configs: Array[RunConfig] = []
	var boss_ids: PackedStringArray = PackedStringArray()
	var encounters: Array[EncounterDefinition] = []
	# boss_id (String) -> BossDefinition
	var boss_defs: Dictionary = {}
	for path: String in files:
		var res: Resource = load(path)
		if res == null:
			print("  ERROR %s: could not load" % path)
			problems += 1
			continue
		if res.has_method("validate"):
			var errors: Variant = res.call("validate")
			if errors is PackedStringArray:
				for e: String in errors:
					print("  ERROR %s: %s" % [path, e])
					problems += 1
		var id: String = _id_of(res)
		if not id.is_empty():
			var key: String = "%s:%s" % [res.get_class(), id]
			if res.get_script() != null:
				key = "%s:%s" % [str(res.get_script().resource_path.get_file()), id]
			if ids.has(key):
				print("  ERROR %s: id %s is also used by %s" % [path, id, ids[key]])
				problems += 1
			ids[key] = path
		if res is BossDefinition:
			bosses += 1
			boss_ids.append(String((res as BossDefinition).boss_id))
			boss_defs[String((res as BossDefinition).boss_id)] = res
		if res is EncounterDefinition:
			encounters.append(res as EncounterDefinition)
		if res is RunConfig:
			run_configs.append(res as RunConfig)
	for enc: EncounterDefinition in encounters:
		for id: String in enc.boss_ids():
			if not boss_ids.has(id):
				print("  ERROR encounter %s: boss %s has no BossDefinition in content/" % [enc.encounter_id, id])
				problems += 1
		problems += _check_triggers(enc, boss_defs)
		problems += _report(ContentChecks.encounter_scene_problems(enc))
	for boss_key: Variant in boss_defs.keys():
		problems += _report(ContentChecks.boss_scene_problems(boss_defs[boss_key] as BossDefinition))
	for rc: RunConfig in run_configs:
		if bosses > 0 and bosses < rc.minimum_roster():
			print("  WARN  roster has %d bosses; the longest run needs at least %d" % [bosses, rc.minimum_roster()])
	print("validate_content: %d files, %d problem(s)" % [files.size(), problems])
	quit(1 if problems > 0 else 0)


# Prints each problem and returns how many there were.
func _report(found: PackedStringArray) -> int:
	for line: String in found:
		print("  ERROR %s" % line)
	return found.size()


# A trigger's phase must exist on every actor it can reach.
func _check_triggers(enc: EncounterDefinition, boss_defs: Dictionary) -> int:
	var problems: int = 0
	for t: EncounterTrigger in enc.triggers:
		if t == null or t.phase_index < 0:
			continue
		for actor: EncounterActorDef in enc.actors:
			if actor == null or (t.target_actor_key != &"" and t.target_actor_key != actor.actor_key):
				continue
			var boss: BossDefinition = boss_defs.get(String(actor.boss_id), null)
			if boss != null and t.phase_index >= boss.phases.size():
				print("  ERROR encounter %s: a trigger asks for phase %d of %s, which has %d" % [enc.encounter_id, t.phase_index, actor.boss_id, boss.phases.size()])
				problems += 1
	return problems


func _collect(dir: String, out: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".tres") or file.ends_with(".res"):
			out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), out)


func _id_of(res: Resource) -> String:
	for field: String in ["boss_id", "special_id", "action_id", "sequence_id", "encounter_id", "arena_id", "mode_id"]:
		if field in res:
			var value: Variant = res.get(field)
			if value != null and str(value) != "":
				return str(value)
	return ""
