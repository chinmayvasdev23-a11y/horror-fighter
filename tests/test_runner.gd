extends Node
# Headless test runner (D-23). Runs every test_*.gd under tests/unit and
# tests/integration and quits with exit code 1 if anything fails.
#
#   godot --headless --path . res://tests/test_runner.tscn
#   godot --headless --path . res://tests/test_runner.tscn -- --filter=meter
#   godot --headless --path . res://tests/test_runner.tscn -- --junit=user://junit.xml
#
# tools/run_tests.sh and tools/run_tests.ps1 wrap these commands and also fail
# the run when the log contains script errors (GDScript has no exceptions, so
# a crashing test can only be seen in the log).

const TEST_DIRS := ["res://tests/unit", "res://tests/integration"]

var _filter: String = ""
var _junit_path: String = ""
var _verbose: bool = false
var _cases: Array[Dictionary] = []


func _ready() -> void:
	_parse_args()
	await get_tree().process_frame
	var code: int = await run_all()
	get_tree().quit(code)


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			_filter = arg.substr("--filter=".length())
		elif arg.begins_with("--junit="):
			_junit_path = arg.substr("--junit=".length())
		elif arg == "--verbose":
			_verbose = true


func run_all() -> int:
	var started: int = Time.get_ticks_msec()
	var passed: int = 0
	var failed: int = 0
	var assertions: int = 0
	for path: String in _collect_files():
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			_report(path, "(load)", false, PackedStringArray(["script failed to load or compile"]), 0.0)
			continue
		for method: String in _test_methods(script):
			var test_id: String = "%s:%s" % [path.get_file(), method]
			if not _filter.is_empty() and not test_id.contains(_filter):
				continue
			var instance: Variant = script.new()
			if not instance is TestCase:
				failed += 1
				_report(path, method, false, PackedStringArray(["test scripts must extend TestCase"]), 0.0)
				break
			var test: TestCase = instance
			# Printed before the test runs, so a test that hangs or hits a
			# script error is the last name in the log.
			print("  run   %s :: %s" % [path.get_file(), method])
			var t0: int = Time.get_ticks_usec()
			test.before_each()
			await test.call(method)
			test.after_each()
			var seconds: float = float(Time.get_ticks_usec() - t0) / 1000000.0
			assertions += test.assertion_count()
			var problems: PackedStringArray = test.failures()
			if test.assertion_count() == 0:
				problems.append("test made no assertions")
			var ok: bool = problems.is_empty()
			if ok:
				passed += 1
			else:
				failed += 1
			_report(path, method, ok, problems, seconds)
	var elapsed: float = float(Time.get_ticks_msec() - started) / 1000.0
	print("")
	print("Tests: %d passed, %d failed, %d assertions in %.2f s" % [passed, failed, assertions, elapsed])
	if not _junit_path.is_empty():
		_write_junit(elapsed)
	if passed + failed == 0:
		print("No tests matched.")
		return 1
	return 1 if failed > 0 else 0


func _collect_files() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for dir: String in TEST_DIRS:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file: String in DirAccess.get_files_at(dir):
			if file.begins_with("test_") and file.ends_with(".gd"):
				out.append(dir.path_join(file))
	out.sort()
	return out


func _test_methods(script: GDScript) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for info: Dictionary in script.get_script_method_list():
		var method_name: String = str(info.get("name", ""))
		if method_name.begins_with("test_") and not out.has(method_name):
			out.append(method_name)
	return out


func _report(path: String, method: String, ok: bool, problems: PackedStringArray, seconds: float) -> void:
	_cases.append({"file": path.get_file(), "name": method, "ok": ok, "problems": problems, "time": seconds})
	if ok:
		if _verbose:
			print("  ok    %s :: %s" % [path.get_file(), method])
		return
	print("  FAIL  %s :: %s" % [path.get_file(), method])
	for p: String in problems:
		print("        - " + p)


func _write_junit(elapsed: float) -> void:
	var failures: int = 0
	var lines: PackedStringArray = PackedStringArray()
	for c: Dictionary in _cases:
		var case_ok: bool = c["ok"]
		if not case_ok:
			failures += 1
	lines.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
	lines.append("<testsuite name=\"godot\" tests=\"%d\" failures=\"%d\" time=\"%.3f\">" % [_cases.size(), failures, elapsed])
	for c: Dictionary in _cases:
		var case_time: float = c["time"]
		lines.append("  <testcase classname=\"%s\" name=\"%s\" time=\"%.4f\">" % [str(c["file"]).xml_escape(), str(c["name"]).xml_escape(), case_time])
		var case_ok: bool = c["ok"]
		if not case_ok:
			var problems: PackedStringArray = c["problems"]
			lines.append("    <failure message=\"%s\"/>" % "; ".join(problems).xml_escape(true))
		lines.append("  </testcase>")
	lines.append("</testsuite>")
	var file: FileAccess = FileAccess.open(_junit_path, FileAccess.WRITE)
	if file == null:
		push_warning("could not write JUnit report to " + _junit_path)
		return
	file.store_string("\n".join(lines) + "\n")
	file.close()
