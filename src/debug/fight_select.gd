class_name FightSelect
extends Node3D
# Playable placeholder fights (S3.F4, for the M3 play). A list of the five
# placeholder encounters (PlaceholderBosses.all_encounters()); picking one
# stages it the way the bot fights in tools/ci/capture.gd do (S3.16), through
# the EncounterPresenter, its HUD, the SpecialDirector and SpecialPresentation,
# but with the keyboard or pad player (PlayerInputDriver) instead of the bot.
# Keys: 1-5 pick a fight; F5 fights the same boss again; F4 goes back to the
# list (from the list, back to the sandbox); Esc frees the mouse. The sandbox
# opens this scene with F4. Debug text is literal, as in the sandbox.

const SANDBOX_SCENE: String = "res://scenes/sandbox/sandbox.tscn"
const PLAYER_START: Vector3 = Vector3(0.0, 0.0, 4.0)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const LABELS := [
	"Duelist: a human-sized swordsman, two phases and a special",
	"Giant: two arenas (court, then the hall below), reach at its feet",
	"Trio: three floating sisters on one shared bar, one attacks at a time",
	"Colossus: climbable, a ballista and a sword in stone it contests",
	"Crawler: walks the vault walls and ceiling, drops on you",
]
const HINT: String = "Click to capture the mouse, Esc to release.\nMove WASD / left stick. Light LMB / RB. Heavy F / RT. Deflect (tap) and guard (hold) RMB / LB.\nDodge Space / B. Heal R / X. Special Q / Y (full meter). Lock on Tab / middle mouse / R3. Use a device E / D-pad up.\nF5 fight again. F4 back to the list."

signal fight_loaded(index: int)
signal fight_ended(index: int, result: StringName)

# The fight on screen, or -1 while the list shows.
var current: int = -1
# Fights of the current boss so far (Encounter attempt number).
var attempts: int = 0
var stage: Node3D = null
var world: CombatWorld = null
var player: CombatActor = null
var rig: CameraRig = null
var presenter: EncounterPresenter = null
var result: StringName = &""
# Dread Director, distortion, telegraph overlay, dread sounds and music (S4.F1),
# rumble, camera and uncanny motion and the retro look (S4.F2).
var feel: FightFeel = null

var _menu: CanvasLayer = null
var _overlay: CanvasLayer = null
var _result_label: Label = null
var _buttons: Array[Button] = []
var _loading: bool = false


func _ready() -> void:
	# The sandbox's F2 slow motion must not carry into the fights.
	TimeService.release(&"debug_slow")
	_build_menu()
	_build_overlay()
	show_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and current >= 0:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var key: InputEventKey = event
	# A fight is loading behind the black cover: retry and back wait for it,
	# since freeing the stage mid-load would leave start_fight waiting forever.
	if _loading and key.physical_keycode != KEY_ESCAPE:
		return
	if key.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif key.physical_keycode == KEY_F5 and current >= 0:
		start_fight(current)
	elif key.physical_keycode == KEY_F4:
		if current >= 0:
			show_menu()
		else:
			get_tree().change_scene_to_file.call_deferred(SANDBOX_SCENE)
	elif current < 0 and key.physical_keycode >= KEY_1 and key.physical_keycode < KEY_1 + LABELS.size():
		start_fight(int(key.physical_keycode - KEY_1))


# Ends any fight and shows the list.
func show_menu() -> void:
	_close_stage()
	current = -1
	attempts = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.visible = true
	_overlay.visible = false
	_focus_first.call_deferred()


# Stages fight `index` (0-4) with a fresh player; the same index again is a
# retry. Returns the presenter's load problems (empty on success).
func start_fight(index: int) -> PackedStringArray:
	if _loading or index < 0 or index >= LABELS.size():
		return PackedStringArray(["no such fight, or one is loading"])
	attempts = attempts + 1 if index == current else 0
	_close_stage()
	_loading = true
	current = index
	result = &""
	_menu.visible = false
	_overlay.visible = true
	_result_label.text = ""
	var definition: EncounterDefinition = PlaceholderBosses.all_encounters()[index]
	stage = Node3D.new()
	stage.name = "Fight"
	add_child(stage)
	world = CombatWorld.new()
	world.name = "CombatWorld"
	stage.add_child(world)
	player = _build_player()
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var director: SpecialDirector = SpecialDirector.new()
	director.name = "SpecialDirector"
	stage.add_child(director)
	var view: SpecialPresentation = SpecialPresentation.new()
	view.name = "SpecialPresentation"
	stage.add_child(view)
	presenter = EncounterPresenter.new()
	presenter.name = "EncounterPresenter"
	presenter.attempt = attempts
	stage.add_child(presenter)
	view.follow(director, presenter, rig)
	var driver: PlayerInputDriver = PlayerInputDriver.new()
	driver.name = "PlayerInputDriver"
	driver.actor_path = player.get_path()
	driver.camera_rig_path = rig.get_path()
	stage.add_child(driver)
	var built: Node3D = stage
	await get_tree().process_frame
	# Closed meanwhile (show_menu or another fight from code): that call owns
	# the flags now.
	if stage != built:
		return PackedStringArray(["the fight was closed while it loaded"])
	rig.camera.make_current()
	var problems: PackedStringArray = await presenter.load_encounter(definition, PlaceholderBosses.roster(), world, player)
	if stage != built:
		return PackedStringArray(["the fight was closed while it loaded"])
	_loading = false
	if not problems.is_empty():
		push_error("FightSelect: fight %d did not load: %s" % [index, str(problems)])
		_result_label.text = "The fight did not load (see the log). F4 back to the list."
		return problems
	presenter.encounter.ended.connect(_on_ended)
	feel = FightFeel.new()
	feel.name = "FightFeel"
	feel.music_track = PlaceholderMusic.build_track()
	feel.music_section = PlaceholderMusic.SECTION_FIGHT
	feel.camera_rig = rig
	stage.add_child(feel)
	feel.bind(presenter, rig.camera)
	fight_loaded.emit(index)
	return problems


func _on_ended(outcome: StringName) -> void:
	result = outcome
	var won: bool = outcome == Encounter.OUTCOME_VICTORY
	_result_label.text = ("Victory" if won else "Defeat") + "\nF5 fight again. F4 back to the list."
	fight_ended.emit(current, outcome)


# The stage leaves the tree before it is freed, so its CombatWorld and actors
# unregister before the next fight's register (AGENTS.md).
func _close_stage() -> void:
	# A load cut short this way never returns from the presenter: start again.
	_loading = false
	if stage != null and is_instance_valid(stage):
		remove_child(stage)
		stage.queue_free()
	stage = null
	world = null
	player = null
	rig = null
	presenter = null
	feel = null


func _build_player() -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = PLAYER_START
	body.collision_layer = 1 << (LAYER_PLAYER - 1)
	body.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOSS - 1))
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	stage.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.player(), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"player"
	actor.is_player = true
	actor.stats = PlaceholderMoves.player_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	actor.socket_offsets = {&"torso": Vector3(0.0, 1.2, 0.0)}
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	actor.fighter.brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), actor.combatant().defense.config)
	return actor


func _build_menu() -> void:
	_menu = CanvasLayer.new()
	_menu.name = "Menu"
	_menu.layer = 50
	add_child(_menu)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(0.03, 0.03, 0.04)
	_menu.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var title: Label = Label.new()
	title.text = "Placeholder fights (M3). Pick one: 1-5, or click. F4 back to the sandbox."
	column.add_child(title)
	for i: int in LABELS.size():
		var button: Button = Button.new()
		button.text = "%d   %s" % [i + 1, LABELS[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_on_button.bind(i))
		column.add_child(button)
		_buttons.append(button)
	_menu.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


# Deferred: the list may have left the tree by then.
func _focus_first() -> void:
	if not _buttons.is_empty() and _buttons[0].is_inside_tree() and _menu.visible:
		_buttons[0].grab_focus()


func _on_button(index: int) -> void:
	start_fight(index)


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "FightOverlay"
	_overlay.layer = 40
	add_child(_overlay)
	var settings: LabelSettings = LabelSettings.new()
	settings.font_size = 13
	settings.outline_size = 4
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	var hint: Label = Label.new()
	hint.text = HINT
	hint.label_settings = settings
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overlay.add_child(hint)
	# Bottom-right, clear of the HUD's player panel at bottom-left.
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	var big: LabelSettings = LabelSettings.new()
	big.font_size = 32
	big.outline_size = 6
	big.outline_color = Color(0.0, 0.0, 0.0, 0.9)
	_result_label = Label.new()
	_result_label.label_settings = big
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_overlay.add_child(_result_label)
	_result_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
