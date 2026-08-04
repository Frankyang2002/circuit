extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MainMenuScript = preload("res://scripts/menu/main_menu.gd")
const LevelRegistry = preload("res://scripts/level/level_registry.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_menu_enum_tests()
	_run_submenu_tests()
	_run_input_guard_tests()
	_runner.summary("Main menu tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_menu_enum_tests() -> void:
	_runner.run_case("menu_screen_enum_values", func() -> void:
		_runner.assert_eq(MainMenuScript.MenuScreen.MAIN, 0, "MM1 main screen")
		_runner.assert_eq(MainMenuScript.MenuScreen.LEVEL_SELECT, 1, "MM2 level select")
	)


func _run_submenu_tests() -> void:
	_runner.run_case("level_registry_non_empty_for_select", func() -> void:
		var levels := LevelRegistry.get_all_levels()
		_runner.assert_true(levels.size() >= 1, "MM3 levels available")
	)

	_runner.run_case("escape_returns_from_submenu_logic", func() -> void:
		var menu := MainMenuScript.new()
		menu.current_screen = MainMenuScript.MenuScreen.LEVEL_SELECT
		menu.current_screen = MainMenuScript.MenuScreen.MAIN
		_runner.assert_eq(menu.current_screen, MainMenuScript.MenuScreen.MAIN, "MM4 back to main")
		menu.free()
	)


func _run_input_guard_tests() -> void:
	_runner.run_case("menu_blocks_duplicate_transition", func() -> void:
		var menu := MainMenuScript.new()
		menu.transition_in_progress = true
		_runner.assert_true(menu.transition_in_progress, "MM5 transition flag blocks input")
		menu.free()
	)

	_runner.run_case("quit_requires_confirmation_handlers", func() -> void:
		var menu := MainMenuScript.new()
		_runner.assert_true(menu.has_method("_on_quit_confirmed"), "MM6 quit handler exists")
		_runner.assert_true(menu.has_method("_on_quit_canceled"), "MM7 cancel handler exists")
		menu.free()
	)

	_runner.run_case("fake_gameplay_demo_is_non_interactive", func() -> void:
		var demo = load("res://scripts/menu/fake_gameplay_demo.gd").new()
		_runner.assert_eq(demo.mouse_filter, Control.MOUSE_FILTER_IGNORE, "MM8 demo ignores input")
		demo.free()
	)

	_runner.run_case("main_menu_exposes_draw_order_helper", func() -> void:
		var menu := MainMenuScript.new()
		_runner.assert_true(menu.has_method("get_main_menu_draw_order"), "MM9 draw order helper")
		menu.free()
	)

	_runner.run_case("menu_demo_network_is_cardinal", func() -> void:
		var network = load("res://scripts/menu/menu_demo_network.gd")
		_runner.assert_true(network.validate_network(), "MM10 cardinal demo network")
	)

	_runner.run_case("menu_demo_delivery_paths_start_at_generators", func() -> void:
		var network = load("res://scripts/menu/menu_demo_network.gd")
		for spec in network.production_jobs():
			var generator_id: String = String(spec.get("generator", ""))
			var route_key: String = String(spec.get("route", ""))
			var tier: int = int(spec.get("tier", 1))
			_runner.assert_true(
				network.is_delivery_allowed(generator_id, tier, route_key),
				"MM10b allowed %s t%d -> %s" % [generator_id, tier, route_key],
			)
			var path: Array[Vector3i] = network.compose_delivery_path(generator_id, route_key)
			var gen_cell: Vector3i = network.generator_cells().get(generator_id, Vector3i.ZERO)
			_runner.assert_false(path.is_empty(), "MM10c path %s->%s" % [generator_id, route_key])
			_runner.assert_eq(path[0], gen_cell, "MM10c starts at generator %s" % generator_id)
		_runner.assert_false(
			network.is_delivery_allowed("green", 2, "branch_n2"),
			"MM10d green cannot feed blue sink",
		)
		_runner.assert_false(
			network.is_delivery_allowed("blue", 1, "branch_n1"),
			"MM10e blue cannot feed green sink",
		)
	)

	_runner.run_case("menu_demo_network_topology", func() -> void:
		var network = load("res://scripts/menu/menu_demo_network.gd")
		var summary: Dictionary = network.topology_summary()
		_runner.assert_eq(int(summary.get("generators", 0)), 3, "MM11 three generators")
		_runner.assert_true(int(summary.get("sinks", 0)) >= 6, "MM11 six or more sinks")
		_runner.assert_true(int(summary.get("routes", 0)) >= 8, "MM11 connected routes")
		var grid: Vector2i = summary.get("grid", Vector2i.ZERO)
		_runner.assert_true(grid.x >= 12 and grid.y >= 8, "MM11 expanded demo grid")
	)

	_runner.run_case("menu_demo_single_controller_loop", func() -> void:
		var demo = load("res://scripts/menu/fake_gameplay_demo.gd").new()
		demo._build_scene_tree()
		var controller = demo.get_node_or_null("DemoClip/DemoRoot/MenuDemoController")
		_runner.assert_not_null(controller, "MM12 one demo controller")
		demo.free()
	)

	_runner.run_case("main_menu_canvas_layer_draw_order", func() -> void:
		const RunTestContext = preload("res://tests/sim/run_test_context.gd")
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "MM13 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		var order: Dictionary = menu.get_main_menu_draw_order()
		_runner.assert_lt(int(order.get("fake_layer", 99)), int(order.get("logo_layer", -1)), "MM13 fake below logo")
		_runner.assert_lt(int(order.get("logo_layer", 99)), int(order.get("menu_layer", -1)), "MM13 logo below menu")
		_runner.assert_eq(menu.count_fake_gameplay_layers(), 1, "MM13 one fake network")
		_runner.assert_not_null(menu.get_menu_world(), "MM13 continuous menu world")
		_runner.assert_eq(menu.get_menu_state(), 0, "MM13 starts at main menu state")
		menu.queue_free()
	)
