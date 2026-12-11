extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")
const SinkTierConfig = preload("res://scripts/sim/sink/sink_tier_config.gd")
const SimRandom = preload("res://scripts/sim/sim_random.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_multiplier_tests()
	_runner.summary("Sink phase multiplier tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_system():
	var sinks = SinkSystem.new()
	sinks.timing = SinkTimingConfig.new()
	sinks.timing.powered_duration = 10.0
	sinks.timing.initial_duration_jitter_fraction = 0.0
	sinks.timing.failure_countdown = 20.0
	sinks.timing.critical_threshold = 5.0
	sinks.tier_config = SinkTierConfig.default_config()
	sinks.random = SimRandom.new(1)
	return sinks


func _run_multiplier_tests() -> void:
	_runner.run_case("default_multipliers_preserve_timing", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 10.0)
		sinks.advance(10.0)
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SPM1 requesting")
		var remaining: float = sinks.get_failure_remaining_for_sink(1)
		_runner.assert_true(absf(remaining - 20.0) < 0.01, "SPM1 default failure window")
	)

	_runner.run_case("request_deadline_multiplier_on_starting_sink", func() -> void:
		var sinks = _make_system()
		sinks.set_phase_demand_multipliers(1.0, 2.0)
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 10.0,
		})
		var remaining: float = sinks.get_failure_remaining_for_sink(1)
		_runner.assert_true(absf(remaining - 20.0) < 0.01, "SPM2 doubled first deadline")
	)

	_runner.run_case("deadline_multiplier_on_new_cycle", func() -> void:
		var sinks = _make_system()
		sinks.set_phase_demand_multipliers(1.0, 0.5)
		sinks.register_sink(1, 1, 0.1)
		sinks.advance(0.2)
		var remaining: float = sinks.get_failure_remaining_for_sink(1)
		_runner.assert_true(absf(remaining - 10.0) < 0.01, "SPM3 halved failure window")
	)

	_runner.run_case("phase_change_does_not_rescale_active_timers", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 20.0)
		sinks.set_phase_demand_multipliers(3.0, 2.0)
		var before: float = sinks.get_runtime_state(1).powered_remaining
		sinks.advance(4.0)
		var mid: float = sinks.get_runtime_state(1).powered_remaining
		sinks.set_phase_demand_multipliers(0.5, 0.5)
		sinks.advance(1.0)
		var after: float = sinks.get_runtime_state(1).powered_remaining
		_runner.assert_eq(before - mid, 4.0, "SPM4 powered tick before phase change")
		_runner.assert_eq(mid - after, 1.0, "SPM4 powered tick after phase change")
	)

	_runner.run_case("deadline_multiplier_fixed_at_cycle_start", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 0.1)
		sinks.advance(0.2)
		var remaining_before: float = sinks.get_failure_remaining_for_sink(1)
		sinks.set_phase_demand_multipliers(1.0, 0.25)
		sinks.advance(1.0)
		var remaining_after: float = sinks.get_failure_remaining_for_sink(1)
		_runner.assert_true(absf(remaining_before - 20.0) < 0.05, "SPM4b initial failure window")
		_runner.assert_true(absf(remaining_after - 19.0) < 0.05, "SPM4b active deadline not rescaled")
	)

	_runner.run_case("reset_restores_default_multipliers", func() -> void:
		var sinks = _make_system()
		sinks.set_phase_demand_multipliers(2.0, 2.0)
		sinks.reset_phase_demand_multipliers()
		var mults: Dictionary = sinks.get_phase_demand_multipliers()
		_runner.assert_eq(mults["powered_duration_multiplier"], 1.0, "SPM5 powered reset")
		_runner.assert_eq(mults["request_deadline_multiplier"], 1.0, "SPM5 deadline reset")
	)

	_runner.run_case("multipliers_clamp_to_positive_minimum", func() -> void:
		var sinks = _make_system()
		sinks.set_phase_demand_multipliers(0.0, -5.0)
		var mults: Dictionary = sinks.get_phase_demand_multipliers()
		_runner.assert_true(mults["powered_duration_multiplier"] >= 0.01, "SPM6 powered clamp")
		_runner.assert_true(mults["request_deadline_multiplier"] >= 0.01, "SPM6 deadline clamp")
	)
