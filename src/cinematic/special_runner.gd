class_name SpecialRunner
extends RefCounted
# Runs specials in a fight (S3.7, D-09, technical design §5): confirm, clash,
# alignment, the choice of full, snap or finisher sequence, the damage split
# with lethality checks, brace and resonance prompts, the bypass for giant,
# airborne and wall-pinned targets, and the exit. One per fight; the owner
# calls step(results, dt) right after every CombatSimulation.step() with the
# hits that step resolved, at the fixed 60 Hz rate (D-03).
#
# Openers are ordinary actions: register_special() names the specials each
# fighter owns, and the runner notices one when that fighter's executor runs
# its opener (PlayerBrain and BossBrain start them as they start any action).
#
#   clash     two opposing openers whose armour begins within clash_window
#             of each other, with the fighters within clash_range, lock both
#             fighters in a struggle of clash_duration. The first
#             press_clash() during it wins (a boss presses on its own
#             clash_answer_time); otherwise the higher meter wins (a tie goes
#             to the earlier armour). The loser
#             is pushed back and refunded clash_refund of the opener's meter
#             cost; the winner's special confirms on the loser.
#   confirm   a clean hit of the opener (HIT or POSTURE_BROKEN). A target the
#             special bypasses (giant, airborne, wall-pinned) takes an
#             in-arena burst of burst_share of its max HP instead. Otherwise
#             the cinematic lock is acquired; when it is not free the hit
#             stays an ordinary hit.
#   align     the victim's spot at pair_offset from the attacker must pass
#             clearance_check; on failure the confirm becomes a heavy stagger
#             with no cinematic.
#   lock      both fighters stop, enter the cinematic and are invulnerable to
#             everything outside it; the victim is placed at the pair offset,
#             facing the attacker; bystanders' clocks run at
#             bystander_time_scale.
#   damage    the special's share of the victim's max HP (low_hp_share while
#             the attacker is below low_hp_threshold): confirm_split of it at
#             the confirm, the rest in the sequence's DamageSteps (SpecialStage).
#             Every hit checks lethality.
#   sequence  the first use per (special, phase) or a lethal one plays full,
#             repeats play the snap cut, and a lethal one plays the finisher
#             when the special has one (SpecialDefinition.sequence_for).
#   prompts   PromptSteps in the sequence; press() answers them. A
#             RESONANCE_RESULT that came out true for a player attacker adds
#             the RESONANCE prompt window's effect of the victim's max posture.
#   exit      every way out goes through _exit(): both leave the cinematic,
#             stay invulnerable invuln_after seconds more, bystanders get
#             their clocks back and the lock is freed. abort(reason) is
#             idempotent.
#
# Lock points and climbing (S3.7c, D-30):
#   lock point  a special with lock_point_target, on a target it would bypass
#             as a giant, locks onto the target's lock point nearest the hit
#             (lock_points_of, within lock_point_reach). The victim is not
#             moved; the attacker is placed on its floor facing the lock
#             point, pair_offset's horizontal length away, and the clearance
#             check is made at the attacker's spot. The stage fixes the victim
#             (the sequence cannot move it) and names the LOCK_POINT anchor.
#             No lock point in reach, or no room for the attacker: the burst.
#   climbing  with `climb` set, an attacker on a climb zone can lock only the
#             body it climbs, through a lock point; it is not moved (the stage
#             fixes it and the climb keeps placing it), its grip holds during
#             the lock, and at the exit it stays on its zone, or lets go when
#             the special has release_climb (a dead body drops it anyway). Any
#             other special from a climb is a burst. A climbing victim hangs
#             off a body with no floor for the pair: it counts as airborne.
#
# SpecialDirector (S3.7b) owns the runner in a scene: it steps it after the
# CombatWorld, fills clearance_check and phase_provider, and routes the
# stage's camera, clip, prompt and time-scale requests.

signal clash_started(first_id: StringName, second_id: StringName)
# The clash's first press was taken (the player's or a boss's answer).
signal clash_press_taken(fighter_id: StringName)
signal clash_ended(winner_id: StringName, loser_id: StringName)
signal confirmed(attacker_id: StringName, victim_id: StringName, special: SpecialDefinition)
signal burst_landed(attacker_id: StringName, victim_id: StringName, hp: float)
signal alignment_failed(attacker_id: StringName, victim_id: StringName)
signal lock_started(attacker_id: StringName, victim_id: StringName, sequence: CinematicSequence)
signal lock_ended(attacker_id: StringName, victim_id: StringName, reason: StringName)

# The prompt result a resonance PromptStep stores (result_id or label).
const RESONANCE_RESULT: StringName = &"resonance"
const ABORT_REQUESTED: StringName = &"aborted"
const END_NO_SEQUENCE: StringName = &"no_sequence"
# A failed alignment staggers the victim this long (seconds).
const ALIGN_FAIL_STAGGER: float = 0.8
# How far the clash loser is pushed (metres).
const CLASH_PUSHBACK: float = 2.0
const EPSILON: float = 0.0001


# One opener seen running: whose, which special, and when its armour began.
class Opener:
	extends RefCounted
	var fighter_id: StringName = &""
	var special: SpecialDefinition
	var run_serial: int = -1
	var armour_time: float = -1.0


var sim: CombatSimulation
var lock: CinematicLock = CinematicLock.new()
var sequencer: Sequencer = Sequencer.new()
var stage: SpecialStage = null
# Callable(position: Vector3, radius: float) -> bool; empty = always clear.
var clearance_check: Callable = Callable()
# Callable(fighter: SimFighter) -> bool; empty = nobody is wall-pinned.
var wall_pinned_check: Callable = Callable()
# Callable() -> int, the boss's current phase; empty = phase 0. The
# encounter (S3.8) sets it.
var phase_provider: Callable = Callable()
# Callable(victim: SimFighter) -> Array of Dictionary with "socket"
# (StringName) and "position" (Vector3), as CombatActor.lock_points() gives
# them; empty = no lock points (S3.7c).
var lock_points_of: Callable = Callable()
# The fight's climbing (CombatWorld.climbing); null = nobody climbs (S3.7c).
var climb: ClimbCoordinator = null
# Seconds since the runner began, on the fixed step.
var time: float = 0.0

var _specials: Dictionary = {}
var _openers: Dictionary = {}
var _used: Dictionary = {}
var _invuln_left: Dictionary = {}
var _slowed: Dictionary = {}
var _special: SpecialDefinition = null
var _clash_left: float = 0.0
var _clash_time: float = 0.0
var _clash: Array = []
var _clash_press: StringName = &""
# The attacker of the running special when it climbs (S3.7c).
var _climber_id: StringName = &""


func _init(simulation: CombatSimulation = null) -> void:
	sim = simulation
	sequencer.finished.connect(_on_sequence_finished)


func register_special(fighter_id: StringName, special: SpecialDefinition) -> void:
	if special == null or special.opener == null:
		return
	if not _specials.has(fighter_id):
		_specials[fighter_id] = []
	var list: Array = _specials[fighter_id]
	if not list.has(special):
		list.append(special)


func is_locked() -> bool:
	return lock.is_held()


func in_clash() -> bool:
	return lock.kind == CinematicLock.KIND_CLASH


# Times this special has played in the given phase.
func uses(fighter_id: StringName, special: SpecialDefinition, phase: int) -> int:
	var n: int = _used.get(_use_key(fighter_id, special, phase), 0)
	return n


# Answers the open prompt of the running sequence.
func press(action: StringName) -> void:
	sequencer.press(action)


# A timed input during a clash; the first one wins it.
func press_clash(fighter_id: StringName) -> void:
	if in_clash() and _clash_press == &"" and lock.involves(fighter_id):
		_clash_press = fighter_id
		clash_press_taken.emit(fighter_id)


# Seconds from the start of the running clash in which a player's press still
# comes first: up to the earliest boss answer, else the whole struggle. 0
# outside a clash.
func clash_press_window() -> float:
	if not in_clash() or _clash.size() != 2:
		return 0.0
	var first: Opener = _clash[0]
	var second: Opener = _clash[1]
	var window: float = maxf(first.special.clash_duration, second.special.clash_duration)
	for o: Opener in [first, second]:
		var f: SimFighter = sim.get_fighter(o.fighter_id)
		if f != null and not f.combatant.is_player and o.special.clash_answer_time >= 0.0:
			window = minf(window, o.special.clash_answer_time)
	return window


func abort(reason: StringName = ABORT_REQUESTED) -> void:
	if sequencer.is_running():
		sequencer.abort(reason)
	elif lock.is_held():
		_exit(reason)


func step(results: Array[HitResult], dt: float) -> void:
	if sim == null:
		return
	time += dt
	_tick_invulnerability(dt)
	if sequencer.is_running():
		sequencer.tick(dt)
	if in_clash():
		_tick_clash(dt)
	# Hits first, against the openers seen last step: an opener whose last
	# active frame lands as it ends still confirms.
	for r: HitResult in results:
		_on_hit(r)
	_watch_openers()


# --- Openers and clash ----------------------------------------------------------

func _opener_of(f: SimFighter) -> SpecialDefinition:
	var ex: ActionExecutor = f.combatant.executor
	if ex.action == null or not ex.is_running():
		return null
	var list: Array = _specials.get(f.id, [])
	for s: SpecialDefinition in list:
		if s.opener == ex.action or s.opener.action_id == ex.action.action_id:
			return s
	return null


func _watch_openers() -> void:
	for f: SimFighter in sim.fighters:
		var special: SpecialDefinition = _opener_of(f)
		if special == null:
			_openers.erase(f.id)
			continue
		var serial: int = f.combatant.executor.run_serial
		var o: Opener = _openers.get(f.id, null)
		if o == null or o.run_serial != serial:
			o = Opener.new()
			o.fighter_id = f.id
			o.special = special
			o.run_serial = serial
			_openers[f.id] = o
		if o.armour_time < 0.0 and f.combatant.executor.state.armor != null:
			o.armour_time = time
			_check_clash(o)


func _check_clash(o: Opener) -> void:
	if lock.is_held():
		return
	var a: SimFighter = sim.get_fighter(o.fighter_id)
	for key: Variant in _openers.keys():
		var other: Opener = _openers[key]
		if other == o or other.armour_time < 0.0:
			continue
		var b: SimFighter = sim.get_fighter(other.fighter_id)
		if b == null or b.team == a.team:
			continue
		if absf(o.armour_time - other.armour_time) > o.special.clash_window + EPSILON:
			continue
		var reach: float = minf(o.special.clash_range, other.special.clash_range)
		if a.xform.origin.distance_to(b.xform.origin) > reach + EPSILON:
			continue
		_begin_clash(b, a, other, o)
		return


# `first` entered armour first.
func _begin_clash(first: SimFighter, second: SimFighter, first_opener: Opener, second_opener: Opener) -> void:
	if not lock.acquire(first, second, CinematicLock.KIND_CLASH):
		return
	_clash = [first_opener, second_opener]
	_clash_left = maxf(first_opener.special.clash_duration, second_opener.special.clash_duration)
	_clash_press = &""
	_clash_time = 0.0
	for f: SimFighter in [first, second]:
		_enter(f)
	_slow_bystanders()
	clash_started.emit(first.id, second.id)


func _tick_clash(dt: float) -> void:
	_clash_left -= dt
	_clash_time += dt
	_boss_clash_answers()
	if _clash_left > EPSILON:
		return
	var first_opener: Opener = _clash[0]
	var second_opener: Opener = _clash[1]
	var first: SimFighter = sim.get_fighter(first_opener.fighter_id)
	var second: SimFighter = sim.get_fighter(second_opener.fighter_id)
	var first_wins: bool = true
	if _clash_press != &"":
		first_wins = _clash_press == first.id
	elif second.combatant.meter.value > first.combatant.meter.value + EPSILON:
		first_wins = false
	var winner: SimFighter = first if first_wins else second
	var loser: SimFighter = second if first_wins else first
	var win_special: SpecialDefinition = first_opener.special if first_wins else second_opener.special
	var lose_special: SpecialDefinition = second_opener.special if first_wins else first_opener.special
	_clash = []
	_exit(&"clash")
	loser.combatant.meter.refund(lose_special.clash_refund * _paid(lose_special))
	loser.add_knockback(winner.direction_to(loser) * CLASH_PUSHBACK)
	clash_ended.emit(winner.id, loser.id)
	_openers.erase(winner.id)
	_openers.erase(loser.id)
	_confirm(winner, loser, win_special, loser.position() + Vector3.UP * 1.2)


# Each boss in the clash presses on its special's clash_answer_time; the
# player has to press first (S3.7b).
func _boss_clash_answers() -> void:
	if _clash_press != &"":
		return
	for o: Opener in _clash:
		var f: SimFighter = sim.get_fighter(o.fighter_id)
		if f == null or f.combatant.is_player or o.special.clash_answer_time < 0.0:
			continue
		if _clash_time >= o.special.clash_answer_time - EPSILON:
			press_clash(f.id)
			return


func _paid(special: SpecialDefinition) -> float:
	return special.opener.meter_cost if special.opener.meter_cost > 0.0 else special.meter_cost


# --- Confirm --------------------------------------------------------------------

func _on_hit(r: HitResult) -> void:
	if r.outcome != HitResult.Outcome.HIT and r.outcome != HitResult.Outcome.POSTURE_BROKEN:
		return
	var o: Opener = _openers.get(r.attacker_id, null)
	if o == null or r.action_id != o.special.opener.action_id or r.arm_group != &"":
		return
	var attacker: SimFighter = sim.get_fighter(r.attacker_id)
	var victim: SimFighter = sim.get_fighter(r.defender_id)
	if attacker == null or victim == null or victim.combatant.is_dead():
		return
	_openers.erase(r.attacker_id)
	_confirm(attacker, victim, o.special, r.point)


func bypass_flags(victim: SimFighter) -> int:
	var flags: int = 0
	if victim.combatant.stats.mass_class == CombatantStats.MassClass.GIANT:
		flags |= SpecialDefinition.BYPASS_GIANT
	if victim.combatant.airborne:
		flags |= SpecialDefinition.BYPASS_AIRBORNE
	if wall_pinned_check.is_valid() and bool(wall_pinned_check.call(victim)):
		flags |= SpecialDefinition.BYPASS_WALL_PINNED
	if _climbed_body(victim) != &"":
		flags |= SpecialDefinition.BYPASS_AIRBORNE
	return flags


# The body `f` climbs, or empty.
func _climbed_body(f: SimFighter) -> StringName:
	if climb == null:
		return &""
	return climb.climbed_body(f.id)


# The victim's lock point nearest `near` within the special's reach, as
# {"socket", "position"}; empty when there is none.
func lock_point_for(victim: SimFighter, special: SpecialDefinition, near: Vector3) -> Dictionary:
	if not lock_points_of.is_valid():
		return {}
	var points: Array = lock_points_of.call(victim)
	var best: Dictionary = {}
	var best_d: float = special.lock_point_reach + EPSILON
	for p: Dictionary in points:
		var socket: StringName = p.get("socket", &"")
		if socket == &"":
			continue
		var at: Vector3 = p.get("position", Vector3.ZERO)
		var d: float = at.distance_to(near)
		if d <= best_d:
			best_d = d
			best = {"socket": socket, "position": at}
	return best


func _confirm(attacker: SimFighter, victim: SimFighter, special: SpecialDefinition, hit_point: Vector3) -> void:
	if victim.combatant.is_dead() or attacker.combatant.is_dead():
		return
	var max_hp: float = victim.combatant.health.max_hp
	var flags: int = bypass_flags(victim)
	var point: Dictionary = {}
	if special.lock_point_target and (flags & SpecialDefinition.BYPASS_GIANT) != 0:
		point = lock_point_for(victim, special, hit_point)
		if not point.is_empty():
			flags &= ~SpecialDefinition.BYPASS_GIANT
	var climbed: StringName = _climbed_body(attacker)
	var bypass: bool = (flags & special.bypass_for) != 0
	if climbed != &"" and (point.is_empty() or climbed != victim.id):
		bypass = true
	if bypass:
		_burst(attacker, victim, special)
		return
	if not lock.acquire(attacker, victim):
		return
	var anchor_xform: Transform3D = attacker.xform.orthonormalized()
	if point.is_empty():
		var spot: Vector3 = anchor_xform * special.pair_offset
		if clearance_check.is_valid() and not bool(clearance_check.call(spot, special.clearance_radius)):
			lock.release()
			victim.combatant.begin_stun(ALIGN_FAIL_STAGGER)
			alignment_failed.emit(attacker.id, victim.id)
			return
		_special = special
		_enter(attacker)
		_enter(victim)
		var facing: Vector3 = anchor_xform.origin - spot
		facing.y = 0.0
		victim.xform = Transform3D(victim.xform.basis.orthonormalized(), spot)
		if facing.length_squared() > EPSILON:
			victim.face(facing.normalized())
	else:
		var lock_at: Vector3 = point["position"]
		if climbed == &"":
			var placed: Transform3D = _facing_lock_point(attacker, special, lock_at)
			if clearance_check.is_valid() and not bool(clearance_check.call(placed.origin, special.clearance_radius)):
				lock.release()
				_burst(attacker, victim, special)
				return
			anchor_xform = placed
		_special = special
		_enter(attacker)
		_enter(victim)
		attacker.xform = anchor_xform
		if climbed != &"":
			_climber_id = attacker.id
	_slow_bystanders()
	confirmed.emit(attacker.id, victim.id, special)
	# A listener may abort the lock from these signals; stop there if so.
	if not _holds(attacker, victim):
		return
	var total: float = special.share_for(attacker.combatant.health.ratio()) * max_hp
	var at_confirm: float = total * special.confirm_split
	var lethal: bool = victim.combatant.health.hp <= total + EPSILON
	var lethal_on_confirm: bool = victim.combatant.health.hp <= at_confirm + EPSILON
	var phase: int = _phase()
	var first_in_phase: bool = uses(attacker.id, special, phase) == 0
	_used[_use_key(attacker.id, special, phase)] = uses(attacker.id, special, phase) + 1
	var seq: CinematicSequence = special.sequence_for(first_in_phase, lethal, phase)
	if lethal_on_confirm and special.finisher_sequence == null:
		seq = null
	victim.combatant.health.damage(at_confirm)
	stage = SpecialStage.new(attacker, victim, anchor_xform, total - at_confirm)
	if not point.is_empty():
		stage.lock_point_socket = point["socket"]
		stage.lock_point = point["position"]
		stage.fix(victim.id)
	if climbed != &"":
		stage.fix(attacker.id)
	lock_started.emit(attacker.id, victim.id, seq)
	if not _holds(attacker, victim):
		return
	if seq == null:
		_exit(END_NO_SEQUENCE)
		return
	sequencer.play(seq, stage)


func _burst(attacker: SimFighter, victim: SimFighter, special: SpecialDefinition) -> void:
	var burst: float = special.burst_share * victim.combatant.health.max_hp
	victim.combatant.health.damage(burst)
	burst_landed.emit(attacker.id, victim.id, burst)


# The attacker on its own floor, facing the lock point horizontally, at
# pair_offset's horizontal length from it.
func _facing_lock_point(attacker: SimFighter, special: SpecialDefinition, lock_at: Vector3) -> Transform3D:
	var here: Vector3 = attacker.position()
	var flat: Vector3 = Vector3(lock_at.x - here.x, 0.0, lock_at.z - here.z)
	var forward: Vector3 = flat.normalized() if flat.length_squared() > EPSILON else attacker.forward()
	var reach: float = Vector2(special.pair_offset.x, special.pair_offset.z).length()
	var spot: Vector3 = Vector3(lock_at.x, here.y, lock_at.z) - forward * reach
	var basis: Basis = Basis.looking_at(forward, Vector3.UP)
	return Transform3D(basis, spot)


func _holds(attacker: SimFighter, victim: SimFighter) -> bool:
	return lock.kind == CinematicLock.KIND_SPECIAL and lock.attacker_id == attacker.id and lock.victim_id == victim.id


func _phase() -> int:
	if phase_provider.is_valid():
		var p: int = phase_provider.call()
		return p
	return 0


func _use_key(fighter_id: StringName, special: SpecialDefinition, phase: int) -> String:
	return "%s|%s|%d" % [fighter_id, special.special_id, phase]


# --- Lock and exit ----------------------------------------------------------------

func _enter(f: SimFighter) -> void:
	var c: Combatant = f.combatant
	c.stop_all(ActionExecutor.END_INTERRUPTED)
	c.in_cinematic = true
	c.cinematic_invulnerable = true
	_invuln_left.erase(f.id)
	f.velocity = Vector3.ZERO
	f.knockback_velocity = Vector3.ZERO


# Bystanders run on CombatClock.lock_scale, never base_scale, so whatever
# changes base_scale during the lock keeps its change after the exit.
func _slow_bystanders() -> void:
	var scale_by: float = _special.bystander_time_scale if _special != null else _clash_scale()
	# Projectiles and hazards run with the bystanders (TD §5).
	sim.lock_scale = scale_by
	for f: SimFighter in sim.fighters:
		if lock.involves(f.id) or _slowed.has(f.id):
			continue
		_slowed[f.id] = true
		f.combatant.clock.lock_scale = scale_by


func _clash_scale() -> float:
	if _clash.size() == 2:
		var o: Opener = _clash[0]
		return o.special.bystander_time_scale
	return 0.05


func _restore_bystanders() -> void:
	sim.lock_scale = 1.0
	for key: Variant in _slowed.keys():
		var f: SimFighter = sim.get_fighter(key)
		if f != null:
			f.combatant.clock.lock_scale = 1.0
	_slowed.clear()


func _on_sequence_finished(reason: StringName) -> void:
	if stage == null:
		return
	var attacker: SimFighter = stage.attacker
	var victim: SimFighter = stage.victim
	if _special != null and attacker.combatant.is_player and sequencer.result(RESONANCE_RESULT) and not victim.combatant.is_dead():
		victim.combatant.posture.add(_resonance_effect(_special) * victim.combatant.posture.max_value)
	_exit(reason)


func _resonance_effect(special: SpecialDefinition) -> float:
	for w: PromptWindow in special.prompts:
		if w != null and w.kind == PromptWindow.Kind.RESONANCE:
			return w.effect
	return 0.0


func _exit(reason: StringName) -> void:
	if not lock.is_held():
		return
	var attacker_id: StringName = lock.attacker_id
	var victim_id: StringName = lock.victim_id
	var tail: float = _special.invuln_after if _special != null else 0.0
	for id: StringName in [attacker_id, victim_id]:
		var f: SimFighter = sim.get_fighter(id)
		if f == null:
			continue
		f.combatant.in_cinematic = false
		if tail > 0.0:
			_invuln_left[id] = tail
		else:
			f.combatant.cinematic_invulnerable = false
	_restore_bystanders()
	var release: bool = _special != null and _special.release_climb
	var climber: StringName = _climber_id
	_climber_id = &""
	lock.release()
	_special = null
	stage = null
	_clash = []
	if release and climber != &"" and climb != null:
		climb.drop(climber)
	lock_ended.emit(attacker_id, victim_id, reason)


func _tick_invulnerability(dt: float) -> void:
	for key: Variant in _invuln_left.keys():
		var left: float = _invuln_left[key]
		left -= dt
		if left > EPSILON:
			_invuln_left[key] = left
			continue
		_invuln_left.erase(key)
		var f: SimFighter = sim.get_fighter(key)
		if f != null and not lock.involves(f.id):
			f.combatant.cinematic_invulnerable = false
