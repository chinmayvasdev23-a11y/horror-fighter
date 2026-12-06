extends TestCase
# The pair coordinator (S3.7e, TD 8.5): during a special the attacker's arm
# reaches for the victim and both heads turn to each other; an abort drops the
# contacts at once; at the exit both stand on valid floor and cut into
# recovery clips.

var _root: Node3D = null
var _world: CombatWorld = null
var _director: SpecialDirector = null
var _view: SpecialPresentation = null
var _rig: CameraRig = null
var _hud: CombatHud = null
var _player: CombatActor = null
var _dummy: CombatActor = null


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	_world = null
	_director = null
	_view = null
	_rig = null
	_hud = null
	_player = null
	_dummy = null


func _floor() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.position = Vector3(0.0, -0.5, 0.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 30.0)
	shape.shape = box
	ground.add_child(shape)
	_root.add_child(ground)


# A standing mannequin fighter with its animation driver.
func _fighter(id: StringName, team: int, at: Vector3, yaw: float, moves: Array[ActionDefinition]) -> CombatActor:
	var player: bool = id == &"player"
	var body: Node3D = Node3D.new()
	body.name = String(id)
	body.position = at
	body.rotation.y = yaw
	_root.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.humanoid(), moves, false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.is_player = player
	actor.stats = PlaceholderMoves.player_stats() if player else PlaceholderMoves.dummy_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules() if player else PlaceholderMoves.dummy_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _driver(actor: CombatActor) -> AnimationDriver:
	return actor.body.get_node("AnimationDriver") as AnimationDriver


# The player at the origin facing -Z, the dummy 2.6 m in front, a camera rig
# behind the player, the HUD, and the director with its presentation.
func _build() -> SceneTree:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_floor()
	_world = CombatWorld.new()
	_root.add_child(_world)
	_player = _fighter(&"player", 0, Vector3.ZERO, 0.0, ProceduralClips.default_actions())
	var dummy_moves: Array[ActionDefinition] = [PlaceholderMoves.dummy_special().opener]
	_dummy = _fighter(&"dummy", 1, Vector3(0.0, 0.0, -2.6), PI, dummy_moves)
	_rig = CameraRig.new()
	_rig.target_path = _player.body.get_path()
	_root.add_child(_rig)
	_hud = CombatHud.new()
	_root.add_child(_hud)
	_director = SpecialDirector.new()
	_director.read_input = false
	_root.add_child(_director)
	return tree


func _wire() -> void:
	_director.bind(_world)
	_view = SpecialPresentation.new()
	_root.add_child(_view)
	_view.bind(_director, _rig, _hud)


func _fire(actor: CombatActor, s: SpecialDefinition) -> void:
	actor.combatant().meter.add_flat(100.0)
	assert_true(actor.combatant().start_action(s.opener), "opener starts")


func _until_locked(tree: SceneTree) -> bool:
	for i: int in 120:
		await tree.physics_frame
		if _director.runner.is_locked() and not _director.runner.in_clash():
			return true
	return false



func _pair() -> PairCoordinator:
	return _view.pair


func _start(tree: SceneTree) -> bool:
	await tree.physics_frame
	await tree.physics_frame
	_wire()
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	_director.register_special(&"player", s)
	await tree.process_frame
	_fire(_player, s)
	var locked: bool = await _until_locked(tree)
	return locked


func _skeleton(actor: CombatActor) -> Skeleton3D:
	return actor.get_node(actor.skeleton_path) as Skeleton3D


func _child_named(skeleton: Skeleton3D, node_name: String) -> Node:
	for child: Node in skeleton.get_children():
		if child.name == node_name:
			return child
	return null


func test_contacts_reach_for_the_victim_and_blend_in() -> void:
	var tree: SceneTree = _build()
	var locked: bool = await _start(tree)
	assert_true(locked, "the opener confirms")
	if not locked:
		return
	var mods: Array[SkeletonModifier3D] = _pair().modifiers_of(&"player")
	assert_eq(mods.size(), 2, "an arm IK and a head aim on the attacker")
	assert_true(mods[0] is ContactArmIKModifier, "the arm reaches with two-bone IK")
	assert_true(mods[1] is AimModifier3D, "the head turns with a BoneConstraint3D")
	assert_eq(_pair().modifiers_of(&"dummy").size(), 1, "the victim's head turns to the attacker")
	var skeleton: Skeleton3D = _skeleton(_player)
	var reaction: Node = _child_named(skeleton, "ReactionLayer")
	assert_gt(mods[0].get_index(), reaction.get_index(), "after the reaction layer")
	# BLEND_IN is 0.15 s of game time (the special may slow it).
	for i: int in 60:
		await tree.physics_frame
		if _pair().weight_of(&"player") >= 1.0:
			break
	await tree.process_frame
	assert_almost(_pair().weight_of(&"player"), 1.0, 0.001, "blended in")
	assert_almost(mods[0].influence, 1.0, 0.001)
	var ik: ContactArmIKModifier = mods[0] as ContactArmIKModifier
	var target: Node3D = ik.target
	assert_true(target != null, "the arm IK has its target")
	if target != null:
		assert_vec_almost(target.global_position, _dummy.socket_world(&"torso"), 0.01, "on the victim's torso")
	var aim: AimModifier3D = mods[1] as AimModifier3D
	var look: Node3D = aim.get_node_or_null(aim.get_reference_node(0)) as Node3D
	assert_true(look != null, "the head aim has its target")
	if look != null:
		assert_vec_almost(look.global_position, _dummy.socket_world(&"head"), 0.01, "on the victim's head")
	# Headless runs never update the skeleton, so the pose itself is checked in
	# the `pair` capture scenario.


func test_an_abort_drops_the_contacts_at_once_and_cuts_to_recovery() -> void:
	var tree: SceneTree = _build()
	var locked: bool = await _start(tree)
	assert_true(locked, "the opener confirms")
	if not locked:
		return
	for i: int in 6:
		await tree.physics_frame
	var mods: Array[SkeletonModifier3D] = _pair().modifiers_of(&"player")
	_director.runner.abort()
	assert_eq(_pair().modifiers_of(&"player").size(), 0, "no contact left")
	assert_false(_pair().is_fading(), "an abort does not fade")
	for m: SkeletonModifier3D in mods:
		assert_false(is_instance_valid(m) and m.is_inside_tree(), "the modifier left the skeleton")
	assert_eq(_child_named(_skeleton(_player), PairCoordinator.CONTACT_NAME), null)
	var clip: StringName = _driver(_dummy).current_clip()
	assert_true(clip == &"hit_heavy" or clip == &"stagger", "the victim cuts into a recovery clip, not '%s'" % clip)
	assert_eq(_driver(_player).current_clip(), &"hit_heavy", "the attacker too")
	await tree.physics_frame
	await tree.physics_frame
	assert_eq(_driver(_player).current_clip(), &"hit_heavy", "locomotion waits for the recovery clip")
	assert_false(_driver(_player).is_playing_cinematic())


func test_the_exit_puts_both_on_valid_floor() -> void:
	var tree: SceneTree = _build()
	var locked: bool = await _start(tree)
	assert_true(locked, "the opener confirms")
	if not locked:
		return
	var start: Vector3 = _dummy.fighter.xform.origin
	# The sequence left the victim in the air, and the attacker off the edge.
	var up: Transform3D = _dummy.fighter.xform
	up.origin += Vector3(0.5, 0.8, 0.0)
	_dummy.fighter.xform = up
	var away: Transform3D = _player.fighter.xform
	var player_start: Vector3 = away.origin
	away.origin = Vector3(40.0, 0.0, 0.0)
	_player.fighter.xform = away
	_director.runner.abort()
	assert_almost(_dummy.fighter.xform.origin.y, 0.0, 0.02, "the victim is on the floor")
	assert_almost(_dummy.fighter.xform.origin.x, start.x + 0.5, 0.01, "where the sequence left it")
	assert_almost(_dummy.body.global_position.y, 0.0, 0.02, "body too")
	assert_vec_almost(_player.fighter.xform.origin, player_start, 0.02, "no floor there: back where it stood at the confirm")


func test_a_normal_end_fades_the_contacts_out() -> void:
	var tree: SceneTree = _build()
	var locked: bool = await _start(tree)
	assert_true(locked, "the opener confirms")
	if not locked:
		return
	for i: int in 400:
		await tree.physics_frame
		if not _director.runner.is_locked():
			break
	assert_false(_director.runner.is_locked(), "the special ends")
	assert_true(_pair().is_fading(), "the contacts fade out")
	for i: int in 60:
		await tree.physics_frame
		if not _pair().is_fading():
			break
	await tree.process_frame
	assert_false(_pair().is_fading(), "and go")
	assert_eq(_child_named(_skeleton(_player), PairCoordinator.CONTACT_NAME), null)
	assert_eq(_child_named(_skeleton(_dummy), PairCoordinator.LOOK_NAME), null)
