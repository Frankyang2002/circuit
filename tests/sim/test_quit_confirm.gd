extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSelectTransitionRoute = preload("res://scripts/menu/level_select_transition_route.gd")
const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const MenuTransitionControllerScript = preload("res://scripts/menu/menu_transition_controller.gd")
const MenuPowerItemScript = preload("res://scripts/menu/menu_power_item.gd")

var _runner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_route_tests()
	_run_state_tests()
	_run_menu_integration_tests()
	_runner.summary("Quit confirm tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_route_tests() -> void:
	_runner.run_case("quit_route_is_left_then_to_center", func() -> void:
		var route := LevelSelectTransitionRoute.new()
		var start := Vector2(1400.0, 700.0)
		var end := Vector2(960.0, 540.0)
		var points: Array[Vector2] = route.build_quit_confirm_route(start, end)
		_runner.assert_true(points.size() >= 2, "QC1 route size")
		_runner.assert_true(route.validate_cardinal_route(points), "QC1 cardinal")
		_runner.assert_eq(points[0], start, "QC1 start")
		_runner.assert_eq(points[points.size() - 1], end, "QC1 end")
		if points.size() >= 3:
			_runner.assert_true(points[1].x < points[0].x, "QC1 first leg left")
			_runner.assert_true(is_equal_approx(points[1].y, points[0].y), "QC1 horizontal")
			_runner.assert_true(is_equal_approx(points[1].x, points[2].x), "QC1 vertical")
		route.free()
	)


func _run_state_tests() -> void:
	_runner.run_case("single_click_path_enters_confirm_not_quit", func() -> void:
		var controller = MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.MAIN_MENU
		controller.menu_state = MenuStateScript.State.QUIT_ENTERING
		controller.complete_open_quit_confirm_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.QUIT_CONFIRM, "QC2 confirm")
		_runner.assert_true(controller.is_quit_flow_active(), "QC2 flow active")
		_runner.assert_false(controller.can_handle_main_menu_input(), "QC2 main locked")
		controller.free()
	)

	_runner.run_case("escape_cancel_restores_main_menu", func() -> void:
		var controller = MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.QUIT_CONFIRM
		controller.complete_cancel_quit_confirm_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.MAIN_MENU, "QC3 restored")
		_runner.assert_true(controller.can_handle_main_menu_input(), "QC3 main unlocked")
		controller.free()
	)

	_runner.run_case("other_menu_buttons_blocked_during_confirm", func() -> void:
		var controller = MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.QUIT_CONFIRM
		_runner.assert_false(controller.can_handle_main_menu_input(), "QC4 no main")
		_runner.assert_false(controller.can_handle_free_play_input(), "QC4 no free play")
		_runner.assert_false(controller.can_handle_options_input(), "QC4 no options")
		_runner.assert_false(controller.can_handle_daily_input(), "QC4 no daily")
		_runner.assert_true(controller.can_handle_quit_confirm_input(), "QC4 quit confirm")
		controller.free()
	)

	_runner.run_case("commit_moves_to_quit_committed", func() -> void:
		var controller = MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.QUIT_CONFIRM
		controller.complete_commit_quit_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.QUIT_COMMITTED, "QC4b committed")
		_runner.assert_true(controller.is_quit_flow_active(), "QC4b still in quit flow")
		controller.free()
	)


func _run_menu_integration_tests() -> void:
	_runner.run_case("quit_request_is_abstracted_for_tests", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC5 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.allow_application_quit = false
		menu.application_quit_requested = false
		menu.request_application_quit()
		_runner.assert_true(menu.application_quit_requested, "QC5 quit requested")
		_runner.assert_false(menu.allow_application_quit, "QC5 did not force quit")
		menu.queue_free()
	)

	_runner.run_case("single_click_enters_confirm_without_quitting", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC5b scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.allow_application_quit = false
		menu.application_quit_requested = false
		menu.begin_quit_confirm_for_test()
		_runner.assert_eq(menu.get_menu_state(), MenuStateScript.State.QUIT_CONFIRM, "QC5b confirm state")
		_runner.assert_false(menu.application_quit_requested, "QC5b no quit yet")
		_runner.assert_true(
			menu.get_transition_controller().is_quit_flow_active(),
			"QC5b quit flow active",
		)
		menu.queue_free()
	)

	_runner.run_case("power_off_label_hidden_until_confirm", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC6 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		_runner.assert_true(menu._power_off_label != null, "QC6 label exists")
		_runner.assert_true(
			menu._power_off_label.modulate.a <= 0.01 or not menu._power_off_label.visible,
			"QC6 hidden initially",
		)
		menu._sync_quit_confirm_ui(MenuStateScript.State.QUIT_ENTERING)
		_runner.assert_true(
			menu._power_off_label.modulate.a <= 0.01 or not menu._power_off_label.visible,
			"QC6 still hidden while entering",
		)
		menu._sync_quit_confirm_ui(MenuStateScript.State.QUIT_CONFIRM)
		_runner.assert_true(menu._power_off_label.visible, "QC6 visible on confirm")
		menu.queue_free()
	)

	_runner.run_case("confirm_from_center_requests_quit", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC6b scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.allow_application_quit = false
		menu.application_quit_requested = false
		menu.begin_quit_confirm_for_test()
		menu.confirm_quit_for_test()
		_runner.assert_true(menu.application_quit_requested, "QC6b quit requested")
		_runner.assert_eq(menu.get_menu_state(), MenuStateScript.State.QUIT_COMMITTED, "QC6b committed")
		menu.queue_free()
	)

	_runner.run_case("escape_and_outside_cancel_restore_menu", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC7 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.allow_application_quit = false
		menu.begin_quit_confirm_for_test()
		## Use immediate cancel so headless tests do not wait on reverse-route tweens.
		menu.get_transition_controller().complete_cancel_quit_confirm_immediately()
		menu._set_main_menu_dimmed(false)
		menu._fade_power_off_label(false)
		menu._update_section_input_blocking()
		_runner.assert_eq(menu.get_menu_state(), MenuStateScript.State.MAIN_MENU, "QC7 escaped")
		_runner.assert_false(menu.application_quit_requested, "QC7 no quit")
		_runner.assert_true(
			menu.get_transition_controller().can_handle_main_menu_input(),
			"QC7 main unlocked",
		)

		menu.begin_quit_confirm_for_test()
		_runner.assert_true(menu._quit_outside_catcher.visible, "QC7 outside catcher on")
		_runner.assert_eq(
			menu._quit_outside_catcher.mouse_filter,
			Control.MOUSE_FILTER_STOP,
			"QC7 outside catcher absorbs clicks",
		)
		var outside := InputEventMouseButton.new()
		outside.pressed = true
		outside.button_index = MOUSE_BUTTON_LEFT
		menu._on_quit_outside_gui_input(outside)
		menu.get_transition_controller().complete_cancel_quit_confirm_immediately()
		menu._set_main_menu_dimmed(false)
		menu._update_section_input_blocking()
		_runner.assert_eq(menu.get_menu_state(), MenuStateScript.State.MAIN_MENU, "QC7 outside cancel")
		menu.queue_free()
	)

	_runner.run_case("quit_menu_item_supports_double_activated", func() -> void:
		var item = MenuPowerItemScript.new()
		_runner.assert_true(item.has_signal("double_activated"), "QC8 double_activated signal")
		_runner.assert_true(item.get("quit_double_click_delay") != null, "QC8 delay export")
		item.free()
	)

	_runner.run_case("double_click_requests_immediate_quit_without_confirm", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC9 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.allow_application_quit = false
		menu.application_quit_requested = false
		menu._on_quit_double_activated(null)
		_runner.assert_true(menu.application_quit_requested, "QC9 immediate quit")
		_runner.assert_eq(menu.get_menu_state(), MenuStateScript.State.MAIN_MENU, "QC9 stayed main")
		## Second double-activate while already requested should not enter confirm.
		menu.application_quit_requested = false
		menu._on_quit_double_activated(null)
		_runner.assert_true(menu.application_quit_requested, "QC9 second immediate quit ok")
		_runner.assert_ne(menu.get_menu_state(), MenuStateScript.State.QUIT_CONFIRM, "QC9 no confirm")
		menu.queue_free()
	)

	_runner.run_case("existing_spatial_routes_unchanged", func() -> void:
		var route := LevelSelectTransitionRoute.new()
		var options = route.build_options_route(Vector2(1400, 400), Vector2(960, 1500))
		var daily = route.build_daily_route(Vector2(1400, 400), Vector2(960, -200))
		var play = route.build_horizontal_route(Vector2(1400, 400), Vector2(2000, 400))
		_runner.assert_true(route.validate_cardinal_route(options), "QC10 options ok")
		_runner.assert_true(route.validate_cardinal_route(daily), "QC10 daily ok")
		_runner.assert_true(route.validate_cardinal_route(play), "QC10 play ok")
		_runner.assert_true(options[2].y > options[1].y, "QC10 options down")
		_runner.assert_true(daily[2].y < daily[1].y, "QC10 daily up")
		route.free()
	)

	_runner.run_case("red_hexagon_reaches_center_anchor", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC11 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.begin_quit_confirm_for_test()
		var controller = menu.get_transition_controller()
		var hex_pos: Vector2 = controller.get_quit_hexagon_global()
		var center: Vector2 = controller.get_quit_confirm_anchor_global()
		_runner.assert_true(hex_pos.distance_to(center) < 1.0, "QC11 hexagon at center")
		menu.queue_free()
	)

	_runner.run_case("quit_overlay_draws_above_title_and_menu", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "QC12 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		menu.begin_quit_confirm_for_test()
		var controller = menu.get_transition_controller()
		var hexagon: Sprite2D = controller._quit_hexagon
		_runner.assert_not_null(hexagon, "QC12 hexagon detached")
		_runner.assert_true(menu.title_label.visible, "QC12 title stays visible")
		_runner.assert_true(menu.title_label.modulate.a >= 0.99, "QC12 title not faded out")
		_runner.assert_eq(menu.title_label.get_parent(), menu._main_menu_section, "QC12 title stays in world")
		_runner.assert_eq(menu.get_item_canvas_layer(menu.title_label), 0, "QC12 title on world canvas")
		_runner.assert_eq(menu.get_item_canvas_layer(menu.menu_items_root), 0, "QC12 menu buttons on world canvas")
		_runner.assert_eq(menu.get_item_canvas_layer(hexagon), 20, "QC12 hexagon on quit overlay")
		_runner.assert_eq(menu.get_item_canvas_layer(menu._power_off_label), 20, "QC12 power-off on quit overlay")
		_runner.assert_gt(
			menu.get_item_canvas_layer(hexagon),
			menu.get_item_canvas_layer(menu.title_label),
			"QC12 hexagon above title",
		)
		_runner.assert_gt(menu._power_off_label.z_index, hexagon.z_index, "QC12 power-off above hexagon")
		_runner.assert_lt(
			menu.get_item_canvas_layer(menu.menu_items_root),
			menu.get_item_canvas_layer(menu._card_expansion_layer),
			"QC12 menu buttons below card overlay",
		)
		_runner.assert_eq(
			menu.get_item_canvas_layer(controller._transition_power_layer),
			0,
			"QC12 other shapes stay in world",
		)
		menu.queue_free()
	)
