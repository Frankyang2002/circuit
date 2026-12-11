extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RewardSelectionScene = preload("res://scenes/ui/rewards/reward_selection.tscn")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_two_step_tests()
	_runner.summary("Reward two-step interaction tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_selection():
	if RunTestContext.scene_tree == null:
		return null
	var selection = RewardSelectionScene.instantiate()
	RunTestContext.scene_tree.root.add_child(selection)
	return selection


func _entry() -> Dictionary:
	return {
		"reward_type": RewardType.Type.MINOR,
		"milestone_key": "test:minor_1",
	}


func _run_two_step_tests() -> void:
	_runner.run_case("first_click_selects_only", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS1 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["minor_standard_wire_bundle", "minor_extra_wire"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		_runner.assert_eq(selection.get_selected_index(), 0, "RS1 selected index")
		_runner.assert_eq(confirmed.size(), 0, "RS1 no confirm on first click")
		selection.queue_free()
	)

	_runner.run_case("second_click_confirms", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS2 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["minor_standard_wire_bundle"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		selection._on_card_pressed(0)
		_runner.assert_eq(confirmed.size(), 1, "RS2 confirmed once")
		_runner.assert_eq(confirmed[0], "minor_standard_wire_bundle", "RS2 correct id")
		selection.queue_free()
	)

	_runner.run_case("other_card_changes_selection", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS3 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["reward_a", "reward_b"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		selection._on_card_pressed(1)
		_runner.assert_eq(selection.get_selected_index(), 1, "RS3 selection changed")
		_runner.assert_eq(confirmed.size(), 0, "RS3 not confirmed")
		selection.queue_free()
	)

	_runner.run_case("opening_guard_blocks_input", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS4 scene tree missing")
			return
		selection.show_for_entry(_entry(), ["reward_a"], null)
		_runner.assert_true(selection.is_input_guard_active(), "RS4 guard active on open")
		selection._on_card_pressed(0)
		_runner.assert_eq(selection.get_selected_index(), -1, "RS4 guard blocked selection")
		selection.queue_free()
	)

	_runner.run_case("reward_modal_blocks_world_placement", func() -> void:
		_runner.assert_true(RunState.State.REWARD_SELECT != RunState.State.RUNNING, "RS5 placement blocked while reward modal active")
	)

	_runner.run_case("double_click_confirms", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS6 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["reward_a"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		selection._last_click_msec = Time.get_ticks_msec()
		selection._on_card_pressed(0)
		_runner.assert_eq(confirmed.size(), 1, "RS6 double click confirms")
		selection.queue_free()
	)

	_runner.run_case("keyboard_confirm", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS7 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["reward_a"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		var event := InputEventKey.new()
		event.pressed = true
		event.keycode = KEY_ENTER
		selection._input(event)
		_runner.assert_eq(confirmed.size(), 1, "RS7 enter confirms")
		selection.queue_free()
	)

	_runner.run_case("hide_clears_selection_state", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS8 scene tree missing")
			return
		selection.show_for_entry(_entry(), ["reward_a"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		selection.hide_selection()
		_runner.assert_eq(selection.get_selected_index(), -1, "RS8 selection cleared on hide")
		selection.queue_free()
	)

	_runner.run_case("confirm_only_once", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS9 scene tree missing")
			return
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection.show_for_entry(_entry(), ["reward_a"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(0)
		selection._on_card_pressed(0)
		selection._on_card_pressed(0)
		_runner.assert_eq(confirmed.size(), 1, "RS9 single resolution signal")
		selection.queue_free()
	)

	_runner.run_case("hide_upgrades_inspects_grid_without_reroll", func() -> void:
		var selection = _make_selection()
		if selection == null:
			_runner.assert_true(false, "RS10 scene tree missing")
			return
		selection.show_for_entry(_entry(), ["reward_a", "reward_b", "reward_c"], null)
		selection._opened_at_msec = 0
		selection._on_card_pressed(1)
		_runner.assert_eq(selection.get_selected_index(), 1, "RS10 selected before hide")
		selection._on_hide_upgrades_pressed()
		_runner.assert_true(selection.is_upgrades_hidden(), "RS10 hidden mode")
		_runner.assert_eq(selection._toggle_button.text, "Show Upgrades", "RS10 button shows restore label")
		_runner.assert_false(selection.columns_row.visible, "RS10 cards hidden")
		_runner.assert_false(selection.dim_overlay.visible, "RS10 overlay hidden")
		_runner.assert_true(selection.title_label.visible, "RS10 title stays")
		_runner.assert_true(selection._header_fade.visible, "RS10 header fade visible")
		_runner.assert_true(selection.visible, "RS10 screen stays active")
		_runner.assert_eq(selection.get_selected_index(), 1, "RS10 selection preserved while hidden")
		var enter := InputEventKey.new()
		enter.pressed = true
		enter.keycode = KEY_ENTER
		var confirmed: Array[String] = []
		selection.choice_selected.connect(func(id: String) -> void: confirmed.append(id))
		selection._input(enter)
		_runner.assert_eq(confirmed.size(), 0, "RS10 hidden mode does not confirm")
		selection._on_hide_upgrades_pressed()
		_runner.assert_false(selection.is_upgrades_hidden(), "RS10 restored")
		_runner.assert_eq(selection._toggle_button.text, "Hide Upgrades", "RS10 button restored")
		_runner.assert_true(selection.columns_row.visible, "RS10 cards restored")
		_runner.assert_true(selection.dim_overlay.visible, "RS10 overlay restored")
		_runner.assert_false(selection._header_fade.visible, "RS10 fade removed")
		_runner.assert_eq(selection.get_selected_index(), 1, "RS10 selection preserved after show")
		_runner.assert_eq(String(selection._candidate_ids[1]), "reward_b", "RS10 candidates not rerolled")
		selection.queue_free()
	)
