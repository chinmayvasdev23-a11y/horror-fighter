extends TestCase
# S3.F4: the playable placeholder fights. Every one of the five encounters
# loads with the keyboard/pad player, HUD and specials; F5's retry replaces
# the whole stage and counts the attempt; the list ends the fight.

var tree: SceneTree
var select: FightSelect


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/fight_select.tscn")
	select = scene.instantiate() as FightSelect
	tree.root.add_child(select)
	await tree.process_frame


func after_each() -> void:
	if select != null and is_instance_valid(select):
		select.get_parent().remove_child(select)
		select.queue_free()
	select = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_opens_on_the_list_of_five() -> void:
	assert_eq(select.current, -1)
	assert_null(select.stage)
	assert_eq(FightSelect.LABELS.size(), PlaceholderBosses.all_encounters().size())


func test_every_fight_loads_with_a_human_player() -> void:
	for i: int in FightSelect.LABELS.size():
		var problems: PackedStringArray = await select.start_fight(i)
		assert_empty(problems, "fight %d loads" % i)
		assert_eq(select.current, i)
		assert_not_null(select.presenter.encounter, "fight %d has an encounter" % i)
		assert_not_null(select.presenter.hud, "fight %d has a HUD" % i)
		assert_not_null(select.stage.get_node_or_null("PlayerInputDriver"), "fight %d reads the pad" % i)
		var brain: PlayerBrain = select.player.fighter.brain as PlayerBrain
		assert_not_null(brain, "fight %d: the player has a PlayerBrain, not the bot" % i)
		assert_false(select.presenter.encounter.spawned_actors().is_empty(), "fight %d spawned its bosses" % i)
		for f: int in 30:
			await tree.physics_frame
		assert_false(select.player.combatant().is_dead(), "fight %d: the player stands after half a second" % i)


func test_retry_replaces_the_stage_and_the_list_ends_it() -> void:
	await select.start_fight(0)
	var first: Node3D = select.stage
	assert_eq(select.attempts, 0)
	await select.start_fight(0)
	assert_ne(select.stage, first, "a retry builds a new stage")
	assert_false(is_instance_valid(first) and first.is_inside_tree(), "the old stage left the tree")
	assert_eq(select.attempts, 1)
	assert_eq(select.presenter.attempt, 1)
	await select.start_fight(1)
	assert_eq(select.attempts, 0, "another boss starts again at attempt 0")
	select.show_menu()
	assert_eq(select.current, -1)
	assert_null(select.stage)
	await tree.process_frame
	assert_eq(tree.get_nodes_in_group(CombatWorld.GROUP).size(), 0, "no CombatWorld is left behind")


func test_back_during_a_load_leaves_the_list_usable() -> void:
	# Not awaited: the list is closed while the duelist loads.
	select.start_fight(0)
	assert_true(select.stage != null, "the first fight started loading")
	select.show_menu()
	assert_null(select.stage)
	var problems: PackedStringArray = await select.start_fight(1)
	assert_empty(problems, "a new fight loads after a cut-short one")
	assert_eq(select.current, 1)
	assert_not_null(select.presenter.encounter)


func test_debug_slow_motion_does_not_follow_into_the_fights() -> void:
	TimeService.request(&"debug_slow", 0.25, TimeService.PRIORITY_DEBUG)
	assert_almost(TimeService.current_scale(), 0.25, 0.001)
	var scene: PackedScene = load("res://scenes/sandbox/fight_select.tscn")
	var second: FightSelect = scene.instantiate() as FightSelect
	tree.root.add_child(second)
	assert_almost(TimeService.current_scale(), 1.0, 0.001, "FightSelect drops the sandbox's slow motion")
	tree.root.remove_child(second)
	second.queue_free()


func test_the_overlay_releases_its_slow_motion_when_it_leaves() -> void:
	var overlay: DebugOverlay = DebugOverlay.new()
	tree.root.add_child(overlay)
	overlay.set("_slow", true)
	TimeService.request(&"debug_slow", 0.25, TimeService.PRIORITY_DEBUG)
	tree.root.remove_child(overlay)
	overlay.queue_free()
	assert_almost(TimeService.current_scale(), 1.0, 0.001)
