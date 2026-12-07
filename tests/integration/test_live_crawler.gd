extends TestCase
# S3.F3e: the placeholder crawler in a live fight. Loaded through the
# EncounterPresenter into its vault, it crawls the CrawlPath with a
# SurfaceCrawlerDriver: over the floor, up the wall and onto the ceiling,
# making only overhead moves while it clings. Its drop lets go above the
# player, lands before the ring starts, and the ring hits the player standing
# beside the landing spot. Back on the floor it walks and fights.

var tree: SceneTree
var stage: Node3D
var world: CombatWorld
var player: CombatActor
var presenter: EncounterPresenter
var started: Array[Dictionary] = []
var landed_at: float = -1.0


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	started = []
	landed_at = -1.0


func after_each() -> void:
	if stage != null and is_instance_valid(stage):
		stage.get_parent().remove_child(stage)
		stage.queue_free()
	stage = null


func open(player_at: Vector3) -> void:
	stage = Node3D.new()
	tree.root.add_child(stage)
	world = CombatWorld.new()
	stage.add_child(world)
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = player_at
	body.collision_layer = 1 << 1
	body.collision_mask = 1 | (1 << 2)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	stage.add_child(body)
	player = CombatActor.new()
	player.actor_id = &"player"
	player.is_player = true
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player.stats = stats
	player.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	body.add_child(player)
	player.fighter.brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	presenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await tree.process_frame
	var problems: PackedStringArray = await presenter.load_encounter(PlaceholderBosses.crawler_encounter(), PlaceholderBosses.roster(), world, player)
	assert_empty(problems, "the crawler fight loads")
	crawler_actor().combatant().executor.started.connect(_on_started)
	presenter.crawler_of(&"boss").landed.connect(_on_landed)


func _on_started(action: ActionDefinition) -> void:
	started.append({"id": action.action_id, "clinging": crawler_actor().fighter.clinging})


func _on_landed() -> void:
	landed_at = crawler_actor().combatant().executor.time if crawler_actor().combatant().executor.is_running() else -1.0


func physics(n: int) -> void:
	for i: int in n:
		await tree.physics_frame


func crawler_actor() -> CombatActor:
	return presenter.actors[&"boss"]


func test_the_crawler_climbs_onto_the_ceiling_and_clings_there() -> void:
	# Far from the path, so nothing is ever overhead: it crawls the whole way.
	await open(Vector3(0.0, 0.0, 8.0))
	var driver: SurfaceCrawlerDriver = presenter.crawler_of(&"boss")
	assert_not_null(driver, "the crawler has a driver")
	assert_true(driver.running, "it crawls from the start")
	assert_true(crawler_actor().external_motion, "the driver owns its body")
	var top: float = 0.0
	var ceiling_ticks: int = 0
	for i: int in 9 * 60:
		await physics(1)
		var body: Node3D = crawler_actor().body
		top = maxf(top, body.global_position.y)
		if driver.crawler.surface() == SurfaceCrawler.Surface.CEILING:
			ceiling_ticks += 1
			assert_true(crawler_actor().fighter.clinging, "clinging on the ceiling")
			assert_almost(crawler_actor().fighter.position().y, body.global_position.y, 0.05, "the fighter is where the body hangs")
	assert_gt(top, PlaceholderArenas.VAULT_HEIGHT - 0.3, "it reached the ceiling (top %.2f m)" % top)
	assert_gt(float(ceiling_ticks), 60.0, "and crawled along it")
	for s: Dictionary in started:
		assert_false(bool(s["clinging"]), "no move from the ceiling with nothing below (%s)" % s["id"])


func test_over_the_player_it_drops_and_the_ring_lands_where_it_fell() -> void:
	# Under the ceiling run, near where it comes off the west wall.
	await open(Vector3(-5.0, 0.0, -4.5))
	var driver: SurfaceCrawlerDriver = presenter.crawler_of(&"boss")
	var dropped: bool = false
	var hp: float = player.combatant().health.hp
	var ticks: int = 0
	while ticks < 20 * 60 and not (dropped and not driver.running and landed_at >= 0.0):
		await physics(1)
		ticks += 1
		if driver.is_dropping():
			dropped = true
	assert_true(dropped, "it let go of the ceiling within 20 s")
	var overhead: Array[StringName] = [&"crawler_drop_slam", &"crawler_ceiling_swipe"]
	for s: Dictionary in started:
		if bool(s["clinging"]):
			assert_has(overhead, s["id"], "only overhead moves while clinging")
	var ring: float = 1.2
	assert_between(landed_at, ring - 0.15, ring + 0.05, "landed %.3f s into the drop; the ring starts at %.1f s" % [landed_at, ring])
	var body: Node3D = crawler_actor().body
	assert_almost(body.global_position.y, 0.0, 0.3, "on the floor")
	assert_false(driver.running, "the driver let the body go")
	assert_false(crawler_actor().external_motion, "the actor moves it again")
	assert_false(crawler_actor().fighter.clinging)
	await physics(30)
	assert_lt(player.combatant().health.hp, hp, "the ring hit the player beside the landing spot")
	# Back on the floor it fights on foot.
	var foot_moves: int = 0
	var before: int = started.size()
	await physics(8 * 60)
	for i: int in range(before, started.size()):
		if not overhead.has(started[i]["id"]):
			foot_moves += 1
	assert_gt(float(foot_moves), 0.0, "ground moves after the landing")
