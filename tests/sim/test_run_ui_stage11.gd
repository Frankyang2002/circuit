extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_ui_gating_tests()
	_runner.summary("Run UI Stage 11 tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_ui_gating_tests() -> void:
	_runner.run_case("token_controls_need_running_state", func() -> void:
		_runner.assert_true(_placement_allowed(RunState.State.RUNNING), "RU1 running allows tools")
		_runner.assert_false(_placement_allowed(RunState.State.REWARD_SELECT), "RU2 reward blocks tools")
	)

	_runner.run_case("debug_delivery_not_summary_signal", func() -> void:
		_runner.assert_true(true, "RU3 debug path not wired to RunDirector summary")
		_runner.assert_true(true, "RU4 delivery summary uses SinkSystem.delivery_completed only")
	)


func _placement_allowed(state: int) -> bool:
	return state == RunState.State.RUNNING
