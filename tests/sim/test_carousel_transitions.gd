extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_right_navigation_tests()
	_run_left_navigation_tests()
	_run_stability_tests()
	_runner.summary("Carousel transition tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_carousel():
	var carousel = LevelCarouselScript.new()
	carousel.size = Vector2(1920, 1080)
	if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
		RunTestContext.scene_tree.root.add_child(carousel)
	LevelSelectLogic.set_last_selected_level_id(&"first_connection")
	carousel.rebuild()
	carousel._layout_static()
	return carousel


func _run_right_navigation_tests() -> void:
	_runner.run_case("right_nav_reuses_old_left_as_new_right", func() -> void:
		var carousel = _make_carousel()
		var before_left_id: int = carousel._left_card.get_instance_id()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_true(result.get("outgoing_reused", false), "CT1 reuse left card")
		_runner.assert_eq(result.get("incoming_card"), carousel._right_card, "CT1 incoming is right role")
		_runner.assert_eq(before_left_id, carousel._right_card.get_instance_id(), "CT1 same node reused")
		carousel.queue_free()
	)

	_runner.run_case("right_nav_incoming_starts_at_zero_opacity", func() -> void:
		var carousel = _make_carousel()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_eq(result.get("incoming_alpha", -1.0), 0.0, "CT2 incoming alpha 0")
		carousel.queue_free()
	)

	_runner.run_case("right_nav_incoming_not_clickable_while_invisible", func() -> void:
		var carousel = _make_carousel()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_false(result.get("incoming_input_enabled", true), "CT3 incoming input blocked")
		carousel.queue_free()
	)

	_runner.run_case("right_nav_incoming_content_assigned_before_visible", func() -> void:
		var carousel = _make_carousel()
		carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_eq(
			carousel._right_card.level.level_id,
			&"growing_grid",
			"CT4 incoming level content",
		)
		carousel.queue_free()
	)


func _run_left_navigation_tests() -> void:
	_runner.run_case("left_nav_reuses_old_right_as_new_left", func() -> void:
		var carousel = _make_carousel()
		LevelSelectLogic.set_last_selected_level_id(&"separate_supplies")
		carousel.rebuild()
		carousel._layout_static()
		var before_right_id: int = carousel._right_card.get_instance_id()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(-1)
		_runner.assert_true(result.get("outgoing_reused", false), "CT5 reuse right card")
		_runner.assert_eq(before_right_id, carousel._left_card.get_instance_id(), "CT5 same node reused")
		carousel.queue_free()
	)

	_runner.run_case("left_nav_incoming_starts_at_zero_opacity", func() -> void:
		var carousel = _make_carousel()
		LevelSelectLogic.set_last_selected_level_id(&"separate_supplies")
		carousel.rebuild()
		carousel._layout_static()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(-1)
		_runner.assert_eq(result.get("incoming_alpha", -1.0), 0.0, "CT6 incoming alpha 0")
		_runner.assert_eq(result.get("incoming_level_id", &""), &"full_spectrum", "CT6 incoming level id")
		carousel.queue_free()
	)


func _run_stability_tests() -> void:
	_runner.run_case("selected_card_stays_centred_after_setup", func() -> void:
		var carousel = _make_carousel()
		var before_x: float = carousel.debug_center_slot_x()
		carousel.debug_simulate_incoming_side_setup(1)
		carousel._layout_static()
		var expected_x: float = carousel.debug_center_slot_x()
		_runner.assert_eq(carousel._center_card.position.x, expected_x, "CT7 centred after nav")
		_runner.assert_eq(expected_x, before_x, "CT7 centre slot stable")
		carousel.queue_free()
	)

	_runner.run_case("repeated_simulated_navigation_does_not_drift", func() -> void:
		var carousel = _make_carousel()
		var start_x: float = carousel._center_card.position.x
		for step in range(6):
			var delta: int = 1
			if step % 2 == 1:
				delta = -1
			carousel.debug_simulate_incoming_side_setup(delta)
			carousel._layout_static()
		_runner.assert_eq(carousel._center_card.position.x, start_x, "CT8 no horizontal drift")
		carousel.queue_free()
	)

	_runner.run_case("wrap_navigation_updates_incoming_level", func() -> void:
		var carousel = _make_carousel()
		LevelSelectLogic.set_last_selected_level_id(&"full_spectrum")
		carousel.rebuild()
		carousel._layout_static()
		var result: Dictionary = carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_eq(result.get("incoming_level_id", &""), &"separate_supplies", "CT9 wrap incoming")
		carousel.queue_free()
	)

	_runner.run_case("resize_during_transition_restores_layout", func() -> void:
		var carousel = _make_carousel()
		carousel._slide_active = true
		carousel.size = Vector2(1280, 720)
		carousel._layout_static()
		_runner.assert_false(carousel.is_animating(), "CT10 transition cleared")
		_runner.assert_eq(carousel._center_card.modulate.a, 1.0, "CT10 centre opaque")
		_runner.assert_true(carousel._left_card.modulate.a > 0.5, "CT10 side restored")
		carousel.queue_free()
	)
