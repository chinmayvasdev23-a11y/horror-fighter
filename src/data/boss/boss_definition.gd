class_name BossDefinition
extends Resource
# Everything the game needs to stage a boss (technical design §6.1).
# tags carry the boss's fears, motifs and folklore roots; the narrative system
# uses them to build transitions between bosses.
# scale_tier is measured in player heights (player 1.8 m, D-29):
# S duelist 1.3-1.5x, M 2-4x, L giant 5-12x, XL colossal 15x and up. The tier
# picks defaults for camera framing, lock-on, arena size, fog and hit-stop.
# XL bosses can be climbed unless climbable is false (D-30).

enum VitalsDisplay { BAR, DIEGETIC, HIDDEN }
enum ScaleTier { S, M, L, XL }
enum BodyType { HUMANOID, LONG_LIMBED, GIANT, FLOATING_ROBED, MANY_ARMED, COLOSSUS }

const PLAYER_HEIGHT: float = 1.8
# Player-height multiples per tier, [min, max]; XL has no upper bound.
const TIER_HEIGHTS := [[1.3, 1.5], [2.0, 4.0], [5.0, 12.0], [15.0, 1000.0]]

# The effect_id of an action that lets a crawling body fall from its wall or
# ceiling (S3.F3e); time effect_time so the landing meets the first active
# window.
const EFFECT_LET_GO: StringName = &"let_go"

@export var boss_id: StringName = &""
@export var display_name_key: String = ""
@export var tags: PackedStringArray = PackedStringArray()
@export var stats: CombatantStats
@export var phases: Array[BossPhaseDefinition] = []
@export var specials: Array[SpecialDefinition] = []
@export var scale_tier: ScaleTier = ScaleTier.M
@export var body_type: BodyType = BodyType.HUMANOID
# Standing height in metres; checked against scale_tier.
@export var height: float = 4.0
@export var climbable: bool = true
# The lock points (D-29); colossi need at least two.
@export var lock_on_sockets: Array[LockOnSocket] = []
@export var hurt_capsules: Array[HurtCapsuleDef] = []
@export var parts: Array[BodyPartDef] = []
@export var climb_zones: Array[ClimbZoneDef] = []
@export var arm_groups: Array[ArmGroupDef] = []
@export var motion_tracks: Array[MotionTrackDef] = []
# The track the boss walks whenever it is free (S3.F3), from the start of the
# fight; after a move, a stagger, a cinematic or a phase change it walks on
# from where it stopped. Its root path is in arena space, so place the boss's
# spawn at the path's first point. Empty = none (the move pool only).
@export var idle_track: StringName = &""
# Movement in m/s (S3.F3b): walking to a move's range, circling, and rising or
# sinking into the hover band. The brain takes them from here.
@export var walk_speed: float = 2.0
@export var strafe_speed: float = 1.5
@export var hover_speed: float = 2.0
# A floating boss (D-34) keeps this band, in metres above the arena floor;
# hover_max 0 = it walks. Keep the band low enough that the player's light and
# heavy sweeps still reach its hurt capsules and its own sweeps still reach a
# standing player (test_placeholder_bosses checks the placeholders).
@export var hover_min: float = 0.0
@export var hover_max: float = 0.0
# Surface crawling (S3.F3e, D-34): the name of a Path3D in the arena that the
# boss crawls along from the start of the fight, from the point nearest its
# spawn until it lets go (an action whose effect_id is EFFECT_LET_GO) or is
# back on a floor. Empty = it walks.
@export var crawl_path: StringName = &""
@export_file("*.tscn") var actor_scene: String = ""
@export_file("*.tscn") var arena_scene: String = ""
@export var dread_profile_id: StringName = &""
@export var vitals_display: VitalsDisplay = VitalsDisplay.BAR
@export var override_fixed_tier: int = -1
@export var intro_sequence: CinematicSequence
@export var defeat_sequence: CinematicSequence


static func tier_for_height(metres: float) -> ScaleTier:
	# The tier whose band contains the height; heights between bands round to
	# the nearer band below.
	var ratio: float = metres / PLAYER_HEIGHT
	if ratio >= 15.0:
		return ScaleTier.XL
	if ratio >= 5.0:
		return ScaleTier.L
	if ratio >= 2.0:
		return ScaleTier.M
	return ScaleTier.S


# Collision radius of a boss body of this height. Giants and colossi are
# slimmer than their scale, so the player can reach their legs. The scene
# (EncounterPresenter) and the bodiless simulation (Encounter, the S3.11
# balance simulator) both use it, so a player stands as far from the feet in
# one as in the other (S3.F3c).
static func body_radius_for(metres: float) -> float:
	var k: float = metres / 2.2
	var tier: ScaleTier = tier_for_height(metres)
	if tier == ScaleTier.L or tier == ScaleTier.XL:
		return minf(0.55 * k, 0.12 * metres)
	return 0.55 * k


func body_radius() -> float:
	return body_radius_for(height)


static func height_fits_tier(metres: float, tier: ScaleTier) -> bool:
	var band: Array = TIER_HEIGHTS[tier]
	var lo: float = band[0]
	var hi: float = band[1]
	var ratio: float = metres / PLAYER_HEIGHT
	return ratio >= lo - 0.0001 and ratio <= hi + 0.0001


func is_climbable() -> bool:
	return scale_tier == ScaleTier.XL and climbable


func part_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p: BodyPartDef in parts:
		if p != null:
			out.append(String(p.part_id))
	return out


func phase_for_hp(hp_ratio: float) -> int:
	# Phases are ordered by descending entry_hp_pct; the last one whose
	# threshold has been reached applies.
	var index: int = 0
	for i: int in phases.size():
		if phases[i] != null and hp_ratio <= phases[i].entry_hp_pct + 0.00001:
			index = i
	return index


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, boss_id != &"", "boss_id is empty")
	DataValidation.check(errors, stats != null, "stats are missing")
	if stats != null:
		DataValidation.merge(errors, "stats", stats.validate())
	DataValidation.check(errors, not phases.is_empty(), "no phases")
	var previous: float = 2.0
	for i: int in phases.size():
		var p: BossPhaseDefinition = phases[i]
		if p == null:
			errors.append("phase %d is empty" % i)
			continue
		DataValidation.check(errors, p.phase_index == i, "phase %d has phase_index %d" % [i, p.phase_index])
		DataValidation.check(errors, p.entry_hp_pct < previous, "phase %d entry_hp_pct is not below the previous phase" % i)
		previous = p.entry_hp_pct
		DataValidation.merge(errors, "phase %d" % i, p.validate())
	if not phases.is_empty() and phases[0] != null:
		DataValidation.check(errors, is_equal_approx(phases[0].entry_hp_pct, 1.0), "first phase must start at entry_hp_pct 1.0")
	for i: int in specials.size():
		if specials[i] == null:
			errors.append("special %d is empty" % i)
		else:
			DataValidation.merge(errors, "special %d" % i, specials[i].validate())
	DataValidation.check(errors, not lock_on_sockets.is_empty(), "no lock-on sockets")
	DataValidation.check(errors, height_fits_tier(height, scale_tier), "height %.1f m is outside scale tier %s (%s player heights)" % [height, ScaleTier.keys()[scale_tier], str(TIER_HEIGHTS[scale_tier])])
	if scale_tier == ScaleTier.XL:
		DataValidation.check(errors, lock_on_sockets.size() >= 2, "an XL boss needs at least 2 lock points")
	var ids: PackedStringArray = part_ids()
	for i: int in lock_on_sockets.size():
		var lp: LockOnSocket = lock_on_sockets[i]
		if lp == null:
			errors.append("lock point %d is empty" % i)
			continue
		DataValidation.merge(errors, "lock point %d" % i, lp.validate())
		if lp.part_id != &"":
			DataValidation.check(errors, ids.has(String(lp.part_id)), "lock point %d names unknown part %s" % [i, lp.part_id])
		for ph: int in lp.enabled_phases:
			DataValidation.check(errors, ph >= 0 and ph < phases.size(), "lock point %d is enabled in phase %d, which does not exist" % [i, ph])
	DataValidation.check(errors, not hurt_capsules.is_empty(), "no hurt capsules")
	var regions: PackedStringArray = PackedStringArray()
	for i: int in hurt_capsules.size():
		if hurt_capsules[i] != null:
			DataValidation.merge(errors, "hurt capsule %d" % i, hurt_capsules[i].validate())
			regions.append(String(hurt_capsules[i].region_id))
			var pid: StringName = hurt_capsules[i].part_id
			if pid != &"":
				DataValidation.check(errors, ids.has(String(pid)), "hurt capsule %d names unknown part %s" % [i, pid])
	var seen_parts: PackedStringArray = PackedStringArray()
	for i: int in parts.size():
		if parts[i] == null:
			errors.append("part %d is empty" % i)
			continue
		DataValidation.merge(errors, "part %d" % i, parts[i].validate())
		DataValidation.check(errors, not seen_parts.has(String(parts[i].part_id)), "part id %s is used twice" % parts[i].part_id)
		seen_parts.append(String(parts[i].part_id))
	_validate_climb_zones(errors, regions)
	_validate_branch_parts(errors, ids)
	var groups: PackedStringArray = PackedStringArray()
	for i: int in arm_groups.size():
		if arm_groups[i] == null:
			errors.append("arm group %d is empty" % i)
			continue
		DataValidation.merge(errors, "arm group %d" % i, arm_groups[i].validate())
		DataValidation.check(errors, not groups.has(String(arm_groups[i].group_id)), "arm group %s is used twice" % arm_groups[i].group_id)
		groups.append(String(arm_groups[i].group_id))
	for i: int in motion_tracks.size():
		if motion_tracks[i] == null:
			errors.append("motion track %d is empty" % i)
		else:
			DataValidation.merge(errors, "motion track %d" % i, motion_tracks[i].validate())
	if idle_track != &"":
		var found: bool = false
		for t: MotionTrackDef in motion_tracks:
			if t != null and t.track_id == idle_track:
				found = true
		DataValidation.check(errors, found, "idle_track %s is not one of the motion tracks" % idle_track)
	DataValidation.check(errors, walk_speed > 0.0, "walk_speed must be above 0")
	DataValidation.check(errors, strafe_speed > 0.0, "strafe_speed must be above 0")
	DataValidation.check(errors, hover_speed > 0.0, "hover_speed must be above 0")
	DataValidation.check(errors, hover_min >= 0.0, "hover_min cannot be negative")
	DataValidation.check(errors, hover_max == 0.0 or hover_max >= hover_min, "hover_max must be 0 (walks) or at least hover_min")
	DataValidation.check(errors, hover_max <= 3.0, "hover_max above 3 m puts the boss out of the player's reach")
	if crawl_path != &"":
		DataValidation.check(errors, body_type == BodyType.LONG_LIMBED, "crawl_path is for long-limbed bodies (D-34)")
		DataValidation.check(errors, hover_max == 0.0 and idle_track == &"", "a crawling boss neither floats nor walks an idle track")
	DataValidation.check(errors, override_fixed_tier >= -1 and override_fixed_tier <= 3, "override_fixed_tier must be -1 (off) or 0-3")
	return errors


func _validate_branch_parts(errors: PackedStringArray, ids: PackedStringArray) -> void:
	for i: int in phases.size():
		if phases[i] == null:
			continue
		for entry: BossMoveEntry in phases[i].move_pool:
			if entry == null:
				continue
			for rule: BranchRule in entry.branches:
				if rule != null and rule.condition == BranchRule.Condition.PART_BROKEN and rule.part_id != &"":
					DataValidation.check(errors, ids.has(String(rule.part_id)), "phase %d has a branch on unknown part %s" % [i, rule.part_id])


func _validate_climb_zones(errors: PackedStringArray, regions: PackedStringArray) -> void:
	var zone_ids: PackedStringArray = PackedStringArray()
	for z: ClimbZoneDef in climb_zones:
		if z != null:
			zone_ids.append(String(z.zone_id))
	for i: int in climb_zones.size():
		var z: ClimbZoneDef = climb_zones[i]
		if z == null:
			errors.append("climb zone %d is empty" % i)
			continue
		DataValidation.merge(errors, "climb zone %d" % i, z.validate())
		DataValidation.check(errors, zone_ids.count(String(z.zone_id)) == 1, "climb zone id %s is used twice" % z.zone_id)
		for other: String in z.connects:
			DataValidation.check(errors, zone_ids.has(other), "climb zone %s connects to unknown zone %s" % [z.zone_id, other])
		if z.weak_point_region != &"":
			DataValidation.check(errors, regions.has(String(z.weak_point_region)), "climb zone %s names unknown weak point region %s" % [z.zone_id, z.weak_point_region])
	if is_climbable():
		DataValidation.check(errors, not climb_zones.is_empty(), "a climbable XL boss needs climb zones (set climbable = false to fight it from the ground)")
