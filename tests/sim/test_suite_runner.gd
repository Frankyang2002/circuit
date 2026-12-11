extends RefCounted
class_name TestSuiteRunner

const BuildConfigScript = preload("res://scripts/build/build_config.gd")

var failures: int = 0
var tests_started: int = 0
var tests_completed: int = 0


func run_case(case_name: String, callback: Callable) -> void:
	BuildConfigScript.clear_override_for_tests()
	if _verbose_logging():
		print("TEST_BEGIN: %s" % case_name)
	tests_started += 1
	callback.call()
	BuildConfigScript.clear_override_for_tests()
	tests_completed += 1
	if _verbose_logging():
		print("TEST_END: %s" % case_name)


func _verbose_logging() -> bool:
	return OS.has_environment("TEST_VERBOSE")


func assert_true(condition: bool, test_name: String) -> void:
	tests_started += 1
	if condition:
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s" % test_name)


func assert_false(condition: bool, test_name: String) -> void:
	assert_true(not condition, test_name)


func assert_eq(actual, expected, test_name: String) -> void:
	tests_started += 1
	if actual == expected:
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s (expected %s, got %s)" % [test_name, str(expected), str(actual)])


func assert_ne(actual, expected, test_name: String) -> void:
	assert_true(actual != expected, test_name)


func assert_gt(actual, expected, test_name: String) -> void:
	tests_started += 1
	if actual > expected:
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s (expected > %s, got %s)" % [test_name, str(expected), str(actual)])


func assert_lt(actual, expected, test_name: String) -> void:
	tests_started += 1
	if actual < expected:
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s (expected < %s, got %s)" % [test_name, str(expected), str(actual)])


func assert_null(value, test_name: String) -> void:
	assert_true(value == null, test_name)


func assert_not_null(value, test_name: String) -> void:
	assert_true(value != null, test_name)


func assert_result_not_null(value, test_name: String) -> void:
	tests_started += 1
	if value != null:
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s (result was null)" % test_name)


func assert_typed_int_array(value: Array, test_name: String) -> void:
	tests_started += 1
	if value == null:
		failures += 1
		tests_completed += 1
		push_error("FAIL: %s (array was null)" % test_name)
		return
	var typed: Array[int] = value
	if typed.size() == value.size():
		tests_completed += 1
		return
	failures += 1
	tests_completed += 1
	push_error("FAIL: %s (array length mismatch after typed assignment)" % test_name)


func summary(label: String) -> void:
	print(
		"%s: started=%d completed=%d failures=%d"
		% [label, tests_started, tests_completed, failures]
	)


func is_complete() -> bool:
	return tests_started == tests_completed
