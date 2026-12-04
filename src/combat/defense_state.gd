class_name DefenseState
extends RefCounted
# Deflect mash decay and helpers that build the standard defensive actions
# from DefenseConfig (D-05), so the numbers live in one place.
# A deflect press within deflect_mash_interval of an unsuccessful previous
# press raises the mash level (max deflect_mash_steps); the window shrinks
# linearly from deflect_window to deflect_min_window. A success, or a pause
# longer than the interval, resets the level.

var config: DefenseConfig
var mash_level: int = 0

var _last_press: float = -999.0
var _last_press_succeeded: bool = true


func _init(cfg: DefenseConfig = null) -> void:
	config = cfg if cfg != null else DefenseConfig.new()


func on_deflect_pressed(now: float) -> float:
	# Returns the deflect window length for this press.
	var since: float = now - _last_press
	if since <= config.deflect_mash_interval and not _last_press_succeeded:
		mash_level = mini(mash_level + 1, config.deflect_mash_steps)
	elif since > config.deflect_mash_interval:
		mash_level = 0
	_last_press = now
	_last_press_succeeded = false
	return config.deflect_window_for(mash_level)


func window_scale_for_current() -> float:
	if config.deflect_window <= 0.0:
		return 1.0
	return config.deflect_window_for(mash_level) / config.deflect_window


func on_deflect_success() -> void:
	mash_level = 0
	_last_press_succeeded = true


static func build_dodge_action(cfg: DefenseConfig, id: StringName = &"dodge", speed: float = 7.0) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.category = ActionDefinition.Category.MOVEMENT
	a.tags = PackedStringArray(["dodge"])
	a.total_duration = cfg.dodge_total
	a.stamina_cost = cfg.dodge_stamina
	a.move_speed = speed
	var inv: InvulnWindow = InvulnWindow.new()
	inv.kind = InvulnWindow.Kind.FULL
	inv.start = 0.0
	inv.end = cfg.dodge_invuln
	inv.perfect_until = cfg.dodge_perfect
	a.invuln_windows.append(inv)
	var attacks: CancelWindow = CancelWindow.new()
	attacks.start = cfg.dodge_attack_unlock
	attacks.end = cfg.dodge_total
	attacks.into_tags = PackedStringArray(["light", "heavy", "deflect", "special", "heal"])
	a.cancel_windows.append(attacks)
	var again: CancelWindow = CancelWindow.new()
	again.start = cfg.dodge_redodge_unlock
	again.end = cfg.dodge_total
	again.into_tags = PackedStringArray(["dodge"])
	a.cancel_windows.append(again)
	return a


static func build_deflect_action(cfg: DefenseConfig, id: StringName = &"deflect") -> ActionDefinition:
	# Press opens the deflect window; holding past it becomes a guard (the
	# controller switches to the guard_hold action at the end of this one).
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.category = ActionDefinition.Category.DEFENSIVE
	a.tags = PackedStringArray(["deflect"])
	a.total_duration = cfg.deflect_window + 0.12
	var deflect: DefenseWindow = DefenseWindow.new()
	deflect.kind = DefenseWindow.Kind.DEFLECT
	deflect.start = 0.0
	deflect.end = cfg.deflect_window
	a.defense_windows.append(deflect)
	var guard: DefenseWindow = DefenseWindow.new()
	guard.kind = DefenseWindow.Kind.GUARD
	guard.start = cfg.deflect_window
	guard.end = a.total_duration
	a.defense_windows.append(guard)
	var counter: CancelWindow = CancelWindow.new()
	counter.start = 0.0
	counter.end = a.total_duration
	counter.into_tags = PackedStringArray(["light", "heavy", "special", "dodge", "deflect"])
	counter.hit_confirm_only = true
	a.cancel_windows.append(counter)
	var escape: CancelWindow = CancelWindow.new()
	escape.start = cfg.deflect_window
	escape.end = a.total_duration
	escape.into_tags = PackedStringArray(["dodge"])
	a.cancel_windows.append(escape)
	return a


static func build_guard_action(id: StringName = &"guard_hold") -> ActionDefinition:
	# A long guard window; the controller stops it when the button is released.
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = id
	a.category = ActionDefinition.Category.DEFENSIVE
	a.tags = PackedStringArray(["guard"])
	a.total_duration = 3600.0
	var guard: DefenseWindow = DefenseWindow.new()
	guard.kind = DefenseWindow.Kind.GUARD
	guard.start = 0.0
	guard.end = a.total_duration
	a.defense_windows.append(guard)
	var out: CancelWindow = CancelWindow.new()
	out.start = 0.0
	out.end = a.total_duration
	out.into_tags = PackedStringArray(["light", "heavy", "special", "dodge", "deflect", "heal"])
	a.cancel_windows.append(out)
	return a
