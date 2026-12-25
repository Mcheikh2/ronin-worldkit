extends SceneTree
## Headless test runner. Exit code = number of failed tests (0 = all green).
##
##   godot --headless --path . -s res://tests/run_tests.gd
##   godot --headless --path . -s res://tests/run_tests.gd -- --only=hydrology   (one suite)
##
## The report is printed and written to res://tests/last-run.txt (full runs only).

const SUITES: Array[String] = [
	"res://tests/suites/test_determinism.gd",
	"res://tests/suites/test_heightmap.gd",
	"res://tests/suites/test_erosion.gd",
	"res://tests/suites/test_climate.gd",
	"res://tests/suites/test_hydrology.gd",
	"res://tests/suites/test_biomes.gd",
	"res://tests/suites/test_resources.gd",
	"res://tests/suites/test_settlements.gd",
	"res://tests/suites/test_roads.gd",
	"res://tests/suites/test_integration.gd",
	"res://tests/suites/test_editor.gd",
]

var _lines: PackedStringArray = []


## Captures engine and script errors raised while a test runs: any error fails that test, so a script error
## that aborts a test function can never pass silently. Warnings are not failures.
class ErrorCatcher:
	extends Logger
	var errors: PackedStringArray = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s at %s:%d %s" % [code if rationale == "" else rationale, file.get_file(), line, function])

	func _log_message(message: String, error: bool) -> void:
		pass


func _initialize() -> void:
	var only: String = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.substr(7)
	var info: Dictionary = Engine.get_version_info()
	_out("Ronin WorldKit tests | Godot %s | %s | %s" % [info.get("string", "?"), OS.get_name(), Time.get_datetime_string_from_system()])
	var passed: int = 0
	var failed: int = 0
	var skipped: int = 0
	var t_all: int = Time.get_ticks_msec()
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	for path in SUITES:
		var suite_name: String = path.get_file().get_basename().trim_prefix("test_")
		if only != "" and suite_name != only:
			continue
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			_out("[FAIL] %s :: could not load the suite" % suite_name)
			failed += 1
			continue
		var methods: Array[String] = []
		for m: Dictionary in script.get_script_method_list():
			var mname: String = m["name"]
			if mname.begins_with("test_") and not methods.has(mname):
				methods.append(mname)
		for mname in methods:
			var suite: RefCounted = script.new()
			catcher.errors.clear()
			var t0: int = Time.get_ticks_msec()
			suite.call(mname)
			var ms: int = Time.get_ticks_msec() - t0
			var fails: PackedStringArray = suite.get("failures")
			var expected: PackedStringArray = suite.get("expected_errors")
			var matched := PackedByteArray()
			matched.resize(expected.size())
			var expected_seen: int = 0
			for e in catcher.errors:
				var hit: int = -1
				for k in expected.size():
					if e.contains(expected[k]):
						hit = k
						break
				if hit < 0:
					fails.append("engine/script error: " + e)
				else:
					matched[hit] = 1
					expected_seen += 1
			for k in expected.size():
				if matched[k] == 0:
					fails.append("expected an error containing \"%s\", none was raised" % expected[k])
			var note: String = "" if expected_seen == 0 else ", %d expected error(s) printed above" % expected_seen
			var skip_reason: String = suite.get("skipped_reason")
			if not fails.is_empty():
				failed += 1
				_out("[FAIL] %s :: %s (%d ms)" % [suite_name, mname, ms])
				for f in fails:
					_out("         - " + f)
			elif skip_reason != "":
				skipped += 1
				_out("[SKIP] %s :: %s - %s" % [suite_name, mname, skip_reason])
			else:
				passed += 1
				_out("[PASS] %s :: %s (%d ms%s)" % [suite_name, mname, ms, note])
	OS.remove_logger(catcher)
	var total_s: float = float(Time.get_ticks_msec() - t_all) / 1000.0
	_out("Summary: %d passed, %d failed, %d skipped in %.1f s" % [passed, failed, skipped, total_s])
	if only == "":
		var f := FileAccess.open("res://tests/last-run.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	quit(failed)


func _out(line: String) -> void:
	print(line)
	_lines.append(line)
