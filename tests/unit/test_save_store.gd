extends TestCase

var dir: String = ""


func before_each() -> void:
	dir = "user://test_saves_%d" % Time.get_ticks_usec()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func test_round_trip() -> void:
	var store: SaveStore = SaveStore.new(dir)
	assert_eq(store.write("profile", "profile", {"runs": 3, "name": "x", "list": [1, 2]}), OK)
	var result: Dictionary = store.read("profile", "profile")
	assert_true(result["ok"])
	var data: Dictionary = result["data"]
	assert_eq(int(data["runs"]), 3)
	assert_eq(data["name"], "x")
	assert_eq(int(data["schema_version"]), 1)


func test_missing_file() -> void:
	var store: SaveStore = SaveStore.new(dir)
	var result: Dictionary = store.read("nothing", "profile")
	assert_false(result["ok"])
	assert_true(result["missing"])


func test_second_write_keeps_backup() -> void:
	var store: SaveStore = SaveStore.new(dir)
	store.write("run", "run", {"v": 1})
	store.write("run", "run", {"v": 2})
	assert_true(FileAccess.file_exists(store.path_for("run") + ".bak"))
	var data: Dictionary = store.read("run", "run")["data"]
	assert_eq(int(data["v"]), 2)


func test_corrupt_file_falls_back_to_backup() -> void:
	var store: SaveStore = SaveStore.new(dir)
	store.write("run", "run", {"v": 1})
	store.write("run", "run", {"v": 2})
	var f: FileAccess = FileAccess.open(store.path_for("run"), FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var result: Dictionary = store.read("run", "run")
	assert_true(result["ok"])
	assert_true(result["from_backup"])
	assert_eq(int(result["data"]["v"]), 1)


func test_damaged_backup_alone_is_not_missing() -> void:
	var store: SaveStore = SaveStore.new(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var f: FileAccess = FileAccess.open(store.path_for("run") + ".bak", FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var result: Dictionary = store.read("run", "run")
	assert_false(result["ok"])
	assert_false(result["missing"], "there is a file, it just cannot be read")


func test_wrong_kind_is_rejected() -> void:
	var store: SaveStore = SaveStore.new(dir)
	store.write("slot", "profile", {})
	assert_false(store.read("slot", "run")["ok"])


func test_migration_chain() -> void:
	var migrations: SaveMigrations = SaveMigrations.new()
	migrations.register("profile", 1, func(d: Dictionary) -> Dictionary:
		d["renamed"] = d.get("old", 0)
		d.erase("old")
		return d)
	migrations.register("profile", 2, func(d: Dictionary) -> Dictionary:
		d["added"] = true
		return d)
	var result: Dictionary = migrations.migrate("profile", {"schema_version": 1, "old": 5}, 3)
	assert_true(result["ok"])
	var data: Dictionary = result["data"]
	assert_eq(int(data["renamed"]), 5)
	assert_true(data["added"])
	assert_eq(int(data["schema_version"]), 3)
	assert_eq(int(result["from"]), 1)


func test_missing_migration_step_fails() -> void:
	var migrations: SaveMigrations = SaveMigrations.new()
	assert_false(migrations.migrate("profile", {"schema_version": 1}, 2)["ok"])


func test_newer_save_is_rejected() -> void:
	var migrations: SaveMigrations = SaveMigrations.new()
	assert_false(migrations.migrate("profile", {"schema_version": 5}, 1)["ok"])


func test_delete() -> void:
	var store: SaveStore = SaveStore.new(dir)
	store.write("x", "run", {})
	store.write("x", "run", {})
	store.delete("x")
	assert_false(store.exists("x"))
