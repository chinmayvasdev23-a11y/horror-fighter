extends TestCase
# Binds the combat HUD inside the sandbox and checks that its bars follow
# the dummy's HP and posture, the boss_vitals setting and the prompt widget.


func test_hud_follows_combat_state() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/sandbox.tscn") as PackedScene
	assert_not_null(scene)
	if scene == null:
		return
	var root: Node = scene.instantiate()
	tree.root.add_child(root)
	for i: int in 3:
		await tree.physics_frame
	await tree.process_frame
	var hud: CombatHud = root.get("hud") as CombatHud
	assert_not_null(hud)
	var world: CombatWorld = CombatWorld.find(root)
	var dummy_actor: CombatActor = world.actor_by_id(&"dummy") if world != null else null
	if hud == null or dummy_actor == null:
		root.queue_free()
		await tree.process_frame
		return
	var snap: Dictionary = hud.snapshot()
	var player_hp: float = snap["player_hp"]
	var boss_hp: float = snap["boss_hp"]
	assert_almost(player_hp, 100.0, 0.001)
	assert_almost(boss_hp, 600.0, 0.001)
	dummy_actor.combatant().health.damage(60.0)
	await tree.process_frame
	snap = hud.snapshot()
	boss_hp = snap["boss_hp"]
	assert_almost(boss_hp, 540.0, 0.001)
	dummy_actor.combatant().posture.add(30.0)
	await tree.process_frame
	snap = hud.snapshot()
	var posture: float = snap["boss_posture"]
	assert_almost(posture, 30.0, 0.5)
	SettingsService.set_value("gameplay/boss_vitals", "hidden")
	await tree.process_frame
	snap = hud.snapshot()
	var visible_hp: bool = snap["boss_hp_visible"]
	assert_false(visible_hp)
	SettingsService.set_value("gameplay/boss_vitals", "bar")
	await tree.process_frame
	snap = hud.snapshot()
	visible_hp = snap["boss_hp_visible"]
	assert_true(visible_hp)
	hud.show_prompt(&"guard", 0.5)
	await tree.process_frame
	snap = hud.snapshot()
	var prompt_visible: bool = snap["prompt_visible"]
	assert_true(prompt_visible)
	root.queue_free()
	await tree.process_frame
