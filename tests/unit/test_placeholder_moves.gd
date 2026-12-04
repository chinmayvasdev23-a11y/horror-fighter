extends TestCase


func test_player_moves_validate() -> void:
	var m: MovesetDefinition = PlaceholderMoves.player_moveset()
	assert_empty(m.validate())
	assert_eq(m.light_chain.size(), 3)


func test_dummy_moves_validate() -> void:
	for a: ActionDefinition in PlaceholderMoves.dummy_moves():
		assert_empty(a.validate(), String(a.action_id))
		assert_not_null(a.telegraph, "%s has a telegraph" % a.action_id)


func test_stats_and_capsules_validate() -> void:
	assert_empty(PlaceholderMoves.player_stats().validate())
	assert_empty(PlaceholderMoves.dummy_stats().validate())
	for c: HurtCapsuleDef in PlaceholderMoves.player_hurt_capsules():
		assert_empty(c.validate())
	for c: HurtCapsuleDef in PlaceholderMoves.dummy_hurt_capsules():
		assert_empty(c.validate())


func test_special_opener_frame_data() -> void:
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	assert_between(s.opener.first_active_time(), 0.3, 0.37)
	assert_almost(s.opener.armor_windows[0].start, 0.133, 0.001)
	assert_almost(s.opener.block_recovery_add, 0.3)
