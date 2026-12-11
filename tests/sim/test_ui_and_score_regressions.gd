extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const SpawnPositionFinderScript = preload("res://scripts/run/spawn_position_finder.gd")
const SinkTimingConfigScript = preload("res://scripts/sim/sink/sink_timing_config.gd")
const SinkSystemScript = preload("res://scripts/sim/sink/sink_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeStateScript = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeBalanceConfigScript = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeModifiersScript = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const InventoryBarScript = preload("res://scenes/ui/inventory/inventory_bar.gd")
const SimRandomScript = preload("res://scripts/sim/sim_random.gd")
const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
const SimRandom = preload("res://scripts/sim/sim_random.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_carousel_input_tests()
	_run_inventory_hotkey_tests()
	_run_critical_tests()
	_run_spawn_tests()
	_run_score_upgrade_tests()
	_run_balance_tests()
	_run_next_level_tests()
	_runner.summary("UI and score regression tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_carousel_input_tests() -> void:
	_runner.run_case("carousel_buttons_have_no_keyboard_focus", func() -> void:
		var carousel = LevelCarouselScript.new()
		carousel._build_ui()
		_runner.assert_eq(carousel._back_button.focus_mode, Control.FOCUS_NONE, "EF1 back focus")
		_runner.assert_eq(carousel._left_button.focus_mode, Control.FOCUS_NONE, "EF2 left focus")
		_runner.assert_eq(carousel._right_button.focus_mode, Control.FOCUS_NONE, "EF3 right focus")
		_runner.assert_eq(carousel._play_button.focus_mode, Control.FOCUS_NONE, "EF4 play focus")
		carousel.free()
	)

	_runner.run_case("carousel_select_next_previous_methods", func() -> void:
		var carousel = LevelCarouselScript.new()
		_runner.assert_true(carousel.has_method("select_next"), "EF5 select_next")
		_runner.assert_true(carousel.has_method("select_previous"), "EF6 select_previous")
		carousel.free()
	)

	_runner.run_case("carousel_input_routes_direction_in_input", func() -> void:
		var carousel = LevelCarouselScript.new()
		carousel._build_ui()
		carousel.rebuild()
		_runner.assert_true(carousel.has_method("_can_consume_directional_input"), "EF7 helper exists")
		_runner.assert_true(carousel._can_consume_directional_input(), "EF7 ready carousel accepts direction")
		carousel.free()
	)

	_runner.run_case("carousel_confirm_and_back_actions", func() -> void:
		var carousel = LevelCarouselScript.new()
		carousel._build_ui()
		carousel.rebuild()
		var confirm := InputEventAction.new()
		confirm.action = "ui_accept"
		confirm.pressed = true
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		_runner.assert_true(carousel.has_method("launch_selected_level"), "EF8 confirm path exists")
		_runner.assert_true(carousel.handle_input(cancel), "EF9 back via ui_cancel")
		carousel.free()
	)


func _run_inventory_hotkey_tests() -> void:
	_runner.run_case("input_map_inventory_hotkeys_q_through_p", func() -> void:
		var expected: Array[String] = ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"]
		for index in range(expected.size()):
			var slot_num: int = index + 1
			var action := "inventory_slot_%d" % slot_num
			_runner.assert_true(InputMap.has_action(action), "EF10 action %s exists" % action)
			_runner.assert_false(InputMap.action_get_events(action).is_empty(), "EF11 action %s mapped" % action)
	)

	_runner.run_case("inventory_bar_hotkey_labels", func() -> void:
		_runner.assert_eq(InventoryBarScript.HOTKEY_LABELS.size(), 10, "EF12 ten hotkey labels")
		_runner.assert_eq(InventoryBarScript.HOTKEY_LABELS[0], "Q", "EF13 slot 1 is Q")
		_runner.assert_eq(InventoryBarScript.HOTKEY_LABELS[1], "W", "EF14 slot 2 is W")
	)

	_runner.run_case("inventory_hotkeys_blocked_while_typing", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "EF15 scene tree")
			return
		var bar = InventoryBarScript.new()
		tree.root.add_child(bar)
		var line_edit := LineEdit.new()
		tree.root.add_child(line_edit)
		line_edit.grab_focus()
		_runner.assert_false(bar._can_use_inventory_hotkeys(), "EF16 blocked with LineEdit focus")
		line_edit.queue_free()
		bar.queue_free()
	)


func _run_critical_tests() -> void:
	_runner.run_case("critical_threshold_defaults_to_33_percent_remaining", func() -> void:
		var balance: GameBalance = load("res://resources/balance/game_balance.tres") as GameBalance
		_runner.assert_not_null(balance, "EF17 balance resource")
		_runner.assert_eq(balance.sink_critical_threshold_fraction, 0.33, "EF18 balance fraction")
		var timing := SinkTimingConfigScript.new()
		_runner.assert_eq(timing.critical_threshold_fraction, 0.33, "EF19 timing fraction")
	)

	_runner.run_case("critical_overlay_keeps_progress_visible", func() -> void:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		var host := Control.new()
		tree.root.add_child(host)
		var indicator = PacketIndicatorScene.instantiate()
		host.add_child(indicator)
		indicator.configure(load("res://assets/icon/powerup/tokenicon.png"), Color.WHITE, Color.GRAY)
		indicator.show_demand_empty(0.2, true, 0.33)
		_runner.assert_true(indicator.get_node("ProgressShape").visible, "EF19 progress visible")
		_runner.assert_false(indicator.get_node("FailureOverlay").visible, "EF20 no failure overlay fill")
		_runner.assert_true(indicator.get_node_or_null("OutlineShape") == null, "EF21 no outline overlay")
		var progress_mat: ShaderMaterial = indicator.get_node("ProgressShape").material as ShaderMaterial
		var progress_value: float = progress_mat.get_shader_parameter("progress")
		var progress_fill: Color = progress_mat.get_shader_parameter("fill_colour")
		_runner.assert_true(progress_fill.is_equal_approx(Color.WHITE), "EF22 critical fill white")
		_runner.assert_true(absf(progress_value - 0.2) < 0.01, "EF22 fill stays 0.2")
		_runner.assert_true(progress_value < 1.0, "EF22 not forced full")
		host.queue_free()
	)

	_runner.run_case("critical_state_does_not_force_full_progress", func() -> void:
		var sinks = SinkSystemScript.new()
		sinks.timing = SinkTimingConfigScript.new()
		sinks.timing.failure_countdown = 20.0
		sinks.timing.critical_threshold_fraction = 0.33
		sinks.random = SimRandomScript.new(42)
		sinks.register_sink(1, 1, 0.0, {"is_starting_sink": true, "initial_request_deadline": 20.0})
		sinks.advance(17.0)
		_runner.assert_eq(int(sinks.get_runtime_state(1).state), int(SinkState.State.CRITICAL), "EF23 critical state")
		var ratio := sinks.get_failure_remaining_ratio(1)
		_runner.assert_true(ratio > 0.0 and ratio < 0.33, "EF24 partial remaining in critical")
		sinks.advance(0.5)
		_runner.assert_true(sinks.get_failure_remaining_ratio(1) < ratio, "EF25 still decreasing")
	)

	_runner.run_case("critical_exits_when_remaining_rises", func() -> void:
		var sinks = SinkSystemScript.new()
		sinks.timing = SinkTimingConfigScript.new()
		sinks.timing.failure_countdown = 20.0
		sinks.timing.critical_threshold_fraction = 0.33
		sinks.random = SimRandomScript.new(42)
		sinks.register_sink(2, 1, 0.0, {"is_starting_sink": true, "initial_request_deadline": 20.0})
		sinks.advance(17.0)
		_runner.assert_eq(int(sinks.get_runtime_state(2).state), int(SinkState.State.CRITICAL), "EF26 entered critical")
		var request_id: int = sinks.get_runtime_state(2).active_request_id
		sinks.debug_deliver_request(request_id)
		_runner.assert_ne(int(sinks.get_runtime_state(2).state), int(SinkState.State.CRITICAL), "EF27 exits critical after delivery")
	)


func _run_spawn_tests() -> void:
	_runner.run_case("expanded_grid_included_in_spawn_candidates", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "EF28 scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		if grid == null:
			_runner.assert_true(false, "EF28 grid manager")
			return
		var before: Vector2i = grid.get_half_extents()
		grid.expand_field(4, 4)
		var after: Vector2i = grid.get_half_extents()
		_runner.assert_true(after.x > before.x or after.y > before.y, "EF29 grid expanded")
		var finder = SpawnPositionFinderScript.new()
		finder.configure(null, null, before.x, before.y)
		var report: Dictionary = finder.debug_spawn_candidate_report()
		_runner.assert_true(int(report.get("grid_half_width", 0)) >= after.x, "EF30 synced half width")
		_runner.assert_true(int(report.get("total_candidates", 0)) > 0, "EF31 candidates exist")
	)

	_runner.run_case("spawn_cache_invalidates_after_expansion", func() -> void:
		var finder = SpawnPositionFinderScript.new()
		finder.configure(null, null, 3, 3)
		finder._grid_half_width = 3
		finder.invalidate_spawn_cache()
		_runner.assert_true(finder.has_method("collect_spawn_candidates"), "EF32 collect method")
		var tree: SceneTree = RunTestContext.scene_tree
		if tree != null and tree.root != null:
			var grid = tree.root.get_node_or_null("GridManager")
			if grid != null:
				grid.expand_field(2, 2)
				finder.invalidate_spawn_cache()
				var halves: Vector2i = grid.get_half_extents()
				_runner.assert_eq(finder._grid_half_width, halves.x, "EF33 cache sync width")
	)


func _run_score_upgrade_tests() -> void:
	_runner.run_case("duration_upgrade_adds_score_bonus", func() -> void:
		var state = UpgradeStateScript.new()
		state.global_duration_level = 1
		var balance = UpgradeBalanceConfigScript.new()
		var modifiers = UpgradeModifiersScript.new()
		modifiers.configure(state, balance, null)
		_runner.assert_true(
			modifiers.get_packet_score_multiplier() > 1.0,
			"EF34 duration score multiplier",
		)
		_runner.assert_eq(modifiers.get_score_for_tier(5, 10), 12, "EF35 T5 score 10 * 1.15")
	)

	_runner.run_case("duration_upgrade_display_shows_score", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var balance = UpgradeBalanceConfigScript.new()
		var display: Dictionary = registry.get_display("minor_global_duration", {"balance": balance})
		_runner.assert_true(String(display.get("description")).find("score") >= 0, "EF36 score in text")
	)

	_runner.run_case("duration_upgrade_stacks", func() -> void:
		var state = UpgradeStateScript.new()
		state.global_duration_level = 2
		var balance = UpgradeBalanceConfigScript.new()
		var modifiers = UpgradeModifiersScript.new()
		modifiers.configure(state, balance, null)
		var expected: float = pow(1.15, 2)
		_runner.assert_true(
			absf(modifiers.get_packet_score_multiplier() - expected) < 0.0001,
			"EF37 stacked score multiplier",
		)
	)


func _run_balance_tests() -> void:
	_runner.run_case("game_balance_resource_loads", func() -> void:
		var balance: GameBalance = load("res://resources/balance/game_balance.tres") as GameBalance
		_runner.assert_not_null(balance, "EF38 balance loads")
		_runner.assert_true(balance.has_method("apply_to_upgrade_balance"), "EF39 applies upgrade balance")
		_runner.assert_eq(balance.sink_critical_threshold_fraction, 0.33, "EF40 critical default")
	)

	_runner.run_case("power_sink_critical_shake_from_game_balance", func() -> void:
		var balance: GameBalance = GameBalance.load_default()
		var sink_script = load("res://scenes/Entities/PowerSink/power_sink.gd")
		var sink = sink_script.new()
		balance.apply_to_power_sink(sink)
		_runner.assert_eq(sink.critical_shake_strength, balance.critical_shake_strength, "EF40b shake strength")
		_runner.assert_eq(sink.critical_shake_interval, balance.critical_shake_interval, "EF40c shake interval")
		sink.free()
	)

	_runner.run_case("balancing_guide_references_valid_properties", func() -> void:
		var guide_path := ProjectSettings.globalize_path("res://docs/GAMEPLAY_TUNING_GUIDE.md")
		_runner.assert_true(FileAccess.file_exists(guide_path), "EF41 guide exists")
		var file := FileAccess.open(guide_path, FileAccess.READ)
		var text := file.get_as_text()
		file.close()
		_runner.assert_true(text.find("game_balance.tres") >= 0, "EF42 guide mentions balance resource")
		_runner.assert_true(text.find("sink_critical_threshold_fraction") >= 0, "EF43 guide mentions critical fraction")
	)


func _run_next_level_tests() -> void:
	_runner.run_case("grid_manager_clears_freed_simulation_reference", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "EF44 scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		if grid == null:
			_runner.assert_true(false, "EF44 grid")
			return
		grid.register_level_simulation(null)
		_runner.assert_null(grid.get_level_simulation(), "EF45 null sim")
	)

	_runner.run_case("scene_manager_tracks_changing_level_flag", func() -> void:
		var scene_manager = load("res://autoloader/SceneManager.gd").new()
		_runner.assert_false(scene_manager.is_changing_level, "EF46 not changing")
		scene_manager.free()
	)

	_runner.run_case("next_level_uses_level_select_logic_not_card", func() -> void:
		var levels = LevelSelectLogic.get_playable_levels()
		if levels.is_empty():
			_runner.assert_true(true, "EF47 skip empty campaign")
			return
		var first_id: StringName = levels[0].level_id
		var next = LevelSelectLogic.get_next_playable_level(first_id)
		if levels.size() > 1:
			_runner.assert_not_null(next, "EF48 next level from logic")
		else:
			_runner.assert_null(next, "EF48 final level has no next")
	)
