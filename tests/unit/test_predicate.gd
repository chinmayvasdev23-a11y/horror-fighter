extends TestCase

var world: WorldState = WorldState.new()


func before_each() -> void:
	world.start_run(13, 1)


func _list(parts: Array) -> Array[Predicate]:
	var typed: Array[Predicate] = []
	for part: Variant in parts:
		typed.append(part as Predicate)
	return typed


func test_no_world_is_false() -> void:
	assert_false(Predicate.flag(&"x").evaluate(null))
	assert_false(Predicate.all_of(_list([])).evaluate(null))


func test_flag_reads_run_and_profile() -> void:
	var predicate: Predicate = Predicate.flag(&"saw_mirror")
	assert_false(predicate.evaluate(world))
	world.set_flag(&"saw_mirror")
	assert_true(predicate.evaluate(world))
	world.clear_flag(&"saw_mirror")
	world.set_flag(&"saw_mirror", WorldState.Scope.PROFILE)
	assert_true(predicate.evaluate(world))


func test_var_compare_every_operator() -> void:
	world.set_var(&"kills", 3)
	var cases: Array[Array] = [
		[Predicate.Compare.EQ, 3.0, true], [Predicate.Compare.EQ, 4.0, false],
		[Predicate.Compare.NE, 4.0, true], [Predicate.Compare.NE, 3.0, false],
		[Predicate.Compare.LT, 4.0, true], [Predicate.Compare.LT, 3.0, false],
		[Predicate.Compare.LE, 3.0, true], [Predicate.Compare.LE, 2.0, false],
		[Predicate.Compare.GT, 2.0, true], [Predicate.Compare.GT, 3.0, false],
		[Predicate.Compare.GE, 3.0, true], [Predicate.Compare.GE, 4.0, false],
	]
	for entry: Array in cases:
		var how: Predicate.Compare = entry[0] as Predicate.Compare
		var against: float = entry[1]
		var expected: bool = entry[2]
		assert_eq(Predicate.var_compare(&"kills", how, against).evaluate(world), expected, "kills %s %s" % [Predicate.Compare.keys()[how], str(against)])


func test_var_compare_treats_a_missing_variable_as_zero() -> void:
	assert_true(Predicate.var_compare(&"never_set", Predicate.Compare.EQ, 0.0).evaluate(world))
	assert_false(Predicate.var_compare(&"never_set", Predicate.Compare.GE, 1.0).evaluate(world))
	world.set_var(&"lit", true)
	assert_true(Predicate.var_compare(&"lit", Predicate.Compare.EQ, 1.0).evaluate(world), "a bool reads as 1")


func test_boss_defeated() -> void:
	var predicate: Predicate = Predicate.boss_defeated(&"giant")
	assert_false(predicate.evaluate(world))
	world.finish_boss(&"giant", &"defeat", false)
	assert_false(predicate.evaluate(world), "a lost fight does not defeat the boss")
	world.finish_boss(&"giant", &"victory", true)
	assert_true(predicate.evaluate(world))


func test_boss_outcome_named_boss_and_last_fought() -> void:
	var named: Predicate = Predicate.boss_outcome(&"giant", &"victory")
	var last: Predicate = Predicate.boss_outcome(&"", &"defeat")
	assert_false(named.evaluate(world))
	assert_false(last.evaluate(world), "nothing fought yet")
	world.finish_boss(&"giant", &"victory", true)
	assert_true(named.evaluate(world))
	assert_false(last.evaluate(world))
	world.finish_boss(&"duelist", &"defeat", false)
	assert_true(last.evaluate(world), "the last fight was lost")
	assert_true(named.evaluate(world), "the giant's own outcome is unchanged")
	assert_false(Predicate.boss_outcome(&"giant", &"").evaluate(world), "no outcome named never matches")


func test_boss_outcome_follows_the_latest_fight() -> void:
	world.finish_boss(&"giant", &"defeat", false)
	assert_true(Predicate.boss_outcome(&"giant", &"defeat").evaluate(world))
	world.finish_boss(&"giant", &"victory", true)
	assert_false(Predicate.boss_outcome(&"giant", &"defeat").evaluate(world))
	assert_true(Predicate.boss_outcome(&"giant", &"victory").evaluate(world))


func test_codex_seen() -> void:
	var predicate: Predicate = Predicate.codex_seen(WorldState.pair_key(&"a", &"b"))
	assert_false(predicate.evaluate(world))
	world.mark_codex_seen(WorldState.pair_key(&"a", &"b"))
	assert_true(predicate.evaluate(world))


func test_tags_shared_with_named_bosses() -> void:
	world.set_boss_tags(&"a", PackedStringArray(["water", "mirror"]))
	world.set_boss_tags(&"b", PackedStringArray(["mirror", "bell"]))
	world.set_boss_tags(&"c", PackedStringArray(["bell"]))
	assert_true(Predicate.tags_shared(&"a", &"b").evaluate(world))
	assert_false(Predicate.tags_shared(&"a", &"b", 2).evaluate(world), "only one tag in common")
	assert_false(Predicate.tags_shared(&"a", &"c").evaluate(world))
	assert_true(Predicate.tags_shared(&"a", &"b", 1, "mirror").evaluate(world))
	assert_false(Predicate.tags_shared(&"a", &"b", 1, "water").evaluate(world), "water is not shared")


func test_tags_shared_defaults_to_last_defeated_and_current_boss() -> void:
	world.set_boss_tags(&"a", PackedStringArray(["mirror"]))
	world.set_boss_tags(&"b", PackedStringArray(["mirror"]))
	var predicate: Predicate = Predicate.tags_shared(&"", &"")
	assert_false(predicate.evaluate(world), "no boss defeated and none current")
	world.finish_boss(&"a", &"victory", true)
	assert_false(predicate.evaluate(world), "no current boss yet")
	world.begin_boss(&"b")
	assert_true(predicate.evaluate(world))


func test_playthrough_and_progress() -> void:
	assert_true(Predicate.playthrough_at_least(1).evaluate(world))
	assert_false(Predicate.playthrough_at_least(2).evaluate(world))
	world.start_run(4, 2)
	assert_true(Predicate.playthrough_at_least(2).evaluate(world))
	var half: Predicate = Predicate.progress_at_least(0.5)
	assert_false(half.evaluate(world))
	world.finish_boss(&"a", &"victory", true)
	assert_false(half.evaluate(world))
	world.finish_boss(&"b", &"victory", true)
	assert_true(half.evaluate(world), "2 of 4 is exactly half")


func test_choice_made_any_or_specific_option() -> void:
	var any_option: Predicate = Predicate.choice_made(&"door")
	var left: Predicate = Predicate.choice_made(&"door", &"left")
	assert_false(any_option.evaluate(world))
	world.record_choice(&"door", &"right")
	assert_true(any_option.evaluate(world))
	assert_false(left.evaluate(world))
	world.record_choice(&"door", &"left")
	assert_true(left.evaluate(world))


func test_devices_found_and_used() -> void:
	var found: Predicate = Predicate.device_found(&"lever")
	var used: Predicate = Predicate.device_used(&"lever")
	assert_false(found.evaluate(world) or used.evaluate(world))
	world.mark_device_found(&"lever")
	assert_true(found.evaluate(world))
	assert_false(used.evaluate(world))
	world.mark_device_used(&"lever")
	assert_true(used.evaluate(world))


func test_composites() -> void:
	world.set_flag(&"a")
	var yes: Predicate = Predicate.flag(&"a")
	var no: Predicate = Predicate.flag(&"b")
	assert_true(Predicate.all_of(_list([yes, yes])).evaluate(world))
	assert_false(Predicate.all_of(_list([yes, no])).evaluate(world))
	assert_true(Predicate.any_of(_list([no, yes])).evaluate(world))
	assert_false(Predicate.any_of(_list([no, no])).evaluate(world))
	assert_true(Predicate.negate(no).evaluate(world))
	assert_false(Predicate.negate(yes).evaluate(world))
	assert_true(Predicate.all_of(_list([])).evaluate(world), "all of nothing holds")
	assert_false(Predicate.any_of(_list([])).evaluate(world), "any of nothing never holds")
	var nested: Predicate = Predicate.all_of(_list([yes, Predicate.negate(Predicate.any_of(_list([no, Predicate.boss_defeated(&"x")])))]))
	assert_true(nested.evaluate(world))


func test_malformed_composites_are_false_not_errors() -> void:
	var bad_not: Predicate = Predicate.new()
	bad_not.kind = Predicate.Kind.NOT
	assert_false(bad_not.evaluate(world), "NOT with no child")
	var with_hole: Predicate = Predicate.new()
	with_hole.kind = Predicate.Kind.ALL
	with_hole.children = [null] as Array[Resource]
	assert_false(with_hole.evaluate(world))


func test_a_predicate_that_contains_itself_stops() -> void:
	var loop: Predicate = Predicate.new()
	loop.kind = Predicate.Kind.ANY
	loop.children = [loop] as Array[Resource]
	assert_false(loop.evaluate(world))
	assert_gt(loop.validate().size(), 0.0, "validate reports the cycle")
	loop.children = [] as Array[Resource]


func test_complexity_counts_the_tree() -> void:
	assert_eq(Predicate.flag(&"a").complexity(), 1)
	var tree: Predicate = Predicate.all_of(_list([Predicate.flag(&"a"), Predicate.negate(Predicate.flag(&"b"))]))
	assert_eq(tree.complexity(), 4)


func test_validate_accepts_good_predicates() -> void:
	var good: Array[Predicate] = [
		Predicate.flag(&"a"),
		Predicate.var_compare(&"kills", Predicate.Compare.GE, 3.0),
		Predicate.boss_defeated(&"giant"),
		Predicate.boss_outcome(&"", &"victory"),
		Predicate.codex_seen(&"story_1"),
		Predicate.tags_shared(&"", &""),
		Predicate.playthrough_at_least(2),
		Predicate.progress_at_least(0.5),
		Predicate.choice_made(&"door"),
		Predicate.device_found(&"lever"),
		Predicate.device_used(&"lever"),
		Predicate.negate(Predicate.flag(&"a")),
		Predicate.all_of(_list([])),
		Predicate.any_of(_list([Predicate.flag(&"a")])),
	]
	for predicate: Predicate in good:
		assert_eq(predicate.validate().size(), 0, "%s: %s" % [Predicate.Kind.keys()[predicate.kind], str(predicate.validate())])


func test_validate_reports_each_kind_of_mistake() -> void:
	assert_gt(Predicate.flag(&"").validate().size(), 0.0, "flag without a key")
	assert_gt(Predicate.boss_defeated(&"").validate().size(), 0.0, "no boss")
	assert_gt(Predicate.boss_outcome(&"giant", &"").validate().size(), 0.0, "no outcome")
	assert_gt(Predicate.tags_shared(&"a", &"a").validate().size(), 0.0, "a boss against itself")
	assert_gt(Predicate.tags_shared(&"a", &"b", 0).validate().size(), 0.0, "count 0")
	assert_gt(Predicate.playthrough_at_least(0).validate().size(), 0.0)
	assert_gt(Predicate.progress_at_least(1.5).validate().size(), 0.0)
	assert_gt(Predicate.any_of(_list([])).validate().size(), 0.0, "empty ANY")
	var bad_not: Predicate = Predicate.new()
	bad_not.kind = Predicate.Kind.NOT
	assert_gt(bad_not.validate().size(), 0.0, "NOT without a child")
	var leaf_with_child: Predicate = Predicate.flag(&"a")
	leaf_with_child.children.assign(_list([Predicate.flag(&"b")]))
	assert_gt(leaf_with_child.validate().size(), 0.0, "a flag does not take children")
	var foreign: Predicate = Predicate.new()
	foreign.kind = Predicate.Kind.ALL
	foreign.children = [Resource.new()] as Array[Resource]
	assert_false(foreign.evaluate(WorldState.new()), "a child that is not a Predicate is false")
	assert_gt(foreign.validate().size(), 0.0, "a child that is not a Predicate is an error")
	var nested: Predicate = Predicate.all_of(_list([Predicate.flag(&"")]))
	var messages: PackedStringArray = nested.validate()
	assert_eq(messages.size(), 1)
	assert_true(messages[0].contains("child 0"), "the message says which child: " + messages[0])
