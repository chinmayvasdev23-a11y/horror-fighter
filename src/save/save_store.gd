class_name SaveStore
extends RefCounted
# JSON save files with versions, migrations and atomic writes (technical
# design §3.5). A write goes to <slot>.json.tmp, the previous file becomes
# <slot>.json.bak, then the temporary file is renamed into place, so a crash
# never leaves a half-written save. Reads fall back to the backup.
# JSON stores every number as a float: convert with int() when reading ints.

var directory: String = "user://saves"
var migrations: SaveMigrations


func _init(dir: String = "user://saves", migration_table: SaveMigrations = null) -> void:
	directory = dir
	migrations = migration_table if migration_table != null else SaveMigrations.new()


func path_for(slot: String) -> String:
	return directory.path_join(slot + ".json")


func exists(slot: String) -> bool:
	var path: String = path_for(slot)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func write(slot: String, kind: String, data: Dictionary) -> Error:
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(directory)
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		return dir_err
	var payload: Dictionary = data.duplicate(true)
	payload["schema_version"] = migrations.current_version(kind)
	payload["kind"] = kind
	var text: String = JSON.stringify(payload, "\t", true, true)
	var path: String = path_for(slot)
	var tmp: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.flush()
	file.close()
	if FileAccess.file_exists(path):
		var backup_err: Error = DirAccess.rename_absolute(path, path + ".bak")
		if backup_err != OK:
			return backup_err
	return DirAccess.rename_absolute(tmp, path)


func read(slot: String, kind: String) -> Dictionary:
	# Returns {"ok": bool, "data": Dictionary, "error": String,
	# "missing": bool, "from_backup": bool, "migrated_from": int}.
	var path: String = path_for(slot)
	var result: Dictionary = _read_file(path)
	if not result["ok"] and FileAccess.file_exists(path + ".bak"):
		var backup: Dictionary = _read_file(path + ".bak")
		if backup["ok"]:
			backup["from_backup"] = true
			result = backup
		elif result["missing"]:
			# Only a damaged backup is left: the slot is unreadable, not missing.
			result = backup
	if not result["ok"]:
		return result
	var data: Dictionary = result["data"]
	var stored_kind: String = str(data.get("kind", kind))
	if stored_kind != kind:
		return _failure("file holds a %s save, expected %s" % [stored_kind, kind], false)
	var migrated: Dictionary = migrations.migrate(kind, data, migrations.current_version(kind))
	if not migrated["ok"]:
		return _failure(str(migrated["error"]), false)
	result["data"] = migrated["data"]
	result["migrated_from"] = int(migrated["from"])
	return result


func delete(slot: String) -> void:
	var path: String = path_for(slot)
	for p: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _failure("no file at " + path, true)
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return _failure("file is empty or unreadable: " + path, false)
	var json: JSON = JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		return _failure("JSON error at line %d: %s" % [json.get_error_line(), json.get_error_message()], false)
	if not json.data is Dictionary:
		return _failure("save file is not a JSON object", false)
	var data: Dictionary = json.data
	return {"ok": true, "data": data, "error": "", "missing": false, "from_backup": false, "migrated_from": 0}


func _failure(message: String, missing: bool) -> Dictionary:
	return {"ok": false, "data": {}, "error": message, "missing": missing, "from_backup": false, "migrated_from": 0}
