extends TestCase


static func make_attack(id: StringName = &"test_slash") -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.total_duration = 0.8
	var w: ActiveWindow = ActiveWindow.new()
	w.start = 0.3
	w.end = 0.42
	a.active_windows.append(w)
	var s: SweptVolume = SweptVolume.new()
	a.sweeps.append(s)
	a.payload = HitPayload.new()
	var c: CancelWindow = CancelWindow.new()
	c.start = 0.45
	c.end = 0.8
	c.into_tags = PackedStringArray(["light", "dodge"])
	a.cancel_windows.append(c)
	return a


func test_valid_attack_has_no_errors() -> void:
	assert_empty(make_attack().validate())


func test_window_outside_duration_is_reported() -> void:
	var a: ActionDefinition = make_attack()
	a.active_windows[0].end = 1.2
	assert_not_empty(a.validate())


func test_active_window_needs_sweep() -> void:
	var a: ActionDefinition = make_attack()
	a.sweeps.clear()
	var errors: PackedStringArray = a.validate()
	assert_true(errors.size() >= 1)
	assert_true(" ".join(errors).contains("no sweep"))


func test_active_windows_need_payload() -> void:
	var a: ActionDefinition = make_attack()
	a.payload = null
	assert_true(" ".join(a.validate()).contains("payload"))


func test_telegraph_rules() -> void:
	var a: ActionDefinition = make_attack()
	a.telegraph = TelegraphCue.new()
	a.telegraph.lead_time = 0.25
	assert_empty(a.validate())
	a.telegraph.static_hold = 1.2
	assert_not_empty(a.validate(), "long static hold without escalation")
	a.telegraph.escalating_charge = true
	assert_empty(a.validate())
	a.telegraph.forward_swing = 0.05
	assert_not_empty(a.validate(), "forward swing below 120 ms")


func test_first_active_time_and_groups() -> void:
	var a: ActionDefinition = make_attack()
	assert_almost(a.first_active_time(), 0.3)
	assert_almost(a.last_active_end(), 0.42)
	assert_eq(a.sweeps_for_group(0).size(), 1)
	assert_eq(a.sweeps_for_group(1).size(), 0)


func test_cancel_window_accepts() -> void:
	var c: CancelWindow = CancelWindow.new()
	c.into_tags = PackedStringArray(["special"])
	c.hit_confirm_only = true
	assert_false(c.accepts(PackedStringArray(["special"]), false))
	assert_true(c.accepts(PackedStringArray(["special"]), true))
	assert_false(c.accepts(PackedStringArray(["light"]), true))


func test_defense_config_mash_decay() -> void:
	var d: DefenseConfig = DefenseConfig.new()
	assert_almost(d.deflect_window_for(0), 0.18)
	assert_almost(d.deflect_window_for(3), 0.10)
	assert_almost(d.deflect_window_for(9), 0.10)
	assert_empty(d.validate())


func test_special_selection_and_share() -> void:
	var sp: SpecialDefinition = SpecialDefinition.new()
	sp.special_id = &"s"
	sp.opener = make_attack(&"opener")
	sp.full_sequence = CinematicSequence.new()
	sp.full_sequence.sequence_id = &"full"
	sp.snap_sequence = CinematicSequence.new()
	sp.snap_sequence.sequence_id = &"snap"
	sp.finisher_sequence = CinematicSequence.new()
	sp.finisher_sequence.sequence_id = &"finisher"
	assert_empty(sp.validate())
	assert_eq(sp.sequence_for(true, false, 0).sequence_id, &"full")
	assert_eq(sp.sequence_for(false, false, 0).sequence_id, &"snap")
	assert_eq(sp.sequence_for(false, true, 0).sequence_id, &"finisher")
	assert_almost(sp.share_for(0.9), 0.22)
	assert_almost(sp.share_for(0.2), 0.30)


func test_boss_definition_validation() -> void:
	var b: BossDefinition = BossDefinition.new()
	assert_not_empty(b.validate(), "empty boss reports errors")
	b.boss_id = &"test_boss"
	b.stats = CombatantStats.new()
	var p0: BossPhaseDefinition = BossPhaseDefinition.new()
	var entry: BossMoveEntry = BossMoveEntry.new()
	entry.action = make_attack()
	p0.move_pool.append(entry)
	b.phases.append(p0)
	var p1: BossPhaseDefinition = BossPhaseDefinition.new()
	p1.phase_index = 1
	p1.entry_hp_pct = 0.5
	var entry2: BossMoveEntry = BossMoveEntry.new()
	entry2.action = make_attack(&"other")
	p1.move_pool.append(entry2)
	b.phases.append(p1)
	b.lock_on_sockets.append(LockOnSocket.new())
	b.hurt_capsules.append(HurtCapsuleDef.new())
	assert_empty(b.validate())
	assert_eq(b.phase_for_hp(1.0), 0)
	assert_eq(b.phase_for_hp(0.51), 0)
	assert_eq(b.phase_for_hp(0.5), 1)
	assert_eq(b.phase_for_hp(0.1), 1)


func test_branch_marker_must_exist() -> void:
	var entry: BossMoveEntry = BossMoveEntry.new()
	entry.action = make_attack()
	var rule: BranchRule = BranchRule.new()
	rule.next_action = make_attack(&"follow")
	entry.branches.append(rule)
	assert_not_empty(entry.validate(), "no markers on the action")
	entry.action.branch_markers = PackedFloat32Array([0.5])
	assert_empty(entry.validate())


func test_run_config() -> void:
	var r: RunConfig = RunConfig.new()
	assert_eq(r.lengths, PackedInt32Array([13, 17, 23, 29]))
	assert_eq(r.default_length, 13)
	assert_true(r.is_valid_length(17))
	assert_false(r.is_valid_length(15))
	assert_eq(r.longest(), 29)
	assert_eq(r.minimum_roster(), 30)
	assert_empty(r.validate())
	var broken: RunConfig = RunConfig.new()
	broken.default_length = 15
	assert_not_empty(broken.validate())


func test_scaling_config() -> void:
	var c: ScalingConfig = ScalingConfig.new()
	assert_empty(c.validate())
	c.tier_thresholds = PackedInt32Array([9, 4, 17])
	assert_not_empty(c.validate())


func test_arena_swap_validation() -> void:
	var s: ArenaSwapSpec = ArenaSwapSpec.new()
	assert_empty(s.validate())
	s.kind = ArenaSwapSpec.Kind.STREAMED
	assert_not_empty(s.validate())
	s.target_scene = "res://scenes/arenas/x.tscn"
	s.transit_sequence = CinematicSequence.new()
	assert_empty(s.validate())


# --- Version 2 schema additions (S0.2) -----------------------------------

func _valid_boss() -> BossDefinition:
	var b: BossDefinition = BossDefinition.new()
	b.boss_id = &"v2_boss"
	b.stats = CombatantStats.new()
	var p0: BossPhaseDefinition = BossPhaseDefinition.new()
	var entry: BossMoveEntry = BossMoveEntry.new()
	entry.action = make_attack()
	p0.move_pool.append(entry)
	b.phases.append(p0)
	b.lock_on_sockets.append(LockOnSocket.new())
	b.hurt_capsules.append(HurtCapsuleDef.new())
	return b


func test_branch_on_a_broken_part_names_a_real_part() -> void:
	var b: BossDefinition = _valid_boss()
	var entry: BossMoveEntry = b.phases[0].move_pool[0]
	entry.action.branch_markers = PackedFloat32Array([0.5])
	var rule: BranchRule = BranchRule.new()
	rule.condition = BranchRule.Condition.PART_BROKEN
	rule.part_id = &"left_arm"
	rule.next_action = make_attack(&"follow")
	entry.branches.append(rule)
	assert_not_empty(b.validate(), "the boss has no such part")
	var part: BodyPartDef = BodyPartDef.new()
	part.part_id = &"left_arm"
	b.parts.append(part)
	assert_empty(b.validate())


func test_scale_tier_bands() -> void:
	assert_eq(BossDefinition.tier_for_height(2.4), BossDefinition.ScaleTier.S)
	assert_eq(BossDefinition.tier_for_height(5.4), BossDefinition.ScaleTier.M)
	assert_eq(BossDefinition.tier_for_height(16.0), BossDefinition.ScaleTier.L)
	assert_eq(BossDefinition.tier_for_height(30.0), BossDefinition.ScaleTier.XL)
	assert_true(BossDefinition.height_fits_tier(2.34, BossDefinition.ScaleTier.S), "1.3x is the smallest boss")
	assert_false(BossDefinition.height_fits_tier(2.0, BossDefinition.ScaleTier.S), "below 1.3x")
	var b: BossDefinition = _valid_boss()
	assert_empty(b.validate())
	b.scale_tier = BossDefinition.ScaleTier.S
	assert_not_empty(b.validate(), "4 m does not fit tier S")


func test_xl_needs_lock_points_and_climb_zones() -> void:
	var b: BossDefinition = _valid_boss()
	b.scale_tier = BossDefinition.ScaleTier.XL
	b.height = 30.0
	assert_true(b.is_climbable(), "XL bosses are climbable by default")
	var errors: PackedStringArray = b.validate()
	assert_not_empty(errors)
	var head: LockOnSocket = LockOnSocket.new()
	head.socket = &"head"
	b.lock_on_sockets.append(head)
	var zone: ClimbZoneDef = ClimbZoneDef.new()
	zone.zone_id = &"back"
	zone.bone = &"chest"
	b.climb_zones.append(zone)
	assert_empty(b.validate())
	zone.connects = PackedStringArray(["nowhere"])
	assert_not_empty(b.validate(), "unknown connected zone")
	zone.connects = PackedStringArray()
	b.climbable = false
	assert_false(b.is_climbable())
	b.climb_zones.clear()
	assert_empty(b.validate(), "an opted-out colossus needs no zones")


func test_parts_and_part_references() -> void:
	var b: BossDefinition = _valid_boss()
	var cap: HurtCapsuleDef = HurtCapsuleDef.new()
	cap.region_id = &"arm"
	cap.part_id = &"left_arm"
	b.hurt_capsules.append(cap)
	assert_not_empty(b.validate(), "capsule names a missing part")
	var part: BodyPartDef = BodyPartDef.new()
	part.part_id = &"left_arm"
	b.parts.append(part)
	assert_empty(b.validate())
	var lp: LockOnSocket = LockOnSocket.new()
	lp.socket = &"hand_l"
	lp.part_id = &"left_arm"
	lp.disable_when_broken = true
	lp.enabled_phases = PackedInt32Array([3])
	b.lock_on_sockets.append(lp)
	assert_not_empty(b.validate(), "phase 3 does not exist")
	lp.enabled_phases = PackedInt32Array([0])
	assert_empty(b.validate())
	assert_true(lp.enabled_in_phase(0))
	assert_false(lp.enabled_in_phase(1))
	b.parts.append(part.duplicate() as BodyPartDef)
	assert_not_empty(b.validate(), "duplicate part id")


func test_arm_group_and_motion_track() -> void:
	var g: ArmGroupDef = ArmGroupDef.new()
	assert_not_empty(g.validate())
	g.group_id = &"arm_1_l"
	g.side = "l"
	g.bones = PackedStringArray(["arm_1_l_shoulder", "arm_1_l_upper_arm", "arm_1_l_forearm", "arm_1_l_hand"])
	assert_empty(g.validate())
	var t: MotionTrackDef = MotionTrackDef.new()
	t.track_id = &"stride"
	t.length = 6.0
	var w: MotionWindowDef = MotionWindowDef.new()
	w.kind = MotionWindowDef.Kind.SHAKE_OFF
	w.start = 2.0
	w.end = 3.0
	t.windows.append(w)
	assert_empty(t.validate())
	assert_eq(t.windows_at(2.5).size(), 1)
	assert_eq(t.windows_at(3.0).size(), 0)
	t.loop = true
	assert_eq(t.windows_at(8.5).size(), 1, "looping track wraps")
	w.end = 7.0
	assert_not_empty(t.validate(), "window past the track end")
	w.end = 3.0
	w.kind = MotionWindowDef.Kind.ATTACK
	assert_not_empty(t.validate(), "attack window without an action")


func test_telegraph_readability_fields() -> void:
	var cue: TelegraphCue = TelegraphCue.new()
	assert_false(cue.glow, "glow is off by default")
	assert_almost(cue.strength, 1.0)
	cue.strength = 1.5
	assert_not_empty(cue.validate(-1.0))


func _device(id: StringName) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = id
	return d


func test_arena_devices() -> void:
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"altar"
	var sword: ArenaDeviceDef = _device(&"sword")
	sword.kind = ArenaDeviceDef.Kind.PULL_HOLD
	sword.states = PackedStringArray(["stuck", "pulled"])
	sword.initial_state = &"stuck"
	sword.contestable = true
	assert_not_empty(sword.validate(), "PULL_HOLD without hold_time")
	sword.hold_time = 3.0
	var effect: DeviceEffectDef = DeviceEffectDef.new()
	effect.on_state = &"pulled"
	effect.kind = DeviceEffectDef.Kind.START_PHASE
	effect.phase_index = 1
	sword.effects.append(effect)
	assert_empty(sword.validate())
	var ballista: ArenaDeviceDef = _device(&"ballista")
	ballista.kind = ArenaDeviceDef.Kind.MOUNTED_WEAPON
	assert_not_empty(ballista.validate(), "weapon missing")
	ballista.weapon = MountedWeaponDef.new()
	var gem: ArenaDeviceDef = _device(&"gem_slot")
	gem.kind = ArenaDeviceDef.Kind.COMBINE_SLOT
	gem.hidden = true
	assert_not_empty(gem.validate(), "hidden needs a reveal rule")
	gem.reveal = ArenaDeviceDef.Reveal.HIT
	gem.requires_devices = PackedStringArray(["sword:pulled"])
	gem.requires_items = PackedStringArray(["gem"])
	var devices: Array[ArenaDeviceDef] = [sword, ballista, gem]
	arena.devices = devices
	assert_empty(arena.validate())
	gem.requires_devices = PackedStringArray(["sword:broken"])
	assert_not_empty(arena.validate(), "required state does not exist")
	gem.requires_devices = PackedStringArray(["sword"])
	sword.requires_devices = PackedStringArray(["gem_slot"])
	assert_not_empty(arena.validate(), "requirement cycle")


func test_encounter_definition() -> void:
	var enc: EncounterDefinition = EncounterDefinition.new()
	enc.encounter_id = &"trio"
	for i: int in 3:
		var a: EncounterActorDef = EncounterActorDef.new()
		a.actor_key = StringName("sister_%d" % i)
		a.boss_id = &"robed_sister"
		a.role = EncounterActorDef.Role.MAIN if i == 0 else EncounterActorDef.Role.PARTNER
		a.shared_bar = &"sisters"
		enc.actors.append(a)
	assert_not_empty(enc.validate(), "group fights need an explicit end condition")
	enc.end_condition = EncounterDefinition.EndCondition.ALL_DOWN
	assert_empty(enc.validate())
	assert_eq(enc.boss_ids(), PackedStringArray(["robed_sister"]))
	enc.end_condition = EncounterDefinition.EndCondition.ACTOR_DOWN
	enc.end_actor_key = &"sister_9"
	assert_not_empty(enc.validate())
	enc.end_actor_key = &"sister_1"
	assert_empty(enc.validate())
	enc.end_condition = EncounterDefinition.EndCondition.DEVICE_STATE
	enc.end_device_id = &"sword"
	enc.end_device_state = &"pulled"
	assert_not_empty(enc.validate(), "no arena")
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"altar"
	var sword: ArenaDeviceDef = _device(&"sword")
	sword.states = PackedStringArray(["stuck", "pulled"])
	sword.initial_state = &"stuck"
	arena.devices.append(sword)
	enc.arena = arena
	assert_empty(enc.validate())
	enc.actors[1].actor_key = &"sister_0"
	assert_not_empty(enc.validate(), "duplicate actor key")
