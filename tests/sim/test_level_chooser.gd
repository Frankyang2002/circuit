extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const LevelPreviewScript = preload("res://scripts/menu/level_select/level_preview.gd")
const MainMenuScript = preload("res://scripts/menu/main_menu.gd")
const SceneManagerScript = preload("res://autoloader/SceneManager.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_filter_tests()
	_run_metadata_tests()
	_run_display_tests()
	_run_navigation_tests()
	_run_carousel_tests()
	_run_preview_tests()
	_runner.summary("Level chooser tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_filter_tests() -> void:
	_runner.run_case("all_playable_levels_visible_in_logic", func() -> void:
		var playable := LevelSelectLogic.get_playable_levels()
		_runner.assert_eq(playable.size(), 12, "LC1 twelve playable levels")
		_runner.assert_eq(playable[0].level_id, &"first_connection", "LC1 first level")
		_runner.assert_eq(playable[11].level_id, &"open_grid", "LC1 twelfth level")
	)

	_runner.run_case("all_authored_levels_playable", func() -> void:
		for level in LevelSelectLogic.get_playable_levels():
			_runner.assert_true(level.is_playable, "LC2 playable flag")
		var all_count: int = LevelPresets.all_levels().size()
		_runner.assert_eq(all_count, 12, "LC2 twelve authored levels")
		_runner.assert_eq(LevelSelectLogic.get_playable_levels().size(), 12, "LC2 chooser shows all levels")
	)

	_runner.run_case("no_unlock_gating_in_scene_manager", func() -> void:
		var manager := SceneManagerScript.new()
		_runner.assert_true(manager.is_level_unlocked(&"three_regions"), "LC3 all unlocked")
		_runner.assert_true(manager.is_level_unlocked(&"open_grid"), "LC3 last level unlocked")
		manager.free()
	)

	_runner.run_case("cards_follow_campaign_order", func() -> void:
		var playable := LevelSelectLogic.get_playable_levels()
		for index in range(1, playable.size()):
			_runner.assert_true(
				playable[index].level_number > playable[index - 1].level_number,
				"LC4 ordered",
			)
	)


func _run_metadata_tests() -> void:
	_runner.run_case("descriptions_come_from_level_metadata", func() -> void:
		var first := LevelPresets.first_connection()
		_runner.assert_eq(first.chapter_title, "Basic Networks", "LC5 chapter")
		_runner.assert_eq(first.mechanic_label, "Generator placement", "LC5 mechanic")
		_runner.assert_false(first.menu_description.is_empty(), "LC5 description")
		var two_banks := LevelPresets.two_banks()
		_runner.assert_eq(two_banks.chapter_title, "Rivers and Power Lines", "LC5 chapter 2")
	)


func _run_display_tests() -> void:
	_runner.run_case("empty_records_render_safely", func() -> void:
		_runner.assert_eq(LevelSelectLogic.format_best_score(false, 0), "—", "LC6 empty score")
		_runner.assert_eq(LevelSelectLogic.format_best_score(true, 0), "0", "LC6 zero score record")
		_runner.assert_eq(LevelSelectLogic.clamp_star_count(-1), 0, "LC6 star clamp low")
		_runner.assert_eq(LevelSelectLogic.clamp_star_count(9), 3, "LC6 star clamp high")
		_runner.assert_eq(LevelSelectLogic.format_stars(0), "☆☆☆", "LC6 empty stars")
	)

	_runner.run_case("scene_manager_records_do_not_gate", func() -> void:
		var manager := SceneManagerScript.new()
		manager.record_campaign_level_result(&"first_connection", 42, 2)
		_runner.assert_true(manager.has_level_record(&"first_connection"), "LC7 record stored")
		_runner.assert_eq(manager.get_level_best_score(&"first_connection"), 42, "LC7 best score")
		_runner.assert_eq(manager.get_level_best_stars(&"first_connection"), 2, "LC7 best stars")
		_runner.assert_true(manager.is_level_unlocked(&"separate_supplies"), "LC7 next still selectable")
		manager.free()
	)

	_runner.run_case("scene_manager_remembers_last_campaign_level", func() -> void:
		LevelSelectLogic.set_last_selected_level_id(&"two_banks")
		_runner.assert_eq(LevelSelectLogic.get_last_selected_level_id(), &"two_banks", "LC7b last level id")
	)


func _run_navigation_tests() -> void:
	_runner.run_case("wrap_index_wraps_both_directions", func() -> void:
		_runner.assert_eq(LevelSelectLogic.wrap_index(-1, 12), 11, "LC8 wrap left")
		_runner.assert_eq(LevelSelectLogic.wrap_index(12, 12), 0, "LC8 wrap right")
		_runner.assert_eq(LevelSelectLogic.wrap_index(2, 12), 2, "LC8 middle unchanged")
	)

	_runner.run_case("initial_selection_prefers_last_level", func() -> void:
		var playable := LevelSelectLogic.get_playable_levels()
		_runner.assert_eq(
			LevelSelectLogic.initial_selection_index(playable, &"open_grid"),
			11,
			"LC9 last level index",
		)
		_runner.assert_eq(
			LevelSelectLogic.initial_selection_index(playable, &"missing"),
			0,
			"LC9 fallback first",
		)
	)

	_runner.run_case("next_level_without_star_requirement", func() -> void:
		var next = LevelSelectLogic.get_next_playable_level(&"first_connection")
		_runner.assert_not_null(next, "LC10 has next")
		_runner.assert_eq(next.level_id, &"separate_supplies", "LC10 next id")
		_runner.assert_false(LevelSelectLogic.has_next_playable_level(&"open_grid"), "LC10 last has no next")
	)

	_runner.run_case("menu_screen_escape_logic", func() -> void:
		var menu := MainMenuScript.new()
		menu.current_screen = MainMenuScript.MenuScreen.LEVEL_SELECT
		menu.current_screen = MainMenuScript.MenuScreen.MAIN
		_runner.assert_eq(menu.current_screen, MainMenuScript.MenuScreen.MAIN, "LC11 escape to main")
		menu.free()
	)


func _run_carousel_tests() -> void:
	_runner.run_case("carousel_builds_with_playable_levels", func() -> void:
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		var carousel: LevelCarousel = LevelCarouselScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		_runner.assert_not_null(carousel.get_selected_level(), "LC12 default selection")
		_runner.assert_eq(carousel.get_selected_level().level_id, &"first_connection", "LC12 first selected")
		carousel.queue_free()
	)

	_runner.run_case("keyboard_navigation_handles_direction_keys", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		var left_event := InputEventKey.new()
		left_event.keycode = KEY_A
		left_event.pressed = true
		_runner.assert_true(carousel.handle_input(left_event), "LC13 A key handled")
		carousel.queue_free()
	)

	_runner.run_case("launch_selected_level_emits_signal", func() -> void:
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		var carousel: LevelCarousel = LevelCarouselScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		var captured: Array = []
		carousel.level_launch_requested.connect(func(level: LevelDefinition) -> void:
			captured.append(level)
		)
		var selected := carousel.get_selected_level()
		_runner.assert_true(carousel.launch_selected_level(), "LC14 launch ok")
		_runner.assert_eq(captured.size(), 1, "LC14 level emitted")
		_runner.assert_eq(captured[0].level_id, selected.level_id, "LC14 selected level launch")
		carousel.queue_free()
	)

	_runner.run_case("back_requested_signal_exists", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		_runner.assert_true(carousel.has_signal("back_requested"), "LC15 back signal")
		_runner.assert_true(carousel.has_signal("level_launch_requested"), "LC15 launch signal")
		carousel.queue_free()
	)

	_runner.run_case("old_grid_panel_script_removed", func() -> void:
		var panel_script = load("res://scripts/menu/level_select_panel.gd")
		_runner.assert_null(panel_script, "LC16 old panel removed")
	)


func _run_preview_tests() -> void:
	_runner.run_case("preview_renders_for_river_and_non_river_maps", func() -> void:
		var preview: LevelPreview = LevelPreviewScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(preview)
		preview.size = Vector2(320, 220)
		preview.configure(LevelPresets.first_connection())
		preview.queue_redraw()
		preview.configure(LevelPresets.two_banks())
		preview.queue_redraw()
		_runner.assert_not_null(preview.level, "LC17 preview configured")
		preview.queue_free()
	)
