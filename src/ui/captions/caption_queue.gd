class_name CaptionQueue
extends RefCounted
# Caption queue (build plan S4.9, technical design §10.2): speech and
# non-speech sounds with their source and direction, timed for reading and
# filtered by the captions/* settings. Pure logic: it takes the GameSettings
# it reads as an argument and is advanced with tick(), so tests need no scene.
#
# Rules:
# - captions/enabled off: nothing is accepted and nothing is shown.
# - captions/sound_captions off: sounds are not accepted, and any already
#   showing are hidden; speech still shows.
# - captions/speaker_names off: the speaker is left out of speech lines.
# - captions/size and captions/background_opacity are read by the view
#   (font_scale(), background_alpha()).
# - At most MAX_LINES show at once. A sound posted again while it shows only
#   renews the line and counts up. A new sound takes the place of the oldest
#   sound; if only speech is showing, the sound is dropped (it is stale before
#   a slot would free). Speech never gets dropped: it waits its turn, up to
#   MAX_PENDING lines, and is shown in order.

const DIR_AHEAD: StringName = &"ahead"
const DIR_BEHIND: StringName = &"behind"
const DIR_LEFT: StringName = &"left"
const DIR_RIGHT: StringName = &"right"
const DIR_ABOVE: StringName = &"above"
const DIR_BELOW: StringName = &"below"
# Right on top of the listener: no useful direction.
const DIR_NEAR: StringName = &"near"

const MAX_LINES: int = 3
const MAX_PENDING: int = 8
# Reading time: a minimum, plus a share per character (about 17 characters a
# second), up to a maximum.
const MIN_SECONDS: float = 1.5
const SECONDS_PER_CHAR: float = 0.06
const MAX_SECONDS: float = 7.0
# Within this horizontal distance a source counts as on top of the listener.
const NEAR_DISTANCE: float = 1.0
# A source this much higher or lower than the listener, and more than twice
# its horizontal distance away, is above or below rather than to a side.
const VERTICAL_MARGIN: float = 2.0
# The front and back cones are this wide on each side of the facing, in degrees.
const FRONT_HALF_ANGLE: float = 45.0
const BACK_HALF_ANGLE: float = 45.0

# Translation keys for direction words, by direction.
const DIRECTION_KEYS := {
	&"ahead": "CAPTION_DIR_AHEAD",
	&"behind": "CAPTION_DIR_BEHIND",
	&"left": "CAPTION_DIR_LEFT",
	&"right": "CAPTION_DIR_RIGHT",
	&"above": "CAPTION_DIR_ABOVE",
	&"below": "CAPTION_DIR_BELOW",
	&"near": "CAPTION_DIR_NEAR",
}

var _settings: GameSettings = null
var _lines: Array[CaptionLine] = []
var _pending: Array[CaptionLine] = []


func _init(settings: GameSettings) -> void:
	_settings = settings


# Seconds a caption of this text stays up.
static func reading_seconds(text: String) -> float:
	return clampf(MIN_SECONDS + SECONDS_PER_CHAR * float(text.length()), MIN_SECONDS, MAX_SECONDS)


# Where a source is, as heard by a listener at listener_pos facing
# listener_forward (a camera's -Z). Sideways is judged on the ground plane.
static func direction_of(listener_pos: Vector3, listener_forward: Vector3, source_pos: Vector3) -> StringName:
	var offset: Vector3 = source_pos - listener_pos
	var flat: Vector3 = Vector3(offset.x, 0.0, offset.z)
	var flat_length: float = flat.length()
	if absf(offset.y) >= VERTICAL_MARGIN and absf(offset.y) > flat_length * 2.0:
		return DIR_ABOVE if offset.y > 0.0 else DIR_BELOW
	if flat_length < NEAR_DISTANCE:
		return DIR_NEAR
	var facing: Vector3 = Vector3(listener_forward.x, 0.0, listener_forward.z)
	if facing.length_squared() < 0.0001:
		# Looking straight up or down: no ground-plane facing to compare.
		return DIR_NEAR
	# Positive angles turn from the facing towards the left (right-hand rule
	# about +Y, with -Z forward).
	var angle: float = rad_to_deg(facing.signed_angle_to(flat, Vector3.UP))
	if absf(angle) <= FRONT_HALF_ANGLE:
		return DIR_AHEAD
	if absf(angle) >= 180.0 - BACK_HALF_ANGLE:
		return DIR_BEHIND
	return DIR_LEFT if angle > 0.0 else DIR_RIGHT


# Shows (or queues) a spoken line. speaker_key may be empty. seconds <= 0 means
# a reading time worked out from the text. Returns false when captions are off.
func post_speech(text_key: String, speaker_key: String = "", seconds: float = 0.0) -> bool:
	if not _settings.get_bool("captions/enabled"):
		return false
	var line: CaptionLine = CaptionLine.new()
	line.kind = CaptionLine.KIND_SPEECH
	line.text_key = text_key
	line.source_key = speaker_key
	line.total = seconds if seconds > 0.0 else reading_seconds(_translate(text_key))
	line.remaining = line.total
	for shown: CaptionLine in _lines:
		if shown.matches(line.kind, text_key, speaker_key, line.direction):
			# The same words again while they still show: keep them up.
			shown.remaining = shown.total
			shown.count += 1
			return true
	if _lines.size() < MAX_LINES:
		_lines.append(line)
		return true
	if _pending.size() >= MAX_PENDING:
		return false
	_pending.append(line)
	return true


# Shows a caption for a sound. direction is one of the DIR_* names, or empty
# when unknown; source_key names what makes it and may be empty. Returns false
# when sound captions are off or the sound was dropped for lack of room.
func post_sound(text_key: String, direction: StringName = &"", seconds: float = 0.0, source_key: String = "") -> bool:
	if not _settings.get_bool("captions/enabled") or not _settings.get_bool("captions/sound_captions"):
		return false
	for shown: CaptionLine in _lines:
		if shown.matches(CaptionLine.KIND_SOUND, text_key, source_key, direction):
			shown.remaining = shown.total
			shown.count += 1
			return true
	var line: CaptionLine = CaptionLine.new()
	line.kind = CaptionLine.KIND_SOUND
	line.text_key = text_key
	line.source_key = source_key
	line.direction = direction
	line.total = seconds if seconds > 0.0 else reading_seconds(_translate(text_key))
	line.remaining = line.total
	if _lines.size() >= MAX_LINES:
		var oldest_sound: int = _oldest_sound_index()
		if oldest_sound < 0:
			return false
		_lines.remove_at(oldest_sound)
	_lines.append(line)
	return true


# Advances every line by delta seconds (real time: captions keep running in
# slow motion and while paused). Expired lines go, and waiting speech moves up.
func tick(delta: float) -> void:
	var kept: Array[CaptionLine] = []
	for line: CaptionLine in _lines:
		line.remaining -= delta
		if line.remaining > 0.0:
			kept.append(line)
	_lines = kept
	while not _pending.is_empty() and _lines.size() < MAX_LINES:
		_lines.append(_pending.pop_front())


func clear() -> void:
	_lines.clear()
	_pending.clear()


# What should be on screen now, oldest first, with the settings applied.
func visible_lines() -> Array[CaptionLine]:
	var out: Array[CaptionLine] = []
	if not _settings.get_bool("captions/enabled"):
		return out
	var sounds_on: bool = _settings.get_bool("captions/sound_captions")
	for line: CaptionLine in _lines:
		if line.is_speech() or sounds_on:
			out.append(line)
	return out


func pending_count() -> int:
	return _pending.size()


# The text of one line, in the current language and settings.
func line_text(line: CaptionLine) -> String:
	var words: String = _translate(line.text_key)
	var text: String = ""
	if line.is_speech():
		text = words
		var speaker: String = _translate(line.source_key) if not line.source_key.is_empty() else ""
		if not speaker.is_empty() and _settings.get_bool("captions/speaker_names"):
			text = _format("CAPTION_SPEECH_NAMED", [speaker, words])
	else:
		if line.direction != &"" and DIRECTION_KEYS.has(line.direction):
			var key: String = DIRECTION_KEYS[line.direction]
			text = _format("CAPTION_SOUND_DIR", [words, _translate(key)])
		else:
			text = _format("CAPTION_SOUND", [words])
		if not line.source_key.is_empty():
			text = _format("CAPTION_SOUND_FROM", [_translate(line.source_key), text])
	if line.count > 1:
		text = _format("CAPTION_REPEAT", [text, line.count])
	return text


# Multiplier on the caption font size (captions/size).
func font_scale() -> float:
	return _settings.get_float("captions/size")


# Opacity of the panel behind each line (captions/background_opacity).
func background_alpha() -> float:
	return _settings.get_float("captions/background_opacity")


func _translate(key: String) -> String:
	return tr(key)


# Fills a translated pattern such as "[%s, %s]". If the key has no translation
# (tr() returns the key itself, with no placeholders), the pieces are joined so
# the caption still reads.
func _format(key: String, args: Array) -> String:
	var pattern: String = _translate(key)
	if pattern.count("%") < args.size():
		var parts: PackedStringArray = PackedStringArray()
		for arg: Variant in args:
			parts.append(str(arg))
		return " ".join(parts)
	return pattern % args


func _oldest_sound_index() -> int:
	for i: int in _lines.size():
		if not _lines[i].is_speech():
			return i
	return -1
