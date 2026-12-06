class_name BossBrain
extends FighterBrain
# The boss brain (S3.5, D-17, technical design §6.2). It ties the parts built
# in S3.1-S3.4 together:
#
#   a state machine   INTRO -> combat {NEUTRAL, ACTING, STAGGERED,
#                     POSTURE_BROKEN} / CINEMATIC / PHASE_TRANSITION / TRACK
#                     -> DEAD, decided again at the top of every think();
#   phases            chosen from HP (BossDefinition phases, skipping those
#                     above the run's tier); a change waits until the body is
#                     free and never interrupts a cinematic, applies the
#                     phase's posture and reaction settings, and waits for
#                     the encounter to play the phase's transition sequence;
#   a goal stack      in neutral the scorer picks a move from the phase pool
#                     (MoveScorer with a MoveContext filled through the
#                     fairness gates) and the brain pushes Approach -> Attack
#                     -> Recover (the idle gap), ShakeOff for a climbing
#                     player, ContestDevice for a device in use; with nothing
#                     to pick it walks to the nearest band or strafes;
#   OnIf branches     at each branch marker of the running move the brain
#                     samples a BranchContext and may chain into the rule's
#                     next action (one step after the marker: markers fire
#                     inside the combat step, after think());
#   enrage            at the phase's HP threshold, after its timer, or when
#                     the encounter calls enrage_now(): cooldowns run
#                     cadence_mult faster and idle gaps shrink; frame data
#                     never changes;
#   motion tracks     play_track() hands the body to a MotionTrackPlayer
#                     (S3.13); ATTACK windows start their action, other
#                     windows are reported; control comes back at the
#                     track's end, at a chosen window kind, or on release;
#   arm groups        many-armed bosses swing arm-group moves on their own
#                     timers, at most max_arms_active at once;
#   attack tokens     in an encounter (S3.8, D-32) an attack, a device contest
#                     or an arm swing needs a token from attack_tokens; without
#                     one the boss closes in or circles. The token goes back at
#                     the attack's recovery. Shake-offs need none, and a
#                     scripted track attack is never refused.
#
# Fairness (D-17): the punish boost and PLAYER_HEALING branches only see what
# Fairness lets through, and during a move's wind-up the branch context has no
# vulnerability at all, so a wind-up never cancels into an instant punish.
#
# Time: everything is measured on the boss's own clock (SimFighter.scaled_dt
# of the previous step, as the goal stack does), so hit-stop pauses it.
# Gameplay randomness uses the encounter's DeterministicRng.
#
# Upper layers listen to the signals. CombatActor copies phase_index each step
# (its lock points follow it). The encounter (S3.8) calls begin_fight(),
# finish_transition(), enrage_now(), request_phase(), stand_down() and
# restore_phase(), shares attack_tokens, device_states and downed_actors, and
# leaves device_positions to S3.15; S3.13b sets player_climbing.

signal state_changed(from_state: State, to_state: State)
signal phase_changed(from_index: int, to_index: int)
# The encounter plays `sequence` and then calls finish_transition().
signal phase_transition_started(index: int, sequence: CinematicSequence)
signal enraged(index: int)
signal move_chosen(entry: BossMoveEntry)
signal branch_taken(from_action: ActionDefinition, rule: BranchRule)
signal track_started(track: MotionTrackDef)
signal track_ended(track: MotionTrackDef)
# Every window of a running track, on entry and on exit. S3.13b turns
# SHAKE_OFF entries into ClimbState.shake(window.shake_strength).
signal track_window(window: MotionWindowDef, entered: bool)

enum State { INTRO, NEUTRAL, ACTING, STAGGERED, POSTURE_BROKEN, CINEMATIC, PHASE_TRANSITION, TRACK, DEAD }

const EPSILON: float = 0.0001
# The player counts as overhead when this far above the boss's own floor
# plane (along the boss's up axis) and this steep above it.
const OVERHEAD_MIN_HEIGHT: float = 1.0
const OVERHEAD_ELEVATION_DEG: float = 45.0
# Strafes when nothing can be picked, in seconds.
const STRAFE_MIN: float = 0.6
const STRAFE_MAX: float = 1.4
# A clinging boss with no overhead move to make waits this long, in seconds,
# before it looks again (S3.F3e).
const CLING_WAIT: float = 0.3
# A clinging boss whose up axis has a world-up part below this hangs from a
# ceiling, past the bend from the wall (about 25° from straight down).
const CEILING_DOT: float = -0.9
# Without an attack token the boss closes to this far outside the move's band.
const HOLD_BACK_MARGIN: float = 1.5
# How far outside its hover band a floating boss may drift before it rises or
# sinks back (metres).
const HOVER_SLACK: float = 0.05
# Longest wait for finish_transition() before the brain goes on alone.
const TRANSITION_TIMEOUT: float = 20.0

var definition: BossDefinition
var rng: DeterministicRng
# Moveset tier of this run (RunScaling), 0-3.
var tier: int = 0
# The fighter to fight; empty = the nearest enemy.
var target_id: StringName = &"player"
var fairness: Fairness
var stack: GoalStack = GoalStack.new()
var track_player: MotionTrackPlayer = MotionTrackPlayer.new()
# Shared by the actors of an encounter; null = no limit.
var attack_tokens: AttackTokens = null

# Movement, in m/s, and the hover band: copied from the definition
# (BossDefinition.walk_speed ... hover_max, S3.F3b); an encounter or a test
# may still change them after.
var walk_speed: float = 2.0
var strafe_speed: float = 1.5
var hover_speed: float = 2.0
var floor_height: float = 0.0
# A floating boss keeps this height band (metres above floor_height); a
# maximum of 0 means it walks.
var hover_min: float = 0.0
var hover_max: float = 0.0
# How long a player's dodge stays in the branch context (seconds).
var dodge_memory: float = 0.6

# Arm groups (many-armed bosses): reach and angle in which an arm swings, the
# gap between one arm's moves, and how many arms may swing at once.
var arm_reach: float = 4.0
var arm_angle_deg: float = 90.0
var arm_gap_min: float = 1.6
var arm_gap_max: float = 3.0
var max_arms_active: int = 1

# Facts the encounter and other systems keep current.
var player_climbing: bool = false
var device_states: Dictionary = {}
var device_positions: Dictionary = {}
var downed_actors: Array[StringName] = []
# Set by the encounter while an arena transit moves the fight (S3.9).
var held: bool = false

var state: State = State.NEUTRAL
# Index into definition.phases.
var phase_index: int = 0
var is_enraged: bool = false
# Seconds on the boss's clock since the fight began and since this phase began.
var fight_time: float = 0.0
var phase_time: float = 0.0

var _cooldowns: Dictionary = {}
var _last_action_id: StringName = &""
var _repeat_count: int = 0
# [ActionDefinition, int] pairs queued by the executor's marker signal.
var _pending_markers: Array = []
var _pending_windows: Array = []
var _pending_phase: int = -1
# True from a phase change until its transition ends. Kept apart from `state`
# because a track the transition sequence plays (TRACK), or a cinematic or
# stagger on that track, must not end the transition or leave posture immune.
var _in_transition: bool = false
var _transition_waiting: bool = false
var _transition_time: float = 0.0
var _forced_enrage: bool = false
var _track_return_kind: int = -1
var _track_done: bool = false
# Where the idle track (BossDefinition.idle_track, S3.F3) stopped.
var _idle_resume_at: float = 0.0
var _dodge: BranchContext.Dodge = BranchContext.Dodge.NONE
var _dodge_time: float = -999.0
var _dodge_serial: int = -1
var _arm_timers: Dictionary = {}
var _base_posture_max: float = -1.0
var _base_posture_regen: float = 1.0
var _bound_executor: int = 0
var _was_climbing: bool = false
var _was_clinging: bool = false
var _seen_device: StringName = &""
var _seen_exposure: StringName = &""


func _init(boss: BossDefinition = null, generator: DeterministicRng = null, run_tier: int = 0) -> void:
	definition = boss if boss != null else BossDefinition.new()
	rng = generator if generator != null else DeterministicRng.new(0)
	tier = run_tier
	walk_speed = definition.walk_speed
	strafe_speed = definition.strafe_speed
	hover_speed = definition.hover_speed
	hover_min = definition.hover_min
	hover_max = definition.hover_max
	fairness = Fairness.new(_reaction_for(0))
	fairness.eye_height = maxf(definition.height * 0.9, 1.0)
	track_player.window_entered.connect(_on_window_entered)
	track_player.window_exited.connect(_on_window_exited)
	track_player.finished.connect(_on_track_finished)


# Holds the boss still until begin_fight() (the encounter's intro).
func hold_for_intro() -> void:
	_set_state(State.INTRO)


func begin_fight() -> void:
	if state == State.INTRO:
		_set_state(State.NEUTRAL)


# The encounter signals that the phase's transition sequence has ended.
func finish_transition() -> void:
	_transition_waiting = false


# True while the phase's transition sequence is still playing.
func is_awaiting_transition() -> bool:
	return _transition_waiting


# Enrage now and for the rest of the fight (summoned parts died).
func enrage_now() -> void:
	_forced_enrage = true


func is_enrage_forced() -> bool:
	return _forced_enrage


# Asks for a later phase whatever HP says (a trigger on an actor down, S3.8).
# Like an HP threshold: only forward, never above the run's tier, and the
# change waits for a free body.
func request_phase(index: int) -> bool:
	if state == State.DEAD or index <= maxi(phase_index, _pending_phase) or index >= definition.phases.size():
		return false
	var wanted: BossPhaseDefinition = definition.phases[index]
	if wanted == null or wanted.min_run_tier > tier:
		return false
	_pending_phase = index
	return true


# For a checkpoint restore, before the first think(): the boss is in phase
# `index` with no transition.
func restore_phase(index: int) -> void:
	phase_index = clampi(index, 0, maxi(definition.phases.size() - 1, 0))
	_pending_phase = -1
	fairness.config = _reaction_for(phase_index)


# The fight is over (S3.8): drop everything and hold still until a new
# begin_fight().
func stand_down() -> void:
	if state == State.DEAD:
		return
	stack.clear()
	_pending_markers.clear()
	_end_track()
	_in_transition = false
	_transition_waiting = false
	_set_state(State.INTRO)


func current_phase() -> BossPhaseDefinition:
	if phase_index < 0 or phase_index >= definition.phases.size():
		return null
	return definition.phases[phase_index]


func cooldown_left(action_id: StringName) -> float:
	var left: float = _cooldowns.get(action_id, 0.0)
	return left


func last_action_id() -> StringName:
	return _last_action_id


func repeat_count() -> int:
	return _repeat_count


# Hands the body to a motion track of the boss. Control comes back when a
# track that does not loop ends, when a window of kind `return_on`
# (MotionWindowDef.Kind, -1 = none) opens, or on release_track(). During a
# phase transition (a motion-track step of its sequence) the body goes back
# to the transition, which still waits for finish_transition().
func play_track(track_id: StringName, return_on: int = -1, start_time: float = 0.0) -> bool:
	var track: MotionTrackDef = _track(track_id)
	if track == null or state == State.DEAD:
		return false
	_end_track()
	stack.clear()
	_pending_markers.clear()
	_pending_windows.clear()
	_track_return_kind = return_on
	_track_done = false
	_set_state(State.TRACK)
	track_player.play(track, start_time)
	track_started.emit(track)
	return true


func release_track() -> void:
	if state != State.TRACK:
		return
	_end_track()
	_set_state(State.PHASE_TRANSITION if _in_transition else State.NEUTRAL)


# Stops a running track and reports it, whatever takes the body from it
# (release, a stagger, a posture break, a cinematic, a phase change, death),
# so whoever drives an external_motion body (S3.13b) always hears
# track_ended. The caller sets the next state.
func _end_track() -> void:
	if state != State.TRACK:
		return
	var track: MotionTrackDef = track_player.track
	if track != null and track.track_id == definition.idle_track:
		_idle_resume_at = track_player.time
	track_player.stop()
	_pending_windows.clear()
	_track_done = false
	track_ended.emit(track)


func think(fighter: SimFighter, sim: CombatSimulation, _dt: float) -> void:
	_decide(fighter, sim)
	_return_token(fighter)


func _decide(fighter: SimFighter, sim: CombatSimulation) -> void:
	_bind(fighter)
	var c: Combatant = fighter.combatant
	# Track armour holds only while a track plays: _run_track sets it again
	# each step, so a stagger, a posture break or a cinematic that ends the
	# track also ends its armour (S3.F3 review).
	c.track_armor = null
	var target: SimFighter = sim.get_fighter(target_id) if target_id != &"" else sim.nearest_enemy(fighter)
	var sdt: float = fighter.scaled_dt
	if c.is_dead():
		_enter_dead(fighter)
		return
	if state == State.INTRO:
		_hold(fighter, target)
		return
	# The encounter is moving the fight elsewhere (S3.9): drop the plan and
	# stand still. Timers and a running phase transition wait.
	if held:
		stack.clear()
		_pending_markers.clear()
		_end_track()
		_hold(fighter, null)
		return
	fight_time += sdt
	phase_time += sdt
	_tick_cooldowns(sdt)
	_watch_dodge(fighter, target)
	_check_phase(c)
	_check_enrage(c)
	if c.in_cinematic:
		stack.clear()
		_pending_markers.clear()
		_hold(fighter, null)
		# The phase's transition sequence may itself lock the boss in a
		# cinematic: the transition (and its poise immunity) goes on, and
		# ends only after the cinematic and finish_transition().
		_end_track()
		_set_state(State.PHASE_TRANSITION if _in_transition else State.CINEMATIC)
		return
	if _in_transition and state != State.TRACK:
		_run_transition(fighter, target, sdt)
		return
	if _pending_phase >= 0 and not _in_transition and c.can_act() and not c.executor.is_running():
		_begin_transition(fighter, target)
		return
	if c.posture.is_broken or c.stun_remaining > 0.0:
		stack.clear()
		_pending_markers.clear()
		_end_track()
		_hold(fighter, null)
		_set_state(State.POSTURE_BROKEN if c.posture.is_broken else State.STAGGERED)
		return
	if state != State.TRACK:
		_resume_idle_track(c)
	if state == State.TRACK:
		_run_track(fighter, target, sdt)
		return
	var exposed: StringName = &""
	if target != null:
		exposed = fairness.update(fighter, target, sim.los_check, rng)
	_handle_markers(fighter, target, exposed)
	_run_arms(fighter, target, sdt)
	_replan_on_change(c, target, exposed)
	# Taking hold of a surface or letting go drops a plan made for the other
	# (only while the body is free: a running drop plays out).
	if fighter.clinging != _was_clinging:
		_was_clinging = fighter.clinging
		if not c.executor.is_running():
			stack.clear()
	if stack.is_empty():
		_choose(fighter, target, exposed)
	stack.tick(_goal_context(fighter, target))
	_set_state(State.ACTING if c.executor.is_running() else State.NEUTRAL)


# --- Contexts ----------------------------------------------------------------

func move_context(fighter: SimFighter, target: SimFighter, exposed: StringName) -> MoveContext:
	var m: MoveContext = MoveContext.new()
	m.tier = tier
	m.cooldowns = _cooldowns
	m.last_action_id = _last_action_id
	m.repeat_count = _repeat_count
	m.vulnerability_tag = exposed
	m.player_climbing = player_climbing
	if target != null:
		m.distance = fighter.distance_to(target)
		m.angle_deg = angle_to(fighter, target.position())
		m.player_overhead = is_overhead(fighter, target.position())
		m.player_using_device = fairness.perceived_device(target) != &""
	return m


func branch_context(fighter: SimFighter, target: SimFighter, exposed: StringName) -> BranchContext:
	var b: BranchContext = BranchContext.new()
	var c: Combatant = fighter.combatant
	# A wind-up never cancels into an instant punish (D-17).
	var winding_up: bool = c.executor.state.phase == ActionState.Phase.STARTUP
	b.vulnerability_tag = &"" if winding_up else exposed
	b.player_climbing = player_climbing
	b.device_states = _known_device_states()
	for id: StringName in c.parts.ids():
		if c.parts.is_broken(id):
			b.broken_parts.append(id)
	b.downed_actors = downed_actors.duplicate()
	if target != null:
		b.distance = fighter.distance_to(target)
		b.angle_deg = angle_to(fighter, target.position())
		b.player_guarding = target.combatant.is_guarding()
		b.player_airborne = target.combatant.airborne
		if fight_time - _dodge_time <= dodge_memory + EPSILON:
			b.player_dodge = _dodge
	return b


# Degrees between the boss's forward and the point, in the boss's own frame
# with height along its up axis ignored (as Fairness.in_vision_cone does).
static func angle_to(boss: SimFighter, point: Vector3) -> float:
	var local: Vector3 = boss.xform.basis.orthonormalized().inverse() * (point - boss.position())
	local.y = 0.0
	if local.length_squared() < 0.000001:
		return 0.0
	return rad_to_deg(Vector3.FORWARD.angle_to(local.normalized()))


# Whether the point is steeply above the boss along its own up axis: a
# player on a ledge above, or below a crawler on the ceiling.
static func is_overhead(boss: SimFighter, point: Vector3) -> bool:
	var local: Vector3 = boss.xform.basis.orthonormalized().inverse() * (point - boss.position())
	if local.y < OVERHEAD_MIN_HEIGHT:
		return false
	var flat: float = Vector2(local.x, local.z).length()
	return rad_to_deg(atan2(local.y, flat)) >= OVERHEAD_ELEVATION_DEG


# Whether a floating boss is up and inside its band (always true for a boss
# that walks). Checked each time the brain chooses, so a boss pushed out of
# the band rises or sinks back before its next move.
func in_hover_band(fighter: SimFighter) -> bool:
	if hover_max <= 0.0:
		return true
	if not fighter.hovering:
		return false
	var above: float = fighter.position().y - floor_height
	return above >= hover_min - HOVER_SLACK and above <= hover_max + HOVER_SLACK


# --- Choosing ----------------------------------------------------------------

func _choose(fighter: SimFighter, target: SimFighter, exposed: StringName) -> void:
	if target == null or target.combatant.is_dead():
		stack.push(WaitGoal.new(0.5))
		return
	if hover_max > 0.0 and not in_hover_band(fighter):
		stack.push(HoverGoal.new(hover_min, hover_max, 0.0, 4.0))
		return
	if fighter.clinging:
		_choose_clinging(fighter, target, exposed)
		return
	var context: MoveContext = move_context(fighter, target, exposed)
	var pool: Array[BossMoveEntry] = _pool()
	var entry: BossMoveEntry = MoveScorer.pick(pool, context, rng)
	if entry == null:
		_reposition(pool, context)
		return
	var shaking: bool = entry.tags.has(MoveScorer.TAG_VS_CLIMBING) and context.player_climbing
	if not shaking and not _take_token(fighter):
		_hold_back(entry, context)
		return
	move_chosen.emit(entry)
	var gap: float = _idle_gap()
	var plan: Array = []
	if entry.tags.has(MoveScorer.TAG_VS_CLIMBING) and context.player_climbing:
		plan.append(ShakeOffGoal.new(entry.action, 1))
	elif entry.tags.has(MoveScorer.TAG_VS_DEVICE) and context.player_using_device:
		plan.append(ContestDeviceGoal.new(fairness.perceived_device(target), entry.action, maxf(entry.max_distance, 0.5)))
	else:
		if context.distance > entry.max_distance + EPSILON or context.distance < entry.min_distance - EPSILON:
			plan.append(ApproachGoal.new(entry.min_distance, entry.max_distance, 3.0))
		plan.append(AttackGoal.new(entry.action))
	plan.append(RecoverGoal.new(gap))
	stack.push_sequence(plan)


# On a wall or ceiling (S3.F3e) the crawler places the body: only vs_overhead
# moves, started where it hangs, and no walking or circling while none fits.
# They come only from a ceiling (its up axis pointing down): from a wall or a
# bend a player in front is "overhead" in its own frame, but a drop from
# there would land early and short of them.
func _choose_clinging(fighter: SimFighter, target: SimFighter, exposed: StringName) -> void:
	if fighter.xform.basis.y.normalized().y > CEILING_DOT:
		stack.push(WaitGoal.new(CLING_WAIT))
		return
	var context: MoveContext = move_context(fighter, target, exposed)
	var pool: Array[BossMoveEntry] = []
	for e: BossMoveEntry in _pool():
		if e != null and e.tags.has(MoveScorer.TAG_VS_OVERHEAD):
			pool.append(e)
	var entry: BossMoveEntry = MoveScorer.pick(pool, context, rng)
	if entry == null or not _take_token(fighter):
		stack.push(WaitGoal.new(CLING_WAIT))
		return
	move_chosen.emit(entry)
	var plan: Array = [AttackGoal.new(entry.action), RecoverGoal.new(_idle_gap())]
	stack.push_sequence(plan)


# A climber, a device in use or a fresh exposure changes what is worth doing:
# drop the plan, but only while the body is free, so a running move (and its
# wind-up) always plays out. Only a fact appearing counts; one going away
# lets the plan run on (no thrashing at the edge of the vision cone).
func _replan_on_change(c: Combatant, target: SimFighter, exposed: StringName) -> void:
	var device: StringName = fairness.perceived_device(target) if target != null else &""
	var appeared: bool = ((player_climbing and not _was_climbing)
			or (device != &"" and device != _seen_device)
			or (exposed != &"" and exposed != _seen_exposure))
	_was_climbing = player_climbing
	_seen_device = device
	_seen_exposure = exposed
	if appeared and not c.executor.is_running():
		stack.clear()


# Nothing can be picked: walk to the nearest band of a move that is ready, or
# circle while cooldowns run.
func _reposition(pool: Array[BossMoveEntry], context: MoveContext) -> void:
	var best: BossMoveEntry = null
	var best_gap: float = INF
	for entry: BossMoveEntry in pool:
		if entry == null or entry.action == null or entry.min_tier > tier:
			continue
		if context.cooldown_left(entry.action.action_id) > EPSILON:
			continue
		if entry.tags.has(MoveScorer.TAG_VS_CLIMBING) or entry.tags.has(MoveScorer.TAG_VS_DEVICE) or entry.tags.has(MoveScorer.TAG_VS_OVERHEAD):
			continue
		var off: float = maxf(maxf(entry.min_distance - context.distance, context.distance - entry.max_distance), 0.0)
		if off < best_gap:
			best_gap = off
			best = entry
	if best != null and best_gap > EPSILON:
		stack.push(ApproachGoal.new(best.min_distance, best.max_distance, 4.0))
		return
	var side: StrafeGoal.StrafeSide = StrafeGoal.StrafeSide.LEFT if rng.chance(0.5) else StrafeGoal.StrafeSide.RIGHT
	stack.push(StrafeGoal.new(rng.float_range(STRAFE_MIN, STRAFE_MAX), side))


# No token: stay in the fight without attacking.
func _hold_back(entry: BossMoveEntry, context: MoveContext) -> void:
	var far: float = entry.max_distance + HOLD_BACK_MARGIN
	if context.distance > far + EPSILON:
		stack.push(ApproachGoal.new(entry.min_distance, far, 4.0))
		return
	var side: StrafeGoal.StrafeSide = StrafeGoal.StrafeSide.LEFT if rng.chance(0.5) else StrafeGoal.StrafeSide.RIGHT
	stack.push(StrafeGoal.new(rng.float_range(STRAFE_MIN, STRAFE_MAX), side))


func _take_token(fighter: SimFighter) -> bool:
	return attack_tokens == null or attack_tokens.request_token(fighter.id)


# Gives the token back once no attack is planned or running: at the attack's
# recovery, or when something dropped the plan.
func _return_token(fighter: SimFighter) -> void:
	if attack_tokens == null or not attack_tokens.has_token(fighter.id):
		return
	if stack.contains(&"attack") or stack.contains(&"contest_device"):
		return
	for ex: ActionExecutor in fighter.combatant.all_executors():
		if ex.is_running():
			return
	attack_tokens.release_token(fighter.id)


func _pool() -> Array[BossMoveEntry]:
	var phase: BossPhaseDefinition = current_phase()
	if phase == null:
		var none: Array[BossMoveEntry] = []
		return none
	return phase.move_pool


func _entry_for(action: ActionDefinition) -> BossMoveEntry:
	for entry: BossMoveEntry in _pool():
		if entry != null and entry.action != null and (entry.action == action or entry.action.action_id == action.action_id):
			return entry
	return null


func _idle_gap() -> float:
	var phase: BossPhaseDefinition = current_phase()
	var low: float = phase.idle_gap_min if phase != null else 0.4
	var high: float = phase.idle_gap_max if phase != null else 1.2
	var gap: float = rng.float_range(low, maxf(low, high))
	return gap * _idle_gap_mult()


func _goal_context(fighter: SimFighter, target: SimFighter) -> GoalContext:
	var g: GoalContext = GoalContext.new(fighter, target)
	g.walk_speed = walk_speed
	g.strafe_speed = strafe_speed
	g.hover_speed = hover_speed
	g.floor_height = floor_height
	g.player_climbing = player_climbing
	if target != null:
		g.device_id = fairness.perceived_device(target)
		if g.device_id != &"":
			var at: Vector3 = device_positions.get(g.device_id, target.position())
			g.device_position = at
	return g


# --- Branches ----------------------------------------------------------------

func _on_marker(action: ActionDefinition, index: int) -> void:
	_pending_markers.append([action, index])


func _handle_markers(fighter: SimFighter, target: SimFighter, exposed: StringName) -> void:
	if _pending_markers.is_empty():
		return
	var markers: Array = _pending_markers.duplicate()
	_pending_markers.clear()
	var c: Combatant = fighter.combatant
	for pair: Array in markers:
		var action: ActionDefinition = pair[0]
		var index: int = pair[1]
		if c.executor.action != action:
			continue
		var entry: BossMoveEntry = _entry_for(action)
		if entry == null or entry.branches.is_empty():
			continue
		var rule: BranchRule = BranchEvaluator.choose(entry.branches, index, branch_context(fighter, target, exposed), rng)
		if rule == null or rule.next_action == null:
			continue
		if c.start_action(rule.next_action):
			fighter.warp_target_id = target.id if target != null else Goal.NO_WARP_TARGET
			fighter.action_direction = fighter.forward()
			branch_taken.emit(action, rule)
			return


func _watch_dodge(fighter: SimFighter, target: SimFighter) -> void:
	if target == null:
		return
	var ex: ActionExecutor = target.combatant.executor
	if ex.action == null or not ex.action.has_tag("dodge") or ex.run_serial == _dodge_serial:
		return
	_dodge_serial = ex.run_serial
	_dodge = BranchContext.dodge_from(target.action_direction, target.position(), fighter.position())
	_dodge_time = fight_time


func _known_device_states() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in device_states.keys():
		var id: StringName = key
		if fairness.knows_device(id):
			out[id] = device_states[key]
	return out


# --- Cooldowns and repeats -----------------------------------------------------

func _on_action_started(action: ActionDefinition) -> void:
	var id: StringName = action.action_id
	var entry: BossMoveEntry = _entry_for(action)
	if entry != null and entry.cooldown > 0.0:
		_cooldowns[id] = entry.cooldown
	if id == _last_action_id:
		_repeat_count += 1
	else:
		_last_action_id = id
		_repeat_count = 1


func _tick_cooldowns(sdt: float) -> void:
	var step: float = sdt * _cadence_mult()
	for key: Variant in _cooldowns.keys():
		var left: float = _cooldowns[key]
		_cooldowns[key] = maxf(0.0, left - step)


# --- Phases and enrage --------------------------------------------------------

# The phase HP calls for: the last one whose threshold is reached, skipping
# phases above the run's tier. Phases only move forward.
func phase_for(hp_ratio: float) -> int:
	var index: int = phase_index
	for i: int in range(phase_index + 1, definition.phases.size()):
		var p: BossPhaseDefinition = definition.phases[i]
		if p == null or p.min_run_tier > tier:
			continue
		if hp_ratio <= p.entry_hp_pct + EPSILON:
			index = i
	return index


func _check_phase(c: Combatant) -> void:
	var wanted: int = phase_for(c.health.ratio())
	if wanted > phase_index and wanted > _pending_phase:
		_pending_phase = wanted


func _begin_transition(fighter: SimFighter, target: SimFighter) -> void:
	var from_index: int = phase_index
	if state == State.TRACK:
		release_track()
	stack.clear()
	_pending_markers.clear()
	phase_index = _pending_phase
	_pending_phase = -1
	_in_transition = true
	phase_time = 0.0
	is_enraged = false
	_apply_phase(fighter.combatant)
	var phase: BossPhaseDefinition = current_phase()
	fighter.combatant.posture.immune = phase != null and phase.transition_poise_immune
	_transition_waiting = phase != null and phase.transition_sequence != null
	_transition_time = 0.0
	_set_state(State.PHASE_TRANSITION)
	phase_changed.emit(from_index, phase_index)
	if _transition_waiting:
		phase_transition_started.emit(phase_index, phase.transition_sequence)
	_check_enrage(fighter.combatant)
	_hold(fighter, target)


# The wait does not count time spent on a track (whose length bounds it).
func _run_transition(fighter: SimFighter, target: SimFighter, sdt: float) -> void:
	_set_state(State.PHASE_TRANSITION)
	_transition_time += sdt
	if _transition_waiting and _transition_time < TRANSITION_TIMEOUT:
		_hold(fighter, target)
		return
	_in_transition = false
	_transition_waiting = false
	fighter.combatant.posture.immune = false
	_set_state(State.NEUTRAL)
	_hold(fighter, target)


func _apply_phase(c: Combatant) -> void:
	var phase: BossPhaseDefinition = current_phase()
	fairness.config = _reaction_for(phase_index)
	if phase == null:
		return
	c.posture.max_value = _base_posture_max * phase.posture_max_mult
	c.posture.value = minf(c.posture.value, c.posture.max_value)
	c.posture.regen_mult = _base_posture_regen * phase.posture_regen_mult


func _reaction_for(index: int) -> ReactionConfig:
	if definition != null and index >= 0 and index < definition.phases.size():
		var phase: BossPhaseDefinition = definition.phases[index]
		if phase != null and phase.reaction_policy != null:
			return phase.reaction_policy
	return ReactionConfig.new()


func _check_enrage(c: Combatant) -> void:
	if is_enraged:
		return
	var config: EnrageConfig = _enrage_config()
	if config == null and not _forced_enrage:
		return
	var by_hp: bool = config != null and c.health.ratio() <= config.hp_threshold + EPSILON
	var by_time: bool = config != null and config.after_seconds >= 0.0 and phase_time >= config.after_seconds - EPSILON
	if _forced_enrage or by_hp or by_time:
		is_enraged = true
		enraged.emit(phase_index)


func _enrage_config() -> EnrageConfig:
	var phase: BossPhaseDefinition = current_phase()
	if phase == null or phase.enrage == null or not phase.enrage.enabled:
		return null
	return phase.enrage


func _cadence_mult() -> float:
	var config: EnrageConfig = _enrage_config()
	return config.cadence_mult if is_enraged and config != null else 1.0


func _idle_gap_mult() -> float:
	var config: EnrageConfig = _enrage_config()
	return config.idle_gap_mult if is_enraged and config != null else 1.0


# --- Motion tracks ------------------------------------------------------------

func _track(track_id: StringName) -> MotionTrackDef:
	for t: MotionTrackDef in definition.motion_tracks:
		if t != null and t.track_id == track_id:
			return t
	return null


# Walks the idle track again, from where it stopped, once the boss is free:
# no move running, no stun, no transition waiting. A root path is in arena
# space (MotionTrackDef), so the boss steps onto it where the track is.
func _resume_idle_track(c: Combatant) -> void:
	if definition.idle_track == &"" or _in_transition or _pending_phase >= 0:
		return
	if not c.can_act() or c.executor.is_running():
		return
	play_track(definition.idle_track, -1, _idle_resume_at)


func _run_track(fighter: SimFighter, target: SimFighter, sdt: float) -> void:
	fighter.velocity = Vector3.ZERO
	fighter.vertical_velocity = 0.0
	fighter.desired_facing = Vector3.ZERO
	track_player.tick(sdt)
	var track: MotionTrackDef = track_player.track
	fighter.combatant.track_armor = track.armor_at(track_player.time) if track != null else null
	if track != null and track.root_path != null and track.root_path.point_count >= 2:
		# A plain body follows the sim; an external_motion body is placed by
		# its owner from track_player.root_transform() (S3.13b).
		fighter.xform = track_player.root_transform()
	var windows: Array = _pending_windows.duplicate()
	_pending_windows.clear()
	for w: MotionWindowDef in windows:
		if w.kind == MotionWindowDef.Kind.ATTACK and w.action != null:
			# Scripted motion is never refused; it still counts when a token
			# is free, so other actors hold back.
			_take_token(fighter)
			if fighter.combatant.start_action(w.action):
				fighter.warp_target_id = target.id if target != null else Goal.NO_WARP_TARGET
				fighter.action_direction = fighter.forward()
		if _track_return_kind >= 0 and int(w.kind) == _track_return_kind:
			_track_done = true
	if _track_done:
		_track_done = false
		release_track()


func _on_window_entered(window: MotionWindowDef) -> void:
	_pending_windows.append(window)
	track_window.emit(window, true)


func _on_window_exited(window: MotionWindowDef) -> void:
	track_window.emit(window, false)


func _on_track_finished(_track_def: MotionTrackDef) -> void:
	_track_done = true


# --- Arm groups ---------------------------------------------------------------

func _run_arms(fighter: SimFighter, target: SimFighter, sdt: float) -> void:
	if definition.arm_groups.is_empty() or target == null or target.combatant.is_dead():
		return
	var c: Combatant = fighter.combatant
	var active: int = 0
	for group: ArmGroupDef in definition.arm_groups:
		if group == null:
			continue
		var ex: ActionExecutor = c.arm_executor(group.group_id)
		if ex != null and ex.is_running():
			active += 1
	var in_reach: bool = fighter.distance_to(target) <= arm_reach and angle_to(fighter, target.position()) <= arm_angle_deg
	for group: ArmGroupDef in definition.arm_groups:
		if group == null or group.moves.is_empty():
			continue
		if not _arm_timers.has(group.group_id):
			_arm_timers[group.group_id] = rng.float_range(arm_gap_min, arm_gap_max)
		var left: float = _arm_timers[group.group_id]
		left -= sdt * _cadence_mult()
		_arm_timers[group.group_id] = left
		var ex: ActionExecutor = c.arm_executor(group.group_id)
		if left > 0.0 or (ex != null and ex.is_running()) or not in_reach or active >= max_arms_active:
			continue
		if not _take_token(fighter):
			continue
		var move: ActionDefinition = group.moves[rng.int_range(0, group.moves.size() - 1)]
		if c.start_arm_action(group.group_id, move):
			active += 1
			_arm_timers[group.group_id] = rng.float_range(arm_gap_min, arm_gap_max) * _idle_gap_mult()


# --- Helpers ------------------------------------------------------------------

func _bind(fighter: SimFighter) -> void:
	var ex: ActionExecutor = fighter.combatant.executor
	if ex.get_instance_id() == _bound_executor:
		return
	_bound_executor = ex.get_instance_id()
	if not ex.started.is_connected(_on_action_started):
		ex.started.connect(_on_action_started)
	if not ex.branch_marker_reached.is_connected(_on_marker):
		ex.branch_marker_reached.connect(_on_marker)
	var posture: Posture = fighter.combatant.posture
	_base_posture_max = posture.max_value
	_base_posture_regen = posture.regen_mult
	_apply_phase(fighter.combatant)


func _hold(fighter: SimFighter, target: SimFighter) -> void:
	fighter.velocity = Vector3.ZERO
	fighter.vertical_velocity = 0.0
	fighter.desired_facing = Vector3.ZERO
	if target != null and not target.combatant.is_dead():
		fighter.desired_facing = fighter.direction_to(target)


func _enter_dead(fighter: SimFighter) -> void:
	stack.clear()
	_pending_markers.clear()
	_end_track()
	_in_transition = false
	_transition_waiting = false
	_hold(fighter, null)
	_set_state(State.DEAD)


func _set_state(next: State) -> void:
	if next == state:
		return
	var previous: State = state
	state = next
	state_changed.emit(previous, next)
