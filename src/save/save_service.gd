extends Node
# Autoload "SaveService": the game's save files (technical design §3.5).
#   settings  user://saves/settings.json   comfort, audio, controls...
#   profile   user://saves/profile.json    codex, achievements, collectibles,
#                                          playthrough count (persistent)
#   run       user://saves/run.json        the run in progress (resume)

signal saved(slot: String)
signal load_failed(slot: String, message: String)

const SLOT_SETTINGS: String = "settings"
const SLOT_PROFILE: String = "profile"
const SLOT_RUN: String = "run"

var store: SaveStore = SaveStore.new("user://saves")


func save_slot(slot: String, data: Dictionary) -> bool:
	var err: Error = store.write(slot, slot, data)
	if err != OK:
		GameLog.error(&"save", "could not write %s: %s" % [slot, error_string(err)])
		return false
	saved.emit(slot)
	return true


func load_slot(slot: String) -> Dictionary:
	# Returns the stored data, or an empty Dictionary when there is no save
	# or it could not be read (the failure is logged and signalled).
	var result: Dictionary = store.read(slot, slot)
	if result["ok"]:
		if result["from_backup"]:
			GameLog.warn(&"save", "%s was restored from its backup" % slot)
		var data: Dictionary = result["data"]
		return data
	if not result["missing"]:
		var message: String = str(result["error"])
		GameLog.error(&"save", "could not read %s: %s" % [slot, message])
		load_failed.emit(slot, message)
	return {}


func has_slot(slot: String) -> bool:
	return store.exists(slot)


func delete_slot(slot: String) -> void:
	store.delete(slot)
