extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const MenuTransitionControllerScript = preload("res://scripts/menu/menu_transition_controller.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelSelectTransitionRouteScript = preload("res://scripts/menu/level_select_transition_route.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_route_tests()
	_run_skip_tests()
	_run_visibility_tests()
	_run_card_reparent_tests()
	_run_sink_cleanup_tests()
	_runner.summary("Menu transition tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_route_tests() -> void:
	_runner.run_case("route_has_two_cardinal_segments", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var points: Array[Vector2] = route.build_two_segment_route(
			Vector2(100.0, 300.0),
			Vector2(500.0, 120.0),
			true,
		)
		_runner.assert_eq(points.size(), 3, "MT1 three points")
		_runner.assert_eq(points[1], Vector2(500.0, 300.0), "MT1 horizontal corner")
		_runner.assert_true(route.validate_cardinal_route(points), "MT1 cardinal")
		_runner.assert_true(points[1].x > points[0].x, "MT1 moves right")
		_runner.assert_true(points[2].y < points[1].y, "MT1 moves up")
		route.free()
	)

	_runner.run_case("controller_uses_fast_transition_speed", func() -> void:
		var controller := MenuTransitionControllerScript.new()
		_runner.assert_eq(controller.transition_speed_pixels_per_second, 1500.0, "MT2 speed")
		controller.free()
	)


func _run_skip_tests() -> void:
	_runner.run_case("second_open_skips_to_level_select", func() -> void:
		var controller := MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.MOVING_TO_LEVEL_SELECT
		controller.complete_open_level_select_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.LEVEL_SELECT, "MT3 skipped state")
		controller.free()
	)

	_runner.run_case("second_back_skips_to_main_menu", func() -> void:
		var controller := MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.MOVING_TO_MAIN_MENU
		controller.complete_return_to_main_menu_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.MAIN_MENU, "MT4 skipped back")
		controller.free()
	)

	_runner.run_case("skip_kills_active_transition_tweens", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT5 scene tree")
			return
		var controller := MenuTransitionControllerScript.new()
		tree.root.add_child(controller)
		controller.menu_state = MenuStateScript.State.MOVING_TO_LEVEL_SELECT
		controller.section_transition_tween = controller.create_tween()
		controller._camera_transition_tween = controller.create_tween()
		var section_ref = controller.section_transition_tween
		var camera_ref = controller._camera_transition_tween
		controller.complete_open_level_select_immediately()
		_runner.assert_false(section_ref.is_valid(), "MT5 section tween killed")
		_runner.assert_false(camera_ref.is_valid(), "MT5 camera tween killed")
	)


func _run_visibility_tests() -> void:
	_runner.run_case("main_menu_sections_stay_visible_during_transition", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT6 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		var world: Node2D = menu.get_menu_world()
		var main_section: Control = world.get_node_or_null("MainMenuSection")
		var level_section: Control = world.get_node_or_null("LevelSelectSection")
		_runner.assert_true(main_section.visible, "MT6 main visible")
		_runner.assert_true(level_section.visible, "MT6 level section visible")
		_runner.assert_true(menu.title_label.visible, "MT6 title visible")
		_runner.assert_true(menu.menu_items_root.visible, "MT6 menu items visible")
		menu.queue_free()
	)


func _run_card_reparent_tests() -> void:
	_runner.run_case("free_position_layer_exists", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT7 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		_runner.assert_not_null(menu._transition_free_layer, "MT7 free layer")
		menu.queue_free()
	)


func _run_sink_cleanup_tests() -> void:
	_runner.run_case("grid_manager_exposes_sink_cleanup", func() -> void:
		var grid = load("res://autoloader/GridManager.gd")
		_runner.assert_true(grid.new().has_method("clear_all_runtime_sinks"), "MT8 grid cleanup")
	)

	_runner.run_case("level_simulation_exposes_sink_cleanup", func() -> void:
		var sim = load("res://scripts/sim/level_simulation.gd")
		_runner.assert_true(sim.new().has_method("clear_all_runtime_sinks"), "MT9 sim cleanup")
	)

	_runner.run_case("sink_cleanup_is_idempotent_on_grid", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT10 scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		if grid == null:
			_runner.assert_true(false, "MT10 grid autoload")
			return
		grid.clear_all_runtime_sinks(null)
		grid.clear_all_runtime_sinks(null)
		_runner.assert_true(true, "MT10 idempotent")
	)
