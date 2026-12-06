class_name CombatHud
extends CanvasLayer
# Combat HUD (build plan S1.2, technical design §13). Built entirely in code.
# Player panel bottom-left: HP with a lighter regain segment, stamina, heal
# charges, special meter with a marker at the normal cap and four history pips
# coloured by staleness tier. Boss panel top-centre: name, HP (hidden when
# gameplay/boss_vitals is "diegetic" or "hidden") and posture. A prompt widget
# in the lower third, below the player so it does not cover a telegraph (D-17,
# D-22), shows the bound key for an action with a shrinking timer, or,
# held (hold_prompt, for arena devices), a bar the caller fills. A timed prompt
# has priority over a held one.
# The HUD only reads combatant state in _process; it never changes gameplay.
# Several bosses (D-32): bind_bosses() stacks up to MAX_BOSS_ROWS rows. Actors
# given the same shared-bar group share one row: HP is summed, posture shows
# the most broken member. The prompt widget also serves device interactions
# (a caption such as "Pull" above the key).

const PIP_COUNT: int = 4
# The prompt's default centre, as a share of the screen's height.
const PROMPT_HEIGHT: float = 0.8
const MAX_BOSS_ROWS: int = 3
const COLOR_PANEL: Color = Color(0.0, 0.0, 0.0, 0.55)
const COLOR_BAR_BACK: Color = Color(0.1, 0.1, 0.1, 0.8)
const COLOR_HP: Color = Color(0.75, 0.12, 0.12)
const COLOR_REGAIN: Color = Color(0.95, 0.55, 0.5)
const COLOR_STAMINA: Color = Color(0.3, 0.7, 0.35)
const COLOR_METER: Color = Color(0.9, 0.75, 0.3)
const COLOR_OVERCHARGE: Color = Color(1.0, 0.95, 0.7)
const COLOR_BOSS_HP: Color = Color(0.7, 0.1, 0.1)
const COLOR_POSTURE: Color = Color(0.55, 0.55, 0.65)
const COLOR_POSTURE_BROKEN: Color = Color(0.4, 0.7, 1.0)
const COLOR_PIP_EMPTY: Color = Color(0.2, 0.2, 0.2, 0.6)
const COLOR_PIP_FRESH: Color = Color(0.9, 0.55, 0.15)
const COLOR_PIP_STALE: Color = Color(0.7, 0.5, 0.25)
const COLOR_PIP_SPENT: Color = Color(0.45, 0.45, 0.45)

var _world: CombatWorld = null
var _player_id: StringName = &""
# One entry per row: {"ids": Array[StringName], "name_key": String}.
var _row_specs: Array[Dictionary] = []

var _player_hp_bar: Control
var _stamina_bar: Control
var _meter_bar: Control
var _heal_label: Label
var _pips: Array[ColorRect] = []
var _boss_panel: Control
var _boss_box: VBoxContainer
# One entry per row: {"name": Label, "hp": Control, "posture": Control}.
var _rows: Array[Dictionary] = []
var _prompt_panel: Control
var _prompt_caption: Label
var _prompt_label: Label
var _prompt_bar: Control
var _prompt_left: float = 0.0
var _prompt_total: float = 0.0
var _prompt_held: bool = false
# Where a held prompt was last put on screen; null = the default place.
var _prompt_at: Variant = null
var _snap: Dictionary = {}


func _ready() -> void:
	layer = 20
	_build_player_panel()
	_build_boss_panel()
	_build_prompt()
	SettingsService.changed.connect(_on_setting_changed)
	_apply_boss_vitals()


func bind(world: CombatWorld, player_id: StringName, boss_id: StringName, boss_name_key: String) -> void:
	var ids: Array[StringName] = [boss_id]
	bind_bosses(world, player_id, ids, PackedStringArray([boss_name_key]))


# boss_ids[i] gets name_keys[i]; shared_bars[i] (optional) is a group name, and
# bosses with the same non-empty group share one row named after the first.
func bind_bosses(world: CombatWorld, player_id: StringName, boss_ids: Array[StringName], name_keys: PackedStringArray, shared_bars: PackedStringArray = PackedStringArray()) -> void:
	_world = world
	_player_id = player_id
	_row_specs = row_specs(boss_ids, name_keys, shared_bars)
	if _boss_box != null:
		_rebuild_rows()


static func row_specs(boss_ids: Array[StringName], name_keys: PackedStringArray, shared_bars: PackedStringArray) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	var group_row: Dictionary = {}
	for i: int in boss_ids.size():
		var group: String = shared_bars[i] if i < shared_bars.size() else ""
		var key: String = name_keys[i] if i < name_keys.size() else ""
		if not group.is_empty() and group_row.has(group):
			var row_index: int = group_row[group]
			var ids: Array[StringName] = specs[row_index]["ids"]
			ids.append(boss_ids[i])
			continue
		if specs.size() >= MAX_BOSS_ROWS:
			continue
		var new_ids: Array[StringName] = [boss_ids[i]]
		specs.append({"ids": new_ids, "name_key": key})
		if not group.is_empty():
			group_row[group] = specs.size() - 1
	return specs


func row_count() -> int:
	return _rows.size()


func show_prompt(action: StringName, seconds: float, caption_key: String = "") -> void:
	_prompt_held = false
	_place_prompt(null)
	_fill_prompt(action, caption_key)
	_prompt_total = maxf(seconds, 0.001)
	_prompt_left = seconds
	_prompt_bar.visible = true
	_set_bar(_prompt_bar, 1.0)
	_prompt_panel.visible = true


# A prompt with no timer, for as long as the caller keeps calling (arena
# devices). `progress` 0..1 fills the bar; below 0 there is no bar. `at` is a
# screen position (Vector2) to float it over, or null for the default place. Ignored
# while a timed prompt is up.
func hold_prompt(action: StringName, progress: float, caption_key: String = "", at: Variant = null) -> void:
	if _prompt_panel.visible and not _prompt_held:
		return
	_prompt_held = true
	_fill_prompt(action, caption_key)
	_prompt_bar.visible = progress >= 0.0
	_set_bar(_prompt_bar, maxf(progress, 0.0))
	_prompt_panel.visible = true
	_place_prompt(at)


# Takes down a held prompt; a timed one stays.
func release_prompt() -> void:
	if _prompt_held:
		hide_prompt()


func _fill_prompt(action: StringName, caption_key: String) -> void:
	_prompt_caption.text = tr(caption_key) if not caption_key.is_empty() else ""
	_prompt_caption.visible = not caption_key.is_empty()
	var text: String = String(action)
	if InputMap.has_action(action):
		var events: Array[InputEvent] = InputMap.action_get_events(action)
		if not events.is_empty():
			text = _key_text(events[0])
	_prompt_label.text = text


# The name of the first binding of an action, as the prompts show it.
static func key_text_for(action: StringName) -> String:
	if InputMap.has_action(action):
		var events: Array[InputEvent] = InputMap.action_get_events(action)
		if not events.is_empty():
			return _key_text(events[0])
	return String(action)


# "E", not as_text()'s "E - Physical" for a binding by key position.
static func _key_text(event: InputEvent) -> String:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_NONE and key.physical_keycode != KEY_NONE:
		return key.as_text_physical_keycode()
	return event.as_text()


func hide_prompt() -> void:
	_prompt_left = 0.0
	_prompt_held = false
	_prompt_panel.visible = false


func _place_prompt(at: Variant) -> void:
	if at == null:
		if _prompt_at != null:
			_dock_prompt()
		_prompt_at = null
		return
	_prompt_at = at
	var point: Vector2 = at
	var panel_size: Vector2 = _prompt_panel.size
	var room: Vector2 = _prompt_panel.get_viewport_rect().size - panel_size
	_prompt_panel.position = (point - panel_size * 0.5).clamp(Vector2.ZERO, room.max(Vector2.ZERO))


func snapshot() -> Dictionary:
	return _snap.duplicate()


func _process(delta: float) -> void:
	_tick_prompt(delta)
	_apply_boss_vitals()
	var player: Combatant = _combatant_for(_player_id)
	var pips_now: Array[int] = []
	for i: int in PIP_COUNT:
		pips_now.append(-1)
	var hp_visible: bool = not _rows.is_empty() and (_rows[0]["hp"] as Control).visible
	var snap: Dictionary = {
		"player_hp": 0.0, "player_hp_max": 0.0, "player_regain": 0.0, "stamina": 0.0,
		"meter": 0.0, "heals": 0, "boss_hp": 0.0, "boss_hp_max": 0.0,
		"boss_posture": 0.0, "boss_posture_max": 0.0,
		"boss_hp_visible": hp_visible, "prompt_visible": _prompt_panel.visible,
		"prompt_caption": _prompt_caption.text, "prompt_key": _prompt_label.text,
		"prompt_progress": _prompt_fill_ratio(),
		"pips": pips_now, "boss_rows": [],
	}
	if player != null:
		_update_player(player, snap)
	_update_bosses(snap)
	_snap = snap


func _update_player(c: Combatant, snap: Dictionary) -> void:
	var hp_max: float = maxf(c.health.max_hp, 1.0)
	_set_bar(_player_hp_bar, c.health.hp / hp_max, c.health.regain / hp_max)
	_set_bar(_stamina_bar, c.stamina.ratio())
	_heal_label.text = "%s %d" % [tr("HUD_HEAL_CHARGES"), c.heal_charges]
	var overcap: float = maxf(c.meter.config.overcharge_cap, 1.0)
	_set_bar(_meter_bar, c.meter.value / overcap)
	_set_marker(_meter_bar, c.meter.config.cap / overcap)
	_fill_of(_meter_bar).color = COLOR_OVERCHARGE if c.meter.value > c.meter.config.cap else COLOR_METER
	var pips: Array[int] = snap["pips"]
	var history: Array[int] = c.meter.history
	var first_slot: int = PIP_COUNT - history.size()
	for i: int in PIP_COUNT:
		var pip: ColorRect = _pips[i]
		var slot: int = i - first_slot
		if slot < 0 or slot >= history.size():
			pip.color = COLOR_PIP_EMPTY
			continue
		var tier: int = c.meter.tier_of(history[slot])
		pips[i] = tier
		pip.color = _tier_color(tier)
	snap["player_hp"] = c.health.hp
	snap["player_hp_max"] = c.health.max_hp
	snap["player_regain"] = c.health.regain
	snap["stamina"] = c.stamina.value
	snap["meter"] = c.meter.value
	snap["heals"] = c.heal_charges


func _update_bosses(snap: Dictionary) -> void:
	var rows_out: Array = snap["boss_rows"]
	for r: int in mini(_rows.size(), _row_specs.size()):
		var ids: Array[StringName] = _row_specs[r]["ids"]
		var hp: float = 0.0
		var hp_max: float = 0.0
		var posture: float = 0.0
		var posture_max: float = 0.0
		var worst: float = -1.0
		var broken: bool = false
		var found: int = 0
		for id: StringName in ids:
			var c: Combatant = _combatant_for(id)
			if c == null:
				continue
			found += 1
			hp += c.health.hp
			hp_max += c.health.max_hp
			# Posture: the member closest to breaking (dead members skipped).
			if not c.is_dead() and c.posture.ratio() > worst:
				worst = c.posture.ratio()
				posture = c.posture.value
				posture_max = c.posture.max_value
				broken = c.posture.is_broken
		var row: Dictionary = _rows[r]
		var row_node: Control = row["root"]
		row_node.visible = found > 0
		if found == 0:
			continue
		_set_bar(row["hp"], hp / maxf(hp_max, 1.0))
		_set_bar(row["posture"], posture / maxf(posture_max, 1.0))
		_fill_of(row["posture"]).color = COLOR_POSTURE_BROKEN if broken else COLOR_POSTURE
		rows_out.append({"ids": ids, "hp": hp, "hp_max": hp_max, "posture": posture, "posture_max": posture_max})
		if r == 0:
			snap["boss_hp"] = hp
			snap["boss_hp_max"] = hp_max
			snap["boss_posture"] = posture
			snap["boss_posture_max"] = posture_max


func _combatant_for(id: StringName) -> Combatant:
	if _world == null or not is_instance_valid(_world) or id == &"":
		return null
	var actor: CombatActor = _world.actor_by_id(id)
	if actor == null or not is_instance_valid(actor):
		return null
	return actor.combatant()


# The prompt bar's fill, -1 when there is no bar.
func _prompt_fill_ratio() -> float:
	if not _prompt_bar.visible:
		return -1.0
	return _fill_of(_prompt_bar).size.x / maxf(_prompt_bar.size.x, 1.0)


func _tick_prompt(delta: float) -> void:
	if not _prompt_panel.visible or _prompt_held:
		return
	_prompt_left -= delta
	if _prompt_left <= 0.0:
		hide_prompt()
		return
	_set_bar(_prompt_bar, _prompt_left / _prompt_total)


func _apply_boss_vitals() -> void:
	var mode: String = SettingsService.get_value("gameplay/boss_vitals")
	for row: Dictionary in _rows:
		(row["hp"] as Control).visible = mode == "bar"


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "gameplay/boss_vitals":
		_apply_boss_vitals()


func _tier_color(tier: int) -> Color:
	match tier:
		SpecialMeter.Tier.FRESH:
			return COLOR_PIP_FRESH
		SpecialMeter.Tier.STALE:
			return COLOR_PIP_STALE
	return COLOR_PIP_SPENT


func _make_panel(panel_name: String, panel_size: Vector2) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.custom_minimum_size = panel_size
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.set_content_margin_all(8.0)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _make_bar(bar_size: Vector2, color: Color, ghost_color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> Control:
	# A bar is a Control holding Back, Ghost (regain), Fill and Marker rects.
	var bar: Control = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = bar_size
	bar.size = bar_size
	var parts: Array[Array] = [["Back", COLOR_BAR_BACK, bar_size.x], ["Ghost", ghost_color, 0.0], ["Fill", color, 0.0], ["Marker", Color(1.0, 1.0, 1.0, 0.8), 2.0]]
	for part: Array in parts:
		var rect: ColorRect = ColorRect.new()
		rect.name = part[0]
		rect.color = part[1]
		var width: float = part[2]
		rect.size = Vector2(width, bar_size.y)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(rect)
	(bar.get_node("Marker") as ColorRect).visible = false
	return bar


func _fill_of(bar: Control) -> ColorRect:
	return bar.get_node("Fill") as ColorRect


func _set_bar(bar: Control, main: float, extra: float = 0.0) -> void:
	var width: float = bar.size.x
	var main_ratio: float = clampf(main, 0.0, 1.0)
	var fill: ColorRect = _fill_of(bar)
	var ghost: ColorRect = bar.get_node("Ghost") as ColorRect
	fill.size.x = width * main_ratio
	ghost.position.x = fill.size.x
	ghost.size.x = width * clampf(extra, 0.0, 1.0 - main_ratio)


func _set_marker(bar: Control, ratio: float) -> void:
	var marker: ColorRect = bar.get_node("Marker") as ColorRect
	marker.visible = true
	marker.position.x = bar.size.x * clampf(ratio, 0.0, 1.0) - 1.0


func _make_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	var settings: LabelSettings = LabelSettings.new()
	settings.font_size = font_size
	settings.outline_size = 3
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	label.label_settings = settings
	return label


func _build_player_panel() -> void:
	var panel: PanelContainer = _make_panel("PlayerPanel", Vector2(280.0, 0.0))
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	_player_hp_bar = _make_bar(Vector2(264.0, 16.0), COLOR_HP, COLOR_REGAIN)
	box.add_child(_player_hp_bar)
	_stamina_bar = _make_bar(Vector2(264.0, 8.0), COLOR_STAMINA)
	box.add_child(_stamina_bar)
	_meter_bar = _make_bar(Vector2(264.0, 10.0), COLOR_METER)
	box.add_child(_meter_bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for i: int in PIP_COUNT:
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = Vector2(16.0, 10.0)
		pip.color = COLOR_PIP_EMPTY
		row.add_child(pip)
		_pips.append(pip)
	_heal_label = _make_label("", 14)
	_heal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_heal_label)
	add_child(panel)
	# Anchor after the children exist so the minimum size is known; the
	# margin keeps it 16 px from the screen edges.
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)


func _build_boss_panel() -> void:
	var panel: PanelContainer = _make_panel("BossPanel", Vector2(520.0, 0.0))
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_boss_panel = panel
	_boss_box = VBoxContainer.new()
	_boss_box.add_theme_constant_override("separation", 8)
	panel.add_child(_boss_box)
	add_child(panel)
	_rebuild_rows()


func _rebuild_rows() -> void:
	for row: Dictionary in _rows:
		(row["root"] as Node).queue_free()
	_rows.clear()
	for spec: Dictionary in _row_specs:
		var row_box: VBoxContainer = VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 4)
		var key: String = spec["name_key"]
		var name_label: Label = _make_label(tr(key), 18 if _row_specs.size() == 1 else 15)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row_box.add_child(name_label)
		var hp_bar: Control = _make_bar(Vector2(504.0, 14.0 if _row_specs.size() == 1 else 10.0), COLOR_BOSS_HP)
		row_box.add_child(hp_bar)
		var posture_bar: Control = _make_bar(Vector2(504.0, 6.0), COLOR_POSTURE)
		row_box.add_child(posture_bar)
		_boss_box.add_child(row_box)
		_rows.append({"root": row_box, "name": name_label, "hp": hp_bar, "posture": posture_bar})
	_boss_panel.visible = not _rows.is_empty()
	_apply_boss_vitals()
	_boss_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)


func _build_prompt() -> void:
	var panel: PanelContainer = _make_panel("PromptPanel", Vector2(160.0, 0.0))
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.visible = false
	_prompt_panel = panel
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	_prompt_caption = _make_label("", 15)
	_prompt_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_caption.visible = false
	box.add_child(_prompt_caption)
	_prompt_label = _make_label("", 22)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_prompt_label)
	_prompt_bar = _make_bar(Vector2(144.0, 6.0), Color(1.0, 0.9, 0.5))
	box.add_child(_prompt_bar)
	add_child(panel)
	_dock_prompt()


# Centred across, PROMPT_HEIGHT of the way down.
func _dock_prompt() -> void:
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	# keep_offset: the panel moves with its anchors. Bottom first, so the top
	# never passes it.
	_prompt_panel.set_anchor(SIDE_BOTTOM, PROMPT_HEIGHT, true)
	_prompt_panel.set_anchor(SIDE_TOP, PROMPT_HEIGHT, true)
