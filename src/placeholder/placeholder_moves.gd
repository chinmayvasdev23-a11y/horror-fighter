class_name PlaceholderMoves
extends RefCounted
# Code-built moves for the sandbox, the tests and the first playable build,
# so every combat system runs before animation exists (D-25). Numbers follow
# the research defaults (A3, A4, B2). Export them to editable .tres files
# with tools/headless/export_placeholders.gd.


static func _attack(id: StringName, category: ActionDefinition.Category, tags: PackedStringArray, duration: float, active_start: float, active_end: float) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.category = category
	a.tags = tags
	a.total_duration = duration
	var w: ActiveWindow = ActiveWindow.new()
	w.start = active_start
	w.end = active_end
	a.active_windows.append(w)
	a.payload = HitPayload.new()
	return a


static func _arc(from_deg: float, to_deg: float, outer: float, height: float, radius: float = 0.25) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.ARC
	s.start_angle_deg = from_deg
	s.end_angle_deg = to_deg
	s.inner_radius = 0.35
	s.outer_radius = outer
	s.height = height
	s.end_height = height
	s.radius = radius
	return s


static func _slam(outer: float, pivot_height: float, radius: float = 0.3) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SLAM
	s.start_angle_deg = 85.0
	s.end_angle_deg = -8.0
	s.inner_radius = 0.4
	s.outer_radius = outer
	s.height = pivot_height
	s.radius = radius
	return s


static func _thrust(from: Vector3, to: Vector3, blade: float, radius: float = 0.25) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.THRUST
	s.start_offset = from
	s.end_offset = to
	s.blade_length = blade
	s.radius = radius
	return s


static func _cancel(start: float, end: float, tags: PackedStringArray, confirm: bool = false) -> CancelWindow:
	var c: CancelWindow = CancelWindow.new()
	c.start = start
	c.end = end
	c.into_tags = tags
	c.hit_confirm_only = confirm
	return c


static func _turn(start: float, end: float, rate: float) -> RotationTrack:
	var r: RotationTrack = RotationTrack.new()
	r.start = start
	r.end = end
	r.max_turn_rate_deg = rate
	return r


static func _telegraph(danger: TelegraphCue.Danger, lead: float, hold: float = 0.0, swing: float = 0.15) -> TelegraphCue:
	var t: TelegraphCue = TelegraphCue.new()
	t.danger = danger
	t.lead_time = lead
	t.static_hold = hold
	t.forward_swing = swing
	return t


# --- Player ----------------------------------------------------------------

static func player_light(index: int) -> ActionDefinition:
	var finisher: bool = index >= 2
	var duration: float = 0.8 if finisher else 0.55
	var active_start: float = 0.3 if finisher else 0.18
	var active_end: float = 0.42 if finisher else 0.28
	var a: ActionDefinition = _attack(StringName("player_light_%d" % (index + 1)), ActionDefinition.Category.LIGHT, PackedStringArray(["light"]), duration, active_start, active_end)
	if finisher:
		a.sweeps.append(_slam(2.0, 1.4))
		a.payload.hp_damage = 12.0
		a.payload.posture_damage = 10.0
		a.payload.poise_damage = 15.0
		a.payload.tier = HitPayload.Tier.HEAVY
		a.freeze = FreezeConfig.heavy()
		a.stamina_cost = 12.0
	else:
		var from_deg: float = -70.0 if index == 0 else 70.0
		a.sweeps.append(_arc(from_deg, -from_deg, 1.9, 1.1))
		a.payload.hp_damage = 8.0
		a.payload.posture_damage = 6.0
		a.payload.poise_damage = 8.0
		a.freeze = FreezeConfig.light()
		a.stamina_cost = 8.0
	a.cancel_windows.append(_cancel(active_end, duration, PackedStringArray(["light", "heavy", "dodge", "deflect"])))
	a.cancel_windows.append(_cancel(active_start, duration, PackedStringArray(["special"]), true))
	a.rotation_tracks.append(_turn(0.0, active_start * 0.8, 540.0))
	a.move_speed = 1.6
	a.move_start = 0.0
	a.move_end = active_start
	a.whiff_recovery_add = 0.05
	return a


static func player_heavy() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"player_heavy", ActionDefinition.Category.HEAVY, PackedStringArray(["heavy"]), 1.1, 0.45, 0.56)
	a.sweeps.append(_slam(2.2, 1.5, 0.32))
	a.payload.hp_damage = 18.0
	a.payload.posture_damage = 22.0
	a.payload.poise_damage = 25.0
	a.payload.guard_stamina_cost = 30.0
	a.payload.tier = HitPayload.Tier.HEAVY
	a.freeze = FreezeConfig.heavy()
	a.stamina_cost = 18.0
	a.cancel_windows.append(_cancel(0.7, 1.1, PackedStringArray(["light", "dodge", "deflect"])))
	a.cancel_windows.append(_cancel(0.45, 1.1, PackedStringArray(["special"]), true))
	a.rotation_tracks.append(_turn(0.0, 0.35, 360.0))
	a.move_speed = 1.0
	a.move_start = 0.3
	a.move_end = 0.5
	a.whiff_recovery_add = 0.1
	return a


static func player_heal() -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"player_heal"
	a.category = ActionDefinition.Category.UTILITY
	a.tags = PackedStringArray(["heal"])
	a.total_duration = 1.3
	a.effect_time = 0.7
	a.effect_id = &"heal"
	a.cancel_windows.append(_cancel(1.0, 1.3, PackedStringArray(["dodge", "deflect"])))
	return a


static func player_special() -> SpecialDefinition:
	var a: ActionDefinition = _attack(&"player_special_opener", ActionDefinition.Category.SPECIAL, PackedStringArray(["special"]), 1.0, 0.3, 0.4)
	a.sweeps.append(_thrust(Vector3(0.0, 1.1, -0.4), Vector3(0.0, 1.1, -2.6), 1.2, 0.3))
	a.payload.hp_damage = 20.0
	a.payload.posture_damage = 30.0
	a.payload.poise_damage = 40.0
	a.payload.tier = HitPayload.Tier.HEAVY
	a.freeze = FreezeConfig.heavy()
	a.meter_cost = 100.0
	a.block_recovery_add = 0.3
	var armor: ArmorWindow = ArmorWindow.new()
	armor.start = 0.133
	armor.end = 0.4
	armor.poise_bonus = 60.0
	armor.damage_reduction = 0.25
	a.armor_windows.append(armor)
	a.move_speed = 3.5
	a.move_start = 0.2
	a.move_end = 0.4
	var s: SpecialDefinition = SpecialDefinition.new()
	s.special_id = &"player_special"
	s.display_name_key = "SPECIAL_PLACEHOLDER"
	s.owner_kind = SpecialDefinition.Owner.PLAYER
	s.opener = a
	s.full_sequence = _empty_sequence(&"player_special_full", 3.0)
	s.snap_sequence = _empty_sequence(&"player_special_snap", 2.0)
	var resonance: PromptWindow = PromptWindow.new()
	resonance.kind = PromptWindow.Kind.RESONANCE
	resonance.time = 1.2
	resonance.action = InputActions.ATTACK_LIGHT
	resonance.effect = 0.10
	s.prompts.append(resonance)
	return s


static func _empty_sequence(id: StringName, length: float) -> CinematicSequence:
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = id
	q.nominal_duration = length
	return q


static func player_moveset() -> MovesetDefinition:
	var m: MovesetDefinition = MovesetDefinition.new()
	for i: int in 3:
		m.light_chain.append(player_light(i))
	m.heavy = player_heavy()
	m.heal = player_heal()
	m.special = player_special()
	m.climb_stab = player_climb_stab()
	return m


# A short stab into the climbed body (S3.13b): straight into the surface the
# climber faces, no movement.
static func player_climb_stab() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"player_climb_stab", ActionDefinition.Category.LIGHT, PackedStringArray(["climb_stab"]), 0.7, 0.3, 0.4)
	# At chest height on the climber (its origin is at the feet, on the face).
	a.sweeps.append(_thrust(Vector3(0.0, 1.2, -0.1), Vector3(0.0, 1.2, -0.8), 0.3, 0.2))
	a.payload.hp_damage = 10.0
	a.payload.posture_damage = 4.0
	a.payload.poise_damage = 4.0
	a.freeze = FreezeConfig.light()
	a.stamina_cost = 6.0
	a.move_speed = 0.0
	return a


static func player_stats() -> CombatantStats:
	var s: CombatantStats = CombatantStats.new()
	s.max_hp = 100.0
	s.max_stamina = 100.0
	s.mass_class = CombatantStats.MassClass.HUMAN
	s.heal_charges = 3
	s.heal_amount = 35.0
	s.posture = PostureConfig.player_default()
	s.meter = MeterConfig.new()
	s.defense = DefenseConfig.new()
	return s


static func player_hurt_capsules() -> Array[HurtCapsuleDef]:
	var upper: HurtCapsuleDef = HurtCapsuleDef.new()
	upper.region_id = &"torso"
	upper.point_a = Vector3(0.0, 0.95, 0.0)
	upper.point_b = Vector3(0.0, 1.5, 0.0)
	upper.radius = 0.3
	var lower: HurtCapsuleDef = HurtCapsuleDef.new()
	lower.region_id = &"legs"
	lower.point_a = Vector3(0.0, 0.3, 0.0)
	lower.point_b = Vector3(0.0, 0.95, 0.0)
	lower.radius = 0.28
	lower.height_class = HurtCapsuleDef.HeightClass.LOWER
	var out: Array[HurtCapsuleDef] = [upper, lower]
	return out


# --- Training dummy --------------------------------------------------------

static func dummy_sweep() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_sweep", ActionDefinition.Category.LIGHT, PackedStringArray(["attack"]), 1.3, 0.5, 0.62)
	a.sweeps.append(_arc(-80.0, 80.0, 2.6, 1.1, 0.3))
	a.payload.hp_damage = 12.0
	a.payload.posture_damage = 15.0
	a.payload.guard_stamina_cost = 20.0
	a.telegraph = _telegraph(TelegraphCue.Danger.NORMAL, 0.5)
	a.rotation_tracks.append(_turn(0.0, 0.35, 180.0))
	a.whiff_recovery_add = 0.2
	return a


static func dummy_slam() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_slam", ActionDefinition.Category.HEAVY, PackedStringArray(["attack"]), 1.6, 0.7, 0.82)
	a.sweeps.append(_slam(2.8, 1.8, 0.35))
	a.payload.hp_damage = 20.0
	a.payload.posture_damage = 25.0
	a.payload.guard_stamina_cost = 35.0
	a.payload.tier = HitPayload.Tier.HEAVY
	a.freeze = FreezeConfig.heavy()
	a.telegraph = _telegraph(TelegraphCue.Danger.HEAVY, 0.7, 0.3, 0.18)
	a.rotation_tracks.append(_turn(0.0, 0.5, 120.0))
	return a


static func dummy_thrust() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_thrust", ActionDefinition.Category.DASH, PackedStringArray(["attack"]), 1.2, 0.45, 0.55)
	a.sweeps.append(_thrust(Vector3(0.0, 1.2, -0.5), Vector3(0.0, 1.2, -3.2), 1.4))
	a.payload.hp_damage = 14.0
	a.payload.posture_damage = 20.0
	a.payload.guard_stamina_cost = 25.0
	a.payload.tier = HitPayload.Tier.HEAVY
	a.telegraph = _telegraph(TelegraphCue.Danger.PERILOUS, 0.45)
	a.rotation_tracks.append(_turn(0.0, 0.3, 240.0))
	var warp: WarpWindow = WarpWindow.new()
	warp.start = 0.2
	warp.end = 0.45
	warp.max_distance = 3.0
	a.warp_windows.append(warp)
	a.move_speed = 3.0
	a.move_start = 0.35
	a.move_end = 0.55
	return a


static func dummy_delayed() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_delayed", ActionDefinition.Category.LIGHT, PackedStringArray(["attack"]), 1.8, 0.9, 1.0)
	a.sweeps.append(_arc(80.0, -80.0, 2.6, 1.0, 0.3))
	a.payload.hp_damage = 14.0
	a.payload.posture_damage = 18.0
	a.telegraph = _telegraph(TelegraphCue.Danger.NORMAL, 0.9, 0.6, 0.15)
	a.rotation_tracks.append(_turn(0.0, 0.6, 200.0))
	return a


static func dummy_shockwave() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_shockwave", ActionDefinition.Category.TOOL, PackedStringArray(["attack"]), 1.6, 0.6, 1.0)
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SHOCKWAVE
	s.inner_radius = 0.5
	s.outer_radius = 4.5
	s.height = 0.4
	s.radius = 0.3
	a.sweeps.append(s)
	a.payload.hp_damage = 12.0
	a.payload.posture_damage = 10.0
	a.payload.height = HitPayload.Height.LOW
	a.payload.deflectable = false
	a.telegraph = _telegraph(TelegraphCue.Danger.PERILOUS, 0.6, 0.2)
	return a


static func dummy_grab() -> ActionDefinition:
	var a: ActionDefinition = _attack(&"dummy_grab", ActionDefinition.Category.THROW, PackedStringArray(["attack"]), 1.5, 0.55, 0.65)
	a.sweeps.append(_thrust(Vector3(0.0, 1.0, -0.4), Vector3(0.0, 1.0, -1.8), 0.6, 0.35))
	a.payload.hp_damage = 25.0
	a.payload.posture_damage = 0.0
	a.payload.is_grab = true
	a.payload.guardable = false
	a.payload.deflectable = false
	a.payload.tier = HitPayload.Tier.CRITICAL
	a.freeze = FreezeConfig.finisher()
	a.telegraph = _telegraph(TelegraphCue.Danger.PERILOUS, 0.55)
	a.rotation_tracks.append(_turn(0.0, 0.4, 200.0))
	return a


static func dummy_moves() -> Array[ActionDefinition]:
	var out: Array[ActionDefinition] = [dummy_sweep(), dummy_slam(), dummy_thrust(), dummy_delayed(), dummy_shockwave(), dummy_grab()]
	return out


static func dummy_stats() -> CombatantStats:
	var s: CombatantStats = CombatantStats.new()
	s.max_hp = 600.0
	s.mass_class = CombatantStats.MassClass.LARGE
	var p: PostureConfig = PostureConfig.new()
	p.max_posture = 120.0
	s.posture = p
	s.meter = MeterConfig.new()
	s.defense = DefenseConfig.new()
	return s


static func dummy_hurt_capsules() -> Array[HurtCapsuleDef]:
	var body: HurtCapsuleDef = HurtCapsuleDef.new()
	body.region_id = &"body"
	body.point_a = Vector3(0.0, 0.5, 0.0)
	body.point_b = Vector3(0.0, 2.0, 0.0)
	body.radius = 0.5
	var head: HurtCapsuleDef = HurtCapsuleDef.new()
	head.region_id = &"head"
	head.point_a = Vector3(0.0, 2.1, 0.0)
	head.point_b = Vector3(0.0, 2.35, 0.0)
	head.radius = 0.3
	head.damage_mult = 1.3
	head.posture_mult = 1.2
	head.priority = 5
	var out: Array[HurtCapsuleDef] = [body, head]
	return out
