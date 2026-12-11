class_name HapticsDirector
extends Node
# Listens for hits and sends rumble to the connected pads (technical design
# §10.4). Reads comfort/haptics and comfort/heartbeat_haptics from
# SettingsService every frame, so a change applies at once. Thin node over
# HapticPlayer, which holds the logic.

# Where motor levels go; the default drives every connected pad. Tests set
# their own.
var sink: Callable = Callable()
var player_id: StringName = &"player"
var player: HapticPlayer = HapticPlayer.new()

var _health: HealthPool = null
var _last: Vector2 = Vector2.ZERO


func _ready() -> void:
	EventBus.hit_resolved.connect(on_hit)


func _exit_tree() -> void:
	if EventBus.hit_resolved.is_connected(on_hit):
		EventBus.hit_resolved.disconnect(on_hit)
	_stop_pads()


# Follow this health pool for the low-HP heartbeat.
func bind_health(health: HealthPool) -> void:
	_health = health


func on_hit(r: HitResult) -> void:
	var strength: Array[float] = []
	var pattern: HapticPattern = HapticPatterns.for_hit(r, player_id, strength)
	if pattern != null:
		player.play(pattern, strength[0])


# A colossus step `distance` metres away.
func on_footstep(distance: float, size_scale: float = 1.0) -> void:
	player.play(HapticPatterns.footstep(distance, size_scale))


# Climbing: strain 0-1 while holding a grip, negative when not climbing.
func set_climbing(strain: float) -> void:
	player.set_grip(strain)


func _process(delta: float) -> void:
	player.master = SettingsService.get_float("comfort/haptics")
	player.heartbeat_enabled = SettingsService.get_bool("comfort/heartbeat_haptics")
	if _health != null:
		player.set_hp_ratio(_health.ratio())
	var level: Vector2 = player.tick(delta)
	if level != _last:
		_last = level
		if level == Vector2.ZERO:
			_stop_pads()
	if level != Vector2.ZERO:
		_send(level)


func _send(level: Vector2) -> void:
	if sink.is_valid():
		sink.call(level.x, level.y)
		return
	for pad: int in Input.get_connected_joypads():
		# Duration just over a frame, so the rumble ends by itself if this node stops.
		Input.start_joy_vibration(pad, level.x, level.y, 0.1)


func _stop_pads() -> void:
	if sink.is_valid():
		sink.call(0.0, 0.0)
		return
	for pad: int in Input.get_connected_joypads():
		Input.stop_joy_vibration(pad)
