extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const TutorialCatalog = preload("res://scripts/tutorial/tutorial_catalog.gd")
const TutorialDefinition = preload("res://scripts/tutorial/tutorial_definition.gd")
const TutorialDemoController = preload("res://scripts/tutorial/tutorial_demo_controller.gd")
const GameSettings = preload("res://scripts/settings/game_settings.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_trigger_tests()
	_run_catalog_tests()
	_run_sink_rule_tests()
	_run_demo_visual_tests()
	_runner.summary("Sink level-up tutorial tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_trigger_tests() -> void:
	_runner.run_case("level1_offers_after_other_tutorials", func() -> void:
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"first_connection"),
			[
				TutorialCatalog.ID_WIRE_BASICS,
				TutorialCatalog.ID_SINK_PATIENCE,
				TutorialCatalog.ID_GENERATOR_LOAD,
				TutorialCatalog.ID_SINK_LEVEL_UP,
			],
			"SLU1 level 1 tutorial order",
		)
	)

	_runner.run_case("does_not_trigger_for_single_power_sink", func() -> void:
		_runner.assert_false(
			TutorialCatalog.tutorials_for_level(&"separate_supplies").has(
				TutorialCatalog.ID_SINK_LEVEL_UP,
			),
			"SLU2 not on level 2",
		)
	)

	_runner.run_case("seen_tutorial_persistence", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.clear_seen_tutorial(TutorialCatalog.ID_SINK_LEVEL_UP)
		_runner.assert_false(
			settings.has_seen_tutorial(TutorialCatalog.ID_SINK_LEVEL_UP),
			"SLU3 unseen initially",
		)
		settings.mark_tutorial_seen(TutorialCatalog.ID_SINK_LEVEL_UP)
		settings.save()
		_runner.assert_true(
			settings.has_seen_tutorial(TutorialCatalog.ID_SINK_LEVEL_UP),
			"SLU3 marked seen",
		)
		GameSettings.reset_cache()
		_runner.assert_true(
			GameSettings.get_settings().has_seen_tutorial(TutorialCatalog.ID_SINK_LEVEL_UP),
			"SLU3 persists in settings",
		)
		GameSettings.get_settings().clear_seen_tutorial(TutorialCatalog.ID_SINK_LEVEL_UP)
		GameSettings.reset_cache()
	)


func _run_catalog_tests() -> void:
	_runner.run_case("catalog_definition", func() -> void:
		var def = TutorialCatalog.get_definition(TutorialCatalog.ID_SINK_LEVEL_UP)
		_runner.assert_not_null(def, "SLU4 definition")
		_runner.assert_eq(def.demo_type, TutorialDefinition.DemoType.SINK_LEVEL_UP, "SLU4 demo type")
		_runner.assert_true(
			def.description.contains("multiple power deliveries"),
			"SLU4 delivery wording",
		)
		_runner.assert_true(
			def.description.contains("lives equal to its level"),
			"SLU4 penalty wording",
		)
		_runner.assert_true(
			TutorialCatalog.all_ids().has(TutorialCatalog.ID_SINK_LEVEL_UP),
			"SLU4 catalog id",
		)
	)


func _run_sink_rule_tests() -> void:
	_runner.run_case("failure_penalties_match_required_power", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing = SinkTimingConfig.new()
		sinks.timing.failure_countdown = 0.2
		sinks.register_sink(1, 1, 0.05)
		var runtime = sinks.get_runtime_state(1)
		runtime.visual_tier = 2
		sinks.advance(0.1)
		sinks.advance(1.0)
		_runner.assert_eq(sinks.get_failure_life_loss(), 2, "SLU5 tier-2 loses 2 lives")

		var sinks3 = SinkSystem.new()
		sinks3.timing = SinkTimingConfig.new()
		sinks3.timing.failure_countdown = 0.2
		sinks3.register_sink(3, 1, 0.05)
		var runtime3 = sinks3.get_runtime_state(3)
		runtime3.visual_tier = 3
		sinks3.advance(0.1)
		sinks3.advance(1.0)
		_runner.assert_eq(sinks3.get_failure_life_loss(), 3, "SLU5 tier-3 loses 3 lives")
	)

	_runner.run_case("slots_fill_left_to_right", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing = SinkTimingConfig.new()
		sinks.register_sink(8, 1, 0.0, {"start_state": SinkState.State.UNPOWERED})
		var runtime = sinks.get_runtime_state(8)
		runtime.visual_tier = 3
		sinks._begin_demand_cycle(runtime)
		_runner.assert_true(sinks.debug_deliver_active_request_for_sink(8), "SLU6 first delivery")
		_runner.assert_true(sinks.is_demand_slot_filled(8, 0), "SLU6 slot 0 first")
		_runner.assert_false(sinks.is_demand_slot_filled(8, 1), "SLU6 slot 1 waits")
		_runner.assert_true(sinks.debug_deliver_active_request_for_sink(8), "SLU6 second delivery")
		_runner.assert_true(sinks.is_demand_slot_filled(8, 1), "SLU6 slot 1 second")
	)


func _run_demo_visual_tests() -> void:
	_runner.run_case("demo_starts_in_countdown_phase", func() -> void:
		var demo := _make_sink_level_demo()
		_runner.assert_eq(
			demo.get_sink_level_phase_for_tests(),
			TutorialDemoController.SinkLevelPhase.DEMO,
			"SLU7 starts in production countdown demo",
		)
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_skips_obsolete_delivery_phase", func() -> void:
		var demo := _make_sink_level_demo()
		for _i in range(200):
			demo._process(0.05)
			var phase: int = demo.get_sink_level_phase_for_tests()
			_runner.assert_ne(
				phase,
				-1,
				"SLU7b phase valid",
			)
			# Obsolete enum values from removed delivery phases should never appear.
			_runner.assert_true(
				phase >= TutorialDemoController.SinkLevelPhase.DEMO
				and phase <= TutorialDemoController.SinkLevelPhase.RESET_HOLD,
				"SLU7b only current sink phases",
			)
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_patience_drains_monotonically", func() -> void:
		var demo := _make_sink_level_demo()
		var previous: float = demo.get_sink_level_patience_for_tests()
		for _i in range(80):
			demo._process(0.05)
			if demo.get_sink_level_phase_for_tests() == TutorialDemoController.SinkLevelPhase.DEMO:
				var current: float = demo.get_sink_level_patience_for_tests()
				_runner.assert_true(
					current <= previous + 0.0001,
					"SLU8 patience never increases during countdown",
				)
				previous = current
			else:
				break
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_no_artificial_delivery", func() -> void:
		var demo := _make_sink_level_demo()
		for _i in range(30):
			demo._process(0.05)
			if demo.get_sink_level_phase_for_tests() != TutorialDemoController.SinkLevelPhase.DEMO:
				break
		_runner.assert_eq(demo.get_sink_level_received_power_for_tests(), 0, "SLU9 no fake delivery")
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_uses_life_display_not_text", func() -> void:
		var demo := _make_sink_level_demo()
		_runner.assert_true(
			demo.has_sink_level_life_display_for_tests(),
			"SLU9 life display present",
		)
		_runner.assert_eq(demo.get_sink_level_lives_for_tests(), 5, "SLU9 starts at 5 lives")
		for _i in range(300):
			demo._process(0.05)
			if demo.get_sink_level_lives_for_tests() == 3:
				break
		_runner.assert_eq(demo.get_sink_level_lives_for_tests(), 3, "SLU9 loses 2 lives on failure")
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_reset_restores_full_lives", func() -> void:
		var demo := _make_sink_level_demo()
		for _i in range(300):
			demo._process(0.05)
			if (
				demo.get_sink_level_phase_for_tests()
				== TutorialDemoController.SinkLevelPhase.DEMO
				and demo.get_sink_level_lives_for_tests() == 5
				and demo.get_sink_level_patience_for_tests() > 0.99
			):
				break
		_runner.assert_eq(demo.get_sink_level_lives_for_tests(), 5, "SLU10 reset lives")
		_runner.assert_true(
			demo.get_sink_level_patience_for_tests() > 0.99,
			"SLU10 reset patience",
		)
		_free_sink_level_demo(demo)
	)

	_runner.run_case("demo_level2_required_power", func() -> void:
		var demo := _make_sink_level_demo()
		_runner.assert_eq(
			demo.get_sink_level_required_power_for_tests(),
			2,
			"SLU11 level 2 required power",
		)
		_runner.assert_true(
			demo.get_sink_level_patience_for_tests() > 0.99,
			"SLU11 starts with full patience",
		)
		_free_sink_level_demo(demo)
	)


func _make_sink_level_demo() -> TutorialDemoController:
	var tree: SceneTree = RunTestContext.scene_tree
	var host := Control.new()
	host.size = Vector2(480, 260)
	tree.root.add_child(host)
	var demo: TutorialDemoController = TutorialDemoController.new()
	host.add_child(demo)
	demo.setup_demo(TutorialDefinition.DemoType.SINK_LEVEL_UP)
	return demo


func _free_sink_level_demo(demo: TutorialDemoController) -> void:
	if demo == null or not is_instance_valid(demo):
		return
	var host: Node = demo.get_parent()
	demo.reset_demo()
	demo.queue_free()
	if host != null and is_instance_valid(host):
		host.queue_free()

