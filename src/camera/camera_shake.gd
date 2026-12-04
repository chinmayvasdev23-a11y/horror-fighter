class_name CameraShake
extends RefCounted
# Trauma-based camera shake (D-15, B2): events add trauma (0-1), trauma
# decays linearly, and the shake is trauma^exponent times smooth noise,
# scaled by the comfort setting. Returns rotation offsets in radians
# (pitch, yaw, roll).

var trauma: float = 0.0
var decay: float = 0.9
var exponent: float = 2.0
var max_pitch_deg: float = 3.0
var max_yaw_deg: float = 3.0
var max_roll_deg: float = 2.0
var speed: float = 300.0
var comfort_scale: float = 1.0
var cap: float = 1.0

var _time: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()


func _init(noise_seed: int = 1337) -> void:
	_noise.seed = noise_seed
	_noise.frequency = 0.05


func add(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, cap)


func intensity() -> float:
	return pow(trauma, exponent) * comfort_scale


func tick(dt: float) -> Vector3:
	_time += dt
	trauma = maxf(0.0, trauma - decay * dt)
	var k: float = intensity()
	if k <= 0.0:
		return Vector3.ZERO
	var t: float = _time * speed
	return Vector3(
		deg_to_rad(max_pitch_deg) * k * _noise.get_noise_2d(1.0, t),
		deg_to_rad(max_yaw_deg) * k * _noise.get_noise_2d(101.0, t),
		deg_to_rad(max_roll_deg) * k * _noise.get_noise_2d(211.0, t))
