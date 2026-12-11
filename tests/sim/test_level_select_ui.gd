extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const LevelCarouselCardScript = preload("res://scripts/menu/level_select/level_carousel_card.gd")
const LevelCarouselScrubberScript = preload("res://scripts/menu/level_select/level_carousel_scrubber.gd")
const LevelPreviewScript = preload("res://scripts/menu/level_select/level_preview.gd")
const LevelSelectTransitionRouteScript = preload("res://scripts/menu/level_select_transition_route.gd")
const CampaignStarIcons = preload("res://scripts/ui/campaign_star_icons.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_preview_tests()
	_run_transition_tests()
	_run_scrubber_tests()
	_run_card_layout_tests()
	_run_font_tests()
	_runner.summary("Level select UI tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_preview_tests() -> void:
	_runner.run_case("preview_is_larger_than_before", func() -> void:
		var card: LevelCarouselCard = LevelCarouselCardScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(card)
		card.apply_base_size(LevelCarouselCardScript.REFERENCE_SIZE)
		_runner.assert_true(
			card._preview.custom_minimum_size.x >= LevelCarouselCardScript.PREVIEW_MIN_WIDTH,
			"LSUI1 preview width",
		)
		_runner.assert_true(
			card._preview.custom_minimum_size.y >= LevelCarouselCardScript.PREVIEW_MIN_HEIGHT,
			"LSUI1 preview height",
		)
		card.queue_free()
	)

	_runner.run_case("preview_supports_zone_layer", func() -> void:
		var preview: LevelPreview = LevelPreviewScript.new()
		var level = LevelPresets.four_districts()
		_runner.assert_false(level.map_definition.tier_zone_cells.is_empty(), "LSUI2 level has zones")
		preview.configure(level)
		_runner.assert_eq(preview.level.level_id, level.level_id, "LSUI2 preview configured")
		preview.queue_free()
	)

	_runner.run_case("preview_has_no_power_line_hint_draw", func() -> void:
		var preview_script := load("res://scripts/menu/level_select/level_preview.gd")
		var source: String = preview_script.source_code
		_runner.assert_false(source.contains("_draw_power_line_hint"), "LSUI3 no white hint line")
	)


func _run_transition_tests() -> void:
	_runner.run_case("transition_route_aligns_y", func() -> void:
		var route := LevelSelectTransitionRouteScript.new()
		var start := Vector2(200.0, 450.0)
		var end := Vector2(1800.0, 100.0)
		var points: Array[Vector2] = route.build_horizontal_route(start, end)
		_runner.assert_true(is_equal_approx(points[0].y, points[1].y), "LSUI4 aligned y")
		_runner.assert_eq(points.size(), 2, "LSUI4 single segment")
		route.free()
	)

	_runner.run_case("carousel_uses_shared_transition_y", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "LSUI5 scene tree")
			return
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.size = Vector2(1920, 1080)
		tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		var target_y: float = LevelSelectLogic.get_transition_power_y(1080.0)
		carousel.set_transition_power_y(target_y)
		var anchor_y: float = carousel.get_selected_card_circle_anchor_global_position().y
		_runner.assert_true(absf(anchor_y - target_y) < 0.05, "LSUI5 anchor uses shared y")
		carousel.queue_free()
	)


func _run_scrubber_tests() -> void:
	_runner.run_case("scrubber_chapter_colours_match_cards", func() -> void:
		var scrubber: LevelCarouselScrubber = LevelCarouselScrubberScript.new()
		for chapter in range(1, LevelSelectLogic.get_chapter_count() + 1):
			var card_colour: Color = LevelSelectLogic.get_chapter_colour(chapter)
			var bar_colour: Color = scrubber.get_chapter_bar_colour(chapter)
			_runner.assert_eq(card_colour, bar_colour, "LSUI6 chapter %d colour" % chapter)
		scrubber.configure(15, 0)
		_runner.assert_eq(scrubber._markers.size(), 15, "LSUI6 fifteen markers")
		scrubber.queue_free()
	)

	_runner.run_case("chapter_ranges_cover_levels_1_to_15", func() -> void:
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(1), Vector2i(1, 3), "LSUI7 ch1")
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(2), Vector2i(4, 6), "LSUI7 ch2")
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(3), Vector2i(7, 9), "LSUI7 ch3")
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(4), Vector2i(10, 12), "LSUI7 ch4")
		_runner.assert_eq(LevelSelectLogic.get_chapter_level_range(5), Vector2i(13, 15), "LSUI7 ch5")
		_runner.assert_eq(LevelSelectLogic.get_chapter_number(13), 5, "LSUI7 level 13 chapter")
		_runner.assert_eq(LevelSelectLogic.get_chapter_title(5), "Challenge", "LSUI7 ch5 title")
	)


func _run_card_layout_tests() -> void:
	_runner.run_case("high_score_label_format", func() -> void:
		_runner.assert_eq(LevelSelectLogic.format_high_score_label(false, 0), "Score —", "LSUI8 empty score")
		_runner.assert_eq(LevelSelectLogic.format_high_score_label(true, 12345), "Score 12345", "LSUI8 stored score")
	)

	_runner.run_case("bottom_layout_has_three_slots", func() -> void:
		var card: LevelCarouselCard = LevelCarouselCardScript.new()
		_runner.assert_not_null(card._score_label, "LSUI9 score slot")
		_runner.assert_not_null(card._stars_row, "LSUI9 stars slot")
		_runner.assert_not_null(card._reserved_label, "LSUI9 reserved slot")
		card.queue_free()
	)

	_runner.run_case("stars_use_larger_font_than_score", func() -> void:
		var card: LevelCarouselCard = LevelCarouselCardScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(card)
		card.set_visual_state(LevelCarouselCard.VisualState.CENTER)
		card._apply_typography()
		var icon: TextureRect = card._stars_row.get_child(0) as TextureRect
		_runner.assert_not_null(icon, "LSUI10 capacitor icon")
		var stars_size: float = icon.custom_minimum_size.y
		var score_size: int = card._score_label.get_theme_font_size("font_size")
		_runner.assert_true(stars_size > float(score_size), "LSUI10 stars larger")
		card.configure(LevelPresets.first_connection(), "Score —", 2)
		_runner.assert_eq(card._stars_row.get_child(0).texture, CampaignStarIcons.CHARGED, "LSUI10 first charged")
		_runner.assert_eq(card._stars_row.get_child(1).texture, CampaignStarIcons.CHARGED, "LSUI10 second charged")
		_runner.assert_eq(card._stars_row.get_child(2).texture, CampaignStarIcons.EMPTY, "LSUI10 third empty")
		card.queue_free()
	)


func _run_font_tests() -> void:
	_runner.run_case("card_font_sizes_increased", func() -> void:
		_runner.assert_true(LevelCarouselCardScript.CENTER_FONT_TITLE >= 32, "LSUI11 title size")
		_runner.assert_true(LevelCarouselCardScript.CENTER_FONT_DETAIL >= 22, "LSUI11 detail size")
		_runner.assert_true(LevelCarouselScrubberScript.SCRUBBER_FONT_SIZE >= 18, "LSUI11 scrubber size")
		_runner.assert_true(LevelCarouselScript.CHROME_BUTTON_FONT_SIZE >= 28, "LSUI11 chrome size")
	)
