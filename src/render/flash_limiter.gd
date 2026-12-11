class_name FlashLimiter
extends RefCounted
# Flash limiter (technical design §10.3, S4.7). Presentation code that wants
# to flash the screen (hit flash, lightning, a telegraph glint, a special
# wipe) calls request() first and draws the flash at the intensity it returns.
# The limiter keeps a rolling one-second record of the flashes it granted and:
#   - refuses a flash once the level's flashes per second are used up,
#   - scales a flash down so its luminance change stays under the level's cap,
#   - scales a saturated-red flash down further (red flashes are riskier),
#   - ignores very small flashes (a glint), which the rate cap does not count.
# Times are real seconds (not the combat clock, so hit-stop and slow motion do
# not stretch a flash window). Pure logic: no nodes, no autoloads.
#
# Thresholds follow the W3C text for WCAG 2.3.1 (general flash: a pair of
# opposing luminance changes of 10% or more where the darker image is below
# 0.80; at most 3 per second; saturated red: R/(R+G+B) >= 0.8), then go
# stricter. https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold

enum Level { NORMAL, REDUCED, PHOTOSENSITIVE }

const WINDOW: float = 1.0
# Flashes covering less than this share of the screen are not counted. The
# W3C area limit is about 0.6 % of a 10-degree field on a typical screen; this
# is deliberately far more cautious.
const SMALL_AREA: float = 0.02
const RED_RATIO: float = 0.8
# Per level: flashes per second, largest luminance change (0-1) of one flash,
# and largest luminance change of a saturated-red flash (0 = no red flashes).
const LIMITS := {
	Level.NORMAL: {"per_second": 3, "max_delta": 0.6, "max_red_delta": 0.3},
	Level.REDUCED: {"per_second": 2, "max_delta": 0.3, "max_red_delta": 0.12},
	Level.PHOTOSENSITIVE: {"per_second": 1, "max_delta": 0.1, "max_red_delta": 0.0},
}

var level: Level = Level.NORMAL

# Times of the flashes granted in the last second, oldest first.
var _granted: Array[float] = []


static func level_from_flags(flash_reduction: bool, photosensitivity: bool) -> Level:
	# Photosensitivity mode wins over flash reduction.
	if photosensitivity:
		return Level.PHOTOSENSITIVE
	if flash_reduction:
		return Level.REDUCED
	return Level.NORMAL


static func relative_luminance(color: Color) -> float:
	# WCAG relative luminance of an sRGB colour (0 black, 1 white).
	return 0.2126 * _linear(color.r) + 0.7152 * _linear(color.g) + 0.0722 * _linear(color.b)


static func is_saturated_red(color: Color) -> bool:
	var total: float = color.r + color.g + color.b
	if total <= 0.0001:
		return false
	return color.r / total >= RED_RATIO


static func _linear(channel: float) -> float:
	var c: float = clampf(channel, 0.0, 1.0)
	if c <= 0.04045:
		return c / 12.92
	return pow((c + 0.055) / 1.055, 2.4)


func apply_settings(settings: GameSettings) -> void:
	level = level_from_flags(
		settings.get_bool("comfort/flash_reduction"),
		settings.get_bool("comfort/photosensitivity_mode"))


func set_level(new_level: Level) -> void:
	level = new_level


func per_second() -> int:
	var limits: Dictionary = LIMITS[level]
	return int(limits["per_second"])


func max_delta(color: Color) -> float:
	var limits: Dictionary = LIMITS[level]
	if is_saturated_red(color):
		return float(limits["max_red_delta"])
	return float(limits["max_delta"])


func request(time: float, intensity: float, color: Color = Color.WHITE, area: float = 1.0) -> float:
	# Asks to flash the screen at `time` (seconds) with `intensity` 0-1 (the
	# luminance change the flash would cause at full strength) and the flash's
	# colour and share of the screen. Returns the intensity to draw: 0 when the
	# flash is refused, otherwise the request cut down to the level's cap.
	var wanted: float = clampf(intensity, 0.0, 1.0)
	if wanted <= 0.0:
		return 0.0
	var cap: float = max_delta(color)
	var granted: float = minf(wanted, cap)
	if granted <= 0.0:
		return 0.0
	if area < SMALL_AREA:
		return granted
	_forget_before(time - WINDOW)
	if _granted.size() >= per_second():
		return 0.0
	_granted.append(time)
	return granted


func flashes_in_window(time: float) -> int:
	_forget_before(time - WINDOW)
	return _granted.size()


func next_allowed_time(time: float) -> float:
	# The earliest time a counted flash would be granted.
	_forget_before(time - WINDOW)
	if _granted.size() < per_second():
		return time
	return _granted[_granted.size() - per_second()] + WINDOW


func reset() -> void:
	_granted.clear()


func _forget_before(oldest: float) -> void:
	while not _granted.is_empty() and _granted[0] <= oldest:
		_granted.remove_at(0)
