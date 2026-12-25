extends RefCounted
## Base class of a WorldKit test suite. Every method named `test_*` is a test; assertions record failures
## (the test keeps running so one report lists every broken expectation).

var failures: PackedStringArray = []
var skipped_reason: String = ""
## Fragments of errors the running test raises on purpose (see `expect_error`).
var expected_errors: PackedStringArray = []


## Declares that the running test raises an engine error containing `fragment` on purpose (an error path
## under test). The runner then does not count matching errors as failures, and fails the test if no error
## matched. Any other error still fails the test.
func expect_error(fragment: String) -> void:
	expected_errors.append(fragment)


func check(condition: bool, message: String) -> bool:
	if not condition:
		failures.append(message)
	return condition


func check_eq(actual: Variant, expected: Variant, message: String) -> bool:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [message, str(expected), str(actual)])
		return false
	return true


func check_near(actual: float, expected: float, tolerance: float, message: String) -> bool:
	if absf(actual - expected) > tolerance:
		failures.append("%s (expected %s +/- %s, got %s)" % [message, str(expected), str(tolerance), str(actual)])
		return false
	return true


## Marks the running test as skipped (with the reason printed in the report).
func skip(reason: String) -> void:
	skipped_reason = reason
