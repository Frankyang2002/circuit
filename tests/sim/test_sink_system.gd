extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var SinkSystem
var SinkState
var DemandRequestState
var SimRandom
var SinkTimingConfig
var SinkTierConfig


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	if SinkSystem == null:
		push_error("Sink system test dependencies failed to load.")
		_runner.failures += 1
		return _result()

	_run_sink_lifecycle_tests()
	_run_additional_stage3_tests()
	_run_sink_visual_tier_tests()
	_run_failure_life_and_slot_tests()
	_runner.summary("Sink system tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var sim_dir := root_dir.path_join("scripts/sim/")
	var sink_dir := sim_dir.path_join("sink/")
	var demand_dir := sim_dir.path_join("demand/")

	SinkSystem = load(sink_dir.path_join("sink_system.gd"))
	SinkState = load(sink_dir.path_join("sink_state.gd"))
	DemandRequestState = load(demand_dir.path_join("demand_request_state.gd"))
	SimRandom = load(sim_dir.path_join("sim_random.gd"))
	SinkTimingConfig = load(sink_dir.path_join("sink_timing_config.gd"))
	SinkTierConfig = load(sink_dir.path_join("sink_tier_config.gd"))


func _typed_floats(values: Array) -> Array[float]:
	var typed: Array[float] = []
	for value in values:
		typed.append(float(value))
	return typed


func _make_tier_config() -> Resource:
	var cfg = SinkTierConfig.new()
	cfg.energy_per_delivery = 1.0
	cfg.energy_required_for_upgrade = _typed_floats([3.0, 6.0])
	cfg.power_reserve_required = _typed_floats([0.0, 2.0, 4.0])
	cfg.powered_duration_by_visual_tier = _typed_floats([10.0, 15.0, 22.0])
	return cfg


func _make_system(seed_value: int = -1):
	var sinks = SinkSystem.new()
	sinks.timing = SinkTimingConfig.new()
	sinks.timing.powered_duration = 10.0
	sinks.tier_config = _make_tier_config()
	sinks.timing.initial_duration_jitter_fraction = 0.2
	sinks.timing.failure_countdown = 8.0
	sinks.timing.critical_threshold = 3.0
	if seed_value >= 0:
		sinks.random = SimRandom.new(seed_value)
	return sinks


func _run_sink_lifecycle_tests() -> void:
	_runner.run_case("sink_lifecycle", func() -> void:
		var sinks = _make_system(42)
		sinks.register_sink(1, 3)
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_not_null(runtime, "SK1 runtime exists")
		_runner.assert_eq(runtime.state, SinkState.State.POWERED, "SK1 starts powered")

		var first_duration: float = runtime.powered_remaining
		sinks.register_sink(2, 2, -1.0)
		var second_duration: float = sinks.get_runtime_state(2).powered_remaining
		_runner.assert_true(absf(first_duration - second_duration) > 0.001, "SK2 durations vary")

		var sinks_seeded = _make_system(99)
		sinks_seeded.register_sink(10, 1)
		var a: float = sinks_seeded.get_runtime_state(10).powered_remaining
		var sinks_seeded_b = _make_system(99)
		sinks_seeded_b.register_sink(10, 1)
		var b: float = sinks_seeded_b.get_runtime_state(10).powered_remaining
		_runner.assert_eq(a, b, "SK3 deterministic seeded duration")

		sinks.advance(first_duration)
		_runner.assert_eq(runtime.state, SinkState.State.REQUESTING, "SK4 powered expiry creates request")
		var request_id: int = runtime.active_request_id
		_runner.assert_true(request_id > 0, "SK4 request id assigned")
		sinks.advance(0.5)
		_runner.assert_eq(runtime.active_request_id, request_id, "SK5 no duplicate request")

		var request = sinks.get_request(request_id)
		_runner.assert_eq(request.sink_node_id, 1, "SK6 sink id on request")
		_runner.assert_eq(request.required_energy_tier, 3, "SK6 tier on request")
		_runner.assert_eq(
			request.failure_deadline_sim_time,
			request.created_at_sim_time + sinks.timing.failure_countdown,
			"SK7 failure deadline at creation",
		)

		sinks.advance(sinks.timing.failure_countdown - sinks.timing.critical_threshold)
		_runner.assert_eq(runtime.state, SinkState.State.CRITICAL, "SK8 enters critical")

		var sinks_fail = _make_system()
		sinks_fail.register_sink(5, 1, 1.0)
		sinks_fail.advance(1.0)
		sinks_fail.advance(sinks_fail.timing.failure_countdown)
		_runner.assert_eq(sinks_fail.get_runtime_state(5).state, SinkState.State.FAILED, "SK9 fails on deadline")

		var sinks_deliver = _make_system()
		sinks_deliver.register_sink(6, 2, 1.0)
		sinks_deliver.advance(1.0)
		var deliver_id: int = sinks_deliver.get_runtime_state(6).active_request_id
		_runner.assert_true(sinks_deliver.debug_deliver_request(deliver_id), "SK10 delivery before failure")
		_runner.assert_eq(sinks_deliver.get_runtime_state(6).state, SinkState.State.POWERED, "SK10 returns powered")
		_runner.assert_eq(
			sinks_deliver.get_runtime_state(6).powered_remaining,
			12.0,
			"SK11 energy-tier duration after delivery",
		)
		_runner.assert_eq(sinks_deliver.get_request(deliver_id).state, DemandRequestState.State.DELIVERED, "SK12 delivered state")
		_runner.assert_eq(sinks_deliver.get_runtime_state(6).active_request_id, -1, "SK13 active request cleared")

		var sinks_unassign = _make_system()
		sinks_unassign.register_sink(7, 1, 1.0)
		sinks_unassign.advance(1.0)
		var unassign_id: int = sinks_unassign.get_runtime_state(7).active_request_id
		var deadline_before: float = sinks_unassign.get_request(unassign_id).failure_deadline_sim_time
		sinks_unassign.unassign_request(unassign_id)
		_runner.assert_eq(
			sinks_unassign.get_request(unassign_id).failure_deadline_sim_time,
			deadline_before,
			"SK14 unassign preserves deadline",
		)

		sinks_fail.advance(1.0)
		_runner.assert_eq(sinks_fail.get_runtime_state(5).active_request_id, -1, "SK15 failed sink has no active request")
		sinks_fail.advance(5.0)
		_runner.assert_eq(sinks_fail.get_request_history().size(), 1, "SK15 failed sink no new requests")

		var sinks_a = _make_system(7)
		var sinks_b = _make_system(8)
		sinks_a.register_sink(20, 1, -1.0)
		sinks_b.register_sink(21, 1, -1.0)
		var dur_a: float = sinks_a.get_runtime_state(20).powered_remaining
		var dur_b: float = sinks_b.get_runtime_state(21).powered_remaining
		_runner.assert_true(absf(dur_a - dur_b) > 0.001, "SK16 sinks desync initial durations")

		var sinks_pause = _make_system()
		sinks_pause.register_sink(30, 1, 5.0)
		sinks_pause.paused = true
		sinks_pause.advance(2.0)
		_runner.assert_eq(sinks_pause.get_runtime_state(30).powered_remaining, 5.0, "SK17 paused timers")

		var sinks_scale = _make_system()
		sinks_scale.time_scale = 2.0
		sinks_scale.register_sink(31, 1, 10.0)
		sinks_scale.advance(1.0)
		_runner.assert_eq(sinks_scale.get_sim_time(), 2.0, "SK18 time scale once")
		_runner.assert_eq(sinks_scale.get_runtime_state(31).powered_remaining, 8.0, "SK18 scaled powered decay")

		var sinks_remove = _make_system()
		sinks_remove.register_sink(40, 1, 1.0)
		sinks_remove.advance(1.0)
		var removed_request: int = sinks_remove.get_runtime_state(40).active_request_id
		sinks_remove.unregister_sink(40)
		_runner.assert_eq(sinks_remove.get_request(removed_request).state, DemandRequestState.State.CANCELLED, "SK19 cancelled on removal")
		_runner.assert_true(removed_request in sinks_remove.get_request_history(), "SK19 history retained")

		var sinks_legacy = _make_system()
		sinks_legacy.register_sink(60, 1, 5.0)
		sinks_legacy.advance(0.0)
		_runner.assert_eq(sinks_legacy.get_request_history().size(), 0, "SK20 legacy path creates no requests without timer")
		sinks_legacy.advance(5.0)
		_runner.assert_eq(sinks_legacy.get_request_history().size(), 1, "SK20 only timer creates requests")
	)


func _run_additional_stage3_tests() -> void:
	_runner.run_case("stage3_extra", func() -> void:
		var sinks = _make_system(123)
		sinks.register_sink(1, 1, -1.0)
		var initial: float = sinks.get_runtime_state(1).powered_remaining
		_runner.assert_true(
			initial >= sinks.timing.powered_duration * 0.8 - 0.001,
			"EX1 jitter lower bound",
		)
		_runner.assert_true(
			initial <= sinks.timing.powered_duration * 1.2 + 0.001,
			"EX1 jitter upper bound",
		)
		sinks.advance(initial)
		var request_id: int = sinks.get_runtime_state(1).active_request_id
		sinks.debug_deliver_request(request_id)
		_runner.assert_eq(
			sinks.get_runtime_state(1).powered_remaining,
			10.0,
			"EX2 energy-tier duration after delivery",
		)

		var sinks_dup = _make_system(5)
		sinks_dup.register_sink(2, 4, -1.0)
		var first_remaining: float = sinks_dup.get_runtime_state(2).powered_remaining
		sinks_dup.register_sink(2, 4, -1.0)
		_runner.assert_eq(
			sinks_dup.get_runtime_state(2).powered_remaining,
			first_remaining,
			"EX6 duplicate registration idempotent",
		)

		var sinks_fail = _make_system()
		sinks_fail.register_sink(3, 1, 0.5)
		sinks_fail.advance(0.5)
		var fail_request: int = sinks_fail.get_runtime_state(3).active_request_id
		sinks_fail.advance(sinks_fail.timing.failure_countdown)
		_runner.assert_false(sinks_fail.debug_deliver_request(fail_request), "EX7 delivery rejected after failure")

		var sinks_edge = _make_system()
		sinks_edge.register_sink(4, 1, 0.5)
		sinks_edge.advance(0.5)
		var edge_request: int = sinks_edge.get_runtime_state(4).active_request_id
		var request = sinks_edge.get_request(edge_request)
		var remaining: float = request.get_failure_remaining(sinks_edge.get_sim_time())
		sinks_edge.advance(maxf(0.0, remaining - 0.01))
		_runner.assert_true(sinks_edge.debug_deliver_request(edge_request), "EX8 delivery before failure succeeds")

		var sinks_hist = _make_system()
		sinks_hist.register_sink(50, 1, 0.2)
		sinks_hist.advance(0.2)
		var hist_id: int = sinks_hist.get_runtime_state(50).active_request_id
		sinks_hist.unregister_sink(50)
		_runner.assert_true(hist_id in sinks_hist.get_request_history(), "EX4 cancelled request in history")

		var sinks_scale = _make_system()
		sinks_scale.time_scale = 3.0
		sinks_scale.advance(2.0)
		_runner.assert_eq(sinks_scale.get_sim_time(), 6.0, "EX5 time scale applied exactly once")
	)


func _run_sink_visual_tier_tests() -> void:
	_runner.run_case("sink_visual_tiers", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 1.0)
		sinks.advance(1.0)
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(runtime.visual_tier, 1, "VT1 starts at visual tier 1")

		for i in range(3):
			runtime = sinks.get_runtime_state(1)
			if runtime.state == SinkState.State.POWERED:
				sinks.advance(runtime.powered_remaining)
			var request_id: int = sinks.get_active_request_id(1)
			_runner.assert_true(sinks.debug_deliver_request(request_id), "VT2 delivery %d" % i)
		_runner.assert_eq(runtime.visual_tier, 2, "VT3 upgrades to tier 2 after 3 deliveries")
		_runner.assert_eq(runtime.stored_energy, 3.0, "VT3 stored energy")
		_runner.assert_eq(runtime.state, SinkState.State.POWERED, "VT4 powered after final delivery")
	)

	_runner.run_case("default_upgrade_curve_is_1_2_5", func() -> void:
		var cfg = SinkTierConfig.new()
		_runner.assert_eq(cfg.get_upgrade_threshold(2), 20.0, "VT5 L2 at 2x unit")
		_runner.assert_eq(cfg.get_upgrade_threshold(3), 50.0, "VT5 L3 at 5x unit")
		var from_curve = SinkTierConfig.default_upgrade_thresholds()
		_runner.assert_eq(from_curve.size(), 2, "VT5 two upgrade steps")
		_runner.assert_eq(from_curve[0], 20.0, "VT5 curve L2")
		_runner.assert_eq(from_curve[1], 50.0, "VT5 curve L3")
	)


func _run_failure_life_and_slot_tests() -> void:
	_runner.run_case("failure_life_cost_matches_sink_level", func() -> void:
		var sinks = _make_system(1)
		sinks.timing.failure_countdown = 0.2
		sinks.register_sink(1, 1, 0.05)
		var runtime = sinks.get_runtime_state(1)
		runtime.visual_tier = 2
		sinks.advance(0.1)
		_runner.assert_eq(sinks.get_required_power(1), 2, "FL1 required power 2")
		sinks.advance(1.0)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.FAILED), "FL1 failed")
		_runner.assert_eq(sinks.get_dead_sink_count(), 1, "FL1 one dead sink")
		_runner.assert_eq(sinks.get_failure_life_loss(), 2, "FL1 loses 2 lives")
		sinks._fail_sink(runtime)
		_runner.assert_eq(sinks.get_failure_life_loss(), 2, "FL1 fail is once")

		var sinks3 = _make_system(1)
		sinks3.timing.failure_countdown = 0.2
		sinks3.register_sink(3, 1, 0.05)
		var runtime3 = sinks3.get_runtime_state(3)
		runtime3.visual_tier = 3
		sinks3.advance(0.1)
		sinks3.advance(1.0)
		_runner.assert_eq(int(sinks3.get_runtime_state(3).state), int(SinkState.State.FAILED), "FL1b failed")
		_runner.assert_eq(sinks3.get_failure_life_loss(), 3, "FL1b loses 3 lives")
	)

	_runner.run_case("multi_power_slots_fill_left_to_right", func() -> void:
		var sinks = _make_system(1)
		sinks.register_sink(8, 1, 0.0, {"start_state": SinkState.State.UNPOWERED})
		var runtime = sinks.get_runtime_state(8)
		runtime.visual_tier = 3
		sinks._begin_demand_cycle(runtime)
		_runner.assert_eq(runtime.demand_cycle_required_power, 3, "FL2 requires 3")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 0), "FL2 0/3 slot0")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 1), "FL2 0/3 slot1")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 2), "FL2 0/3 slot2")
		_runner.assert_true(sinks.debug_deliver_active_request_for_sink(8), "FL2 first delivery")
		_runner.assert_true(sinks.is_demand_slot_filled(8, 0), "FL2 1/3 slot0")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 1), "FL2 1/3 slot1")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 2), "FL2 1/3 slot2")
		_runner.assert_true(sinks.debug_deliver_active_request_for_sink(8), "FL2 second delivery")
		_runner.assert_true(sinks.is_demand_slot_filled(8, 0), "FL2 2/3 slot0")
		_runner.assert_true(sinks.is_demand_slot_filled(8, 1), "FL2 2/3 slot1")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 2), "FL2 2/3 slot2")
	)
