class_name AnimationDriver
extends Node
# Per-actor animation driver (technical design §8.2, S2.3). Maps the running
# action to a clip and plays it as a hard cut (custom blend 0) after calling
# DeadBlendModifier.capture(). Picks idle, walk or run by horizontal speed
# when no action runs, plays reaction clips by tier, and feeds the actor's
# clock scale (0 during hit-stop) to the player and every modifier.
# Cosmetic cues are re-emitted on `cue` only while the action that sent them
# is still running (D-12).
# setup() is the scene entry point; bind_fighter() does the same work with
# no CombatActor, so tests can drive the handlers directly.
# Version 2:
# - arm_group set: the driver follows that arm group's ActionExecutor on the
#   combatant (created if missing) and plays only its own player's clips; it
#   leaves locomotion, reactions, clocks of the modifiers and the telegraph
#   guard to the body's driver (S2.3, D-34).
# - hovering: idle and moving use hover_idle and glide (floating bodies).
# - crawling (set by SurfaceCrawlerDriver): locomotion plays the crawl clip.
# - scale_tier: light flinches shrink with size; XL bosses react only to
#   data-marked hits (a part broke, a device hit them) (S2.7).
# Cinematics (S3.7d): play_cinematic() holds a sequence's clip while the
# fighter is in_cinematic; locomotion takes over again at the exit.

signal cue(cue: FxCue)

const CLIP_IDLE: StringName = &"idle"
const CLIP_WALK: StringName = &"walk"
const CLIP_RUN: StringName = &"run"
const CLIP_GUARD: StringName = &"guard"
const CLIP_HIT_LIGHT: StringName = &"hit_light"
const CLIP_HIT_HEAVY: StringName = &"hit_heavy"
const CLIP_STAGGER: StringName = &"stagger"
const CLIP_FALL: StringName = &"fall"
const CLIP_HOVER_IDLE: StringName = &"hover_idle"
const CLIP_GLIDE: StringName = &"glide"
const CLIP_CRAWL_IDLE: StringName = &"crawl_idle"
const CLIP_CRAWL: StringName = &"crawl"
# Light-flinch strength by scale tier S, M, L, XL.
const TIER_FLINCH := [1.0, 0.8, 0.45, 0.25]

@export var idle_speed: float = 0.2
@export var walk_speed: float = 3.0
@export var arm_group: StringName = &""
@export var hovering: bool = false
# S (the default) leaves flinches at full strength: use it for the player too.
@export var scale_tier: BossDefinition.ScaleTier = BossDefinition.ScaleTier.S

# Playback speed taken from the combatant clock on the last update.
var time_scale: float = 1.0
# Set by SurfaceCrawlerDriver: locomotion uses the crawl clips.
var crawling: bool = false

var _actor: CombatActor = null
var _fighter: SimFighter = null
var _combatant: Combatant = null
var _executor: ActionExecutor = null
var _player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _dead_blend: DeadBlendModifier = null
var _reaction_layer: ReactionLayerModifier = null
var _uncanny: Array[UncannyModifier] = []
var _limb_ik: SurfaceLimbIKModifier = null
var _guard: TelegraphGuard = TelegraphGuard.new()
var _pending_clip: StringName = &""
var _bound: bool = false
var _death_played: bool = false
# The clip a cinematic asked for and its speed; empty = none.
var _cinematic_clip: StringName = &""
var _cinematic_speed: float = 1.0
# A clip played to its end after a special (S3.7e, PairCoordinator); empty =
# none. A new action, a hit reaction or death ends it early.
var _recovery_clip: StringName = &""


static func reaction_clip(reaction: int, stunned: bool, dead: bool) -> StringName:
	# Clip for a hit tier when the reaction layer does not take it.
	match reaction:
		HitFeel.Reaction.LIGHT:
			return CLIP_HIT_LIGHT
		HitFeel.Reaction.HEAVY:
			return CLIP_STAGGER if stunned else CLIP_HIT_HEAVY
		HitFeel.Reaction.CRITICAL:
			return CLIP_FALL if dead else CLIP_STAGGER
	return &""


static func locomotion_clip(speed: float, idle_limit: float, walk_limit: float, hover: bool = false) -> StringName:
	if hover:
		return CLIP_HOVER_IDLE if speed < idle_limit else CLIP_GLIDE
	if speed < idle_limit:
		return CLIP_IDLE
	if speed < walk_limit:
		return CLIP_WALK
	return CLIP_RUN


static func flinch_scale(tier: int) -> float:
	var t: int = clampi(tier, 0, TIER_FLINCH.size() - 1)
	var value: float = TIER_FLINCH[t]
	return value


# Whether a hit plays any reaction at all on a boss of this tier.
static func reacts_to(tier: int, result: HitResult) -> bool:
	if tier == BossDefinition.ScaleTier.XL:
		return result != null and result.is_data_marked()
	return true


func is_arm_driver() -> bool:
	return arm_group != &""


func setup(actor: CombatActor, player: AnimationPlayer, skeleton: Skeleton3D) -> void:
	if actor == null or actor.fighter == null:
		push_warning("AnimationDriver.setup needs an actor with a fighter")
		return
	bind_fighter(actor.fighter, player, skeleton, actor)


func bind_fighter(fighter: SimFighter, player: AnimationPlayer, skeleton: Skeleton3D, actor: CombatActor = null) -> void:
	teardown()
	_actor = actor
	_fighter = fighter
	_combatant = fighter.combatant
	_executor = _combatant.ensure_arm(arm_group) if is_arm_driver() else _combatant.executor
	_player = player
	_skeleton = skeleton
	_dead_blend = null
	_reaction_layer = null
	_limb_ik = null
	_uncanny.clear()
	if skeleton != null:
		for child: Node in skeleton.get_children():
			if child is DeadBlendModifier and _dead_blend == null:
				_dead_blend = child as DeadBlendModifier
			elif child is ReactionLayerModifier and _reaction_layer == null:
				_reaction_layer = child as ReactionLayerModifier
			elif child is UncannyModifier:
				_uncanny.append(child as UncannyModifier)
			elif child is SurfaceLimbIKModifier and _limb_ik == null:
				_limb_ik = child as SurfaceLimbIKModifier
	if _reaction_layer != null and not is_arm_driver():
		_reaction_layer.flinch_strength = flinch_scale(scale_tier)
	_guard = TelegraphGuard.new()
	var ex: ActionExecutor = _executor
	ex.started.connect(_on_action_started)
	ex.ended.connect(_on_action_ended)
	ex.cue_fired.connect(_on_cue_fired)
	if _actor != null and not is_arm_driver():
		_actor.hit_taken.connect(_on_hit_taken)
	_bound = true


func teardown() -> void:
	if not _bound:
		return
	_bound = false
	if _executor != null:
		var ex: ActionExecutor = _executor
		if ex.started.is_connected(_on_action_started):
			ex.started.disconnect(_on_action_started)
		if ex.ended.is_connected(_on_action_ended):
			ex.ended.disconnect(_on_action_ended)
		if ex.cue_fired.is_connected(_on_cue_fired):
			ex.cue_fired.disconnect(_on_cue_fired)
	if _actor != null and is_instance_valid(_actor) and _actor.hit_taken.is_connected(_on_hit_taken):
		_actor.hit_taken.disconnect(_on_hit_taken)
	_actor = null
	_fighter = null
	_combatant = null
	_executor = null
	_pending_clip = &""
	_cinematic_clip = &""
	_recovery_clip = &""


func _exit_tree() -> void:
	teardown()


func play_cut(clip: StringName) -> void:
	# Hard cut: capture the outgoing pose for dead blending, then play with
	# custom blend 0. A looping clip already playing is left alone.
	if _player == null or clip == &"" or not _player.has_animation(clip):
		return
	if _player.is_playing() and _player.current_animation == String(clip):
		var anim: Animation = _player.get_animation(clip)
		if anim != null and anim.loop_mode != Animation.LOOP_NONE:
			return
	if _dead_blend != null:
		_dead_blend.capture()
	_player.play(clip, 0.0)


func clip_for_action(action: ActionDefinition) -> StringName:
	if action == null or _player == null:
		return &""
	if action.animation != &"" and _player.has_animation(action.animation):
		return action.animation
	if _player.has_animation(action.action_id):
		return action.action_id
	return &""


func current_clip() -> StringName:
	return StringName(_player.current_animation) if _player != null else &""


# Length in seconds of one of this fighter's clips; 0 when it has none.
func clip_length(clip: StringName) -> float:
	if _player == null or not _player.has_animation(clip):
		return 0.0
	return _player.get_animation(clip).length


# A sequence's clip (PlayAnimationStep): starts from its beginning and holds
# until the fighter leaves the cinematic. It replaces a reaction still waiting
# for hit-stop to end. Unknown clips change nothing.
func play_cinematic(clip: StringName, speed: float = 1.0) -> bool:
	if _player == null or _combatant == null or not _player.has_animation(clip):
		return false
	_pending_clip = &""
	_recovery_clip = &""
	_cinematic_clip = clip
	_cinematic_speed = speed
	if _dead_blend != null:
		_dead_blend.capture()
	# play() on the clip already running would carry on where it is.
	_player.stop(true)
	_player.play(clip, 0.0)
	_player.speed_scale = _combatant.clock.current_scale() * speed
	return true


func is_playing_cinematic() -> bool:
	return _cinematic_clip != &""


# Out of a special (S3.7e): leaves the cinematic clip and cuts into `clip`
# (dead blending absorbs the jump). A clip that does not loop holds until it
# ends, unless an action, a hit reaction or death comes first; a looping one
# (locomotion) is only the cut. Unknown clips change nothing.
func play_recovery(clip: StringName) -> void:
	if _player == null or not _player.has_animation(clip):
		return
	_cinematic_clip = &""
	_pending_clip = &""
	var anim: Animation = _player.get_animation(clip)
	_recovery_clip = clip if anim.loop_mode == Animation.LOOP_NONE else &""
	if _player.current_animation == String(clip):
		# play() on the clip already running carries on where it is.
		_player.stop(true)
	play_cut(clip)


func recovery_clip() -> StringName:
	return _recovery_clip


func _on_action_started(action: ActionDefinition) -> void:
	_pending_clip = &""
	play_cut(clip_for_action(action))


func _on_action_ended(_action: ActionDefinition, _reason: StringName) -> void:
	# The next _physics_process picks the locomotion clip.
	pass


func _on_cue_fired(action: ActionDefinition, fx: FxCue) -> void:
	if _executor == null:
		return
	var ex: ActionExecutor = _executor
	if ex.action != action or not ex.is_running():
		return
	cue.emit(fx)


func _on_hit_taken(result: HitResult) -> void:
	if result == null or _combatant == null:
		return
	var reaction: int = result.reaction
	if result.killed or _combatant.is_dead():
		# Death always falls, whatever the tier of the last hit (update_frame
		# plays it once the hit-stop ends).
		return
	if reaction == HitFeel.Reaction.NONE:
		return
	if not reacts_to(scale_tier, result):
		return
	if reaction == HitFeel.Reaction.LIGHT and _reaction_layer != null:
		if _reaction_layer.react(reaction, hit_direction(result)):
			return
	var clip: StringName = reaction_clip(reaction, _combatant.is_stunned(), _combatant.is_dead())
	if clip == &"":
		return
	if _combatant.clock.is_frozen():
		# Start on the first frame after hit-stop.
		_pending_clip = clip
	else:
		_pending_clip = &""
		play_cut(clip)


func hit_direction(result: HitResult) -> Vector3:
	# Direction the blow travels: from the attacker toward the victim.
	var victim_pos: Vector3 = _fighter.position()
	if _actor != null:
		var world: CombatWorld = CombatWorld.find(_actor)
		if world != null:
			var attacker: CombatActor = world.actor_by_id(result.attacker_id)
			if attacker != null and attacker.fighter != null:
				var d: Vector3 = victim_pos - attacker.fighter.position()
				d.y = 0.0
				if d.length_squared() > 0.000001:
					return d.normalized()
	return -_fighter.forward()


func update_frame(_delta: float) -> void:
	if _combatant == null:
		return
	time_scale = _combatant.clock.current_scale()
	if _player != null:
		_player.speed_scale = time_scale
	if is_arm_driver():
		if not _executor.is_running() and not _combatant.is_dead():
			play_cut(ProceduralClips.ARM_IDLE)
		return
	if _limb_ik != null:
		_limb_ik.active = crawling
	if _dead_blend != null:
		_dead_blend.time_scale = time_scale
	if _reaction_layer != null:
		_reaction_layer.time_scale = time_scale
	for m: UncannyModifier in _uncanny:
		m.time_scale = time_scale
	var ex: ActionExecutor = _combatant.executor
	if ex.is_running():
		_guard.update(ex.action, ex.time)
	else:
		_guard.update(null, 0.0)
	_guard.apply_to(_uncanny)
	if _cinematic_clip != &"":
		if _combatant.in_cinematic:
			if _player != null:
				_player.speed_scale = time_scale * _cinematic_speed
			return
		# Out of the lock. A finisher that already played the fall must not
		# play it a second time.
		if _combatant.is_dead() and _cinematic_clip == CLIP_FALL:
			_death_played = true
		_cinematic_clip = &""
	if _combatant.is_dead():
		if not _death_played and not _combatant.clock.is_frozen():
			_death_played = true
			_pending_clip = &""
			play_cut(CLIP_FALL)
		return
	_death_played = false
	if _recovery_clip != &"":
		var holding: bool = _pending_clip == &"" and not ex.is_running() and _player != null and _player.is_playing() and _player.current_animation == String(_recovery_clip)
		if holding:
			return
		_recovery_clip = &""
	if _pending_clip != &"" and not _combatant.clock.is_frozen():
		var clip: StringName = _pending_clip
		_pending_clip = &""
		play_cut(clip)
		return
	if _pending_clip != &"":
		return
	if not ex.is_running() and not _combatant.is_stunned() and not _combatant.is_dead():
		play_cut(locomotion_for(_fighter.velocity))


func locomotion_for(velocity: Vector3) -> StringName:
	if crawling and _player != null and _player.has_animation(CLIP_CRAWL):
		return CLIP_CRAWL
	var speed: float = Vector2(velocity.x, velocity.z).length()
	return locomotion_clip(speed, idle_speed, walk_speed, hovering)


func _physics_process(delta: float) -> void:
	update_frame(delta)
