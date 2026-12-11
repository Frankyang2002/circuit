extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")
const SinkTierConfig = preload("res://scripts/sim/sink/sink_tier_config.gd")
const SinkRunTimingPolicy = preload("res://scripts/sim/sink/sink_run_timing_policy.gd")
const SimRandom = preload("res://scripts/sim/sim_random.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_starting_sink_tests()
	_run_dynamic_sink_tests()
	_run_post_delivery_tests()
	_runner.summary("Sink initial state tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_system(seed_value: int = 42):
	var sinks = SinkSystem.new()
	sinks.timing = SinkTimingConfig.new()
	sinks.timing.powered_duration = 10.0
	sinks.timing.initial_duration_jitter_fraction = 0.0
	sinks.timing.failure_countdown = 20.0
	sinks.tier_config = SinkTierConfig.default_config()
	sinks.random = SimRandom.new(seed_value)
	return sinks


func _run_starting_sink_tests() -> void:
	_runner.run_case("starting_sink_starts_requesting_immediately", func() -> void:
		var sinks = _make_system()
		var policy := SinkRunTimingPolicy.new()
		policy.starting_sink_first_request_deadline = 35.0
		sinks.configure_run_timing_policy(policy)
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 35.0,
		})
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SIG1 requesting at start")
		_runner.assert_true(runtime.active_request_id > 0, "SIG1 demand exists")
		_runner.assert_eq(runtime.powered_remaining, 0.0, "SIG1 not powered")
	)

	_runner.run_case("starting_sink_staggered_demand_delay", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 30.0,
			"initial_demand_delay": 6.0,
		})
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.UNPOWERED), "SIG2 unpowered during delay")
		sinks.advance(5.9)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.UNPOWERED), "SIG2 still waiting")
		sinks.advance(0.2)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.REQUESTING), "SIG2 demanding after delay")
	)

	_runner.run_case("starting_sink_uses_fallback_deadline", func() -> void:
		var sinks = _make_system()
		var policy := SinkRunTimingPolicy.new()
		policy.starting_sink_first_request_deadline = 30.0
		sinks.configure_run_timing_policy(policy)
		sinks.register_sink(1, 1, 0.0, {"is_starting_sink": true})
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SIG3 requesting via fallback")
		var remaining: float = sinks.get_failure_remaining_for_sink(1)
		_runner.assert_true(absf(remaining - 30.0) < 0.05, "SIG3 ~30s first deadline")
	)


func _run_dynamic_sink_tests() -> void:
	_runner.run_case("dynamic_sink_starts_requesting_after_spawn", func() -> void:
		var sinks = _make_system()
		var policy := SinkRunTimingPolicy.new()
		policy.dynamic_sink_first_request_deadline = 25.0
		sinks.configure_run_timing_policy(policy)
		sinks.register_sink(2, 1, -1.0, {
			"start_state": SinkState.State.SPAWN_ANIMATING,
			"spawn_animation_complete": false,
		})
		sinks.activate_sink_after_spawn(2, -1.0)
		var runtime = sinks.get_runtime_state(2)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.REQUESTING), "SIG6 dynamic requesting")
		_runner.assert_true(runtime.active_request_id > 0, "SIG6 dynamic demand")
	)

	_runner.run_case("dynamic_sink_explicit_first_deadline", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(3, 1, -1.0, {
			"start_state": SinkState.State.SPAWN_ANIMATING,
			"spawn_animation_complete": false,
		})
		sinks.activate_sink_after_spawn(3, 18.0)
		var remaining: float = sinks.get_failure_remaining_for_sink(3)
		_runner.assert_true(absf(remaining - 18.0) < 0.05, "SIG7 explicit first deadline")
	)


func _run_post_delivery_tests() -> void:
	_runner.run_case("post_delivery_powered_duration_unchanged", func() -> void:
		var sinks = _make_system()
		var tier_durations: Array[float] = [10.0, 20.0, 30.0]
		sinks.tier_config.powered_duration_by_visual_tier = tier_durations
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 20.0,
		})
		var request_id: int = sinks.get_runtime_state(1).active_request_id
		sinks.debug_deliver_request(request_id)
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.POWERED), "SIG9 post-delivery powered")
		_runner.assert_eq(runtime.powered_remaining, 10.0, "SIG9 visual tier 1 duration")
	)
