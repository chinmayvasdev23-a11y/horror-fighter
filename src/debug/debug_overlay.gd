class_name DebugOverlay
extends CanvasLayer
# Text readout of the combat state (F1 toggles, F2 toggles 25% slow motion):
# health, regain, stamina, posture, meter with staleness per category,
# running action with phase and time, buffered input and stun, plus the last
# few hit results.

const CATEGORY_LABELS := {0: "L", 1: "H", 2: "D", 3: "Th", 4: "T"}

var _label: Label
var _recent: PackedStringArray = PackedStringArray()
var _slow: bool = false
var _world: CombatWorld = null


func _ready() -> void:
	layer = 50
	_label = Label.new()
	# Below the HUD boss panel (up to three rows), which sits top-centre.
	_label.position = Vector2(12.0, 170.0)
	var settings: LabelSettings = LabelSettings.new()
	settings.font_size = 14
	settings.outline_size = 4
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	_label.label_settings = settings
	add_child(_label)


# Leaving the scene (F4 to the fight list) must not take the debug slow
# motion along: nothing outside the overlay can turn it off.
func _exit_tree() -> void:
	if _slow:
		_slow = false
		TimeService.release(&"debug_slow")


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed(InputActions.DEBUG_OVERLAY):
		visible = not visible
	if Input.is_action_just_pressed(InputActions.DEBUG_SLOW_MOTION):
		_slow = not _slow
		if _slow:
			TimeService.request(&"debug_slow", 0.25, TimeService.PRIORITY_DEBUG)
		else:
			TimeService.release(&"debug_slow")
	var world: CombatWorld = CombatWorld.find(self)
	if world != _world:
		_attach(world)
	if not visible or world == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	lines.append("FPS %d  tick %d  time x%.2f  [F1 overlay, F2 slow, F3 volumes, F5 reset]" % [Engine.get_frames_per_second(), world.sim.tick_index, Engine.time_scale])
	for actor: CombatActor in world.actors:
		lines.append_array(_describe(actor))
	lines.append("")
	lines.append_array(_recent)
	_label.text = "\n".join(lines)


func _attach(world: CombatWorld) -> void:
	if _world != null and is_instance_valid(_world) and _world.hit_resolved.is_connected(_on_hit):
		_world.hit_resolved.disconnect(_on_hit)
	_world = world
	if _world != null:
		_world.hit_resolved.connect(_on_hit)


func _on_hit(r: HitResult) -> void:
	_recent.append("%s > %s  %s  %s  hp %.1f" % [r.attacker_id, r.defender_id, r.action_id, r.outcome_name(), r.hp_damage])
	if _recent.size() > 6:
		_recent = _recent.slice(_recent.size() - 6)


func _describe(actor: CombatActor) -> PackedStringArray:
	var c: Combatant = actor.combatant()
	var out: PackedStringArray = PackedStringArray()
	var stale: PackedStringArray = PackedStringArray()
	for category: int in SpecialMeter.TRACKED:
		stale.append("%s%.1f" % [CATEGORY_LABELS.get(category, "?"), c.meter.staleness_of(category)])
	out.append("[%s] HP %.0f/%.0f (regain %.1f)  ST %.0f  POSTURE %.0f/%.0f%s  METER %.1f [%s]  heals %d" % [
		actor.actor_id, c.health.hp, c.health.max_hp, c.health.regain, c.stamina.value,
		c.posture.value, c.posture.max_value, " BROKEN" if c.posture.is_broken else "",
		c.meter.value, " ".join(stale), c.heal_charges])
	var ex: ActionExecutor = c.executor
	var action_text: String = "idle"
	if ex.is_running():
		action_text = "%s %s t=%.2f/%.2f" % [ex.current_id(), ActionState.Phase.keys()[ex.state.phase], ex.time, ex.end_time()]
		if ex.state.deflect_open:
			action_text += " DEFLECT"
		if ex.state.guard_open:
			action_text += " GUARD"
		if not ex.state.open_invulns.is_empty():
			action_text += " INVULN"
		if ex.state.armor != null:
			action_text += " ARMOR"
	var buffered: String = "-"
	if c.buffer.has_command():
		buffered = "%s %.2fs" % [InputBuffer.Command.keys()[c.buffer.peek()], c.buffer.age()]
	out.append("    %s   buffer %s   stun %.2f%s" % [action_text, buffered, c.stun_remaining, "  FROZEN" if c.clock.is_frozen() else ""])
	return out
