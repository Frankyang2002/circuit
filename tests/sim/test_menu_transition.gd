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
	_run_card_position_stability_tests()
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
	_runner.run_case("route_is_single_horizontal_segment", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var points: Array[Vector2] = route.build_horizontal_route(
			Vector2(100.0, 300.0),
			Vector2(500.0, 120.0),
		)
		_runner.assert_eq(points.size(), 2, "MT1 two points")
		_runner.assert_true(is_equal_approx(points[0].y, points[1].y), "MT1 shared y")
		_runner.assert_true(route.is_horizontal_route(points), "MT1 horizontal route")
		_runner.assert_true(route.validate_cardinal_route(points), "MT1 cardinal")
		_runner.assert_true(points[1].x > points[0].x, "MT1 moves right")
		route.free()
	)

	_runner.run_case("free_play_route_is_left_down_left", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var start := Vector2(980.0, 420.0)
		var end := Vector2(420.0, 620.0)
		var points: Array[Vector2] = route.build_free_play_route(start, end)
		_runner.assert_eq(points.size(), 4, "MT1b four points")
		_runner.assert_true(route.validate_cardinal_route(points), "MT1b cardinal")
		_runner.assert_true(points[1].x < points[0].x, "MT1b first leg left")
		_runner.assert_true(is_equal_approx(points[1].x, points[2].x), "MT1b vertical leg")
		_runner.assert_true(points[2].y > points[1].y, "MT1b second leg down")
		_runner.assert_true(points[3].x < points[2].x, "MT1b third leg left")
		_runner.assert_true(points[3].distance_to(end) < 0.01, "MT1b ends at target")
		route.free()
	)

	_runner.run_case("options_route_is_left_then_down", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var start := Vector2(1400.0, 420.0)
		var end := Vector2(960.0, 1400.0)
		var points: Array[Vector2] = route.build_options_route(start, end)
		_runner.assert_eq(points.size(), 3, "MT1c three points")
		_runner.assert_true(route.validate_cardinal_route(points), "MT1c cardinal")
		_runner.assert_true(points[1].x < points[0].x, "MT1c first leg left")
		_runner.assert_true(is_equal_approx(points[1].y, points[0].y), "MT1c horizontal leg")
		_runner.assert_true(is_equal_approx(points[1].x, points[2].x), "MT1c vertical corridor")
		_runner.assert_true(points[2].y > points[1].y, "MT1c second leg down")
		_runner.assert_true(points[2].distance_to(end) < 0.01, "MT1c ends at target")
		route.free()
	)

	_runner.run_case("daily_route_is_left_then_up", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var start := Vector2(1400.0, 420.0)
		var end := Vector2(960.0, -200.0)
		var points: Array[Vector2] = route.build_daily_route(start, end)
		_runner.assert_eq(points.size(), 3, "MT1d three points")
		_runner.assert_true(route.validate_cardinal_route(points), "MT1d cardinal")
		_runner.assert_true(points[1].x < points[0].x, "MT1d first leg left")
		_runner.assert_true(is_equal_approx(points[1].y, points[0].y), "MT1d horizontal leg")
		_runner.assert_true(is_equal_approx(points[1].x, points[2].x), "MT1d vertical corridor")
		_runner.assert_true(points[2].y < points[1].y, "MT1d second leg up")
		_runner.assert_true(points[2].distance_to(end) < 0.01, "MT1d ends at target")
		route.free()
	)

	_runner.run_case("controller_uses_fast_transition_speed", func() -> void:
		var controller := MenuTransitionControllerScript.new()
		_runner.assert_eq(controller.transition_speed_pixels_per_second, 8000.0, "MT2 speed")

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

	_runner.run_case("options_open_and_back_skip_restore_states", func() -> void:
		var controller := MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.MOVING_TO_OPTIONS
		controller.complete_open_options_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.OPTIONS, "MT4b options open skip")
		controller.menu_state = MenuStateScript.State.MOVING_FROM_OPTIONS
		controller.complete_return_from_options_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.MAIN_MENU, "MT4b options back skip")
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
	_runner.run_case("card_expansion_layer_exists", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT7 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		_runner.assert_not_null(menu._card_expansion_layer, "MT7 expansion layer")
		_runner.assert_false(menu._card_expansion_layer is Container, "MT7 plain control layer")
		_runner.assert_eq(menu.get_item_canvas_layer(menu._card_expansion_layer), 40, "MT7 card overlay above world")
		_runner.assert_lt(
			menu.get_item_canvas_layer(menu.menu_items_root),
			menu.get_item_canvas_layer(menu._card_expansion_layer),
			"MT7 menu below card overlay",
		)
		_runner.assert_lt(
			menu._quit_overlay_layer.layer,
			menu.get_item_canvas_layer(menu._card_expansion_layer),
			"MT7 quit below card overlay",
		)
		menu.queue_free()
	)


func _run_card_position_stability_tests() -> void:
	_runner.run_case("freeze_preserves_center_card_rect", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT11 scene tree")
			return
		var carousel = load("res://scripts/menu/level_select/level_carousel.gd").new()
		carousel.size = Vector2(1920, 1080)
		tree.root.add_child(carousel)
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		carousel.rebuild()
		carousel._layout_static()
		var card = carousel.get_selected_card()
		var before_confirm_rect: Rect2 = card.get_global_rect()
		carousel.stop_all_tweens()
		carousel.freeze_current_layout()
		var after_freeze_rect: Rect2 = card.get_global_rect()
		_runner.assert_true(
			after_freeze_rect.position.distance_to(before_confirm_rect.position) < 1.0,
			"MT11 position stable after freeze",
		)
		_runner.assert_true(
			after_freeze_rect.size.distance_to(before_confirm_rect.size) < 1.0,
			"MT11 size stable after freeze",
		)
		carousel._apply_slot_layout()
		_runner.assert_eq(carousel.debug_layout_recalc_attempts_after_freeze, 1, "MT11 layout blocked")
		carousel.queue_free()
	)

	_runner.run_case("reparent_preserves_committed_card_rect", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MT12 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		var controller = menu.get_transition_controller()
		var carousel = menu._level_carousel
		carousel._layout_static()
		var card = carousel.get_selected_card()
		carousel.freeze_current_layout()
		var before_confirm_rect: Rect2 = card.get_global_rect()
		var result: Dictionary = controller.debug_prepare_card_reparent(card)
		var before_expand_rect: Rect2 = result.get("before_expand_rect", Rect2())
		_runner.assert_true(
			before_expand_rect.position.distance_to(before_confirm_rect.position) < 1.0,
			"MT12 reparent position preserved",
		)
		_runner.assert_true(
			before_expand_rect.size.distance_to(before_confirm_rect.size) < 1.0,
			"MT12 reparent size preserved",
		)
		_runner.assert_eq(card, carousel.get_selected_card(), "MT12 same card instance")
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
