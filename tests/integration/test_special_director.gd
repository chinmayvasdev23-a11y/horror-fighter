extends TestCase
# Specials in the scene (S3.7b): the SpecialDirector steps the runner after
# the CombatWorld, moves the victim's body to the pair spot, pauses the fight
# timer, routes time-scale requests to TimeService, checks clearance against
# world geometry and takes the player's clash press.

var _root: Node3D = null
var _world: CombatWorld = null
var _director: SpecialDirector = null
var _player: CombatActor = null
var _dummy: CombatActor = null
var _shots: int = 0


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	_world = null
	_director = null
	_player = null
	_dummy = null


func _actor(id: StringName, team: int, at: Vector3, player: bool) -> CombatActor:
	var body: Node3D = Node3D.new()
	body.name = String(id)
	_root.add_child(body)
	body.global_position = at
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.is_player = player
	actor.stats = PlaceholderMoves.player_stats() if player else PlaceholderMoves.dummy_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules() if player else PlaceholderMoves.dummy_hurt_capsules()
	body.add_child(actor)
	return actor


func _sequence() -> CinematicSequence:
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = &"full"
	var slow: TimeScaleStep = TimeScaleStep.new()
	slow.request_id = &"slow"
	slow.scale = 0.5
	q.steps.append(slow)
	var shot: CameraShotStep = CameraShotStep.new()
	q.steps.append(shot)
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.5
	q.steps.append(w)
	var d: DamageStep = DamageStep.new()
	d.source = SpecialStage.ATTACKER
	d.target = SpecialStage.VICTIM
	d.max_hp_share = 1.0
	q.steps.append(d)
	return q


func _special(id: StringName) -> SpecialDefinition:
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	s.special_id = id
	s.full_sequence = _sequence()
	s.snap_sequence = _sequence()
	return s


# The player at the origin facing -Z (Godot forward), the dummy `distance` in front.
func _build(distance: float, wall: bool = false) -> SceneTree:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_world = CombatWorld.new()
	_root.add_child(_world)
	if wall:
		var block: StaticBody3D = StaticBody3D.new()
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(4.0, 3.0, 0.5)
		shape.shape = box
		block.add_child(shape)
		_root.add_child(block)
		block.global_position = Vector3(0.0, 1.5, -1.6)
	_player = _actor(&"player", 0, Vector3.ZERO, true)
	_dummy = _actor(&"dummy", 1, Vector3(0.0, 0.0, -distance), false)
	_dummy.body.look_at(Vector3(0.0, 0.0, 1.0) * 10.0, Vector3.UP)
	_director = SpecialDirector.new()
	_director.read_input = false
	_root.add_child(_director)
	return tree


func _fire(actor: CombatActor, s: SpecialDefinition) -> void:
	actor.combatant().meter.add_flat(100.0)
	assert_true(actor.combatant().start_action(s.opener), "opener starts")


func _on_shot(_step: CameraShotStep) -> void:
	_shots += 1


func test_lock_places_the_body_pauses_the_timer_and_slows_time() -> void:
	var tree: SceneTree = _build(2.6)
	await tree.physics_frame
	await tree.physics_frame
	var fight: Encounter = Encounter.new()
	_director.bind(_world, fight)
	_director.camera_shot_requested.connect(_on_shot)
	var s: SpecialDefinition = _special(&"player_special")
	_director.register_special(&"player", s)
	_fire(_player, s)
	var locked: bool = false
	for i: int in 90:
		await tree.physics_frame
		if _director.runner.is_locked():
			locked = true
			break
	assert_true(locked, "the opener confirms in the scene")
	if not locked:
		return
	assert_true(fight.timer_paused, "the fight timer stops during the lock")
	var spot: Vector3 = Vector3(0.0, 0.0, -1.6)
	assert_vec_almost(_dummy.body.global_position, _player.body.global_transform * s.pair_offset, 0.05, "the victim's body is at the pair spot")
	await tree.physics_frame
	await tree.physics_frame
	assert_vec_almost(_dummy.fighter.position(), _player.fighter.xform * s.pair_offset, 0.05, "the body does not pull the fighter back")
	assert_lt(TimeService.current_scale(), 0.99, "the sequence's slow motion reaches TimeService")
	assert_gt(float(_shots), 0.0, "the camera shot is passed on")
	for i: int in 120:
		await tree.physics_frame
		if not _director.runner.is_locked():
			break
	assert_false(_director.runner.is_locked())
	assert_false(fight.timer_paused, "the timer runs again after the exit")
	await tree.process_frame
	assert_almost(TimeService.current_scale(), 1.0, 0.001, "slow motion released at the exit")
	assert_lt(_dummy.combatant().health.hp, _dummy.combatant().health.max_hp)
	assert_true(spot.length() > 0.0)


func test_a_wall_at_the_pair_spot_fails_alignment() -> void:
	var tree: SceneTree = _build(1.2, true)
	await tree.physics_frame
	await tree.physics_frame
	_director.bind(_world)
	var failed: Array = []
	_director.runner.alignment_failed.connect(func(a: StringName, v: StringName) -> void: failed.append([a, v]))
	var s: SpecialDefinition = _special(&"player_special")
	_director.register_special(&"player", s)
	_fire(_player, s)
	for i: int in 90:
		await tree.physics_frame
		if not failed.is_empty():
			break
	assert_eq(failed, [[&"player", &"dummy"]], "no room behind the wall: stagger, no cinematic")
	assert_false(_director.runner.is_locked())


func test_player_clash_press_wins() -> void:
	var tree: SceneTree = _build(2.6)
	await tree.physics_frame
	await tree.physics_frame
	_director.bind(_world)
	var ended: Array = []
	_director.runner.clash_ended.connect(func(w: StringName, l: StringName) -> void: ended.append([w, l]))
	var mine: SpecialDefinition = _special(&"player_special")
	var theirs: SpecialDefinition = _special(&"dummy_special")
	theirs.owner_kind = SpecialDefinition.Owner.BOSS
	_director.register_special(&"player", mine)
	_director.register_special(&"dummy", theirs)
	_fire(_player, mine)
	_fire(_dummy, theirs)
	_dummy.combatant().meter.add_flat(50.0)
	for i: int in 60:
		await tree.physics_frame
		if _director.runner.in_clash():
			break
	assert_true(_director.runner.in_clash(), "the openers clash")
	_director.press_clash()
	for i: int in 120:
		await tree.physics_frame
		if not ended.is_empty():
			break
	assert_eq(ended, [[&"player", &"dummy"]], "the press beats the boss's answer and its higher meter")


# A MoveActorStep moves the victim inside the runner's step, after the world
# copied fighters to bodies: the director must move the body too, or the next
# step's CombatActor.before_step() pulls the fighter back.
func test_a_sequence_move_carries_the_body() -> void:
	var tree: SceneTree = _build(2.6)
	await tree.physics_frame
	await tree.physics_frame
	_director.bind(_world)
	var s: SpecialDefinition = _special(&"player_special")
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = &"move"
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.1
	q.steps.append(w)
	var move: MoveActorStep = MoveActorStep.new()
	move.actor = SpecialStage.VICTIM
	move.offset = Vector3(3.0, 0.0, -2.0)
	q.steps.append(move)
	var hold: WaitStep = WaitStep.new()
	hold.seconds = 0.5
	q.steps.append(hold)
	s.full_sequence = q
	s.snap_sequence = q
	_director.register_special(&"player", s)
	_fire(_player, s)
	for i: int in 90:
		await tree.physics_frame
		if _director.runner.is_locked():
			break
	assert_true(_director.runner.is_locked())
	var anchor: Transform3D = _director.runner.stage.combat_anchor
	for i: int in 15:
		await tree.physics_frame
	var goal: Vector3 = anchor * move.offset
	assert_vec_almost(_dummy.fighter.position(), goal, 0.05, "the fighter stays where the step put it")
	assert_vec_almost(_dummy.body.global_position, goal, 0.05, "and so does its body")
