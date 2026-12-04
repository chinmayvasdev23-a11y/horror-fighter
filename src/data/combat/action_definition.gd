class_name ActionDefinition
extends Resource
# One move: attack, dodge, deflect, heal or special opener (technical design
# §4.1, A3's AttackDefinition generalised). All combat windows are data sampled
# on the action's own clock and cleared when the action ends (D-12).

enum Category { LIGHT, HEAVY, DASH, THROW, TOOL, SPECIAL, DEFENSIVE, UTILITY, MOVEMENT }

@export var action_id: StringName = &""
@export var animation: StringName = &""
@export var category: Category = Category.LIGHT
@export var tags: PackedStringArray = PackedStringArray()

@export_group("Timing")
@export var total_duration: float = 0.6
@export var whiff_recovery_add: float = 0.0
@export var block_recovery_add: float = 0.0
@export var branch_markers: PackedFloat32Array = PackedFloat32Array()

@export_group("Windows")
@export var active_windows: Array[ActiveWindow] = []
@export var cancel_windows: Array[CancelWindow] = []
@export var armor_windows: Array[ArmorWindow] = []
@export var invuln_windows: Array[InvulnWindow] = []
@export var defense_windows: Array[DefenseWindow] = []
@export var rotation_tracks: Array[RotationTrack] = []
@export var warp_windows: Array[WarpWindow] = []
@export var fx_cues: Array[FxCue] = []

@export_group("Hit")
@export var sweeps: Array[SweptVolume] = []
@export var payload: HitPayload
@export var freeze: FreezeConfig
@export var telegraph: TelegraphCue

@export_group("Costs and movement")
@export var stamina_cost: float = 0.0
@export var meter_cost: float = 0.0
@export var root_motion: bool = false
# Without root motion the actor moves at move_speed (m/s) along the direction
# chosen when the action starts, between move_start and move_end (-1 = end).
@export var move_speed: float = 0.0
@export var move_start: float = 0.0
@export var move_end: float = -1.0
@export var move_direction: Vector3 = Vector3.FORWARD

@export_group("Effects")
# A gameplay effect fired once when the action clock reaches effect_time
# (for example &"heal"). Unlike fx_cues, effects change game state.
@export var effect_time: float = -1.0
@export var effect_id: StringName = &""

@export_group("Links")
@export var special_id: StringName = &""


func has_active_windows() -> bool:
	return not active_windows.is_empty()


func first_active_time() -> float:
	var best: float = -1.0
	for w: ActiveWindow in active_windows:
		if best < 0.0 or w.start < best:
			best = w.start
	return best


func last_active_end() -> float:
	var best: float = -1.0
	for w: ActiveWindow in active_windows:
		best = maxf(best, w.end)
	return best


func sweeps_for_group(group: int) -> Array[SweptVolume]:
	var out: Array[SweptVolume] = []
	for s: SweptVolume in sweeps:
		if s.hit_group == group:
			out.append(s)
	return out


func has_deflect_window() -> bool:
	for w: DefenseWindow in defense_windows:
		if w != null and w.kind == DefenseWindow.Kind.DEFLECT:
			return true
	return false


func has_tag(tag: String) -> bool:
	return tags.has(tag)


func freeze_or_default() -> FreezeConfig:
	return freeze if freeze != null else FreezeConfig.new()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, action_id != &"", "action_id is empty")
	DataValidation.check(errors, total_duration > 0.0, "total_duration must be above 0")
	DataValidation.check(errors, whiff_recovery_add >= 0.0 and block_recovery_add >= 0.0, "recovery additions cannot be negative")
	var groups: Dictionary = {
		"active": active_windows,
		"cancel": cancel_windows,
		"armor": armor_windows,
		"invuln": invuln_windows,
		"defense": defense_windows,
		"rotation": rotation_tracks,
		"warp": warp_windows,
	}
	for group_name: String in groups.keys():
		var list: Array = groups[group_name]
		for i: int in list.size():
			var w: TimedWindow = list[i]
			if w == null:
				errors.append("%s window %d is empty" % [group_name, i])
				continue
			errors.append_array(w.validate_window("%s window %d" % [group_name, i], total_duration))
	for w: ActiveWindow in active_windows:
		if w != null and sweeps_for_group(w.hit_group).is_empty():
			errors.append("active window for hit group %d has no sweep" % w.hit_group)
	for i: int in sweeps.size():
		var s: SweptVolume = sweeps[i]
		if s == null:
			errors.append("sweep %d is empty" % i)
		else:
			DataValidation.merge(errors, "sweep %d" % i, s.validate())
	if has_active_windows():
		DataValidation.check(errors, payload != null, "has active windows but no payload")
	if payload != null:
		DataValidation.merge(errors, "payload", payload.validate())
	for w: CancelWindow in cancel_windows:
		if w != null and w.hit_confirm_only:
			DataValidation.check(errors, has_active_windows() or has_deflect_window(), "hit-confirm cancel on an action that can neither hit nor deflect")
	for w: InvulnWindow in invuln_windows:
		if w != null and w.perfect_until >= 0.0:
			DataValidation.check(errors, w.perfect_until <= w.end + 0.0001, "perfect_until %.3f is after its invulnerability window ends" % w.perfect_until)
	for cue: FxCue in fx_cues:
		if cue != null:
			DataValidation.check(errors, cue.time >= 0.0 and cue.time <= total_duration + whiff_recovery_add + block_recovery_add, "cue %s at %.3f is outside the action" % [cue.cue_id, cue.time])
	for m: float in branch_markers:
		DataValidation.check(errors, m >= 0.0 and m <= total_duration, "branch marker %.3f is outside the action" % m)
	if telegraph != null:
		DataValidation.merge(errors, "telegraph", telegraph.validate(first_active_time()))
	DataValidation.check(errors, stamina_cost >= 0.0 and meter_cost >= 0.0, "costs cannot be negative")
	if move_end >= 0.0:
		DataValidation.check(errors, move_end >= move_start, "move_end is before move_start")
	if effect_time >= 0.0:
		DataValidation.check(errors, effect_time <= total_duration, "effect_time %.3f is after the action ends" % effect_time)
		DataValidation.check(errors, effect_id != &"", "effect_time is set but effect_id is empty")
	return errors


func moves_at(t: float) -> bool:
	if move_speed <= 0.0 or t < move_start:
		return false
	return move_end < 0.0 or t < move_end
