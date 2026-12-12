class_name DreadCameraMotion
extends RefCounted
# The Dread Director's camera channels as motion (technical design 10.1,
# S4.F2): a slow FOV "breath" and a slower roll drift, each as large as its
# channel (0 to 1) says. Pure logic, real seconds. Comfort is already in the
# channels (DreadDirectorCore: `comfort/fov_effects` for the breath,
# `comfort/camera_shake` for the roll), so nothing is scaled again here.
# The channel levels are followed at LEVEL_RATE, so a director switched off
# for a cutscene does not make the view jump.

# Largest swing each way at channel 1. Provisional until the owner has seen it.
const BREATH_FOV_DEG: float = 2.5
const ROLL_DEG: float = 1.2
const BREATH_PERIOD: float = 4.6
const ROLL_PERIOD: float = 11.0
# Fastest change of a level, per second.
const LEVEL_RATE: float = 2.0

# The swing now: degrees added to the camera's FOV, and its roll in radians.
var fov_deg: float = 0.0
var roll: float = 0.0
# The followed channel levels, 0 to 1.
var breathing: float = 0.0
var drift: float = 0.0

var _time: float = 0.0


func step(delta: float, breathing_channel: float, drift_channel: float) -> void:
	if delta <= 0.0:
		return
	_time += delta
	breathing = move_toward(breathing, clampf(breathing_channel, 0.0, 1.0), LEVEL_RATE * delta)
	drift = move_toward(drift, clampf(drift_channel, 0.0, 1.0), LEVEL_RATE * delta)
	fov_deg = BREATH_FOV_DEG * breathing * sin(TAU * _time / BREATH_PERIOD)
	roll = deg_to_rad(ROLL_DEG) * drift * sin(TAU * _time / ROLL_PERIOD)
