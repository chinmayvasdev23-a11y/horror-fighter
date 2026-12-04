extends TestCase
# Tests for AnimationDriver (S2.3): clip choice, hard cuts, clock-driven
# playback speed, locomotion by speed and the cue guard (D-12). The driver is
# bound to a bare SimFighter (no CombatActor) and its handlers are called
# directly.

var _rig: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _dead_blend: DeadBlendModifier
var _reaction: ReactionLayerModifier
var _tremor: TremorModifier
var _driver: AnimationDriver
var _fighter: SimFighter
var _cues: Array[FxCue] = []


func before_each() -> void:
	_rig = MannequinFactory.humanoid()
	_skeleton = MannequinFactory.skeleton_of(_rig)
	_dead_blend = DeadBlendModifier.new()
	_reaction = ReactionLayerModifier.new()
	_tremor = TremorModifier.new()
	_skeleton.add_child(_dead_blend)
	_skeleton.add_child(_reaction)
	_skeleton.add_child(_tremor)
	_player = AnimationPlayer.new()
	_rig.add_child(_player)
	_player.root_node = _player.get_path_to(_rig)
	_player.add_animation_library(&"", ProceduralClips.build_library(ProceduralClips.default_actions()))
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_rig)
	_fighter = SimFighter.new(&"hero", 0, Combatant.new(&"hero", PlaceholderMoves.player_stats(), 0))
	_driver = AnimationDriver.new()
	_rig.add_child(_driver)
	_driver.bind_fighter(_fighter, _player, _skeleton)
	_cues.clear()
	_driver.cue.connect(_on_cue)


func after_each() -> void:
	_driver.teardown()
	_rig.queue_free()


func _on_cue(fx: FxCue) -> void:
	_cues.append(fx)


func test_reaction_clip_mapping() -> void:
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.LIGHT, false, false), &"hit_light")
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.HEAVY, false, false), &"hit_heavy")
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.HEAVY, true, false), &"stagger")
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.CRITICAL, true, false), &"stagger")
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.CRITICAL, true, true), &"fall")
	assert_eq(AnimationDriver.reaction_clip(HitFeel.Reaction.NONE, false, false), &"")


func test_action_start_plays_its_clip() -> void:
	var action: ActionDefinition = PlaceholderMoves.player_light(0)
	assert_true(_fighter.combatant.start_action(action))
	assert_eq(_driver.current_clip(), action.action_id)
	assert_true(_player.is_playing())


func test_unknown_action_clip_plays_nothing() -> void:
	var action: ActionDefinition = ActionDefinition.new()
	action.action_id = &"no_such_clip"
	_driver.call("_on_action_started", action)
	assert_eq(_driver.current_clip(), &"")


func test_frozen_clock_gives_zero_scale() -> void:
	_fighter.combatant.clock.freeze(0.1)
	_driver.update_frame(0.016)
	assert_almost(_driver.time_scale, 0.0)
	assert_almost(_player.speed_scale, 0.0)
	assert_almost(_dead_blend.time_scale, 0.0)
	assert_almost(_reaction.time_scale, 0.0)
	assert_almost(_tremor.time_scale, 0.0)


func test_slowed_and_normal_scale() -> void:
	_driver.update_frame(0.016)
	assert_almost(_player.speed_scale, 1.0)
	_fighter.combatant.clock.slow(0.4, 1.0)
	_driver.update_frame(0.016)
	assert_almost(_player.speed_scale, 0.4)
	assert_almost(_tremor.time_scale, 0.4)


func test_clock_current_scale() -> void:
	var c: CombatClock = CombatClock.new()
	assert_almost(c.current_scale(), 1.0)
	c.slow(0.5, 1.0)
	assert_almost(c.current_scale(), 0.5)
	c.freeze(0.1)
	assert_almost(c.current_scale(), 0.0)
	c.clear()
	c.base_scale = 0.8
	assert_almost(c.current_scale(), 0.8)


func test_locomotion_by_speed() -> void:
	_fighter.velocity = Vector3.ZERO
	_driver.update_frame(0.016)
	assert_eq(_driver.current_clip(), &"idle")
	_fighter.velocity = Vector3(0.0, 0.0, -1.5)
	_driver.update_frame(0.016)
	assert_eq(_driver.current_clip(), &"walk")
	_fighter.velocity = Vector3(4.0, 5.0, 0.0)
	_driver.update_frame(0.016)
	assert_eq(_driver.current_clip(), &"run")


func test_cue_suppressed_when_other_action_runs() -> void:
	var a: ActionDefinition = PlaceholderMoves.player_light(0)
	var b: ActionDefinition = PlaceholderMoves.player_heavy()
	var fx: FxCue = FxCue.new()
	_fighter.combatant.executor.start(a)
	_driver.call("_on_cue_fired", b, fx)
	assert_eq(_cues.size(), 0)
	_driver.call("_on_cue_fired", a, fx)
	assert_eq(_cues.size(), 1)
	_fighter.combatant.executor.stop()
	_driver.call("_on_cue_fired", a, fx)
	assert_eq(_cues.size(), 1)


func test_hit_during_freeze_is_queued() -> void:
	var result: HitResult = HitResult.new()
	result.reaction = HitFeel.Reaction.HEAVY
	_fighter.combatant.clock.freeze(0.1)
	_driver.update_frame(0.0)
	_driver.call("_on_hit_taken", result)
	assert_ne(_driver.current_clip(), &"hit_heavy")
	_fighter.combatant.clock.advance(0.2)
	_driver.update_frame(0.016)
	assert_eq(_driver.current_clip(), &"hit_heavy")


# --- Version 2: hover, scale tiers, arm groups -----------------------------------

func test_hover_locomotion() -> void:
	assert_eq(AnimationDriver.locomotion_clip(0.0, 0.2, 3.0, true), &"hover_idle")
	assert_eq(AnimationDriver.locomotion_clip(5.0, 0.2, 3.0, true), &"glide")


func test_flinch_shrinks_with_tier_and_xl_needs_marked_hits() -> void:
	assert_almost(AnimationDriver.flinch_scale(BossDefinition.ScaleTier.S), 1.0)
	assert_gt(AnimationDriver.flinch_scale(BossDefinition.ScaleTier.M), AnimationDriver.flinch_scale(BossDefinition.ScaleTier.L))
	assert_gt(AnimationDriver.flinch_scale(BossDefinition.ScaleTier.L), AnimationDriver.flinch_scale(BossDefinition.ScaleTier.XL))
	var plain: HitResult = HitResult.new()
	assert_true(AnimationDriver.reacts_to(BossDefinition.ScaleTier.L, plain))
	assert_false(AnimationDriver.reacts_to(BossDefinition.ScaleTier.XL, plain))
	var broke: HitResult = HitResult.new()
	broke.part_broken = true
	assert_true(AnimationDriver.reacts_to(BossDefinition.ScaleTier.XL, broke))
	var device: HitResult = HitResult.new()
	device.from_device = true
	assert_true(AnimationDriver.reacts_to(BossDefinition.ScaleTier.XL, device))


func test_player_driver_keeps_full_flinch() -> void:
	assert_almost(_reaction.flinch_strength, 1.0, 0.0001, "default tier S does not shrink the flinch")


func test_arm_driver_follows_its_own_executor() -> void:
	var arm_player: AnimationPlayer = AnimationPlayer.new()
	_rig.add_child(arm_player)
	arm_player.root_node = arm_player.get_path_to(_rig)
	var bones: PackedStringArray = MannequinRig.arm_bones(0, "l")
	arm_player.add_animation_library(&"", ProceduralClips.build_arm_library(PlaceholderMoves.dummy_moves(), bones, "l"))
	var arm: AnimationDriver = AnimationDriver.new()
	arm.arm_group = &"left"
	_rig.add_child(arm)
	arm.bind_fighter(_fighter, arm_player, _skeleton)
	var c: Combatant = _fighter.combatant
	assert_not_null(c.arm_executor(&"left"), "binding creates the arm executor")
	arm.update_frame(0.016)
	assert_eq(arm.current_clip(), ProceduralClips.ARM_IDLE)
	var sweep: ActionDefinition = PlaceholderMoves.dummy_sweep()
	c.start_arm_action(&"left", sweep)
	assert_eq(arm.current_clip(), sweep.action_id, "the arm cuts to its swing")
	assert_ne(_driver.current_clip(), sweep.action_id, "the body driver is not affected")
	arm.teardown()


func test_death_plays_the_fall_clip_even_after_a_light_hit() -> void:
	# A light hit that kills used to leave the body frozen in its last pose.
	var c: Combatant = _fighter.combatant
	_driver.play_cut(&"run")
	c.health.damage(c.health.max_hp)
	assert_true(c.is_dead())
	_driver.update_frame(0.016)
	assert_eq(_driver.current_clip(), &"fall")
