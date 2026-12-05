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


# The sandbox's two specials (S3.7d): valid data, D-09 lengths, and a climax
# that the damage steps deal in full.
func test_placeholder_specials_validate() -> void:
	for s: SpecialDefinition in [PlaceholderMoves.player_special(), PlaceholderMoves.dummy_special()]:
		assert_empty(s.validate(), String(s.special_id))
		assert_between(s.full_sequence.nominal_duration, 2.5, 4.0)
		assert_between(s.snap_sequence.nominal_duration, 1.8, 2.5)
		for q: CinematicSequence in [s.full_sequence, s.snap_sequence]:
			var share: float = 0.0
			var shots: int = 0
			var waits: float = 0.0
			for step: SequenceStep in q.steps:
				if step is DamageStep:
					share += (step as DamageStep).max_hp_share
				elif step is CameraShotStep:
					shots += 1
				elif step is WaitStep:
					waits += (step as WaitStep).seconds
				elif step is PromptStep:
					waits += (step as PromptStep).window
			assert_almost(share, 1.0, 0.0001, "%s deals the whole climax" % q.sequence_id)
			assert_gt(float(shots), 0.0, "%s has a camera shot" % q.sequence_id)
			assert_almost(waits, q.nominal_duration, 0.0001, "%s lasts what it says" % q.sequence_id)
	var boss: SpecialDefinition = PlaceholderMoves.dummy_special()
	assert_between(boss.opener.first_active_time(), 0.55, 0.7, "a boss opener winds up (D-09)")
	assert_between(boss.clash_answer_time, 0.0, boss.clash_duration)
