class_name ActionExecutor
extends RefCounted
# Plays one ActionDefinition on its owner's scaled clock (technical design
# §4.2). Each tick recomputes the live ActionState from the windows, fires
# cosmetic cues and branch markers whose time was crossed, and ends the action
# at total_duration plus whiff or block recovery.

signal started(action: ActionDefinition)
signal ended(action: ActionDefinition, reason: StringName)
signal cue_fired(action: ActionDefinition, cue: FxCue)
signal branch_marker_reached(action: ActionDefinition, index: int)
signal effect_triggered(action: ActionDefinition, effect_id: StringName)

const END_COMPLETE: StringName = &"complete"
const END_CANCELLED: StringName = &"cancelled"
const END_INTERRUPTED: StringName = &"interrupted"
const END_CINEMATIC: StringName = &"cinematic"

var action: ActionDefinition = null
var time: float = 0.0
var previous_time: float = 0.0
var state: ActionState = ActionState.new()
var hit_history: HitHistory = HitHistory.new()
var hit_confirmed: bool = false
var did_hit: bool = false
var was_blocked: bool = false
var hits_landed: int = 0
# Counts start() calls, so code that keeps per-run state (motion warping)
# can tell a repeat of the same action from the run before it.
var run_serial: int = 0
# Deflect windows are scaled by this factor (deflect mash decay, D-05).
var deflect_window_scale: float = 1.0

var _cues_fired: int = 0
var _sorted_cues: Array[FxCue] = []
var _markers_fired: int = 0
var _effect_fired: bool = false


func is_running() -> bool:
	return action != null


func current_id() -> StringName:
	return action.action_id if action != null else &""


func start(def: ActionDefinition) -> void:
	if def == null:
		return
	if action != null:
		stop(END_CANCELLED)
	action = def
	run_serial += 1
	time = 0.0
	previous_time = 0.0
	hit_confirmed = false
	did_hit = false
	was_blocked = false
	hits_landed = 0
	hit_history.clear()
	_cues_fired = 0
	_markers_fired = 0
	_effect_fired = false
	_sorted_cues = []
	for cue: FxCue in def.fx_cues:
		if cue != null:
			_sorted_cues.append(cue)
	_sorted_cues.sort_custom(func(a: FxCue, b: FxCue) -> bool: return a.time < b.time)
	_recompute()
	started.emit(def)
	_fire_due()


func tick(dt: float) -> void:
	if action == null:
		return
	previous_time = time
	time += dt
	var running: ActionDefinition = action
	_fire_due()
	if action != running:
		return
	_recompute()
	if time >= end_time() - 0.000001:
		_finish(END_COMPLETE)


func end_time() -> float:
	if action == null:
		return 0.0
	var t: float = action.total_duration
	if action.has_active_windows():
		if was_blocked:
			t += action.block_recovery_add
		elif not did_hit and time >= action.last_active_end():
			t += action.whiff_recovery_add
	return t


func remaining() -> float:
	return maxf(0.0, end_time() - time)


func stop(reason: StringName = END_INTERRUPTED) -> void:
	if action == null:
		return
	_finish(reason)


func can_cancel_into(tags: PackedStringArray) -> bool:
	if action == null:
		return true
	for w: CancelWindow in action.cancel_windows:
		if w != null and w.contains(time) and w.accepts(tags, hit_confirmed):
			return true
	return false


func confirm_hit() -> void:
	# Opens hit-confirm cancels without counting a hit (successful deflect).
	hit_confirmed = true


func notify_contact(blocked: bool) -> void:
	hit_confirmed = true
	hits_landed += 1
	if blocked:
		was_blocked = true
	else:
		did_hit = true


func is_hit_group_live(group: int, from_time: float, to_time: float) -> bool:
	# True when an active window of the group overlaps (from_time, to_time],
	# so windows shorter than a tick are never skipped.
	if action == null:
		return false
	for w: ActiveWindow in action.active_windows:
		if w != null and w.hit_group == group and from_time < w.end and to_time >= w.start:
			return true
	return false


func live_hit_groups() -> PackedInt32Array:
	var groups: PackedInt32Array = PackedInt32Array()
	if action == null:
		return groups
	for w: ActiveWindow in action.active_windows:
		if w != null and previous_time < w.end and time >= w.start and not groups.has(w.hit_group):
			groups.append(w.hit_group)
	return groups


func window_for_group(group: int) -> ActiveWindow:
	if action == null:
		return null
	for w: ActiveWindow in action.active_windows:
		if w != null and w.hit_group == group and previous_time < w.end and time >= w.start:
			return w
	return null


func _finish(reason: StringName) -> void:
	var finished: ActionDefinition = action
	action = null
	state.reset()
	ended.emit(finished, reason)


func _fire_due() -> void:
	# Listeners may stop or replace the action; stop firing as soon as the
	# running action changes.
	var running: ActionDefinition = action
	while _cues_fired < _sorted_cues.size() and _sorted_cues[_cues_fired].time <= time + 0.000001:
		var cue: FxCue = _sorted_cues[_cues_fired]
		_cues_fired += 1
		cue_fired.emit(running, cue)
		if action != running:
			return
	var markers: PackedFloat32Array = running.branch_markers
	while _markers_fired < markers.size() and markers[_markers_fired] <= time + 0.000001:
		var index: int = _markers_fired
		_markers_fired += 1
		branch_marker_reached.emit(running, index)
		if action != running:
			return
	if not _effect_fired and running.effect_time >= 0.0 and running.effect_time <= time + 0.000001:
		_effect_fired = true
		effect_triggered.emit(running, running.effect_id)


func _recompute() -> void:
	state.reset()
	if action == null:
		return
	var t: float = time
	if action.has_active_windows():
		if t < action.first_active_time():
			state.phase = ActionState.Phase.STARTUP
		elif t >= action.last_active_end():
			state.phase = ActionState.Phase.RECOVERY
		else:
			state.phase = ActionState.Phase.ACTIVE
	else:
		state.phase = ActionState.Phase.ACTIVE
	for w: ActiveWindow in action.active_windows:
		if w != null and w.contains(t) and not state.open_hit_groups.has(w.hit_group):
			state.open_hit_groups.append(w.hit_group)
	for w: CancelWindow in action.cancel_windows:
		if w != null and w.contains(t):
			state.open_cancels.append(w)
	for w: InvulnWindow in action.invuln_windows:
		if w != null and w.contains(t):
			state.open_invulns.append(w)
	for w: ArmorWindow in action.armor_windows:
		if w != null and w.contains(t):
			if state.armor == null or w.poise_bonus > state.armor.poise_bonus:
				state.armor = w
	for w: DefenseWindow in action.defense_windows:
		if w == null:
			continue
		if w.kind == DefenseWindow.Kind.DEFLECT:
			var scaled_end: float = w.start + w.length() * deflect_window_scale
			if t >= w.start and t < scaled_end:
				state.deflect_open = true
		elif w.contains(t):
			state.guard_open = true
	for w: RotationTrack in action.rotation_tracks:
		if w != null and w.contains(t):
			if state.max_turn_rate_deg < 0.0 or w.max_turn_rate_deg < state.max_turn_rate_deg:
				state.max_turn_rate_deg = w.max_turn_rate_deg
	for w: WarpWindow in action.warp_windows:
		if w != null and w.contains(t):
			state.warp = w
