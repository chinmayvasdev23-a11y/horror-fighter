class_name Fairness
extends RefCounted
# The fairness gates of the boss brain (D-17, technical design §6.2): what a
# boss is allowed to react to. The player publishes what they are exposed by on
# their Combatant (heal, cast, device, climb_rest); update() returns that tag
# only when
#   the boss knows about it   (a device it does not know is not there for it),
#   punish_delay has passed   (on the player's own clock, so hit-stop and slow
#                              motion stretch the delay with the pose),
#   the boss can see them     (inside the vision cone, with line of sight),
#   and a punish roll passed  (one roll per exposure: the base chance, plus
#                              punish_ramp for each earlier one of that tag).
# The result is what S3.5 puts into MoveContext.vulnerability_tag and
# BranchContext.vulnerability_tag.
#
# One Fairness per boss and per attempt: it remembers the repeats and which
# hidden devices have been revealed. It keeps no reference to any fighter.
# Deciding when to act on the tag is the brain's job (a wind-up never cancels
# into an instant punish).

# Timers counted up in 1/60 s steps can land a hair short.
const EPSILON: float = 0.0001
# Sight lines slightly past the cone's edge are float noise, not outside it.
const ANGLE_EPSILON_DEG: float = 0.001

# The running phase's reaction_policy; S3.5 sets it again at each phase change.
var config: ReactionConfig
# The arena whose devices the player can use. Without one, only revealed
# devices are known.
var arena: ArenaDefinition = null
# Height of the boss's eyes above its origin, along its own up axis, and of the
# point on the player it looks at (m). S3.5 sets the first from the boss's size.
var eye_height: float = 1.6
var target_height: float = 1.0

# tag -> how many exposures of it have had their roll.
var _repeats: Dictionary = {}
# device_id -> true, for devices revealed during the fight.
var _revealed: Dictionary = {}
# Combatant.vulnerability_serial of the exposure already rolled for.
var _rolled_serial: int = -1
var _roll_passed: bool = false


func _init(reaction: ReactionConfig = null) -> void:
	config = reaction if reaction != null else ReactionConfig.new()


static func punish_chance(reaction: ReactionConfig, repeats: int) -> float:
	# 30%, then 55%, 80%, 100% with the default numbers.
	return clampf(reaction.punish_base_chance + reaction.punish_ramp * float(maxi(repeats, 0)), 0.0, 1.0)


static func in_vision_cone(boss: SimFighter, point: Vector3, cone_deg: float) -> bool:
	# cone_deg is the full width. The angle is measured in the boss's own frame,
	# ignoring height along its up axis: an upright boss sees overhead what is
	# in front of it, and a crawler on a ceiling or wall looks along its body.
	var local: Vector3 = boss.xform.basis.orthonormalized().inverse() * (point - boss.position())
	local.y = 0.0
	if local.length_squared() < 0.000001:
		return true
	return rad_to_deg(Vector3.FORWARD.angle_to(local.normalized())) <= cone_deg * 0.5 + ANGLE_EPSILON_DEG


func has_line_of_sight(boss: SimFighter, player: SimFighter, los_check: Callable) -> bool:
	# los_check is CombatSimulation.los_check; empty means nothing blocks. It
	# ray-casts, so call this from the physics step (FighterBrain.think()).
	if not config.requires_line_of_sight or not los_check.is_valid():
		return true
	var eyes: Vector3 = boss.position() + boss.xform.basis.y.normalized() * eye_height
	var at: Vector3 = player.position() + Vector3.UP * target_height
	var clear: bool = los_check.call(eyes, at)
	return clear


func can_see(boss: SimFighter, player: SimFighter, los_check: Callable) -> bool:
	return (in_vision_cone(boss, player.position(), config.vision_cone_deg)
			and has_line_of_sight(boss, player, los_check))


# A hidden device was revealed to this boss (S3.15 calls this).
func reveal(device_id: StringName) -> void:
	if device_id != &"":
		_revealed[device_id] = true


func knows_device(device_id: StringName) -> bool:
	if _revealed.has(device_id):
		return true
	if arena == null:
		return false
	var device: ArenaDeviceDef = arena.device(device_id)
	return device != null and device.known_to_boss


# The device the player is using, as far as this boss is concerned: empty when
# there is none or the boss does not know it. For MoveContext.player_using_device
# and GoalContext.device_id. Knowledge only: no sight or delay.
func perceived_device(player: SimFighter) -> StringName:
	if player == null:
		return &""
	var id: StringName = player.combatant.vulnerability_device_id
	return id if id != &"" and knows_device(id) else &""


func repeats_of(tag: StringName) -> int:
	var count: int = _repeats.get(tag, 0)
	return count


# Call once per think(). Returns the tag the boss may punish now, or empty.
# The sight gates apply to every call; the chance is rolled once, the first
# time the boss gets to see an exposure, and holds until that exposure ends.
func update(boss: SimFighter, player: SimFighter, los_check: Callable, rng: DeterministicRng) -> StringName:
	if boss == null or player == null:
		return &""
	var c: Combatant = player.combatant
	var tag: StringName = c.vulnerability_tag
	if tag == &"" or c.is_dead():
		return &""
	if tag == Combatant.VULNERABLE_DEVICE and perceived_device(player) == &"":
		return &""
	if c.local_time() - c.vulnerability_since < config.punish_delay - EPSILON:
		return &""
	if not can_see(boss, player, los_check):
		return &""
	if c.vulnerability_serial != _rolled_serial:
		_rolled_serial = c.vulnerability_serial
		var repeats: int = repeats_of(tag)
		_roll_passed = rng.chance(punish_chance(config, repeats))
		_repeats[tag] = repeats + 1
	return tag if _roll_passed else &""
