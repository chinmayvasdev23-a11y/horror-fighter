class_name BossMoveKit
extends RefCounted
# Small builders for the placeholder bosses' data (S3.10): moves, move-pool
# entries, branches, phases, hurt capsules, lock points. PlaceholderBosses
# uses them so each boss reads as a list of numbers. Times are seconds on the
# move's own clock; space is metres in the actor's frame (forward is -Z).
# Every telegraph is built from the move's first active frame, so the lead
# time can never be longer than the wind-up (D-17).


# A move with one active window and a payload whose posture, poise and guard
# numbers follow its HP damage. `hit_tier` picks the hit-stop.
static func attack(id: StringName, category: ActionDefinition.Category, duration: float, active_start: float, active_end: float, hp: float, posture: float, hit_tier: HitPayload.Tier = HitPayload.Tier.LIGHT) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.category = category
	a.tags = PackedStringArray(["attack"])
	a.total_duration = duration
	var w: ActiveWindow = ActiveWindow.new()
	w.start = active_start
	w.end = active_end
	a.active_windows.append(w)
	var p: HitPayload = HitPayload.new()
	p.hp_damage = hp
	p.posture_damage = posture
	p.poise_damage = posture
	p.guard_stamina_cost = hp * 1.5
	p.tier = hit_tier
	a.payload = p
	match hit_tier:
		HitPayload.Tier.HEAVY:
			a.freeze = FreezeConfig.heavy()
		HitPayload.Tier.CRITICAL:
			a.freeze = FreezeConfig.finisher()
		_:
			a.freeze = FreezeConfig.light()
	return a


# A second hit group: its own active window and sweep (a two-hit move).
static func add_group(a: ActionDefinition, group: int, start: float, end: float, volume: SweptVolume) -> void:
	var w: ActiveWindow = ActiveWindow.new()
	w.start = start
	w.end = end
	w.hit_group = group
	a.active_windows.append(w)
	volume.hit_group = group
	a.sweeps.append(volume)


static func arc(from_deg: float, to_deg: float, outer: float, height: float, radius: float = 0.3) -> SweptVolume:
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


static func slam(outer: float, pivot_height: float, radius: float = 0.4) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SLAM
	s.start_angle_deg = 85.0
	s.end_angle_deg = -8.0
	s.inner_radius = 0.4
	s.outer_radius = outer
	s.height = pivot_height
	s.radius = radius
	return s


static func thrust(from: Vector3, to: Vector3, blade: float, radius: float = 0.3) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.THRUST
	s.start_offset = from
	s.end_offset = to
	s.blade_length = blade
	s.radius = radius
	return s


static func shockwave(inner: float, outer: float, top: float = 0.4) -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SHOCKWAVE
	s.inner_radius = inner
	s.outer_radius = outer
	s.height = top
	s.radius = 0.3
	return s


# The wind-up of a move: it starts lead = the first active time before the
# hit, holds still for `hold` and swings forward for `swing` (>= 0.12 s).
static func telegraph(a: ActionDefinition, danger: TelegraphCue.Danger, hold: float, swing: float) -> void:
	var t: TelegraphCue = TelegraphCue.new()
	t.danger = danger
	t.lead_time = a.first_active_time()
	t.static_hold = hold
	t.forward_swing = swing
	a.telegraph = t


# The boss may turn toward the target at most `rate` deg/s from start to end.
static func turn(a: ActionDefinition, start: float, end: float, rate: float) -> void:
	var r: RotationTrack = RotationTrack.new()
	r.start = start
	r.end = end
	r.max_turn_rate_deg = rate
	a.rotation_tracks.append(r)


# Moves along the facing at `speed` m/s between start and end.
static func advance(a: ActionDefinition, speed: float, start: float, end: float) -> void:
	a.move_speed = speed
	a.move_start = start
	a.move_end = end


# Motion warping toward the target, `reach` metres at most.
static func lunge(a: ActionDefinition, start: float, end: float, reach: float) -> void:
	var w: WarpWindow = WarpWindow.new()
	w.start = start
	w.end = end
	w.max_distance = reach
	a.warp_windows.append(w)


static func armor(a: ActionDefinition, start: float, end: float, poise: float, reduction: float) -> void:
	var w: ArmorWindow = ArmorWindow.new()
	w.start = start
	w.end = end
	w.poise_bonus = poise
	w.damage_reduction = reduction
	a.armor_windows.append(w)


static func unguardable_grab(a: ActionDefinition) -> void:
	a.payload.is_grab = true
	a.payload.guardable = false
	a.payload.deflectable = false
	a.payload.posture_damage = 0.0


# --- Pool, branches, phases -------------------------------------------------

static func entry(a: ActionDefinition, min_distance: float, max_distance: float, weight: float = 1.0, max_angle_deg: float = 90.0, tags: PackedStringArray = PackedStringArray(), cooldown: float = 0.0) -> BossMoveEntry:
	var e: BossMoveEntry = BossMoveEntry.new()
	e.action = a
	e.min_distance = min_distance
	e.max_distance = max_distance
	e.weight = weight
	e.max_angle_deg = max_angle_deg
	e.tags = tags
	e.cooldown = cooldown
	return e


static func branch(marker: int, condition: BranchRule.Condition, next: ActionDefinition, probability: float = 1.0, low: float = 0.0, high: float = 999.0) -> BranchRule:
	var b: BranchRule = BranchRule.new()
	b.marker_index = marker
	b.condition = condition
	b.next_action = next
	b.probability = probability
	b.min_value = low
	b.max_value = high
	return b


static func with_branches(e: BossMoveEntry, rules: Array[BranchRule]) -> BossMoveEntry:
	e.branches = rules
	return e


static func phase(index: int, entry_hp_pct: float, pool: Array[BossMoveEntry], gap_min: float = 0.5, gap_max: float = 1.3) -> BossPhaseDefinition:
	var p: BossPhaseDefinition = BossPhaseDefinition.new()
	p.phase_index = index
	p.entry_hp_pct = entry_hp_pct
	p.move_pool = pool
	p.idle_gap_min = gap_min
	p.idle_gap_max = gap_max
	p.enrage = EnrageConfig.new()
	return p


# --- Bodies ------------------------------------------------------------------

static func stats(hp: float, mass: CombatantStats.MassClass, posture: float) -> CombatantStats:
	var s: CombatantStats = CombatantStats.new()
	s.max_hp = hp
	s.mass_class = mass
	var p: PostureConfig = PostureConfig.new()
	p.max_posture = posture
	s.posture = p
	s.meter = MeterConfig.new()
	s.defense = DefenseConfig.new()
	return s


static func capsule(region: StringName, from: Vector3, to: Vector3, radius: float, damage_mult: float = 1.0, posture_mult: float = 1.0, lower: bool = false, part_id: StringName = &"", priority: int = 0) -> HurtCapsuleDef:
	var c: HurtCapsuleDef = HurtCapsuleDef.new()
	c.region_id = region
	c.point_a = from
	c.point_b = to
	c.radius = radius
	c.damage_mult = damage_mult
	c.posture_mult = posture_mult
	if lower:
		c.height_class = HurtCapsuleDef.HeightClass.LOWER
	c.part_id = part_id
	c.priority = priority
	return c


# Legs (lower), torso and head of an upright body of `height` metres whose
# torso is `girth` metres in radius. The head is the weak point.
static func standing_capsules(height: float, girth: float) -> Array[HurtCapsuleDef]:
	var out: Array[HurtCapsuleDef] = []
	out.append(capsule(&"legs", Vector3(0.0, height * 0.08, 0.0), Vector3(0.0, height * 0.38, 0.0), girth * 0.9, 1.0, 1.0, true))
	out.append(capsule(&"torso", Vector3(0.0, height * 0.4, 0.0), Vector3(0.0, height * 0.78, 0.0), girth))
	out.append(capsule(&"head", Vector3(0.0, height * 0.82, 0.0), Vector3(0.0, height * 0.95, 0.0), girth * 0.6, 1.3, 1.2, false, &"", 5))
	return out


static func lock_point(socket: StringName, weight: float = 1.0, priority: int = 0, lower_limb: bool = false) -> LockOnSocket:
	var l: LockOnSocket = LockOnSocket.new()
	l.socket = socket
	l.weight = weight
	l.priority = priority
	l.lower_limb = lower_limb
	return l


static func part(id: StringName, name_key: String, hp: float, main_share: float, disable_capsules: bool = true) -> BodyPartDef:
	var p: BodyPartDef = BodyPartDef.new()
	p.part_id = id
	p.display_name_key = name_key
	p.max_hp = hp
	p.main_damage_share = main_share
	p.disable_capsules_on_break = disable_capsules
	return p


# --- Sequences ---------------------------------------------------------------

# A sequence that only waits: a stand-in for a cutscene the story layer will
# supply (arena transit, phase change).
static func wait_sequence(id: StringName, seconds: float) -> CinematicSequence:
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = id
	q.nominal_duration = seconds
	var w: WaitStep = WaitStep.new()
	w.seconds = seconds
	q.steps.append(w)
	return q
