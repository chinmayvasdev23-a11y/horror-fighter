extends TestCase
# DreadDirector node (S4.1): events on the bus reach the tension model, the
# channels reach the AudioDirector parameters, the distortion stack and
# EventBus.dread_changed, and telegraphs open and close on both.

var _director: DreadDirector = null
var _stack: DistortionStack = null
var _last: Dictionary = {}


func before_each() -> void:
	_last = {}
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	_stack = DistortionStack.new()
	root.add_child(_stack)
	_director = DreadDirector.new()
	root.add_child(_director)
	_director.distortion_stack = _stack
	var p: DreadProfile = DreadProfile.new()
	p.profile_id = &"test_profile"
	p.phase_baselines = PackedFloat32Array([0.1, 0.3])
	p.low_hp_baseline = 0.0
	_director.register_profile(p)
	_director.start_for(&"test_profile")
	EventBus.dread_changed.connect(_on_dread)


func after_each() -> void:
	if EventBus.dread_changed.is_connected(_on_dread):
		EventBus.dread_changed.disconnect(_on_dread)
	for n: Node in [_director, _stack]:
		if n != null:
			n.get_parent().remove_child(n)
			n.queue_free()
	_director = null
	_stack = null


func _on_dread(params: Dictionary) -> void:
	_last = params


func _hit(outcome: HitResult.Outcome, damage: float) -> void:
	var r: HitResult = HitResult.new()
	r.attacker_id = &"boss"
	r.defender_id = &"player"
	r.outcome = outcome
	r.hp_damage = damage
	EventBus.hit_resolved.emit(r)


func test_profile_is_picked_by_id_and_unknown_falls_back() -> void:
	assert_almost(_director.core.tension, 0.1)
	_director.start_for(&"missing")
	assert_almost(_director.core.tension, DreadProfile.new().baseline(0, 1.0))


func test_bus_events_add_tension() -> void:
	_hit(HitResult.Outcome.HIT, 10.0)
	assert_almost(_director.core.tension, 0.18)
	_hit(HitResult.Outcome.PERFECT_EVADE, 0.0)
	assert_almost(_director.core.tension, 0.28, 0.0001, "a near miss")
	_hit(HitResult.Outcome.HIT, 0.0)
	assert_almost(_director.core.tension, 0.28, 0.0001, "no damage, no impulse")
	EventBus.special_confirmed.emit(&"boss", &"spec")
	assert_almost(_director.core.tension, 0.53)
	EventBus.special_confirmed.emit(&"player", &"spec")
	assert_almost(_director.core.tension, 0.53, 0.0001, "the player's own special adds nothing")
	EventBus.boss_phase_changed.emit(&"boss", 1)
	assert_almost(_director.core.tension, 0.83)


func test_channels_reach_audio_stack_and_bus() -> void:
	_director.core.tension = 0.6
	_director.step(1.0 / 60.0)
	assert_not_empty(_last)
	assert_almost(AudioDirector.core.get_param(SynthParams.DRONE_GAIN), float(_last[&"drone_gain"]), 0.0001)
	assert_almost(AudioDirector.core.get_param(MusicParams.INTENSITY), float(_last[&"music_intensity"]), 0.0001)
	assert_almost(AudioDirector.core.get_param(SynthParams.HEARTBEAT_RATE), float(_last[&"heartbeat_rate"]), 0.0001)
	assert_gt(AudioDirector.core.get_param(SynthParams.HEARTBEAT_RATE), 62.0)
	assert_almost(_stack.channels.vignette, float(_last[&"vignette"]), 0.0001)


func test_telegraph_opens_and_closes_after_lead_time() -> void:
	EventBus.telegraph_started.emit(&"boss", {"strength": 1.0, "lead_time": 0.3})
	assert_true(_director.core.is_telegraph_open())
	assert_eq(_stack.open_telegraph_count(), 1)
	EventBus.telegraph_started.emit(&"player", {"lead_time": 0.3})
	assert_eq(_stack.open_telegraph_count(), 1, "the player's own moves are not telegraphs")
	for i: int in 12:
		_director.step(1.0 / 60.0)
	assert_true(_director.core.is_telegraph_open())
	for i: int in 8:
		_director.step(1.0 / 60.0)
	assert_false(_director.core.is_telegraph_open())
	assert_eq(_stack.open_telegraph_count(), 0)


func test_health_pools_drive_low_hp_and_heal() -> void:
	var player_pool: HealthPool = HealthPool.new(100.0)
	var boss_pool: HealthPool = HealthPool.new(100.0)
	_director.bind_health(player_pool, boss_pool)
	player_pool.damage(80.0)
	_director.step(1.0 / 60.0)
	assert_almost(_director.core.tension, 0.25, 0.002, "low HP impulse")
	var before: float = _director.core.tension
	player_pool.heal(10.0)
	_director.step(1.0 / 60.0)
	assert_lt(_director.core.tension, before - 0.04, "a heal lowers tension")
	boss_pool.damage(50.0)
	_director.step(1.0 / 60.0)
	assert_almost(_director.core.boss_hp_ratio, 0.5)


func test_comfort_setting_changes_apply_at_once() -> void:
	var saved: Variant = SettingsService.get_value("comfort/fov_effects")
	SettingsService.settings.set_value("comfort/fov_effects", 0.0)
	SettingsService.changed.emit("comfort/fov_effects", 0.0)
	_director.core.tension = 0.7
	assert_almost(_director.core.channel(&"fov_breathing"), 0.0)
	SettingsService.settings.set_value("comfort/fov_effects", saved)
	SettingsService.changed.emit("comfort/fov_effects", saved)
	assert_almost(_director.core.channel(&"fov_breathing"), 0.7)
