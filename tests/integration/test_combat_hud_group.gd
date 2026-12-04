extends TestCase
# The combat HUD with several bosses (S1.2 version 2, D-32): up to three
# stacked rows, and one shared row for actors in the same group.


func test_row_specs_group_and_cap() -> void:
	var ids: Array[StringName] = [&"a", &"b", &"c", &"d", &"e"]
	var specs: Array[Dictionary] = CombatHud.row_specs(ids, PackedStringArray(["A", "B", "C", "D", "E"]), PackedStringArray())
	assert_eq(specs.size(), CombatHud.MAX_BOSS_ROWS, "at most three rows")
	var grouped: Array[Dictionary] = CombatHud.row_specs(ids, PackedStringArray(["TRIO", "", "", "SUMMONER", ""]), PackedStringArray(["trio", "trio", "trio", "", "trio"]))
	assert_eq(grouped.size(), 2)
	var trio: Array[StringName] = grouped[0]["ids"]
	assert_eq(trio.size(), 4, "every trio member joins the first trio row")
	assert_eq(String(grouped[0]["name_key"]), "TRIO")
	var single: Array[StringName] = grouped[1]["ids"]
	assert_eq(single.size(), 1)
	if single.size() == 1:
		assert_eq(single[0], &"d")


func _actor(parent: Node, id: StringName, team: int, hp: float) -> CombatActor:
	var body: Node3D = Node3D.new()
	body.name = String(id)
	parent.add_child(body)
	var stats: CombatantStats = CombatantStats.new()
	stats.max_hp = hp
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.stats = stats
	body.add_child(actor)
	return actor


func test_three_bosses_and_a_shared_bar() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var world: CombatWorld = CombatWorld.new()
	world.paused = true
	root.add_child(world)
	_actor(root, &"player", 0, 100.0)
	var sisters: Array[CombatActor] = []
	for i: int in 3:
		sisters.append(_actor(root, StringName("sister_%d" % i), 1, 200.0))
	var hud: CombatHud = CombatHud.new()
	root.add_child(hud)
	await tree.process_frame
	await tree.process_frame
	var ids: Array[StringName] = [&"sister_0", &"sister_1", &"sister_2"]
	hud.bind_bosses(world, &"player", ids, PackedStringArray(["S0", "S1", "S2"]))
	assert_eq(hud.row_count(), 3)
	sisters[1].combatant().health.damage(50.0)
	await tree.process_frame
	var snap: Dictionary = hud.snapshot()
	var rows: Array = snap["boss_rows"]
	assert_eq(rows.size(), 3)
	if rows.size() == 3:
		var second: Dictionary = rows[1]
		var hp: float = second["hp"]
		assert_almost(hp, 150.0, 0.001)
	hud.bind_bosses(world, &"player", ids, PackedStringArray(["SISTERS", "", ""]), PackedStringArray(["s", "s", "s"]))
	assert_eq(hud.row_count(), 1)
	sisters[2].combatant().posture.add(40.0)
	await tree.process_frame
	snap = hud.snapshot()
	var total: float = snap["boss_hp"]
	var total_max: float = snap["boss_hp_max"]
	assert_almost(total, 550.0, 0.001, "shared bar sums HP")
	assert_almost(total_max, 600.0, 0.001)
	var posture: float = snap["boss_posture"]
	assert_almost(posture, 40.0, 0.5, "shared bar shows the member closest to breaking")
	root.queue_free()
	await tree.process_frame
