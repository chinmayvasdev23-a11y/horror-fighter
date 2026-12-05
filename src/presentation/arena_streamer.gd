class_name ArenaStreamer
extends RefCounted
# Background loading of the scenes a streamed arena swap needs (S3.9, D-18),
# with ResourceLoader's threaded requests:
# https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html
# One load runs at a time, because several large scenes at once have crashed
# or frozen recent versions (godotengine/godot#111202). A missing path is
# refused up front: load_threaded_request() returns OK for one (4.7.2). Each
# request is collected exactly once; call poll() every frame and drain()
# before dropping the streamer.

var _queue: PackedStringArray = PackedStringArray()
var _loading: String = ""
# path -> PackedScene
var _loaded: Dictionary = {}
var _failed: PackedStringArray = PackedStringArray()


# False when there is nothing to load at `path`.
func request(path: String) -> bool:
	if path.is_empty():
		return false
	if _loaded.has(path) or _loading == path or _queue.has(path):
		return true
	if not ResourceLoader.exists(path, "PackedScene"):
		_fail(path)
		return false
	var failed_before: int = _failed.find(path)
	if failed_before >= 0:
		_failed.remove_at(failed_before)
	_queue.append(path)
	poll()
	return true


func poll() -> void:
	if not _loading.is_empty():
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_loading)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_collect()
	while _loading.is_empty() and not _queue.is_empty():
		var path: String = _queue[0]
		_queue.remove_at(0)
		if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
			_loading = path
		else:
			_fail(path)


func is_ready(path: String) -> bool:
	return _loaded.has(path)


func has_failed(path: String) -> bool:
	return _failed.has(path)


# The path being loaded now, or empty.
func loading() -> String:
	return _loading


# Null until is_ready().
func packed(path: String) -> PackedScene:
	var found: PackedScene = _loaded.get(path, null)
	return found


# Waits for the load in flight and forgets the queue.
func drain() -> void:
	_queue.clear()
	if not _loading.is_empty():
		_collect()


# load_threaded_get() waits if the load is not finished.
func _collect() -> void:
	var path: String = _loading
	_loading = ""
	var resource: Resource = ResourceLoader.load_threaded_get(path)
	if resource is PackedScene:
		_loaded[path] = resource
	else:
		_fail(path)


func _fail(path: String) -> void:
	if not _failed.has(path):
		_failed.append(path)
