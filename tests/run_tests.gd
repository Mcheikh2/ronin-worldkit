extends SceneTree
## Headless test runner. Exit code = number of failed tests (0 = all green).
##
##   godot --headless --path . -s res://tests/run_tests.gd
##   godot --headless --path . -s res://tests/run_tests.gd -- --only=hydrology   (one suite)
##
## The report is printed and written to res://tests/last-run.txt (full runs only).
## After the suites, the checks of tests/live_checks.gd run with real frames (they are skipped by
## `--only=<suite>`; `--only=live` runs them alone).

const LiveChecks := preload("res://tests/live_checks.gd")
## Seconds the live checks may take before they count as failed (they need about 5).
const LIVE_TIMEOUT_S: float = 90.0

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
var _only: String = ""
var _passed: int = 0
var _failed: int = 0
var _skipped: int = 0
var _t_all: int = 0
var _catcher: ErrorCatcher
var _live: Node
var _live_t0: int = 0
var _finished: bool = false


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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			_only = arg.substr(7)
	var info: Dictionary = Engine.get_version_info()
	_out("Ronin WorldKit tests | Godot %s | %s | %s" % [info.get("string", "?"), OS.get_name(), Time.get_datetime_string_from_system()])
	_t_all = Time.get_ticks_msec()
	_catcher = ErrorCatcher.new()
	OS.add_logger(_catcher)
	for path in SUITES:
		var suite_name: String = path.get_file().get_basename().trim_prefix("test_")
		if _only != "" and suite_name != _only:
			continue
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			_out("[FAIL] %s :: could not load the suite" % suite_name)
			_failed += 1
			continue
		var methods: Array[String] = []
		for m: Dictionary in script.get_script_method_list():
			var mname: String = m["name"]
			if mname.begins_with("test_") and not methods.has(mname):
				methods.append(mname)
		for mname in methods:
			var suite: RefCounted = script.new()
			_catcher.errors.clear()
			var t0: int = Time.get_ticks_msec()
			suite.call(mname)
			var ms: int = Time.get_ticks_msec() - t0
			var fails: PackedStringArray = suite.get("failures")
			var expected: PackedStringArray = suite.get("expected_errors")
			var matched := PackedByteArray()
			matched.resize(expected.size())
			var expected_seen: int = 0
			for e in _catcher.errors:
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
				_failed += 1
				_out("[FAIL] %s :: %s (%d ms)" % [suite_name, mname, ms])
				for f in fails:
					_out("         - " + f)
			elif skip_reason != "":
				_skipped += 1
				_out("[SKIP] %s :: %s - %s" % [suite_name, mname, skip_reason])
			else:
				_passed += 1
				_out("[PASS] %s :: %s (%d ms%s)" % [suite_name, mname, ms, note])
	if _only != "" and _only != "live":
		_finish()


## Frames: start the live checks on the first one, then wait for them (or the timeout).
func _process(_delta: float) -> bool:
	if _finished:
		return false
	if _live == null:
		_catcher.errors.clear()
		_live_t0 = Time.get_ticks_msec()
		_live = LiveChecks.new()
		root.add_child(_live)
		return false
	var waited_s: float = float(Time.get_ticks_msec() - _live_t0) / 1000.0
	var live_done: bool = _live.get("done")
	if not live_done and waited_s < LIVE_TIMEOUT_S:
		return false
	var results: Array = _live.get("results")
	var errors: PackedStringArray = _catcher.errors.duplicate()
	for k in results.size():
		var fails: PackedStringArray = (results[k] as Array)[1]
		# Errors cannot be told apart between live checks: they fail the last one.
		if k == results.size() - 1:
			for e in errors:
				fails.append("engine/script error during the live checks: " + e)
		_record_live(String((results[k] as Array)[0]), fails, waited_s)
	if results.is_empty() and not errors.is_empty():
		_record_live("live.checks", errors, waited_s)
	if not live_done:
		_record_live("live.checks_finish", PackedStringArray(["the live checks did not finish within %d s" % int(LIVE_TIMEOUT_S)]), waited_s)
	root.remove_child(_live)
	_live.free()
	_finish()
	return false


func _record_live(check_name: String, fails: PackedStringArray, waited_s: float) -> void:
	if fails.is_empty():
		_passed += 1
		_out("[PASS] %s (live, %.1f s for all live checks)" % [check_name, waited_s])
	else:
		_failed += 1
		_out("[FAIL] %s (live)" % check_name)
		for f in fails:
			_out("         - " + f)


func _finish() -> void:
	_finished = true
	OS.remove_logger(_catcher)
	var total_s: float = float(Time.get_ticks_msec() - _t_all) / 1000.0
	_out("Summary: %d passed, %d failed, %d skipped in %.1f s" % [_passed, _failed, _skipped, total_s])
	# Not in an exported build: there a write to res:// lands in the working folder (the repository, when run
	# from it) and would replace the committed report.
	if _only == "" and not OS.has_feature("template"):
		var f := FileAccess.open("res://tests/last-run.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lines) + "\n")
			f.close()
	quit(_failed)


func _out(line: String) -> void:
	print(line)
	_lines.append(line)
