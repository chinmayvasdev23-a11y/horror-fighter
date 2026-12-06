class_name ContentChecks
extends RefCounted
# Cross-reference checks that one resource's validate() cannot make because they
# need files on disk (S3.10, the S3.9 review): the scenes a boss or an
# encounter names must exist, load as scenes, have a Node3D root (ArenaSwitch
# hides a whole arena through its root's `visible`) and carry the markers the
# fight reads. Used by validate_content.gd and tested in
# test_placeholder_bosses. Not part of BossDefinition.validate(), whose tests
# use made-up paths.


# Problems with one scene path; `markers` are node names that must exist in it.
static func scene_problems(path: String, markers: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not ResourceLoader.exists(path):
		out.append("%s does not exist" % path)
		return out
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		out.append("%s is not a scene" % path)
		return out
	var root: Node = packed.instantiate()
	if not (root is Node3D):
		out.append("%s has a %s root; arena scene roots must be Node3D" % [path, root.get_class()])
	for marker_name: String in markers:
		if root.find_child(marker_name, true, false) == null:
			out.append("%s has no %s marker" % [path, marker_name])
	root.free()
	return out


# The streamed scenes, traversals and arena scene of a boss.
static func boss_scene_problems(boss: BossDefinition) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var fight_markers: PackedStringArray = PackedStringArray([ArenaStage.PLAYER_SPAWN, ArenaStage.BOSS_ANCHOR])
	var walk_markers: PackedStringArray = PackedStringArray([ArenaStage.PLAYER_SPAWN, ArenaStage.EXIT])
	if not boss.arena_scene.is_empty():
		_add(out, "boss %s arena_scene" % boss.boss_id, scene_problems(boss.arena_scene, fight_markers))
	for i: int in boss.phases.size():
		var swap: ArenaSwapSpec = boss.phases[i].arena_transition
		if swap == null or swap.kind != ArenaSwapSpec.Kind.STREAMED:
			continue
		if not swap.target_scene.is_empty():
			_add(out, "boss %s phase %d target_scene" % [boss.boss_id, i], scene_problems(swap.target_scene, fight_markers))
		if swap.transit == ArenaSwapSpec.Transit.TRAVERSAL and not swap.traversal_scene.is_empty():
			_add(out, "boss %s phase %d traversal_scene" % [boss.boss_id, i], scene_problems(swap.traversal_scene, walk_markers))
	return out


# The arena scene of an encounter.
static func encounter_scene_problems(encounter: EncounterDefinition) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if encounter.arena != null and not encounter.arena.scene.is_empty():
		var markers: PackedStringArray = PackedStringArray([ArenaStage.PLAYER_SPAWN, ArenaStage.BOSS_ANCHOR])
		_add(out, "encounter %s arena %s" % [encounter.encounter_id, encounter.arena.arena_id], scene_problems(encounter.arena.scene, markers))
	return out


static func _add(out: PackedStringArray, where: String, problems: PackedStringArray) -> void:
	for p: String in problems:
		out.append("%s: %s" % [where, p])
