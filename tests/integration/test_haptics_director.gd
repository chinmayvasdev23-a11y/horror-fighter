extends TestCase
# HapticsDirector (S4.8): hits on the bus reach the motor sink, comfort/haptics
# and comfort/heartbeat_haptics apply at once, and nothing is left rumbling
# when the node leaves the tree.

var _director: HapticsDirector = null
var _sent: Array[Vector2] = []
var _saved: Dictionary = {}


func before_each() -> void:
	_sent = []
	_saved = {
		"comfort/haptics": SettingsService.get_value("comfort/haptics"),
		"comfort/heartbeat_haptics": SettingsService.get_value("comfort/heartbeat_haptics"),
	}
	_director = HapticsDirector.new()
	_director.sink = _on_motors
	(Engine.get_main_loop() as SceneTree).root.add_child(_director)


func after_each() -> void:
	if _director != null:
		_director.get_parent().remove_child(_director)
		_director.queue_free()
		_director = null
	# Set the stored values straight on the settings object: no save to disk.
	for key: String in _saved:
		SettingsService.settings.set_value(key, _saved[key])


func _on_motors(weak: float, strong: float) -> void:
	_sent.append(Vector2(weak, strong))


func _hit_on_player(reaction: HitFeel.Reaction) -> HitResult:
	var r: HitResult = HitResult.new()
	r.outcome = HitResult.Outcome.HIT
	r.reaction = reaction
	r.hp_damage = 60.0
	r.attacker_id = &"boss"
	r.defender_id = &"player"
	return r


func _peak() -> Vector2:
	var best: Vector2 = Vector2.ZERO
	for v: Vector2 in _sent:
		best = Vector2(maxf(best.x, v.x), maxf(best.y, v.y))
	return best


func test_a_hit_on_the_player_rumbles_and_then_stops() -> void:
	EventBus.hit_resolved.emit(_hit_on_player(HitFeel.Reaction.HEAVY))
	_director._process(0.016)
	assert_gt(_peak().y, 0.5, "heavy thump on the strong motor")
	for i: int in 30:
		_director._process(0.016)
	assert_eq(_sent[_sent.size() - 1], Vector2.ZERO, "the last thing sent is a stop")


func test_haptics_setting_scales_and_zero_is_silent() -> void:
	SettingsService.settings.set_value("comfort/haptics", 0.5)
	EventBus.hit_resolved.emit(_hit_on_player(HitFeel.Reaction.CRITICAL))
	_director._process(0.016)
	assert_almost(_peak().y, 0.5, 0.001)
	_sent.clear()
	SettingsService.settings.set_value("comfort/haptics", 0.0)
	EventBus.hit_resolved.emit(_hit_on_player(HitFeel.Reaction.CRITICAL))
	for i: int in 10:
		_director._process(0.016)
	assert_eq(_peak(), Vector2.ZERO, "nothing at zero")


func test_low_health_heartbeat_follows_its_setting() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	health.hp = 10.0
	_director.bind_health(health)
	for i: int in 90:
		_director._process(1.0 / 60.0)
	assert_gt(_peak().y, 0.0, "heartbeat at 10% health")
	SettingsService.settings.set_value("comfort/heartbeat_haptics", false)
	for i: int in 30:
		_director._process(1.0 / 60.0)
	_sent.clear()
	for i: int in 90:
		_director._process(1.0 / 60.0)
	assert_eq(_peak(), Vector2.ZERO, "heartbeat off")


func test_climbing_and_footsteps() -> void:
	_director.set_climbing(0.5)
	_director._process(0.016)
	assert_gt(_peak().x, 0.0, "grip rumble")
	_director.set_climbing(-1.0)
	_sent.clear()
	_director.on_footstep(3.0)
	_director._process(0.016)
	assert_gt(_peak().y, 0.3, "close colossus step")
	for i: int in 60:
		_director._process(0.016)
	_sent.clear()
	_director.on_footstep(200.0)
	_director._process(0.016)
	assert_eq(_peak(), Vector2.ZERO, "too far to feel")


func test_leaving_the_tree_stops_the_motors() -> void:
	EventBus.hit_resolved.emit(_hit_on_player(HitFeel.Reaction.HEAVY))
	_director._process(0.016)
	_sent.clear()
	_director.get_parent().remove_child(_director)
	assert_eq(_sent[_sent.size() - 1], Vector2.ZERO)
	assert_false(EventBus.hit_resolved.is_connected(_director.on_hit))
	_director.queue_free()
	_director = null
