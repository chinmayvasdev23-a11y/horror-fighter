class_name PlaceholderBosses
extends RefCounted
# The five placeholder bosses of milestone M3 (S3.10), built in code so every
# boss system runs before art exists (D-25), and their encounters. Export them
# to editable .tres files with tools/headless/export_placeholders.gd.
#
#   duelist   tier S, humanoid: 2 phases, 10 moves, branches, 1 special
#   giant     tier L: 2 phases, 8 moves, a streamed second arena, lower-limb lock-on
#   sister    tier S, floating robed: three of them share a bar, one attacks at a time
#   colossus  tier XL, climbable: scripted track, parts, lock points, ballista, sword
#   crawler   tier M, long limbed: walls and ceiling, drop attacks
#
# Numbers are provisional: the balance simulator (S3.11) is where they get
# tuned. Every move has a telegraph (D-17); see test_placeholder_bosses.

const DUELIST: StringName = &"placeholder_duelist"
const GIANT: StringName = &"placeholder_giant"
const SISTER: StringName = &"placeholder_sister"
const COLOSSUS: StringName = &"placeholder_colossus"
const CRAWLER: StringName = &"placeholder_crawler"

const DUELIST_HEIGHT: float = 2.5
const GIANT_HEIGHT: float = 10.0
const SISTER_HEIGHT: float = 2.4
# The sisters' hover band, metres above the floor.
const SISTER_HOVER_MIN: float = 0.4
const SISTER_HOVER_MAX: float = 0.7
const COLOSSUS_HEIGHT: float = 30.0
# How far a climber's origin sits off the colossus's surface (its capsule's
# radius).
const CLIMBER_CLEARANCE: float = 0.35
const CRAWLER_HEIGHT: float = 4.0
# The fall from the vault's ceiling (PlaceholderArenas.VAULT_HEIGHT, 8 m) at
# SurfaceCrawler.gravity (20 m/s²), in seconds, rounded up to whole 60 Hz
# steps: sqrt(2 * 8 / 20) = 0.894 s, 54 steps (S3.F3e).
const CRAWLER_CEILING_FALL: float = 0.92
# How far below the ceiling (along the hanging crawler's own up axis) its
# swipe sweeps: chest height of a standing player under an 8 m ceiling.
const CRAWLER_SWIPE_DEPTH: float = 6.8

const SWORD: StringName = &"sword_stone"
const BALLISTA: StringName = &"ballista"
# The colossus's second phase starts at this HP share, or when the sword is
# drawn, whichever comes first.
const COLOSSUS_PHASE_TWO: float = 0.4
# Armour poise of a big boss mid-swing (the giant's moves, the colossus's
# patrol): above the player's light (15), heavy (25) and climb stab (4), below
# the special opener (40), since an ARMORED hit never confirms a special.
const SWING_POISE: float = 30.0


static func all_bosses() -> Array[BossDefinition]:
	var out: Array[BossDefinition] = [duelist(), giant(), sister(), colossus(), crawler()]
	return out


static func all_encounters() -> Array[EncounterDefinition]:
	var out: Array[EncounterDefinition] = [duelist_encounter(), giant_encounter(), trio_encounter(), colossus_encounter(), crawler_encounter()]
	return out


# Walking and strafing speeds in m/s (S3.F3b; provisional, tuned with S3.11).
static func _speeds(boss: BossDefinition, walk: float, strafe: float) -> void:
	boss.walk_speed = walk
	boss.strafe_speed = strafe


# The roster an Encounter needs: boss id -> BossDefinition.
static func roster() -> Dictionary:
	var out: Dictionary = {}
	for boss: BossDefinition in all_bosses():
		out[boss.boss_id] = boss
	return out


# --- 1. Duelist ----------------------------------------------------------------

static func duelist() -> BossDefinition:
	var slash: ActionDefinition = BossMoveKit.attack(&"duelist_slash", ActionDefinition.Category.LIGHT, 1.0, 0.45, 0.55, 12.0, 14.0)
	slash.sweeps.append(BossMoveKit.arc(-80.0, 80.0, 3.0, 1.3))
	BossMoveKit.telegraph(slash, TelegraphCue.Danger.NORMAL, 0.1, 0.18)
	BossMoveKit.turn(slash, 0.0, 0.3, 270.0)
	slash.whiff_recovery_add = 0.15
	slash.branch_markers.append(0.6)

	var backslash: ActionDefinition = BossMoveKit.attack(&"duelist_backslash", ActionDefinition.Category.LIGHT, 0.9, 0.35, 0.45, 12.0, 14.0)
	backslash.sweeps.append(BossMoveKit.arc(80.0, -80.0, 3.0, 1.3))
	BossMoveKit.telegraph(backslash, TelegraphCue.Danger.NORMAL, 0.0, 0.2)
	BossMoveKit.turn(backslash, 0.0, 0.2, 270.0)
	backslash.whiff_recovery_add = 0.2

	var thrust: ActionDefinition = BossMoveKit.attack(&"duelist_thrust", ActionDefinition.Category.DASH, 1.2, 0.5, 0.6, 14.0, 20.0, HitPayload.Tier.HEAVY)
	thrust.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 1.4, -0.6), Vector3(0.0, 1.4, -4.0), 1.6))
	BossMoveKit.telegraph(thrust, TelegraphCue.Danger.PERILOUS, 0.2, 0.15)
	BossMoveKit.turn(thrust, 0.0, 0.35, 240.0)
	BossMoveKit.lunge(thrust, 0.25, 0.5, 4.5)
	BossMoveKit.advance(thrust, 4.0, 0.4, 0.6)

	var overhead: ActionDefinition = BossMoveKit.attack(&"duelist_overhead", ActionDefinition.Category.HEAVY, 1.7, 0.85, 0.97, 22.0, 28.0, HitPayload.Tier.HEAVY)
	overhead.sweeps.append(BossMoveKit.slam(3.2, 2.2))
	BossMoveKit.telegraph(overhead, TelegraphCue.Danger.HEAVY, 0.5, 0.2)
	BossMoveKit.turn(overhead, 0.0, 0.6, 150.0)
	overhead.branch_markers.append(1.15)

	var low_sweep: ActionDefinition = BossMoveKit.attack(&"duelist_low_sweep", ActionDefinition.Category.LIGHT, 1.1, 0.5, 0.62, 11.0, 12.0)
	low_sweep.sweeps.append(BossMoveKit.arc(-90.0, 90.0, 3.0, 0.4))
	low_sweep.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(low_sweep, TelegraphCue.Danger.NORMAL, 0.1, 0.2)
	BossMoveKit.turn(low_sweep, 0.0, 0.35, 200.0)

	var delayed: ActionDefinition = BossMoveKit.attack(&"duelist_delayed_cut", ActionDefinition.Category.LIGHT, 1.9, 1.0, 1.1, 14.0, 18.0)
	delayed.sweeps.append(BossMoveKit.arc(80.0, -80.0, 3.0, 1.2))
	BossMoveKit.telegraph(delayed, TelegraphCue.Danger.NORMAL, 0.6, 0.2)
	BossMoveKit.turn(delayed, 0.0, 0.7, 200.0)

	var grab: ActionDefinition = BossMoveKit.attack(&"duelist_grab", ActionDefinition.Category.THROW, 1.5, 0.55, 0.65, 25.0, 0.0, HitPayload.Tier.CRITICAL)
	grab.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 1.2, -0.4), Vector3(0.0, 1.2, -2.0), 0.6, 0.35))
	BossMoveKit.unguardable_grab(grab)
	BossMoveKit.telegraph(grab, TelegraphCue.Danger.PERILOUS, 0.2, 0.15)
	BossMoveKit.turn(grab, 0.0, 0.4, 200.0)

	var flurry: ActionDefinition = BossMoveKit.attack(&"duelist_flurry", ActionDefinition.Category.LIGHT, 1.6, 0.4, 0.9, 7.0, 8.0)
	var spin: SweptVolume = BossMoveKit.arc(-100.0, 100.0, 2.8, 1.2)
	spin.max_hits = 3
	spin.rehit_cooldown = 0.15
	flurry.sweeps.append(spin)
	BossMoveKit.telegraph(flurry, TelegraphCue.Danger.NORMAL, 0.1, 0.18)
	BossMoveKit.turn(flurry, 0.0, 0.3, 240.0)

	var leap: ActionDefinition = BossMoveKit.attack(&"duelist_leap_slam", ActionDefinition.Category.DASH, 1.9, 1.0, 1.12, 20.0, 26.0, HitPayload.Tier.HEAVY)
	leap.sweeps.append(BossMoveKit.slam(3.0, 2.4))
	BossMoveKit.telegraph(leap, TelegraphCue.Danger.HEAVY, 0.4, 0.2)
	BossMoveKit.turn(leap, 0.0, 0.5, 180.0)
	BossMoveKit.lunge(leap, 0.45, 0.95, 7.0)
	BossMoveKit.advance(leap, 6.0, 0.5, 0.95)

	var riposte: ActionDefinition = BossMoveKit.attack(&"duelist_riposte", ActionDefinition.Category.LIGHT, 1.6, 0.8, 0.9, 15.0, 18.0)
	riposte.sweeps.append(BossMoveKit.arc(-70.0, 70.0, 3.0, 1.3))
	BossMoveKit.telegraph(riposte, TelegraphCue.Danger.NORMAL, 0.5, 0.2)
	BossMoveKit.armor(riposte, 0.1, 0.8, 50.0, 0.2)
	BossMoveKit.turn(riposte, 0.0, 0.6, 180.0)

	var cross: ActionDefinition = BossMoveKit.attack(&"duelist_cross_cut", ActionDefinition.Category.LIGHT, 1.5, 0.45, 0.55, 10.0, 12.0)
	cross.sweeps.append(BossMoveKit.arc(-70.0, 70.0, 3.0, 1.3))
	BossMoveKit.add_group(cross, 1, 0.8, 0.9, BossMoveKit.arc(70.0, -70.0, 3.0, 1.3))
	BossMoveKit.telegraph(cross, TelegraphCue.Danger.NORMAL, 0.1, 0.18)
	BossMoveKit.turn(cross, 0.0, 0.3, 240.0)

	var punish: PackedStringArray = PackedStringArray(["punish"])
	var closer: PackedStringArray = PackedStringArray(["gap_closer"])
	var opening: Array[BossMoveEntry] = [
		_slash_entry(slash, backslash, thrust),
		BossMoveKit.entry(thrust, 2.5, 7.0, 1.0, 60.0, closer),
		_overhead_entry(overhead, grab),
		BossMoveKit.entry(low_sweep, 0.0, 3.0, 0.8),
		BossMoveKit.entry(delayed, 0.0, 3.2, 0.7),
		BossMoveKit.entry(grab, 0.0, 1.8, 0.6, 60.0, punish),
	]
	var second: Array[BossMoveEntry] = [
		_slash_entry(slash, backslash, thrust),
		BossMoveKit.entry(thrust, 2.5, 7.0, 1.0, 60.0, closer),
		_overhead_entry(overhead, grab),
		BossMoveKit.entry(low_sweep, 0.0, 3.0, 0.8),
		BossMoveKit.entry(delayed, 0.0, 3.2, 0.7),
		BossMoveKit.entry(grab, 0.0, 1.8, 0.6, 60.0, punish),
		BossMoveKit.entry(flurry, 0.0, 3.0, 1.0),
		BossMoveKit.entry(leap, 4.0, 9.0, 1.0, 60.0, closer),
		BossMoveKit.entry(riposte, 0.0, 3.0, 0.8, 90.0, PackedStringArray(), 4.0),
		BossMoveKit.entry(cross, 0.0, 3.0, 1.0),
	]
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = DUELIST
	boss.display_name_key = "BOSS_PLACEHOLDER_DUELIST"
	boss.tags = PackedStringArray(["duel", "blade"])
	boss.scale_tier = BossDefinition.ScaleTier.S
	boss.body_type = BossDefinition.BodyType.HUMANOID
	boss.height = DUELIST_HEIGHT
	_speeds(boss, 2.6, 1.8)
	boss.stats = BossMoveKit.stats(450.0, CombatantStats.MassClass.HUMAN, 100.0)
	var phases: Array[BossPhaseDefinition] = [
		BossMoveKit.phase(0, 1.0, opening),
		BossMoveKit.phase(1, 0.5, second, 0.4, 1.0),
	]
	boss.phases = phases
	var specials: Array[SpecialDefinition] = [_duelist_special()]
	boss.specials = specials
	var sockets: Array[LockOnSocket] = [BossMoveKit.lock_point(&"chest", 1.0, 1), BossMoveKit.lock_point(&"head", 0.5)]
	boss.lock_on_sockets = sockets
	boss.hurt_capsules = BossMoveKit.standing_capsules(DUELIST_HEIGHT, 0.4)
	return boss


# The slash chains into the backslash when the player dodges right, and into
# a thrust when the player has backed off.
static func _slash_entry(slash: ActionDefinition, backslash: ActionDefinition, thrust: ActionDefinition) -> BossMoveEntry:
	var e: BossMoveEntry = BossMoveKit.entry(slash, 0.0, 3.0, 1.2)
	var rules: Array[BranchRule] = [
		BossMoveKit.branch(0, BranchRule.Condition.PLAYER_DODGED_RIGHT, backslash, 0.8),
		BossMoveKit.branch(0, BranchRule.Condition.DISTANCE_BAND, thrust, 0.6, 3.0, 7.0),
	]
	return BossMoveKit.with_branches(e, rules)


# The overhead blow grabs a player who is guarding.
static func _overhead_entry(overhead: ActionDefinition, grab: ActionDefinition) -> BossMoveEntry:
	var e: BossMoveEntry = BossMoveKit.entry(overhead, 0.0, 3.4, 0.8)
	var rules: Array[BranchRule] = [BossMoveKit.branch(0, BranchRule.Condition.PLAYER_GUARDING, grab, 0.6)]
	return BossMoveKit.with_branches(e, rules)


# The training dummy's special with the duelist's names: a 0.65 s wind-up with
# armour, one brace prompt, a clash answer.
static func _duelist_special() -> SpecialDefinition:
	var s: SpecialDefinition = PlaceholderMoves.dummy_special()
	var old_clip: StringName = s.opener.action_id
	s.special_id = &"placeholder_duelist_special"
	s.opener.action_id = &"placeholder_duelist_special_opener"
	s.opener.payload.hp_damage = 20.0
	s.full_sequence.sequence_id = &"placeholder_duelist_special_full"
	s.snap_sequence.sequence_id = &"placeholder_duelist_special_snap"
	_retarget_clips(s.full_sequence, old_clip, s.opener.action_id)
	_retarget_clips(s.snap_sequence, old_clip, s.opener.action_id)
	return s


static func _retarget_clips(q: CinematicSequence, from_clip: StringName, to_clip: StringName) -> void:
	for step: SequenceStep in q.steps:
		var play: PlayAnimationStep = step as PlayAnimationStep
		if play != null and play.clip == from_clip:
			play.clip = to_clip


static func duelist_encounter() -> EncounterDefinition:
	var e: EncounterDefinition = _single(&"placeholder_duelist_fight", DUELIST, PlaceholderArenas.DUELIST_HALL)
	return e


# --- 2. Giant --------------------------------------------------------------------

static func giant() -> BossDefinition:
	var stomp: ActionDefinition = BossMoveKit.attack(&"giant_stomp", ActionDefinition.Category.HEAVY, 2.0, 1.1, 1.4, 16.0, 20.0, HitPayload.Tier.HEAVY)
	stomp.sweeps.append(BossMoveKit.shockwave(0.8, 7.0, 0.5))
	stomp.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(stomp, TelegraphCue.Danger.HEAVY, 0.5, 0.4)
	BossMoveKit.turn(stomp, 0.0, 0.8, 90.0)

	var sweep: ActionDefinition = BossMoveKit.attack(&"giant_sweep", ActionDefinition.Category.HEAVY, 2.2, 1.2, 1.5, 18.0, 22.0, HitPayload.Tier.HEAVY)
	sweep.sweeps.append(BossMoveKit.arc(-100.0, 100.0, 8.0, 1.2, 0.8))
	BossMoveKit.telegraph(sweep, TelegraphCue.Danger.HEAVY, 0.6, 0.4)
	BossMoveKit.turn(sweep, 0.0, 0.9, 80.0)
	sweep.branch_markers.append(1.6)

	var slam: ActionDefinition = BossMoveKit.attack(&"giant_slam", ActionDefinition.Category.HEAVY, 2.6, 1.5, 1.65, 26.0, 30.0, HitPayload.Tier.HEAVY)
	slam.sweeps.append(BossMoveKit.slam(7.5, 8.0, 1.0))
	BossMoveKit.telegraph(slam, TelegraphCue.Danger.HEAVY, 0.8, 0.4)
	BossMoveKit.turn(slam, 0.0, 1.0, 70.0)
	slam.branch_markers.append(1.85)

	var kick: ActionDefinition = BossMoveKit.attack(&"giant_kick", ActionDefinition.Category.LIGHT, 2.0, 1.1, 1.3, 14.0, 14.0)
	kick.sweeps.append(BossMoveKit.arc(-60.0, 60.0, 7.0, 0.5, 0.8))
	kick.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(kick, TelegraphCue.Danger.NORMAL, 0.4, 0.4)
	BossMoveKit.turn(kick, 0.0, 0.7, 100.0)

	var backhand: ActionDefinition = BossMoveKit.attack(&"giant_backhand", ActionDefinition.Category.LIGHT, 2.0, 1.0, 1.2, 15.0, 16.0)
	backhand.sweeps.append(BossMoveKit.arc(90.0, -90.0, 8.0, 2.0, 0.8))
	BossMoveKit.telegraph(backhand, TelegraphCue.Danger.NORMAL, 0.4, 0.4)
	BossMoveKit.turn(backhand, 0.0, 0.6, 160.0)

	var charge: ActionDefinition = BossMoveKit.attack(&"giant_charge", ActionDefinition.Category.DASH, 2.6, 1.3, 1.6, 22.0, 26.0, HitPayload.Tier.HEAVY)
	charge.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 3.0, -2.0), Vector3(0.0, 3.0, -10.0), 2.0, 1.0))
	BossMoveKit.telegraph(charge, TelegraphCue.Danger.PERILOUS, 0.5, 0.4)
	BossMoveKit.turn(charge, 0.0, 0.8, 120.0)
	BossMoveKit.lunge(charge, 0.6, 1.2, 9.0)
	BossMoveKit.advance(charge, 6.0, 0.9, 1.6)

	var grab: ActionDefinition = BossMoveKit.attack(&"giant_grab", ActionDefinition.Category.THROW, 2.4, 1.4, 1.55, 28.0, 0.0, HitPayload.Tier.CRITICAL)
	grab.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 2.0, -1.0), Vector3(0.0, 2.0, -6.0), 1.5, 0.8))
	BossMoveKit.unguardable_grab(grab)
	BossMoveKit.telegraph(grab, TelegraphCue.Danger.PERILOUS, 0.6, 0.4)
	BossMoveKit.turn(grab, 0.0, 0.9, 110.0)

	var pound: ActionDefinition = BossMoveKit.attack(&"giant_pound", ActionDefinition.Category.HEAVY, 2.6, 1.6, 2.0, 18.0, 22.0, HitPayload.Tier.HEAVY)
	pound.sweeps.append(BossMoveKit.shockwave(1.0, 11.0, 0.6))
	pound.payload.height = HitPayload.Height.LOW
	pound.payload.deflectable = false
	BossMoveKit.telegraph(pound, TelegraphCue.Danger.PERILOUS, 0.7, 0.4)

	# S3.F3c: without armour, each light from a player at the ankle stunned the
	# giant before its first active frame, so no move ever landed there.
	for a: ActionDefinition in [stomp, sweep, slam, kick, backhand, charge, grab, pound]:
		_swing_armor(a)

	var closer: PackedStringArray = PackedStringArray(["gap_closer"])
	var sweep_entry: BossMoveEntry = BossMoveKit.entry(sweep, 0.0, 8.0, 1.2, 100.0)
	var sweep_rules: Array[BranchRule] = [BossMoveKit.branch(0, BranchRule.Condition.PLAYER_BEHIND, backhand, 0.8)]
	sweep_entry.branches = sweep_rules
	var slam_entry: BossMoveEntry = BossMoveKit.entry(slam, 2.0, 8.0, 1.0, 70.0)
	var slam_rules: Array[BranchRule] = [BossMoveKit.branch(0, BranchRule.Condition.DISTANCE_BAND, kick, 0.5, 0.0, 3.0)]
	slam_entry.branches = slam_rules
	var opening: Array[BossMoveEntry] = [
		BossMoveKit.entry(stomp, 0.0, 6.0, 1.0, 120.0),
		sweep_entry,
		slam_entry,
		BossMoveKit.entry(kick, 0.0, 5.0, 0.9, 80.0),
		BossMoveKit.entry(backhand, 0.0, 7.0, 0.8, 180.0),
		BossMoveKit.entry(charge, 8.0, 20.0, 1.0, 40.0, closer),
	]
	var second: Array[BossMoveEntry] = [
		BossMoveKit.entry(stomp, 0.0, 6.0, 1.0, 120.0),
		sweep_entry,
		slam_entry,
		BossMoveKit.entry(kick, 0.0, 5.0, 0.9, 80.0),
		BossMoveKit.entry(backhand, 0.0, 7.0, 0.8, 180.0),
		BossMoveKit.entry(charge, 8.0, 20.0, 1.0, 40.0, closer),
		BossMoveKit.entry(grab, 0.0, 5.0, 0.8, 60.0),
		BossMoveKit.entry(pound, 0.0, 10.0, 0.9, 180.0, PackedStringArray(), 6.0),
	]
	var below: BossPhaseDefinition = BossMoveKit.phase(1, 0.55, second, 0.4, 1.0)
	var swap: ArenaSwapSpec = ArenaSwapSpec.new()
	swap.kind = ArenaSwapSpec.Kind.STREAMED
	swap.target_scene = PlaceholderArenas.path_of(PlaceholderArenas.GIANT_BELOW)
	swap.preload_hp_pct = 0.7
	swap.transit = ArenaSwapSpec.Transit.CUTSCENE
	swap.transit_sequence = BossMoveKit.wait_sequence(&"placeholder_giant_transit", 4.0)
	swap.checkpoint = true
	below.arena_transition = swap

	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = GIANT
	boss.display_name_key = "BOSS_PLACEHOLDER_GIANT"
	boss.tags = PackedStringArray(["giant", "stone"])
	boss.scale_tier = BossDefinition.ScaleTier.L
	boss.body_type = BossDefinition.BodyType.GIANT
	boss.height = GIANT_HEIGHT
	_speeds(boss, 2.2, 1.0)
	boss.stats = BossMoveKit.stats(1800.0, CombatantStats.MassClass.GIANT, 300.0)
	var phases: Array[BossPhaseDefinition] = [BossMoveKit.phase(0, 1.0, opening, 0.6, 1.4), below]
	boss.phases = phases
	# The ankles are the way in; the chest and head are for a climb or a leap.
	var sockets: Array[LockOnSocket] = [
		BossMoveKit.lock_point(&"foot_l", 1.0, 0, true),
		BossMoveKit.lock_point(&"foot_r", 1.0, 0, true),
		BossMoveKit.lock_point(&"chest", 1.0, 1),
		BossMoveKit.lock_point(&"head", 0.5),
	]
	boss.lock_on_sockets = sockets
	boss.hurt_capsules = BossMoveKit.standing_capsules(GIANT_HEIGHT, 1.2)
	return boss


# Armour from the start of a move to the end of its last active window, at
# SWING_POISE: the player's light, heavy and climb stab do not stagger it, the
# special opener does, and the recovery stays open to punishes.
static func _swing_armor(a: ActionDefinition) -> void:
	BossMoveKit.armor(a, 0.0, a.last_active_end(), SWING_POISE, 0.0)


static func giant_encounter() -> EncounterDefinition:
	return _single(&"placeholder_giant_fight", GIANT, PlaceholderArenas.GIANT_COURT)


# --- 3. Robed sisters -------------------------------------------------------------

# One definition, used three times by the encounter: the HUD bar is shared, one
# sister attacks at a time, and each fall speeds up the rest. They float in a
# low band (S3.F3b), so their sweeps sit 0.5 m lower than a standing
# duelist's: at either edge of the band they still reach a standing player,
# and the player's light and heavy still reach them (test_placeholder_bosses).
static func sister() -> BossDefinition:
	var slash: ActionDefinition = BossMoveKit.attack(&"sister_slash", ActionDefinition.Category.LIGHT, 1.1, 0.5, 0.62, 9.0, 10.0)
	slash.sweeps.append(BossMoveKit.arc(-80.0, 80.0, 2.8, 0.9))
	BossMoveKit.telegraph(slash, TelegraphCue.Danger.NORMAL, 0.1, 0.2)
	BossMoveKit.turn(slash, 0.0, 0.35, 240.0)

	var bolt: ActionDefinition = BossMoveKit.attack(&"sister_bolt", ActionDefinition.Category.TOOL, 1.5, 0.8, 0.95, 10.0, 8.0)
	bolt.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 1.0, -0.8), Vector3(0.0, 1.0, -12.0), 1.0, 0.25))
	bolt.payload.is_projectile = true
	BossMoveKit.telegraph(bolt, TelegraphCue.Danger.NORMAL, 0.4, 0.2)
	BossMoveKit.turn(bolt, 0.0, 0.7, 150.0)

	var twin: ActionDefinition = BossMoveKit.attack(&"sister_twin_cut", ActionDefinition.Category.LIGHT, 1.5, 0.45, 0.55, 8.0, 9.0)
	twin.sweeps.append(BossMoveKit.arc(-70.0, 70.0, 2.8, 0.9))
	BossMoveKit.add_group(twin, 1, 0.8, 0.9, BossMoveKit.arc(70.0, -70.0, 2.8, 0.9))
	BossMoveKit.telegraph(twin, TelegraphCue.Danger.NORMAL, 0.1, 0.18)
	BossMoveKit.turn(twin, 0.0, 0.3, 240.0)

	var burst: ActionDefinition = BossMoveKit.attack(&"sister_burst", ActionDefinition.Category.TOOL, 1.8, 0.9, 1.05, 12.0, 14.0, HitPayload.Tier.HEAVY)
	burst.sweeps.append(BossMoveKit.arc(-180.0, 180.0, 3.6, 0.7, 0.4))
	burst.payload.deflectable = false
	BossMoveKit.telegraph(burst, TelegraphCue.Danger.PERILOUS, 0.5, 0.3)

	var dive: ActionDefinition = BossMoveKit.attack(&"sister_dive", ActionDefinition.Category.DASH, 1.6, 0.7, 0.8, 12.0, 16.0, HitPayload.Tier.HEAVY)
	dive.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 0.9, -0.6), Vector3(0.0, 0.9, -4.5), 1.6))
	BossMoveKit.telegraph(dive, TelegraphCue.Danger.PERILOUS, 0.3, 0.2)
	BossMoveKit.turn(dive, 0.0, 0.5, 200.0)
	BossMoveKit.lunge(dive, 0.35, 0.65, 6.0)
	BossMoveKit.advance(dive, 5.0, 0.55, 0.8)

	var pool: Array[BossMoveEntry] = [
		BossMoveKit.entry(slash, 0.0, 3.0, 1.0),
		BossMoveKit.entry(bolt, 4.0, 14.0, 1.0, 60.0),
		BossMoveKit.entry(twin, 0.0, 3.0, 1.0),
		BossMoveKit.entry(burst, 0.0, 3.4, 0.7, 180.0, PackedStringArray(), 5.0),
		BossMoveKit.entry(dive, 3.0, 9.0, 1.0, 60.0, PackedStringArray(["gap_closer"])),
	]
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = SISTER
	boss.display_name_key = "BOSS_PLACEHOLDER_SISTER"
	boss.tags = PackedStringArray(["grief", "veil"])
	boss.scale_tier = BossDefinition.ScaleTier.S
	boss.body_type = BossDefinition.BodyType.FLOATING_ROBED
	boss.height = SISTER_HEIGHT
	_speeds(boss, 1.8, 1.6)
	boss.hover_speed = 1.2
	boss.hover_min = SISTER_HOVER_MIN
	boss.hover_max = SISTER_HOVER_MAX
	boss.stats = BossMoveKit.stats(260.0, CombatantStats.MassClass.HUMAN, 80.0)
	var phases: Array[BossPhaseDefinition] = [BossMoveKit.phase(0, 1.0, pool, 0.6, 1.4)]
	boss.phases = phases
	var sockets: Array[LockOnSocket] = [BossMoveKit.lock_point(&"chest", 1.0, 1), BossMoveKit.lock_point(&"head", 0.5)]
	boss.lock_on_sockets = sockets
	boss.hurt_capsules = BossMoveKit.standing_capsules(SISTER_HEIGHT, 0.4)
	return boss


static func trio_encounter() -> EncounterDefinition:
	var e: EncounterDefinition = EncounterDefinition.new()
	e.encounter_id = &"placeholder_trio_fight"
	var offsets: Array[Vector3] = [Vector3(-3.5, 0.0, -1.0), Vector3(0.0, 0.0, -3.5), Vector3(3.5, 0.0, -1.0)]
	var keys: Array[StringName] = [&"sister_a", &"sister_b", &"sister_c"]
	var actors: Array[EncounterActorDef] = []
	for i: int in 3:
		var a: EncounterActorDef = EncounterActorDef.new()
		a.actor_key = keys[i]
		a.boss_id = SISTER
		a.role = EncounterActorDef.Role.MAIN
		a.spawn_offset = offsets[i]
		a.shared_bar = &"sisters"
		actors.append(a)
	e.actors = actors
	e.end_condition = EncounterDefinition.EndCondition.ALL_DOWN
	e.attack_tokens = 1
	# Whoever falls, the sisters still standing speed up.
	var anger: EncounterTrigger = EncounterTrigger.new()
	anger.enrage = true
	var triggers: Array[EncounterTrigger] = [anger]
	e.triggers = triggers
	e.arena = _arena(PlaceholderArenas.TRIO_CHAPEL, [])
	return e


# --- 4. Colossus ---------------------------------------------------------------

static func colossus() -> BossDefinition:
	var stomp: ActionDefinition = BossMoveKit.attack(&"colossus_stomp", ActionDefinition.Category.HEAVY, 2.4, 1.4, 1.7, 24.0, 30.0, HitPayload.Tier.HEAVY)
	stomp.sweeps.append(BossMoveKit.shockwave(1.5, 14.0, 0.6))
	stomp.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(stomp, TelegraphCue.Danger.HEAVY, 0.8, 0.4)
	BossMoveKit.turn(stomp, 0.0, 1.0, 40.0)

	var sweep: ActionDefinition = BossMoveKit.attack(&"colossus_sweep", ActionDefinition.Category.HEAVY, 3.0, 1.6, 1.9, 26.0, 30.0, HitPayload.Tier.HEAVY)
	sweep.sweeps.append(BossMoveKit.arc(-100.0, 100.0, 16.0, 1.0, 1.0))
	BossMoveKit.telegraph(sweep, TelegraphCue.Danger.HEAVY, 0.7, 0.5)
	BossMoveKit.turn(sweep, 0.0, 1.2, 35.0)

	var slam: ActionDefinition = BossMoveKit.attack(&"colossus_slam", ActionDefinition.Category.HEAVY, 3.2, 2.0, 2.2, 35.0, 40.0, HitPayload.Tier.HEAVY)
	slam.sweeps.append(BossMoveKit.slam(14.0, 12.0, 2.0))
	BossMoveKit.telegraph(slam, TelegraphCue.Danger.PERILOUS, 0.85, 0.5)
	BossMoveKit.turn(slam, 0.0, 1.5, 30.0)

	# Made for a player working the sword: the colossus swats at the stone.
	var swat: ActionDefinition = BossMoveKit.attack(&"colossus_swat", ActionDefinition.Category.LIGHT, 2.0, 1.0, 1.2, 20.0, 20.0)
	swat.sweeps.append(BossMoveKit.arc(-40.0, 40.0, 12.0, 1.0, 1.0))
	BossMoveKit.telegraph(swat, TelegraphCue.Danger.NORMAL, 0.4, 0.4)
	BossMoveKit.turn(swat, 0.0, 0.7, 60.0)

	# Made for a player on the body: the colossus shakes itself.
	var shake: ActionDefinition = BossMoveKit.attack(&"colossus_shake", ActionDefinition.Category.TOOL, 2.0, 1.0, 1.3, 14.0, 20.0)
	shake.sweeps.append(BossMoveKit.shockwave(0.5, 10.0, 0.5))
	BossMoveKit.telegraph(shake, TelegraphCue.Danger.HEAVY, 0.4, 0.4)

	var double_stomp: ActionDefinition = BossMoveKit.attack(&"colossus_double_stomp", ActionDefinition.Category.HEAVY, 3.0, 1.2, 1.4, 22.0, 30.0, HitPayload.Tier.HEAVY)
	double_stomp.sweeps.append(BossMoveKit.shockwave(1.5, 12.0, 0.6))
	BossMoveKit.add_group(double_stomp, 1, 2.0, 2.2, BossMoveKit.shockwave(1.5, 16.0, 0.6))
	double_stomp.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(double_stomp, TelegraphCue.Danger.PERILOUS, 0.6, 0.4)

	var climbing: PackedStringArray = PackedStringArray(["vs_climbing"])
	var near_sword: PackedStringArray = PackedStringArray(["vs_device"])
	var opening: Array[BossMoveEntry] = [
		BossMoveKit.entry(stomp, 0.0, 12.0, 1.0, 180.0),
		BossMoveKit.entry(sweep, 4.0, 16.0, 1.0, 100.0),
		BossMoveKit.entry(slam, 6.0, 18.0, 1.0, 60.0),
		BossMoveKit.entry(swat, 0.0, 20.0, 1.0, 180.0, near_sword),
		BossMoveKit.entry(shake, 0.0, 30.0, 1.0, 180.0, climbing),
	]
	var second: Array[BossMoveEntry] = [
		BossMoveKit.entry(stomp, 0.0, 12.0, 1.0, 180.0),
		BossMoveKit.entry(sweep, 4.0, 16.0, 1.0, 100.0),
		BossMoveKit.entry(slam, 6.0, 18.0, 1.0, 60.0),
		BossMoveKit.entry(swat, 0.0, 20.0, 1.0, 180.0, near_sword),
		BossMoveKit.entry(shake, 0.0, 30.0, 1.0, 180.0, climbing),
		BossMoveKit.entry(double_stomp, 0.0, 12.0, 1.2, 180.0),
	]
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = COLOSSUS
	boss.display_name_key = "BOSS_PLACEHOLDER_COLOSSUS"
	boss.tags = PackedStringArray(["colossus", "mountain"])
	boss.scale_tier = BossDefinition.ScaleTier.XL
	boss.body_type = BossDefinition.BodyType.COLOSSUS
	boss.height = COLOSSUS_HEIGHT
	_speeds(boss, 1.5, 0.8)
	boss.climbable = true
	boss.stats = BossMoveKit.stats(2600.0, CombatantStats.MassClass.GIANT, 400.0)
	var phases: Array[BossPhaseDefinition] = [
		BossMoveKit.phase(0, 1.0, opening, 0.8, 1.8),
		BossMoveKit.phase(1, COLOSSUS_PHASE_TWO, second, 0.6, 1.4),
	]
	boss.phases = phases

	# Two breakable parts: the head's crest and the left shoulder plate.
	var parts: Array[BodyPartDef] = [
		BossMoveKit.part(&"crest", "PART_PLACEHOLDER_CREST", 300.0, 0.6),
		BossMoveKit.part(&"pauldron", "PART_PLACEHOLDER_PAULDRON", 240.0, 0.5),
	]
	boss.parts = parts
	# Three lock points: the crest and the plate while they stand, the chest always.
	var crest: LockOnSocket = BossMoveKit.lock_point(&"head", 1.0, 2)
	crest.part_id = &"crest"
	crest.disable_when_broken = true
	var plate: LockOnSocket = BossMoveKit.lock_point(&"upper_arm_l", 1.0, 1)
	plate.part_id = &"pauldron"
	plate.disable_when_broken = true
	var sockets: Array[LockOnSocket] = [crest, plate, BossMoveKit.lock_point(&"chest", 1.0, 0)]
	boss.lock_on_sockets = sockets
	var capsules: Array[HurtCapsuleDef] = [
		BossMoveKit.capsule(&"legs", Vector3(0.0, 2.0, 0.0), Vector3(0.0, 11.0, 0.0), 3.0, 1.0, 1.0, true),
		BossMoveKit.capsule(&"chest", Vector3(0.0, 12.0, 0.0), Vector3(0.0, 22.0, 0.0), 4.0),
		BossMoveKit.capsule(&"shoulder", Vector3(-3.5, 20.0, 0.0), Vector3(-3.5, 23.0, 0.0), 2.2, 1.0, 1.0, false, &"pauldron", 3),
		BossMoveKit.capsule(&"head", Vector3(0.0, 24.0, 0.0), Vector3(0.0, 28.0, 0.0), 2.2, 1.5, 1.2, false, &"crest", 5),
	]
	boss.hurt_capsules = capsules
	# The climb zones are the rig's own (S3.13): a shin, thigh, back, arm and
	# the head, where the stab at the weak point is.
	var rig: Node3D = MannequinFactory.colossus(COLOSSUS_HEIGHT)
	boss.climb_zones = MannequinFactory.climb_zone_defs(rig)
	for zone: ClimbZoneDef in boss.climb_zones:
		zone.grip_cost = 8.0
		zone.rest_spot = zone.zone_id == &"back" or zone.zone_id == &"head"
		_fit_zone_to_box(zone, rig)
	rig.free()
	var tracks: Array[MotionTrackDef] = [_colossus_track(stomp, sweep, slam)]
	boss.motion_tracks = tracks
	# It walks its patrol whenever it is free (S3.F3).
	boss.idle_track = &"colossus_patrol"
	return boss


# A zone on the bone's visible box (S3.F3): centred on the box, as long as it,
# with its +Z face CLIMBER_CLEARANCE outside the box's surface, where the
# climber's origin sits. The rig's own zones sit around the joint and inside
# the box, so a climber hid inside the limb and the shins were out of reach
# from the floor.
static func _fit_zone_to_box(zone: ClimbZoneDef, rig: Node3D) -> void:
	var box_node: MeshInstance3D = rig.get_node_or_null("Skeleton/Attach_%s/Box" % zone.bone) as MeshInstance3D
	if box_node == null or not (box_node.mesh is BoxMesh):
		return
	var size: Vector3 = (box_node.mesh as BoxMesh).size
	zone.offset = box_node.position
	zone.half_extents = Vector3(minf(zone.half_extents.x, size.x * 0.5), maxf(zone.half_extents.y, size.y * 0.5 * 0.95), size.z * 0.5 + CLIMBER_CLEARANCE)


# Twenty seconds on a loop: a walk with three attack windows (each as long as
# its move), an opening for the player, a shake-off, and a stretch where the
# sword is within reach.
static func _colossus_track(stomp: ActionDefinition, sweep: ActionDefinition, slam: ActionDefinition) -> MotionTrackDef:
	var track: MotionTrackDef = MotionTrackDef.new()
	track.track_id = &"colossus_patrol"
	track.length = 20.0
	track.loop = true
	var path: Curve3D = Curve3D.new()
	path.add_point(Vector3(0.0, 0.0, 0.0))
	path.add_point(Vector3(4.0, 0.0, 4.0))
	path.add_point(Vector3(8.0, 0.0, 12.0))
	path.add_point(Vector3(4.0, 0.0, 18.0))
	path.add_point(Vector3(0.0, 0.0, 12.0))
	# Back to the start, so the loop does not jump (S3.F3).
	path.add_point(Vector3(0.0, 0.0, 0.0))
	track.root_path = path
	# No light, heavy or climb stab staggers it off its walk (the heaviest has
	# 25 poise); a posture break still stops it, as an opening (S3.F3). The
	# special opener (40) gets through, so a special can confirm on it: an
	# ARMORED hit never confirms one (S3.F3 review).
	var armor: ArmorWindow = ArmorWindow.new()
	armor.start = 0.0
	armor.end = 20.0
	armor.poise_bonus = SWING_POISE
	var armors: Array[ArmorWindow] = [armor]
	track.armor_windows = armors
	var windows: Array[MotionWindowDef] = [
		_window(MotionWindowDef.Kind.VULNERABLE, 0.0, 1.5),
		_window(MotionWindowDef.Kind.VULNERABLE, 2.0, 5.0),
		_attack_window(5.5, 7.9, stomp),
		_shake_window(8.0, 9.0),
		_attack_window(9.5, 12.5, sweep),
		_device_window(12.5, 15.5, SWORD),
		_attack_window(16.0, 19.2, slam),
	]
	track.windows = windows
	return track


static func _window(kind: MotionWindowDef.Kind, start: float, end: float) -> MotionWindowDef:
	var w: MotionWindowDef = MotionWindowDef.new()
	w.kind = kind
	w.start = start
	w.end = end
	return w


static func _attack_window(start: float, end: float, action: ActionDefinition) -> MotionWindowDef:
	var w: MotionWindowDef = _window(MotionWindowDef.Kind.ATTACK, start, end)
	w.action = action
	return w


static func _shake_window(start: float, end: float) -> MotionWindowDef:
	var w: MotionWindowDef = _window(MotionWindowDef.Kind.SHAKE_OFF, start, end)
	w.shake_strength = 1.0
	return w


static func _device_window(start: float, end: float, device: StringName) -> MotionWindowDef:
	var w: MotionWindowDef = _window(MotionWindowDef.Kind.DEVICE_REACHABLE, start, end)
	w.device_id = device
	return w


# The colossus's field: a ballista that hits the crest and the plate, and a
# sword in a stone that the colossus contests; drawing it starts phase 2.
static func colossus_devices() -> Array[ArenaDeviceDef]:
	var ballista: ArenaDeviceDef = ArenaDeviceDef.new()
	ballista.device_id = BALLISTA
	ballista.kind = ArenaDeviceDef.Kind.MOUNTED_WEAPON
	ballista.display_name_key = "DEVICE_BALLISTA"
	ballista.states = PackedStringArray(["ready", "spent"])
	ballista.initial_state = &"ready"
	ballista.weapon = MountedWeaponDef.new()
	ballista.weapon.max_range = 120.0
	var sword: ArenaDeviceDef = ArenaDeviceDef.new()
	sword.device_id = SWORD
	sword.kind = ArenaDeviceDef.Kind.PULL_HOLD
	sword.display_name_key = "DEVICE_SWORD"
	sword.states = PackedStringArray(["stuck", "drawn"])
	sword.initial_state = &"stuck"
	sword.hold_time = 4.0
	sword.contestable = true
	sword.interruptible = true
	var start_two: DeviceEffectDef = DeviceEffectDef.new()
	start_two.on_state = &"drawn"
	start_two.kind = DeviceEffectDef.Kind.START_PHASE
	start_two.phase_index = 1
	sword.effects.append(start_two)
	var out: Array[ArenaDeviceDef] = [ballista, sword]
	return out


static func colossus_encounter() -> EncounterDefinition:
	var e: EncounterDefinition = _single(&"placeholder_colossus_fight", COLOSSUS, PlaceholderArenas.COLOSSUS_PLAIN)
	e.arena.devices = colossus_devices()
	return e


# --- 5. Crawler -------------------------------------------------------------------

static func crawler() -> BossDefinition:
	var claw: ActionDefinition = BossMoveKit.attack(&"crawler_claw", ActionDefinition.Category.LIGHT, 1.2, 0.55, 0.67, 11.0, 12.0)
	claw.sweeps.append(BossMoveKit.arc(-75.0, 75.0, 4.0, 1.2))
	BossMoveKit.telegraph(claw, TelegraphCue.Danger.NORMAL, 0.1, 0.2)
	BossMoveKit.turn(claw, 0.0, 0.4, 260.0)

	var lunge: ActionDefinition = BossMoveKit.attack(&"crawler_lunge", ActionDefinition.Category.DASH, 1.4, 0.6, 0.72, 14.0, 18.0, HitPayload.Tier.HEAVY)
	lunge.sweeps.append(BossMoveKit.thrust(Vector3(0.0, 1.5, -0.8), Vector3(0.0, 1.5, -6.0), 2.0))
	BossMoveKit.telegraph(lunge, TelegraphCue.Danger.PERILOUS, 0.2, 0.2)
	BossMoveKit.turn(lunge, 0.0, 0.4, 220.0)
	BossMoveKit.lunge(lunge, 0.3, 0.6, 6.0)
	BossMoveKit.advance(lunge, 5.0, 0.45, 0.72)

	var skitter: ActionDefinition = BossMoveKit.attack(&"crawler_skitter_cut", ActionDefinition.Category.LIGHT, 1.5, 0.45, 0.55, 9.0, 10.0)
	skitter.sweeps.append(BossMoveKit.arc(-70.0, 70.0, 4.0, 1.2))
	BossMoveKit.add_group(skitter, 1, 0.8, 0.9, BossMoveKit.arc(70.0, -70.0, 4.0, 1.2))
	BossMoveKit.telegraph(skitter, TelegraphCue.Danger.NORMAL, 0.1, 0.18)
	BossMoveKit.turn(skitter, 0.0, 0.3, 240.0)

	var pounce: ActionDefinition = BossMoveKit.attack(&"crawler_pounce", ActionDefinition.Category.DASH, 1.8, 0.9, 1.02, 18.0, 22.0, HitPayload.Tier.HEAVY)
	pounce.sweeps.append(BossMoveKit.slam(4.0, 3.0))
	BossMoveKit.telegraph(pounce, TelegraphCue.Danger.HEAVY, 0.4, 0.2)
	BossMoveKit.turn(pounce, 0.0, 0.5, 200.0)
	BossMoveKit.lunge(pounce, 0.4, 0.85, 9.0)
	BossMoveKit.advance(pounce, 7.0, 0.5, 0.85)

	# The drop: it lets go of the ceiling over the player and lands with a
	# ring on the floor (the shockwave starts at the landing).
	var drop: ActionDefinition = BossMoveKit.attack(&"crawler_drop_slam", ActionDefinition.Category.HEAVY, 2.2, 1.2, 1.5, 20.0, 24.0, HitPayload.Tier.HEAVY)
	drop.sweeps.append(BossMoveKit.shockwave(0.6, 5.0, 0.8))
	drop.payload.height = HitPayload.Height.LOW
	BossMoveKit.telegraph(drop, TelegraphCue.Danger.HEAVY, 0.6, 0.3)
	BossMoveKit.turn(drop, 0.0, 0.5, 150.0)
	# It lets go so that the fall from the vault's ceiling ends as the ring
	# starts (S3.F3e).
	drop.effect_time = drop.active_windows[0].start - CRAWLER_CEILING_FALL
	drop.effect_id = BossDefinition.EFFECT_LET_GO

	# From the ceiling, a long reach down at a player beneath it: a sweep at
	# chest height under the crawler (its own up axis points down there).
	var swipe: ActionDefinition = BossMoveKit.attack(&"crawler_ceiling_swipe", ActionDefinition.Category.LIGHT, 1.4, 0.7, 0.82, 12.0, 12.0)
	swipe.sweeps.append(BossMoveKit.arc(-60.0, 60.0, 5.0, CRAWLER_SWIPE_DEPTH, 0.4))
	BossMoveKit.telegraph(swipe, TelegraphCue.Danger.NORMAL, 0.2, 0.2)
	BossMoveKit.turn(swipe, 0.0, 0.5, 200.0)

	var overhead: PackedStringArray = PackedStringArray(["vs_overhead"])
	var pool: Array[BossMoveEntry] = [
		BossMoveKit.entry(claw, 0.0, 4.0, 1.0),
		BossMoveKit.entry(lunge, 3.0, 8.0, 1.0, 60.0, PackedStringArray(["gap_closer"])),
		BossMoveKit.entry(skitter, 0.0, 4.0, 1.0),
		BossMoveKit.entry(pounce, 5.0, 10.0, 1.0, 60.0, PackedStringArray(["gap_closer"])),
		BossMoveKit.entry(drop, 0.0, 4.5, 1.2, 180.0, overhead, 5.0),
		BossMoveKit.entry(swipe, 0.0, 5.0, 1.0, 90.0, overhead),
	]
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = CRAWLER
	boss.display_name_key = "BOSS_PLACEHOLDER_CRAWLER"
	boss.tags = PackedStringArray(["vermin", "dark"])
	boss.scale_tier = BossDefinition.ScaleTier.M
	boss.body_type = BossDefinition.BodyType.LONG_LIMBED
	boss.height = CRAWLER_HEIGHT
	_speeds(boss, 2.4, 2.0)
	boss.crawl_path = StringName(PlaceholderArenas.CRAWL_PATH)
	boss.stats = BossMoveKit.stats(700.0, CombatantStats.MassClass.LARGE, 150.0)
	var phases: Array[BossPhaseDefinition] = [BossMoveKit.phase(0, 1.0, pool, 0.4, 1.0)]
	boss.phases = phases
	var sockets: Array[LockOnSocket] = [BossMoveKit.lock_point(&"chest", 1.0, 1), BossMoveKit.lock_point(&"head", 0.5)]
	boss.lock_on_sockets = sockets
	boss.hurt_capsules = BossMoveKit.standing_capsules(CRAWLER_HEIGHT, 0.5)
	return boss


static func crawler_encounter() -> EncounterDefinition:
	return _single(&"placeholder_crawler_fight", CRAWLER, PlaceholderArenas.CRAWLER_VAULT)


# --- Shared ---------------------------------------------------------------------

static func _single(id: StringName, boss_id: StringName, arena_id: StringName) -> EncounterDefinition:
	var e: EncounterDefinition = EncounterDefinition.new()
	e.encounter_id = id
	var a: EncounterActorDef = EncounterActorDef.new()
	a.actor_key = &"boss"
	a.boss_id = boss_id
	a.role = EncounterActorDef.Role.MAIN
	var actors: Array[EncounterActorDef] = [a]
	e.actors = actors
	e.end_condition = EncounterDefinition.EndCondition.MAIN_DOWN
	e.arena = _arena(arena_id, [])
	return e


static func _arena(arena_id: StringName, devices: Array[ArenaDeviceDef]) -> ArenaDefinition:
	var d: ArenaDefinition = ArenaDefinition.new()
	d.arena_id = arena_id
	d.scene = PlaceholderArenas.path_of(arena_id)
	d.devices = devices
	return d


# Every action a boss can start: the pool, branch follow-ups, track attacks,
# arm moves and specials, once each.
static func actions_of(boss: BossDefinition) -> Array[ActionDefinition]:
	var out: Array[ActionDefinition] = []
	for p: BossPhaseDefinition in boss.phases:
		for e: BossMoveEntry in p.move_pool:
			_add(out, e.action)
			for rule: BranchRule in e.branches:
				_add(out, rule.next_action)
	for track: MotionTrackDef in boss.motion_tracks:
		for w: MotionWindowDef in track.windows:
			_add(out, w.action)
	for group: ArmGroupDef in boss.arm_groups:
		for m: ActionDefinition in group.moves:
			_add(out, m)
	for s: SpecialDefinition in boss.specials:
		_add(out, s.opener)
	return out


static func _add(out: Array[ActionDefinition], action: ActionDefinition) -> void:
	if action != null and not out.has(action):
		out.append(action)
