extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner
var ProgressionBarMath
var ProgressionDefaults
var ProgressionValidator


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_bar_math_tests()
	_runner.summary("Progression bar math tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var tests_dir := ProjectSettings.globalize_path("res://")
	var root_dir := tests_dir.path_join("../")
	var prog_dir := root_dir.path_join("scripts/progression/")
	ProgressionBarMath = load(prog_dir.path_join("progression_bar_math.gd"))
	ProgressionDefaults = load(prog_dir.path_join("progression_defaults.gd"))
	ProgressionValidator = load(prog_dir.path_join("progression_validator.gd"))


func _run_bar_math_tests() -> void:
	_runner.run_case("progression_bar_math", func() -> void:
		_runner.assert_eq(ProgressionBarMath.display_ratio(0, 0), 0.0, "BM1 zero target")
		_runner.assert_eq(ProgressionBarMath.display_ratio(150, 100), 1.0, "BM2 ratio clamped high")
		_runner.assert_eq(ProgressionBarMath.display_ratio(-5, 100), 0.0, "BM3 ratio clamped low")

		var bar_width: float = 400.0
		var tick_width: float = 8.0
		var x_mid: float = ProgressionBarMath.tick_position_x(0.5, bar_width, tick_width)
		_runner.assert_true(absf(x_mid - 196.0) < 0.01, "BM4 tick centered at midpoint")

		var x_final: float = ProgressionBarMath.tick_position_x(1.0, bar_width, tick_width)
		_runner.assert_true(x_final >= 0.0, "BM5 final tick non-negative")
		_runner.assert_true(x_final <= bar_width - tick_width, "BM6 final tick inside bar")

		var library = ProgressionDefaults.build_default_library()
		var cycle = library.cycles[0]
		var previous_x: float = -1.0
		for milestone in cycle.milestones:
			var x: float = ProgressionBarMath.tick_position_x(
				milestone.normalized_position,
				bar_width,
				tick_width,
			)
			_runner.assert_true(x >= previous_x, "BM7 tick positions monotonic")
			previous_x = x

		var positions: Array[float] = [0.12, 0.24, 0.38, 0.5, 0.62, 0.76, 0.88, 1.0]
		for pos in positions:
			var tick_x: float = ProgressionBarMath.tick_position_x(pos, 300.0, 8.0)
			_runner.assert_true(tick_x >= 0.0 and tick_x <= 292.0, "BM8 arbitrary count in bounds")

		var threshold_super: int = ProgressionValidator.compute_milestone_threshold(100, 250, 1.0)
		_runner.assert_eq(threshold_super, 250, "BM9 super threshold at cycle end")
	)
