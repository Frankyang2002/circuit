extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const LevelCarouselCardScript = preload("res://scripts/menu/level_select/level_carousel_card.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_visual_smoke()
	_runner.summary("Level chooser visual smoke tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_visual_smoke() -> void:
	_runner.run_case("carousel_builds_three_slots_at_hd_width", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.custom_minimum_size = Vector2(1920, 1080)
		carousel.size = Vector2(1920, 1080)
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		_runner.assert_eq(carousel._levels.size(), 15, "LCV1 playable count")
		_runner.assert_not_null(carousel._left_card, "LCV1 left card")
		_runner.assert_not_null(carousel._center_card, "LCV1 center card")
		_runner.assert_not_null(carousel._right_card, "LCV1 right card")
		carousel.queue_free()
	)

	_runner.run_case("center_card_full_opacity_side_cards_dimmed", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.size = Vector2(1920, 1080)
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		_runner.assert_eq(carousel._center_card.modulate.a, 1.0, "LCV2 center opacity")
		_runner.assert_true(carousel._left_card.modulate.a < 1.0, "LCV2 left dimmed")
		_runner.assert_true(carousel._right_card.modulate.a < 1.0, "LCV2 right dimmed")
		_runner.assert_eq(carousel._center_card.scale.x, 1.0, "LCV2 center scale")
		_runner.assert_true(carousel._left_card.scale.x < 1.0, "LCV2 side scale")
		carousel.queue_free()
	)

	_runner.run_case("navigation_buttons_flank_center_card", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.size = Vector2(1920, 1080)
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		var card_size := carousel._card_size()
		var stage_center_x := carousel._stage.size.x * 0.5
		var center_left := stage_center_x - card_size.x * 0.5
		var center_right := stage_center_x + card_size.x * 0.5
		_runner.assert_true(carousel._left_button.position.x < center_left, "LCV3 left btn left of card")
		_runner.assert_true(carousel._right_button.position.x > center_right, "LCV3 right btn right of card")
		carousel.queue_free()
	)

	_runner.run_case("center_card_aligns_with_stage_center", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.size = Vector2(1280, 720)
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		var card_size := carousel._card_size()
		var expected_x := carousel._stage.size.x * 0.5 - card_size.x * 0.5
		_runner.assert_true(
			absf(carousel._center_card.position.x - expected_x) < 0.05,
			"LCV3b centered card x",
		)
		carousel.queue_free()
	)

	_runner.run_case("center_card_fits_vertically_in_usable_area", func() -> void:
		for viewport_size in [Vector2(1920, 1080), Vector2(1280, 720)]:
			var carousel: LevelCarousel = LevelCarouselScript.new()
			carousel.size = viewport_size
			if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
				RunTestContext.scene_tree.root.add_child(carousel)
			carousel.rebuild()
			carousel._layout_static()
			var stage_size := carousel._usable_stage_size()
			var card_size := carousel._card_size()
			var card_bottom := carousel._center_card.position.y + card_size.y
			_runner.assert_true(carousel._center_card.position.y >= 0.0, "LCV3c card top in stage")
			_runner.assert_true(card_bottom <= stage_size.y + 0.5, "LCV3c card bottom in stage")
			var expected_y := (stage_size.y - card_size.y) * 0.5
			_runner.assert_eq(carousel._center_card.position.y, expected_y, "LCV3c card vertically centred")
			_runner.assert_eq(carousel._left_card.position.y, expected_y, "LCV3c side cards share y")
			carousel.queue_free()
	)

	_runner.run_case("position_indicator_matches_selection", func() -> void:
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		var carousel: LevelCarousel = LevelCarouselScript.new()
		carousel.size = Vector2(1920, 1080)
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		carousel._layout_scrubber()
		var scrubber_width: float = carousel._level_scrubber.size.x
		var area_width: float = carousel._scrubber_area.size.x
		var expected_x: float = (area_width - scrubber_width) * 0.5
		_runner.assert_true(absf(carousel._level_scrubber.position.x - expected_x) < 1.0, "LCV4b scrubber centered")
		_runner.assert_eq(carousel._level_scrubber.get_selected_index(), 0, "LCV4 scrubber selection")
		_runner.assert_eq(carousel._level_scrubber.get_level_count(), 15, "LCV4 scrubber count")
		carousel.queue_free()
	)

	_runner.run_case("card_text_fits_with_metadata", func() -> void:
		var card: LevelCarouselCard = LevelCarouselCardScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(card)
		var level = LevelSelectLogic.get_playable_levels()[0]
		card.apply_base_size(LevelCarouselCard.REFERENCE_SIZE)
		card.configure(level, "—", 0, 0)
		_runner.assert_false(card._description_label.text.is_empty(), "LCV5 description visible")
		_runner.assert_false(card._mechanic_label.text.is_empty(), "LCV5 mechanic visible")
		_runner.assert_true(card._preview.custom_minimum_size.x >= 400.0, "LCV5 preview width")
		_runner.assert_true(card._preview.custom_minimum_size.y >= 280.0, "LCV5 preview height")
		card.queue_free()
	)

	_runner.run_case("fifteen_levels_navigable_via_wrap_logic", func() -> void:
		var index: int = 0
		for step in range(15):
			index = LevelSelectLogic.wrap_index(index + 1, 15)
		_runner.assert_eq(index, 0, "LCV6 wrap returns to start")
		for step in range(15):
			index = LevelSelectLogic.wrap_index(index - 1, 15)
		_runner.assert_eq(index, 0, "LCV6 wrap left returns to start")
	)

	_runner.run_case("side_card_click_navigates_not_launch", func() -> void:
		var carousel: LevelCarousel = LevelCarouselScript.new()
		if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
			RunTestContext.scene_tree.root.add_child(carousel)
		carousel.rebuild()
		carousel._layout_static()
		var launched: bool = false
		carousel.level_launch_requested.connect(func(_level: LevelDefinition) -> void:
			launched = true
		)
		carousel._right_card.side_clicked.emit(1)
		_runner.assert_false(launched, "LCV7 side click does not launch")
		carousel.queue_free()
	)
