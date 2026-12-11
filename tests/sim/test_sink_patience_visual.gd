extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")
const SinkTierConfig = preload("res://scripts/sim/sink/sink_tier_config.gd")
const SinkRunTimingPolicy = preload("res://scripts/sim/sink/sink_run_timing_policy.gd")
const SimRandom = preload("res://scripts/sim/sim_random.gd")
const PowerSink = preload("res://scenes/Entities/PowerSink/power_sink.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_patience_tests()
	_runner.summary("Sink patience visual/state tests")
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
	sinks.timing.critical_threshold = 5.0
	sinks.tier_config = SinkTierConfig.default_config()
	sinks.random = SimRandom.new(seed_value)
	return sinks


func _proxy_ratio(sinks, sink_node_id: int) -> float:
	var sink := PowerSink.new()
	sink.bind_simulation_proxy({"sinks": sinks}, sink_node_id)
	return sink.get_demand_patience_ratio()


func _run_patience_tests() -> void:
	_runner.run_case("starting_sink_immediate_demand_decreases", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 30.0,
		})
		var start_ratio := sinks.get_failure_remaining_ratio(1)
		_runner.assert_true(absf(start_ratio - 1.0) < 0.01, "SPV1 starts full")
		sinks.advance(6.0)
		var later_ratio := sinks.get_failure_remaining_ratio(1)
		_runner.assert_true(later_ratio < start_ratio, "SPV1 decreases over time")
		_runner.assert_true(absf(later_ratio - 0.8) < 0.05, "SPV1 ~80% after 6s of 30s")
	)

	_runner.run_case("starting_sink_delay_stable_then_decreases", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(1, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 30.0,
			"initial_demand_delay": 6.0,
		})
		var runtime = sinks.get_runtime_state(1)
		_runner.assert_eq(int(runtime.state), int(SinkState.State.UNPOWERED), "SPV2 delay unpowered")
		sinks.advance(5.0)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.UNPOWERED), "SPV2 still waiting")
		sinks.advance(1.5)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.REQUESTING), "SPV2 now requesting")
		var start_ratio := sinks.get_failure_remaining_ratio(1)
		_runner.assert_true(absf(start_ratio - 1.0) < 0.01, "SPV2 full at demand start")
		sinks.advance(7.5)
		var later_ratio := sinks.get_failure_remaining_ratio(1)
		_runner.assert_true(later_ratio < start_ratio, "SPV2 decreases after activation")
	)

	_runner.run_case("dynamic_sink_counts_down_after_activation", func() -> void:
		var sinks = _make_system()
		var policy := SinkRunTimingPolicy.new()
		policy.dynamic_sink_first_request_deadline = 25.0
		sinks.configure_run_timing_policy(policy)
		sinks.register_sink(2, 1, -1.0, {
			"start_state": SinkState.State.SPAWN_ANIMATING,
			"spawn_animation_complete": false,
		})
		sinks.activate_sink_after_spawn(2, -1.0)
		_runner.assert_eq(int(sinks.get_runtime_state(2).state), int(SinkState.State.REQUESTING), "SPV3 requesting")
		var start_ratio := sinks.get_failure_remaining_ratio(2)
		_runner.assert_true(absf(start_ratio - 1.0) < 0.01, "SPV3 starts full")
		sinks.advance(5.0)
		_runner.assert_true(sinks.get_failure_remaining_ratio(2) < start_ratio, "SPV3 dynamic decreases")
	)

	_runner.run_case("extended_first_deadline_uses_correct_denominator", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(3, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 35.0,
		})
		sinks.advance(10.0)
		var ratio := sinks.get_failure_remaining_ratio(3)
		_runner.assert_true(absf(ratio - ((35.0 - 10.0) / 35.0)) < 0.02, "SPV4 extended denominator")
	)

	_runner.run_case("countdown_continues_into_critical", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(4, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 12.0,
		})
		sinks.advance(6.0)
		_runner.assert_eq(int(sinks.get_runtime_state(4).state), int(SinkState.State.REQUESTING), "SPV5 requesting")
		sinks.advance(2.5)
		_runner.assert_eq(int(sinks.get_runtime_state(4).state), int(SinkState.State.CRITICAL), "SPV5 critical")
		var critical_ratio := sinks.get_failure_remaining_ratio(4)
		_runner.assert_true(critical_ratio < 0.35, "SPV5 low remaining in critical")
		sinks.advance(0.5)
		_runner.assert_true(
			sinks.get_failure_remaining_ratio(4) < critical_ratio,
			"SPV5 still decreasing in critical",
		)
	)

	_runner.run_case("later_demand_cycles_use_runtime_deadline", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(5, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 20.0,
		})
		var request_id: int = sinks.get_runtime_state(5).active_request_id
		sinks.debug_deliver_request(request_id)
		sinks.advance(11.0)
		_runner.assert_eq(int(sinks.get_runtime_state(5).state), int(SinkState.State.REQUESTING), "SPV6 second cycle")
		var runtime = sinks.get_runtime_state(5)
		_runner.assert_true(absf(runtime.active_failure_deadline_duration - 20.0) < 0.05, "SPV6 cycle duration")
		sinks.advance(5.0)
		_runner.assert_true(sinks.get_failure_remaining_ratio(5) < 1.0, "SPV6 second cycle decreases")
	)

	_runner.run_case("proxy_exposes_same_ratio_as_runtime", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(6, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 24.0,
		})
		sinks.advance(6.0)
		var runtime_ratio := sinks.get_failure_remaining_ratio(6)
		var proxy_ratio := _proxy_ratio(sinks, 6)
		_runner.assert_true(absf(runtime_ratio - proxy_ratio) < 0.001, "SPV7 proxy matches runtime")
	)

	_runner.run_case("critical_state_not_powered", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(8, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 20.0,
		})
		sinks.advance(16.0)
		_runner.assert_eq(int(sinks.get_runtime_state(8).state), int(SinkState.State.CRITICAL), "SPV9 critical")
		var powered_ratio := sinks.get_powered_progress_ratio(8)
		var failure_ratio := sinks.get_failure_remaining_ratio(8)
		_runner.assert_true(failure_ratio < 0.3, "SPV9 low patience remaining")
		_runner.assert_true(powered_ratio <= 0.0, "SPV9 not in powered countdown")
	)

	_runner.run_case("critical_indicator_preserves_fill_ratio", func() -> void:
		var PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var host := Control.new()
		tree.root.add_child(host)
		var indicator = PacketIndicatorScene.instantiate()
		host.add_child(indicator)
		var light := Color(0.9, 0.95, 0.5)
		var dark := Color(0.15, 0.25, 0.1)
		indicator.configure(TierVisuals.get_packet_texture(1), light, dark)
		## Regression: critical must NOT force fill to 1.0.
		indicator.show_demand_empty(0.25, true, 0.33)
		var progress_shape: CanvasItem = indicator.get_node("ProgressShape")
		var progress_mat: ShaderMaterial = progress_shape.material as ShaderMaterial
		var progress_fill: Color = progress_mat.get_shader_parameter("fill_colour")
		var progress_value: float = progress_mat.get_shader_parameter("progress")
		_runner.assert_true(progress_fill.is_equal_approx(Color.WHITE), "SPV10 critical fill is white")
		_runner.assert_true(absf(progress_value - 0.25) < 0.01, "SPV10 fill stays 0.25")
		_runner.assert_false(indicator.get_node("FailureOverlay").visible, "SPV10 no failure overlay")
		_runner.assert_true(indicator.get_node_or_null("OutlineShape") == null, "SPV10 no outline node")
		indicator.show_demand_empty(0.35, false)
		var normal_value: float = progress_mat.get_shader_parameter("progress")
		_runner.assert_true(absf(normal_value - 0.35) < 0.01, "SPV10 normal fill 0.35")
		indicator.show_demand_empty(0.35, true, 0.33)
		progress_value = progress_mat.get_shader_parameter("progress")
		_runner.assert_true(absf(progress_value - 0.35) < 0.01, "SPV10 critical keeps same fill")
		indicator.show_demand_empty(0.0, true, 0.33)
		progress_value = progress_mat.get_shader_parameter("progress")
		_runner.assert_true(progress_value <= 0.001, "SPV10 zero white at failure")
		indicator.show_failed()
		_runner.assert_false(indicator.get_node("ProgressShape").visible, "SPV10 failed clears white")
		host.queue_free()
	)

	_runner.run_case("disconnected_warning_uses_fading_exclamation_marks", func() -> void:
		var PowerSink = preload("res://scenes/Entities/PowerSink/power_sink.gd")
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var view = PowerSink.new()
		var anchor := Control.new()
		var indicators := HBoxContainer.new()
		indicators.custom_minimum_size = Vector2(16.0, 16.0)
		indicators.size = Vector2(16.0, 16.0)
		anchor.add_child(indicators)
		view.add_child(anchor)
		tree.root.add_child(view)
		view.demand_indicator_anchor = anchor
		view.demand_indicators = indicators
		view._ensure_visual_hierarchy()
		view._route_warning_desired = true
		view.advance_route_warning_visuals(0.04)
		_runner.assert_true(view.has_patience_route_warning_visual(), "SPV11 marks shown")
		_runner.assert_eq(view._route_warning_left.text, "!", "SPV11 left !")
		_runner.assert_eq(view._route_warning_right.text, "!", "SPV11 right !")
		_runner.assert_true(view._route_warning_left.visible, "SPV11 left visible")
		_runner.assert_true(view._route_warning_right.visible, "SPV11 right visible")
		_runner.assert_true(
			view._route_warning_left.position.x < indicators.position.x,
			"SPV11 left mark is beside patience",
		)
		_runner.assert_true(
			view._route_warning_right.position.x >= indicators.position.x + indicators.size.x,
			"SPV11 right mark is beside patience",
		)
		var fade_in_alpha: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.04)
		_runner.assert_true(
			view.get_route_warning_outline_alpha() > fade_in_alpha,
			"SPV11 fades in on disconnect",
		)
		view.advance_route_warning_visuals(0.2)
		var alpha_high: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.65)
		var alpha_low: float = view.get_route_warning_outline_alpha()
		_runner.assert_true(alpha_high > alpha_low, "SPV11 outline opacity throbs")
		_runner.assert_true(alpha_high >= 0.9, "SPV11 bright pulse is fully opaque")
		_runner.assert_true(alpha_low >= 0.5, "SPV11 dim pulse stays visible")
		view._route_warning_desired = false
		var fade_out_start: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.05)
		_runner.assert_true(
			view.get_route_warning_outline_alpha() < fade_out_start,
			"SPV11 fades out on reconnect",
		)
		view._route_warning_desired = true
		var reverse_start: float = view.get_route_warning_outline_alpha()
		view.advance_route_warning_visuals(0.05)
		_runner.assert_true(
			view.get_route_warning_outline_alpha() > reverse_start,
			"SPV11 reversing fade-out resumes from current opacity",
		)
		view._route_warning_desired = false
		view.advance_route_warning_visuals(0.3)
		_runner.assert_false(view.has_patience_route_warning_visual(), "SPV11 warning clears")
		view._route_warning_desired = true
		view.advance_route_warning_visuals(0.2)
		_runner.assert_true(view.has_patience_route_warning_visual(), "SPV11 warning returns after later disconnect")
		view.queue_free()
	)

	_runner.run_case("reset_clears_failure_bindings", func() -> void:
		var sinks = _make_system()
		sinks.register_sink(7, 1, 0.0, {
			"is_starting_sink": true,
			"initial_request_deadline": 20.0,
		})
		sinks.advance(4.0)
		sinks.reset_for_run()
		_runner.assert_true(sinks.get_runtime_state(7) == null, "SPV8 runtime cleared")
	)
