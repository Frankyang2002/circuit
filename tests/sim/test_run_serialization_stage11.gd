extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const RunSerialization = preload("res://scripts/run/run_serialization.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_serialization_tests()
	_runner.summary("Run serialization Stage 11 tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _director_stub() -> Object:
	var director = RunDirector.new()
	director.config = RunDefaults.mvp_config()
	director.run_state = RunState.State.RUNNING
	director.phase_index = 1
	director.failure_count = 2
	director.counted_failure_keys = {"1:1": true}
	director.summary.starting_sink_count = 2
	director.summary.dynamic_sinks_spawned = 3
	director.rng.seed = director.config.run_seed
	director.rng.randf()
	return director


func _run_serialization_tests() -> void:
	_runner.run_case("entity_snapshot_marked_absent", func() -> void:
		var director = _director_stub()
		var data = RunSerialization.to_dictionary(director)
		_runner.assert_false(bool(data.get("entity_snapshot_included", true)), "RZ1 snapshot absent")
	)

	_runner.run_case("run_layer_fields_persist", func() -> void:
		var director = _director_stub()
		var data = RunSerialization.to_dictionary(director)
		_runner.assert_eq(int(data.get("phase_index", -1)), 1, "RZ2 phase index")
		_runner.assert_eq(int(data.get("failure_count", -1)), 2, "RZ3 failure count")
		_runner.assert_true(data.has("rng_state"), "RZ4 rng state saved")
	)

	_runner.run_case("load_without_spatial_warns", func() -> void:
		var director = _director_stub()
		var data = RunSerialization.to_dictionary(director)
		var result = RunSerialization.load_into(director, data)
		_runner.assert_true(result.get("ok", false), "RZ5 run layer load ok")
		_runner.assert_eq(director.phase_index, 1, "RZ6 phase restored")
	)
