extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const TutorialCatalog = preload("res://scripts/tutorial/tutorial_catalog.gd")
const TutorialDefinition = preload("res://scripts/tutorial/tutorial_definition.gd")
const TutorialDemoController = preload("res://scripts/tutorial/tutorial_demo_controller.gd")
const GameSettings = preload("res://scripts/settings/game_settings.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_catalog_tests()
	_run_demo_tests()
	_runner.summary("Generator load tutorial tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_catalog_tests() -> void:
	_runner.run_case("level1_includes_generator_load", func() -> void:
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"first_connection"),
			[
				TutorialCatalog.ID_WIRE_BASICS,
				TutorialCatalog.ID_SINK_PATIENCE,
				TutorialCatalog.ID_GENERATOR_LOAD,
				TutorialCatalog.ID_SINK_LEVEL_UP,
			],
			"GLT1 level 1 order",
		)
	)

	_runner.run_case("catalog_definition", func() -> void:
		var def = TutorialCatalog.get_definition(TutorialCatalog.ID_GENERATOR_LOAD)
		_runner.assert_not_null(def, "GLT2 definition")
		_runner.assert_eq(def.demo_type, TutorialDefinition.DemoType.GENERATOR_LOAD, "GLT2 demo type")
		_runner.assert_true(
			def.description.contains("stronger, faster pulse"),
			"GLT2 load wording",
		)
	)

	_runner.run_case("seen_tutorial_persistence", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.clear_seen_tutorial(TutorialCatalog.ID_GENERATOR_LOAD)
		_runner.assert_false(
			settings.has_seen_tutorial(TutorialCatalog.ID_GENERATOR_LOAD),
			"GLT3 unseen initially",
		)
		settings.mark_tutorial_seen(TutorialCatalog.ID_GENERATOR_LOAD)
		settings.save()
		GameSettings.reset_cache()
		_runner.assert_true(
			GameSettings.get_settings().has_seen_tutorial(TutorialCatalog.ID_GENERATOR_LOAD),
			"GLT3 persists",
		)
		GameSettings.get_settings().clear_seen_tutorial(TutorialCatalog.ID_GENERATOR_LOAD)
		GameSettings.reset_cache()
	)


func _run_demo_tests() -> void:
	_runner.run_case("demo_uses_production_pulse_renderer", func() -> void:
		var demo := _make_generator_load_demo()
		_runner.assert_true(demo.get_entity_count_for_tests() >= 1, "GLT4 has generator")
		var params: Dictionary = demo.get_generator_pulse_params_for_tests()
		_runner.assert_true(float(params.get("period", 0.0)) > 1.5, "GLT4 starts slow")
		_runner.assert_true(float(params.get("alpha", 1.0)) < 0.16, "GLT4 starts faint")
		var colour: Color = demo.get_generator_pulse_colour_for_tests()
		_runner.assert_true(colour.b > 0.85, "GLT4 starts white")
		_free_demo(demo)
	)

	_runner.run_case("demo_steps_through_four_colour_stages", func() -> void:
		var demo := _make_generator_load_demo()
		var white: Color = demo.get_generator_pulse_colour_for_tests()
		_advance_generator_load_demo(demo, _generator_load_stage_time(1))
		var yellow: Color = demo.get_generator_pulse_colour_for_tests()
		_advance_generator_load_demo(demo, _generator_load_stage_time(2) - _generator_load_stage_time(1))
		var orange: Color = demo.get_generator_pulse_colour_for_tests()
		_advance_generator_load_demo(demo, _generator_load_stage_time(3) - _generator_load_stage_time(2) + 0.1)
		var red: Color = demo.get_generator_pulse_colour_for_tests()
		_runner.assert_true(white.b > 0.85, "GLT5 starts white")
		_runner.assert_true(yellow.g > 0.85 and yellow.b < 0.25, "GLT5 reaches yellow")
		_runner.assert_true(orange.g < yellow.g - 0.2, "GLT5 reaches orange")
		_runner.assert_true(red.g < 0.25, "GLT5 reaches red")
		_free_demo(demo)
	)

	_runner.run_case("demo_pulse_speed_increases_with_stage", func() -> void:
		var demo := _make_generator_load_demo()
		var white_period: float = float(demo.get_generator_pulse_params_for_tests().get("period", 0.0))
		_advance_generator_load_demo(demo, _generator_load_stage_time(1))
		var yellow_period: float = float(demo.get_generator_pulse_params_for_tests().get("period", 0.0))
		_advance_generator_load_demo(demo, _generator_load_stage_time(2) - _generator_load_stage_time(1))
		var orange_period: float = float(demo.get_generator_pulse_params_for_tests().get("period", 0.0))
		_advance_generator_load_demo(demo, _generator_load_stage_time(3) - _generator_load_stage_time(2))
		var red_period: float = float(demo.get_generator_pulse_params_for_tests().get("period", 0.0))
		_runner.assert_true(yellow_period < white_period, "GLT6 yellow faster than white")
		_runner.assert_true(orange_period < yellow_period, "GLT6 orange faster than yellow")
		_runner.assert_true(red_period < orange_period, "GLT6 red fastest")
		_free_demo(demo)
	)

	_runner.run_case("tutorial_override_does_not_mutate_load_state", func() -> void:
		var gen: PowerSource = PowerSourceScene.instantiate() as PowerSource
		gen.configure_generator_visual(false, 1)
		RunTestContext.scene_tree.root.add_child(gen)
		gen.set_tutorial_load_override(0.95)
		var override_params: Dictionary = gen.get_load_pulse_params_for_tests()
		gen.clear_tutorial_load_override()
		var idle_params: Dictionary = gen.get_load_pulse_params_for_tests()
		_runner.assert_true(
			float(override_params.get("period", 10.0)) < float(idle_params.get("period", 0.0)),
			"GLT7 override uses high-load visuals",
		)
		gen.queue_free()
	)


func _advance_generator_load_demo(demo: TutorialDemoController, duration: float) -> void:
	var remaining: float = maxf(duration, 0.0)
	while remaining > 0.0:
		var step: float = minf(remaining, 0.05)
		demo._process(step)
		remaining -= step


func _generator_load_stage_time(stage: int) -> float:
	var elapsed: float = 0.0
	for i in range(stage):
		elapsed += TutorialDemoController.GENERATOR_LOAD_STAGE_HOLDS[i]
		elapsed += TutorialDemoController.GENERATOR_LOAD_STAGE_RAMP
	return elapsed


func _make_generator_load_demo() -> TutorialDemoController:
	var tree: SceneTree = RunTestContext.scene_tree
	var host := Control.new()
	host.size = Vector2(480, 260)
	tree.root.add_child(host)
	var demo: TutorialDemoController = TutorialDemoController.new()
	host.add_child(demo)
	demo.setup_demo(TutorialDefinition.DemoType.GENERATOR_LOAD)
	return demo


func _free_demo(demo: TutorialDemoController) -> void:
	if demo == null or not is_instance_valid(demo):
		return
	var host: Node = demo.get_parent()
	demo.reset_demo()
	demo.queue_free()
	if host != null and is_instance_valid(host):
		host.queue_free()
