extends TestCase
# Breakable parts (S2.6) and arm groups that act on their own (S2.3, D-34):
# part pools, damage routing, capsules of broken parts, arm executors that
# land hits while the body is idle, lock points filtered by phase and part,
# and climb zones riding a bone.

const TICK: float = 1.0 / 60.0

var _broken_ids: Array[StringName] = []


func _part(id: StringName, hp: float, share: float, disable: bool) -> BodyPartDef:
	var p: BodyPartDef = BodyPartDef.new()
	p.part_id = id
	p.max_hp = hp
	p.main_damage_share = share
	p.disable_capsules_on_break = disable
	return p


func _on_broken(id: StringName) -> void:
	_broken_ids.append(id)


func test_part_pool_breaks_once() -> void:
	_broken_ids.clear()
	var pools: PartPools = PartPools.new()
	var list: Array[BodyPartDef] = [_part(&"chain", 50.0, 0.5, true)]
	pools.setup(list)
	pools.part_broken.connect(_on_broken)
	assert_true(pools.has_part(&"chain"))
	assert_almost(pools.main_share(&"chain"), 0.5)
	assert_false(pools.damage(&"chain", 30.0))
	assert_almost(pools.hp(&"chain"), 20.0)
	assert_true(pools.damage(&"chain", 30.0), "this hit breaks it")
	assert_false(pools.damage(&"chain", 30.0), "breaks only once")
	assert_eq(_broken_ids.size(), 1)
	assert_true(pools.is_broken(&"chain"))
	assert_almost(pools.main_share(&"chain"), 1.0, 0.0001, "broken parts pass all damage on")
	var cap: HurtCapsuleDef = HurtCapsuleDef.new()
	cap.part_id = &"chain"
	assert_false(pools.capsule_enabled(cap))
	pools.reset()
	assert_false(pools.is_broken(&"chain"))
	assert_true(pools.capsule_enabled(cap))


func _attack() -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"slash"
	a.total_duration = 1.0
	var w: ActiveWindow = ActiveWindow.new()
	w.start = 0.0
	w.end = 0.5
	a.active_windows.append(w)
	a.sweeps.append(SweptVolume.new())
	a.payload = HitPayload.new()
	a.payload.hp_damage = 40.0
	return a


func _contact(attacker: Combatant, defender: Combatant, region: HurtCapsuleDef) -> HitContact:
	var c: HitContact = HitContact.new()
	c.attacker_id = attacker.actor_id
	c.target_id = defender.actor_id
	c.region = region
	return c


func _front() -> HitContext:
	var ctx: HitContext = HitContext.new()
	ctx.attacker_position = Vector3(0, 0, -2)
	ctx.defender_forward = Vector3.FORWARD
	return ctx


func test_hit_on_part_fills_its_pool() -> void:
	var player: Combatant = Combatant.new(&"player", CombatantStats.new(), 0)
	var stats: CombatantStats = CombatantStats.new()
	stats.max_hp = 1000.0
	var boss: Combatant = Combatant.new(&"boss", stats, 1)
	var list: Array[BodyPartDef] = [_part(&"arm", 60.0, 0.25, false)]
	boss.parts.setup(list)
	var region: HurtCapsuleDef = HurtCapsuleDef.new()
	region.region_id = &"arm"
	region.part_id = &"arm"
	var attack: ActionDefinition = _attack()
	player.start_action(attack)
	var r: HitResult = DamageResolver.resolve(player, boss, attack, _contact(player, boss, region), _front())
	assert_eq(r.part_id, &"arm")
	assert_almost(r.part_damage, 40.0)
	assert_almost(r.hp_damage, 10.0, 0.0001, "main HP takes a quarter")
	assert_false(r.part_broken)
	player.start_action(attack)
	r = DamageResolver.resolve(player, boss, attack, _contact(player, boss, region), _front())
	assert_true(r.part_broken)
	assert_true(r.is_data_marked(), "part breaks are data-marked hits for XL reactions")
	assert_almost(r.part_damage, 20.0, 0.0001, "only what was left")
	player.start_action(attack)
	r = DamageResolver.resolve(player, boss, attack, _contact(player, boss, region), _front())
	assert_almost(r.hp_damage, 40.0, 0.0001, "a broken part passes the whole hit on")
	assert_false(r.part_broken)


func test_broken_part_capsules_leave_the_hurt_target() -> void:
	var boss: Combatant = Combatant.new(&"boss", CombatantStats.new(), 1)
	var list: Array[BodyPartDef] = [_part(&"plate", 10.0, 1.0, true)]
	boss.parts.setup(list)
	var fighter: SimFighter = SimFighter.new(&"boss", 1, boss)
	var body: HurtCapsuleDef = HurtCapsuleDef.new()
	var plate: HurtCapsuleDef = HurtCapsuleDef.new()
	plate.region_id = &"plate"
	plate.part_id = &"plate"
	var defs: Array[HurtCapsuleDef] = [body, plate]
	fighter.hurt_defs = defs
	assert_eq(fighter.hurt_target().capsules.size(), 2)
	boss.parts.damage(&"plate", 10.0)
	assert_eq(fighter.hurt_target().capsules.size(), 1)


func test_arm_executor_lands_hits_while_body_idles() -> void:
	var sim: CombatSimulation = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	var player: SimFighter = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	var dc: Combatant = Combatant.new(&"dummy", PlaceholderMoves.dummy_stats(), 1)
	var dummy: SimFighter = SimFighter.new(&"dummy", 1, dc)
	dummy.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	dummy.set_position(Vector3(0.0, 0.0, -1.8))
	dummy.face(Vector3(0.0, 0.0, 1.0))
	sim.add(player)
	sim.add(dummy)
	assert_true(dc.start_arm_action(&"arm_1_r", PlaceholderMoves.dummy_sweep()))
	assert_false(dc.executor.is_running(), "the body is idle")
	var results: Array[HitResult] = []
	for i: int in 90:
		results.append_array(sim.step(TICK))
	assert_eq(results.size(), 1)
	if results.is_empty():
		return
	assert_eq(results[0].outcome, HitResult.Outcome.HIT)
	assert_eq(results[0].arm_group, &"arm_1_r")
	assert_eq(dc.arm_executor(&"arm_1_r").hits_landed, 1, "the arm's executor counts the hit")
	assert_eq(dc.executor.hits_landed, 0)


func test_stun_stops_every_arm() -> void:
	var c: Combatant = Combatant.new(&"boss", CombatantStats.new(), 1)
	c.start_arm_action(&"a", _attack())
	c.start_arm_action(&"b", _attack())
	assert_eq(c.all_executors().size(), 3)
	c.begin_stun(0.5)
	assert_false(c.arm_executor(&"a").is_running())
	assert_false(c.arm_executor(&"b").is_running())
	assert_false(c.start_arm_action(&"a", _attack()), "no arm actions while stunned")


func test_lock_points_follow_phase_and_parts() -> void:
	var actor: CombatActor = CombatActor.new()
	var c: Combatant = Combatant.new(&"boss", CombatantStats.new(), 1)
	var list: Array[BodyPartDef] = [_part(&"horn", 10.0, 1.0, false)]
	c.parts.setup(list)
	actor.fighter = SimFighter.new(&"boss", 1, c)
	var always: LockOnSocket = LockOnSocket.new()
	var late: LockOnSocket = LockOnSocket.new()
	late.socket = &"head"
	late.enabled_phases = PackedInt32Array([1])
	var horn: LockOnSocket = LockOnSocket.new()
	horn.socket = &"horn"
	horn.part_id = &"horn"
	horn.disable_when_broken = true
	horn.priority = 5
	var sockets: Array[LockOnSocket] = [always, late, horn]
	actor.lock_on_sockets = sockets
	assert_eq(actor.lock_points().size(), 2, "phase 0: torso and horn")
	actor.phase_index = 1
	assert_eq(actor.lock_points().size(), 3)
	c.parts.damage(&"horn", 10.0)
	var points: Array[Dictionary] = actor.lock_points()
	assert_eq(points.size(), 2, "a broken horn is no longer a target")
	for p: Dictionary in points:
		assert_ne(p["socket"], &"horn")
	actor.free()


func test_climb_zone_rides_its_bone() -> void:
	var rig: Node3D = MannequinFactory.colossus(30.0)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(rig)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(skeleton)
	var zone: ClimbZoneDef = ClimbZoneDef.new()
	zone.zone_id = &"arm"
	zone.bone = &"upper_arm_r"
	zone.offset = Vector3(0.0, -2.0, 0.0)
	var before: Transform3D = sockets.zone_transform(zone)
	var bone: int = skeleton.find_bone("upper_arm_r")
	assert_vec_almost(before.origin, skeleton.get_bone_global_pose(bone) * zone.offset, 0.01)
	skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, 1.2))
	sockets.sample()
	var after: Transform3D = sockets.zone_transform(zone)
	assert_gt(before.origin.distance_to(after.origin), 1.0, "the zone moved with the arm")
	assert_vec_almost(after.origin, skeleton.get_bone_global_pose(bone) * zone.offset, 0.01)
	tree.root.remove_child(rig)
	rig.free()
