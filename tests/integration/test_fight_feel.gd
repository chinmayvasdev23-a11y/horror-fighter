extends TestCase
# S4.F1: the feel systems run in the playable fights. The duelist fight gets a
# FightFeel with its Dread Director bound to both health pools, a distortion
# stack and the music; boss telegraphs open and close the director's mask on
# the action's own time; leaving the fight closes everything.

var tree: SceneTree
var select: FightSelect
var _opened: Array[StringName] = []
var _ended: Array[StringName] = []


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/fight_select.tscn")
	select = scene.instantiate() as FightSelect
	tree.root.add_child(select)
	_opened.clear()
	_ended.clear()
	EventBus.telegraph_started.connect(_on_started)
	EventBus.telegraph_ended.connect(_on_ended)
	await tree.process_frame


func after_each() -> void:
	EventBus.telegraph_started.disconnect(_on_started)
	EventBus.telegraph_ended.disconnect(_on_ended)
	if select != null and is_instance_valid(select):
		select.get_parent().remove_child(select)
		select.queue_free()
	select = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_started(actor_id: StringName, _cue: Dictionary) -> void:
	_opened.append(actor_id)


func _on_ended(actor_id: StringName) -> void:
	_ended.append(actor_id)


func test_fight_has_the_feel_systems_bound() -> void:
	var problems: PackedStringArray = await select.start_fight(0)
	assert_empty(problems)
	var feel: FightFeel = select.feel
	assert_not_null(feel, "the fight adds a FightFeel")
	assert_true(feel.is_inside_tree())
	assert_not_null(feel.dread)
	assert_eq(feel.dread.distortion_stack, feel.stack, "the director feeds the stack")
	assert_not_null(feel.music)
	assert_true(feel.music.is_playing(), "the placeholder music plays")
	assert_eq(feel.tracker.tracked_count(), select.presenter.encounter.spawned_actors().size(), "every boss is watched")


func test_boss_telegraphs_open_and_close_the_mask() -> void:
	await select.start_fight(0)
	var feel: FightFeel = select.feel
	var saw_mask: bool = false
	# The duelist attacks within a few seconds of the fight starting.
	for f: int in 900:
		await tree.physics_frame
		if feel.stack.open_telegraph_count() > 0:
			saw_mask = true
		if saw_mask and not _ended.is_empty():
			break
	assert_false(_opened.is_empty(), "a boss telegraph opened")
	assert_true(saw_mask, "the distortion stack saw it")
	assert_false(_ended.is_empty(), "and it closed")
	assert_false(_opened.has(&"player"), "the player's moves never open one")


func test_dread_rises_when_the_player_is_hit() -> void:
	await select.start_fight(0)
	var feel: FightFeel = select.feel
	var before: float = feel.dread.core.tension
	var r: HitResult = HitResult.new()
	r.attacker_id = &"duelist"
	r.defender_id = &"player"
	r.outcome = HitResult.Outcome.HIT
	r.hp_damage = 10.0
	EventBus.hit_resolved.emit(r)
	assert_gt(feel.dread.core.tension, before, "a hit on the player raises tension")


func test_leaving_the_fight_closes_open_telegraphs() -> void:
	await select.start_fight(0)
	var feel: FightFeel = select.feel
	for f: int in 900:
		await tree.physics_frame
		if not feel.tracker.open_ids().is_empty():
			break
	var open: Array[StringName] = feel.tracker.open_ids()
	select.show_menu()
	assert_null(select.feel)
	for actor_id: StringName in open:
		assert_has(_ended, actor_id, "closed on leaving")
	assert_true(true)
