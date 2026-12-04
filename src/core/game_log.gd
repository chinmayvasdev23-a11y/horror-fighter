extends Node
# Autoload "GameLog": levelled, channelled logging.
# Warnings and errors are mirrored to push_warning / push_error so they show
# in the editor debugger. Recent lines are kept for the debug overlay and for
# crash reports.

enum Level { TRACE, DEBUG, INFO, WARN, ERROR }

const LEVEL_NAMES := ["TRACE", "DEBUG", "INFO", "WARN", "ERROR"]
const HISTORY_SIZE: int = 256

var level: Level = Level.INFO
var muted_channels: Dictionary = {}

var _history: PackedStringArray = PackedStringArray()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.is_debug_build():
		level = Level.DEBUG


func trace(channel: StringName, message: String) -> void:
	_write(Level.TRACE, channel, message)


func debug(channel: StringName, message: String) -> void:
	_write(Level.DEBUG, channel, message)


func info(channel: StringName, message: String) -> void:
	_write(Level.INFO, channel, message)


func warn(channel: StringName, message: String) -> void:
	_write(Level.WARN, channel, message)


func error(channel: StringName, message: String) -> void:
	_write(Level.ERROR, channel, message)


func mute(channel: StringName, muted: bool = true) -> void:
	if muted:
		muted_channels[channel] = true
	else:
		muted_channels.erase(channel)


func recent(count: int = 50) -> PackedStringArray:
	var start: int = maxi(0, _history.size() - count)
	return _history.slice(start)


func _write(lvl: Level, channel: StringName, message: String) -> void:
	if lvl < level or muted_channels.has(channel):
		return
	var line: String = "[%s] %s: %s" % [LEVEL_NAMES[lvl], channel, message]
	_history.append(line)
	if _history.size() > HISTORY_SIZE:
		_history = _history.slice(_history.size() - HISTORY_SIZE)
	match lvl:
		Level.WARN:
			push_warning(line)
		Level.ERROR:
			push_error(line)
		_:
			print(line)
