extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const GameSettings = preload("res://scripts/settings/game_settings.gd")
const TutorialService = preload("res://scripts/tutorial/tutorial_service.gd")
const TutorialCatalog = preload("res://scripts/tutorial/tutorial_catalog.gd")
const TutorialDefinition = preload("res://scripts/tutorial/tutorial_definition.gd")
const TutorialDemoController = preload("res://scripts/tutorial/tutorial_demo_controller.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	var previous_suppress: bool = TutorialService.suppress_auto_present
	TutorialService.suppress_auto_present = true
	GameSettings.reset_cache()
	var original_seen: Dictionary = GameSettings.get_settings().seen_tutorials.duplicate(true)
	TutorialService.close_active()
	_run_catalog_and_persistence()
	_run_popup_and_demo()
	_run_pause_and_isolation()
	TutorialService.close_active()
	TutorialService.allow_auto_present_in_tests = false
	TutorialService.suppress_auto_present = previous_suppress
	GameSettings.reset_cache()
	var settings = GameSettings.get_settings()
	settings.seen_tutorials = original_seen.duplicate(true)
	settings.save()
	GameSettings.reset_cache()
	_runner.summary("Tutorial system tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_catalog_and_persistence() -> void:
	_runner.run_case("catalog_definitions", func() -> void:
		var ids: Array[String] = TutorialCatalog.all_ids()
		_runner.assert_eq(ids.size(), 14, "T1 catalog size")
		for tutorial_id in ids:
			var def = TutorialCatalog.get_definition(tutorial_id)
			_runner.assert_true(def != null, "T1 def %s" % tutorial_id)
			_runner.assert_eq(def.id, tutorial_id, "T1 id %s" % tutorial_id)
			_runner.assert_true(not def.description.is_empty(), "T1 text %s" % tutorial_id)
		_runner.assert_eq(
			TutorialCatalog.get_definition(TutorialCatalog.ID_ZONES).demo_type,
			TutorialDefinition.DemoType.ZONES,
			"T1 zones type",
		)
		_runner.assert_eq(
			TutorialCatalog.get_definition(TutorialCatalog.ID_POWER_LINE).demo_type,
			TutorialDefinition.DemoType.POWER_LINE,
			"T1 power line type",
		)
		var power_line_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_POWER_LINE).description
		_runner.assert_true(power_line_text.contains("connect distant parts of the grid"), "T1 power line placement")
		_runner.assert_true(power_line_text.contains("take time to load and unload"), "T1 power line load cost")
		_runner.assert_true(power_line_text.contains("travel a little faster while on them"), "T1 power line travel bonus")
		_runner.assert_false(power_line_text.to_lower().contains("teleport"), "T1 power line does not say teleport")
		_runner.assert_true(
			TutorialCatalog.get_definition(TutorialCatalog.ID_GENERATOR_COLOURS).description.contains("matching"),
			"T1 generator colours text",
		)
		var zones_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_ZONES).description
		_runner.assert_true(zones_text.contains("matching-tier"), "T1 zones sink restriction text")
		_runner.assert_true(zones_text.contains("spawn"), "T1 zones spawn wording")
		var up_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_STEP_UP_TRANSFORMER).description
		_runner.assert_true(up_text.contains("Step-up"), "T1 step-up guidance")
		var down_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_STEP_DOWN_TRANSFORMER).description
		_runner.assert_true(down_text.contains("Step-down"), "T1 step-down guidance")
		var no_chain_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_TRANSFORMER_NO_CHAIN).description
		_runner.assert_true(no_chain_text.contains("cannot be chained"), "T1 transformer no-chain guidance")
		var traffic_def = TutorialCatalog.get_definition(TutorialCatalog.ID_POWER_TRAFFIC)
		_runner.assert_eq(traffic_def.title, "Power Traffic", "T1 traffic title")
		_runner.assert_eq(traffic_def.demo_type, TutorialDefinition.DemoType.POWER_TRAFFIC, "T1 traffic demo")
		_runner.assert_true(traffic_def.description.contains("cannot overtake"), "T1 traffic overtake text")
		_runner.assert_true(traffic_def.description.contains("as fast as the packet in front"), "T1 traffic follow text")
		_runner.assert_true(traffic_def.description.contains("avoid traffic"), "T1 traffic plan text")
		var universal_text: String = TutorialCatalog.get_definition(TutorialCatalog.ID_UNIVERSAL_GENERATOR).description
		_runner.assert_true(universal_text.contains("every power type"), "T1 universal all types")
		_runner.assert_true(universal_text.contains("2× production speed"), "T1 universal 2x speed")
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"first_connection"),
			[
				TutorialCatalog.ID_WIRE_BASICS,
				TutorialCatalog.ID_SINK_PATIENCE,
				TutorialCatalog.ID_GENERATOR_LOAD,
				TutorialCatalog.ID_SINK_LEVEL_UP,
			],
			"T1 L1 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"separate_supplies"),
			[TutorialCatalog.ID_GENERATOR_COLOURS, TutorialCatalog.ID_POWER_TRAFFIC],
			"T1 L2 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"growing_grid"),
			[TutorialCatalog.ID_UNIVERSAL_GENERATOR, TutorialCatalog.ID_GRID_DEVELOPMENT],
			"T1 L3 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"two_banks"),
			[TutorialCatalog.ID_POWER_LINE],
			"T1 L4 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"uneven_shores"),
			[TutorialCatalog.ID_GENERATOR_FREE_ZONE],
			"T1 L5 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"four_districts"),
			[TutorialCatalog.ID_ZONES],
			"T1 L7 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_level(&"converter_ring"),
			[
				TutorialCatalog.ID_STEP_UP_TRANSFORMER,
				TutorialCatalog.ID_STEP_DOWN_TRANSFORMER,
				TutorialCatalog.ID_TRANSFORMER_NO_CHAIN,
			],
			"T1 L10 mapping",
		)
		_runner.assert_eq(
			TutorialCatalog.tutorials_for_run(&"first_connection", {"has_zones": true}),
			TutorialCatalog.tutorials_for_level(&"first_connection"),
			"T1 campaign mapping wins over extra features",
		)
		var free_play_ids: Array[String] = TutorialCatalog.tutorials_for_run(
			&"",
			{"has_power_lines": true, "has_zones": true},
		)
		_runner.assert_true(free_play_ids.has(TutorialCatalog.ID_WIRE_BASICS), "T1 free play wires")
		_runner.assert_true(free_play_ids.has(TutorialCatalog.ID_POWER_TRAFFIC), "T1 free play traffic")
		_runner.assert_true(free_play_ids.has(TutorialCatalog.ID_POWER_LINE), "T1 free play power lines")
		_runner.assert_true(free_play_ids.has(TutorialCatalog.ID_ZONES), "T1 free play zones")
	)

	_runner.run_case("seen_tutorials_persist_in_settings_payload", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.defaults()
		_runner.assert_false(settings.has_seen_tutorial("wire_basics"), "T2 unseen")
		settings.mark_tutorial_seen("wire_basics")
		_runner.assert_true(settings.has_seen_tutorial("wire_basics"), "T2 marked")
		var payload = settings.to_dictionary()
		_runner.assert_true(payload.has("seen_tutorials"), "T2 payload key")
		var loaded = GameSettings.defaults()
		loaded.apply_dictionary(payload)
		_runner.assert_true(loaded.has_seen_tutorial("wire_basics"), "T2 reload")
		_runner.assert_false(loaded.has_seen_tutorial("sink_patience"), "T2 other unseen")
		loaded.clear_seen_tutorial("wire_basics")
		_runner.assert_false(loaded.has_seen_tutorial("wire_basics"), "T2 cleared")
		loaded.clear_all_seen_tutorials()
		_runner.assert_false(loaded.has_seen_tutorial("wire_basics"), "T2 all clear")
	)

	_runner.run_case("show_if_unseen_skips_seen", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.clear_all_seen_tutorials()
		settings.mark_tutorial_seen(TutorialCatalog.ID_WIRE_BASICS)
		_runner.assert_false(
			TutorialService.show_tutorial_if_unseen(TutorialCatalog.ID_WIRE_BASICS),
			"T3 skips seen",
		)
		_runner.assert_false(TutorialService.is_open(), "T3 not open")
		settings.clear_seen_tutorial(TutorialCatalog.ID_WIRE_BASICS)
	)

	_runner.run_case("force_show_reopens_seen", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.mark_tutorial_seen(TutorialCatalog.ID_SINK_PATIENCE)
		_runner.assert_true(
			TutorialService.force_show_tutorial(TutorialCatalog.ID_SINK_PATIENCE),
			"T4 force opens",
		)
		_runner.assert_true(TutorialService.is_open(), "T4 open")
		TutorialService.close_active()
		_runner.assert_false(TutorialService.is_open(), "T4 closed")
		_runner.assert_true(settings.has_seen_tutorial(TutorialCatalog.ID_SINK_PATIENCE), "T4 still seen")
	)


func _run_popup_and_demo() -> void:
	_runner.run_case("popup_esc_closes", func() -> void:
		GameSettings.reset_cache()
		GameSettings.get_settings().clear_all_seen_tutorials()
		_runner.assert_true(TutorialService.show_tutorial(TutorialCatalog.ID_WIRE_BASICS, false), "T5 open")
		var popup = Engine.get_main_loop().root.get_node_or_null("TutorialPopup")
		_runner.assert_true(popup != null and popup.is_open(), "T5 popup open")
		var esc := InputEventKey.new()
		esc.pressed = true
		esc.keycode = KEY_ESCAPE
		popup._unhandled_input(esc)
		_runner.assert_false(popup.is_open(), "T5 esc closes")
	)

	_runner.run_case("demo_setup_and_reset_cleans", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var host := Control.new()
		host.size = Vector2(480, 260)
		tree.root.add_child(host)
		var demo := TutorialDemoController.new()
		host.add_child(demo)
		var demo_types: Array[int] = [
			TutorialDefinition.DemoType.WIRE_BASICS,
			TutorialDefinition.DemoType.SINK_PATIENCE,
			TutorialDefinition.DemoType.ZONES,
			TutorialDefinition.DemoType.GENERATOR_COLOURS,
			TutorialDefinition.DemoType.UNIVERSAL_GENERATOR,
			TutorialDefinition.DemoType.STEP_UP_TRANSFORMER,
			TutorialDefinition.DemoType.STEP_DOWN_TRANSFORMER,
			TutorialDefinition.DemoType.TRANSFORMER_NO_CHAIN,
			TutorialDefinition.DemoType.POWER_LINE,
			TutorialDefinition.DemoType.GRID_DEVELOPMENT,
			TutorialDefinition.DemoType.GENERATOR_FREE_ZONE,
			TutorialDefinition.DemoType.GENERATOR_LOAD,
			TutorialDefinition.DemoType.SINK_LEVEL_UP,
			TutorialDefinition.DemoType.POWER_TRAFFIC,
		]
		for demo_type in demo_types:
			demo.setup_demo(demo_type)
			_runner.assert_true(demo.is_running_for_tests(), "T6 running %s" % demo_type)
			_runner.assert_true(demo.get_entity_count_for_tests() >= 1, "T6 entities %s" % demo_type)
			demo.reset_demo()
			_runner.assert_false(demo.is_running_for_tests(), "T6 stopped %s" % demo_type)
			_runner.assert_eq(demo.get_entity_count_for_tests(), 0, "T6 cleared %s" % demo_type)
		host.queue_free()
	)

	_runner.run_case("force_show_all_catalog_ids", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		for tutorial_id in TutorialCatalog.all_ids():
			settings.mark_tutorial_seen(tutorial_id)
			_runner.assert_true(
				TutorialService.force_show_tutorial(tutorial_id),
				"T6b force %s" % tutorial_id,
			)
			_runner.assert_true(TutorialService.is_open(), "T6b open %s" % tutorial_id)
			TutorialService.close_active()
			_runner.assert_false(TutorialService.is_open(), "T6b closed %s" % tutorial_id)
	)

	_runner.run_case("repeated_open_close_no_leak", func() -> void:
		GameSettings.reset_cache()
		GameSettings.get_settings().clear_all_seen_tutorials()
		for _i in range(3):
			TutorialService.show_tutorial(TutorialCatalog.ID_WIRE_BASICS, false)
			_runner.assert_true(TutorialService.is_open(), "T7 open loop")
			TutorialService.close_active()
			_runner.assert_false(TutorialService.is_open(), "T7 closed loop")
		var root: Window = Engine.get_main_loop().root
		var count := 0
		for child in root.get_children():
			if String(child.name).begins_with("TutorialPopup"):
				count += 1
		_runner.assert_eq(count, 1, "T7 single popup host")
	)


func _run_pause_and_isolation() -> void:
	_runner.run_case("popup_pauses_and_close_resumes", func() -> void:
		var ctx := _make_running_context()
		var hud = ctx.hud
		var director = ctx.director
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "T8 running before")
		_runner.assert_true(
			TutorialService.show_tutorial(TutorialCatalog.ID_WIRE_BASICS, false),
			"T8 show",
		)
		_runner.assert_true(TutorialService.is_open(), "T8 open")
		_runner.assert_eq(director.run_state, RunState.State.PAUSED, "T8 paused while open")
		_runner.assert_false(hud.is_pause_menu_open(), "T8 no pause menu")
		TutorialService.close_active()
		_runner.assert_false(TutorialService.is_open(), "T8 closed")
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "T8 resumed")
		_free_context(ctx)
	)

	_runner.run_case("tutorial_timings_do_not_mutate_balance", func() -> void:
		var balance_path := "res://resources/balance/game_balance.tres"
		var before_frac := 0.33
		if ResourceLoader.exists(balance_path):
			var balance: GameBalance = load(balance_path) as GameBalance
			if balance != null:
				before_frac = balance.sink_critical_threshold_fraction
		var timing := SinkTimingConfig.new()
		var timing_before: float = timing.failure_countdown
		var demo := TutorialDemoController.new()
		_runner.assert_eq(demo.SINK_PATIENCE_DURATION, 4.0, "T9 local patience")
		_runner.assert_eq(demo.WIRE_PRODUCTION_DURATION, 0.7, "T9 local production")
		_runner.assert_eq(timing.failure_countdown, timing_before, "T9 timing untouched")
		if ResourceLoader.exists(balance_path):
			var balance_after: GameBalance = load(balance_path) as GameBalance
			if balance_after != null:
				_runner.assert_eq(
					balance_after.sink_critical_threshold_fraction,
					before_frac,
					"T9 balance untouched",
				)
		demo.free()
	)

	_runner.run_case("suppress_auto_present_blocks_request", func() -> void:
		GameSettings.reset_cache()
		GameSettings.get_settings().clear_all_seen_tutorials()
		TutorialService.suppress_auto_present = true
		_runner.assert_false(
			TutorialService.request_tutorial_if_unseen(TutorialCatalog.ID_WIRE_BASICS),
			"T10 suppressed",
		)
		_runner.assert_false(TutorialService.is_open(), "T10 not open")
	)

	_runner.run_case("request_during_gameplay_does_not_open", func() -> void:
		GameSettings.reset_cache()
		GameSettings.get_settings().clear_all_seen_tutorials()
		TutorialService.suppress_auto_present = false
		TutorialService.allow_auto_present_in_tests = true
		_runner.assert_false(
			TutorialService.request_tutorial_if_unseen(TutorialCatalog.ID_WIRE_BASICS),
			"T14 mid-run request ignored",
		)
		_runner.assert_false(TutorialService.is_open(), "T14 not open")
		TutorialService.allow_auto_present_in_tests = false
		TutorialService.suppress_auto_present = true
	)

	_runner.run_case("pre_run_offer_shows_unseen_sequentially_then_finishes", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.get_settings()
		settings.clear_all_seen_tutorials()
		TutorialService.suppress_auto_present = false
		TutorialService.allow_auto_present_in_tests = true
		var finished := {"count": 0}
		TutorialService.offer_for_run(
			&"first_connection",
			{},
			func() -> void:
				finished["count"] = int(finished["count"]) + 1,
		)
		_runner.assert_true(TutorialService.is_open(), "T15 first tutorial open before gameplay")
		_runner.assert_eq(finished["count"], 0, "T15 does not finish while tutorials remain")
		var shown: Array[String] = []
		for _i in range(8):
			if not TutorialService.is_open():
				break
			var popup = Engine.get_main_loop().root.get_node_or_null("TutorialPopup")
			if popup != null:
				shown.append(popup.get_tutorial_id())
			TutorialService.close_active()
		_runner.assert_eq(finished["count"], 1, "T15 finishes after all pre-run tutorials")
		_runner.assert_false(TutorialService.is_open(), "T15 closed after sequence")
		_runner.assert_eq(shown.size(), 4, "T15 four unseen first-connection tutorials")
		_runner.assert_eq(shown[0], TutorialCatalog.ID_WIRE_BASICS, "T15 first is wires")
		_runner.assert_eq(shown[1], TutorialCatalog.ID_SINK_PATIENCE, "T15 second is sinks")
		settings.mark_tutorial_seen(TutorialCatalog.ID_WIRE_BASICS)
		settings.mark_tutorial_seen(TutorialCatalog.ID_SINK_PATIENCE)
		settings.mark_tutorial_seen(TutorialCatalog.ID_GENERATOR_LOAD)
		settings.mark_tutorial_seen(TutorialCatalog.ID_SINK_LEVEL_UP)
		finished["count"] = 0
		TutorialService.offer_for_run(&"first_connection", {}, func() -> void: finished["count"] = 1)
		_runner.assert_eq(finished["count"], 1, "T15 seen tutorials skip immediately")
		_runner.assert_false(TutorialService.is_open(), "T15 no popup for already-seen")
		TutorialService.allow_auto_present_in_tests = false
		TutorialService.suppress_auto_present = true
	)

	_runner.run_case("pre_run_offer_holds_director_until_dismissed", func() -> void:
		GameSettings.reset_cache()
		GameSettings.get_settings().clear_all_seen_tutorials()
		TutorialService.suppress_auto_present = false
		TutorialService.allow_auto_present_in_tests = true
		var ctx := _make_running_context()
		var director = ctx.director
		_runner.assert_eq(director.run_state, RunState.State.PRE_RUN, "T16 held in pre-run")
		_runner.assert_true(TutorialService.is_open(), "T16 tutorial open before start")
		var elapsed_before: float = director.total_elapsed
		director.advance(0.5)
		_runner.assert_eq(director.total_elapsed, elapsed_before, "T16 timers do not advance")
		while TutorialService.is_open():
			TutorialService.close_active()
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "T16 gameplay starts after dismiss")
		TutorialService.allow_auto_present_in_tests = false
		TutorialService.suppress_auto_present = true
		_free_context(ctx)
	)

	_runner.run_case("zones_entities_use_cell_centers", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var host := Control.new()
		host.size = Vector2(480, 260)
		tree.root.add_child(host)
		var demo := TutorialDemoController.new()
		host.add_child(demo)
		demo.setup_demo(TutorialDefinition.DemoType.ZONES)
		var expected: Vector2 = demo.get_cell_center_for_tests(Vector3i(0, 1, 0))
		var positions: Array[Vector2] = demo.get_entity_local_positions_for_tests()
		_runner.assert_true(positions.size() >= 1, "T11 zone entities exist")
		var found := false
		for pos in positions:
			if pos.distance_to(expected) < 0.01:
				found = true
				break
		_runner.assert_true(found, "T11 matching sink on cell center")
		for pos in positions:
			var gx: float = pos.x / demo.CELL_SIZE
			var gy: float = pos.y / demo.CELL_SIZE
			_runner.assert_true(is_equal_approx(gx, roundf(gx)), "T11 x on cell center")
			_runner.assert_true(is_equal_approx(gy, roundf(gy)), "T11 y on cell center")
		demo.reset_demo()
		host.queue_free()
	)

	_runner.run_case("transformer_invalid_chain_vs_valid_branch", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var host := Control.new()
		host.size = Vector2(560, 280)
		tree.root.add_child(host)
		var demo := TutorialDemoController.new()
		host.add_child(demo)
		demo.setup_demo(TutorialDefinition.DemoType.TRANSFORMER_NO_CHAIN)
		var reached_invalid := false
		for _i in range(400):
			demo._process(0.05)
			if demo.is_transformer_invalid_hold_for_tests():
				reached_invalid = true
				break
		_runner.assert_true(reached_invalid, "T12 reached invalid hold")
		_runner.assert_true(demo.has_chain_block_marker_for_tests(), "T12 chain block marker shown")
		var invalid_mod: Color = demo.sink_b_modulate_for_tests()
		_runner.assert_true(invalid_mod.g < 0.7, "T12 chained sink never powered")
		var reached_valid := false
		for _i in range(400):
			demo._process(0.05)
			if demo.is_transformer_valid_hold_for_tests():
				reached_valid = true
				break
		_runner.assert_true(reached_valid, "T12 reached valid hold")
		_runner.assert_false(demo.has_chain_block_marker_for_tests(), "T12 marker cleared on valid route")
		var valid_mod: Color = demo.sink_modulate_for_tests()
		_runner.assert_true(valid_mod.a >= 0.99 and valid_mod.g >= 0.99, "T12 branch sink powered")
		demo.reset_demo()
		host.queue_free()
	)

	_runner.run_case("grid_development_progress_is_smooth", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var host := Control.new()
		host.size = Vector2(560, 320)
		tree.root.add_child(host)
		var demo := TutorialDemoController.new()
		host.add_child(demo)
		demo.setup_demo(TutorialDefinition.DemoType.GRID_DEVELOPMENT)
		_runner.assert_eq(demo.get_dev_milestone_ratio_for_tests(), 0.55, "T13 fixed milestone")
		var last: float = 0.0
		var saw_expand := false
		for _i in range(120):
			demo._process(0.05)
			var progress: float = demo.get_dev_progress_for_tests()
			_runner.assert_true(progress + 0.0001 >= last, "T13 monotonic fill")
			last = progress
			if demo.was_dev_expanded_for_tests():
				saw_expand = true
				break
		_runner.assert_true(saw_expand, "T13 expands once")
		## Continue into reset and confirm progress returns to start.
		for _i in range(80):
			demo._process(0.05)
			if demo.get_dev_progress_for_tests() <= 0.001 and not demo.was_dev_expanded_for_tests():
				break
		_runner.assert_true(demo.get_dev_progress_for_tests() <= 0.001, "T13 reset to zero")
		_runner.assert_false(demo.was_dev_expanded_for_tests(), "T13 expansion cleared on reset")
		demo.reset_demo()
		host.queue_free()
	)

	_runner.run_case("power_traffic_demo_does_not_overtake", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var host := Control.new()
		host.size = Vector2(560, 260)
		tree.root.add_child(host)
		var demo := TutorialDemoController.new()
		host.add_child(demo)
		demo.setup_demo(TutorialDefinition.DemoType.POWER_TRAFFIC)
		_runner.assert_true(demo.is_running_for_tests(), "T17 traffic demo running")
		var saw_two := false
		var min_gap := 999.0
		var rear_held := false
		var previous_rear := -1.0
		for _i in range(240):
			demo._process(0.05)
			var distances: Array[float] = demo.get_traffic_distances_for_tests()
			if distances.size() >= 2:
				saw_two = true
				var gap: float = distances[1] - distances[0]
				_runner.assert_true(gap + 0.0001 >= 0.54, "T17 packets keep spacing")
				if gap < min_gap:
					min_gap = gap
				if previous_rear >= 0.0 and gap <= 0.62:
					var rear_step: float = distances[0] - previous_rear
					if rear_step + 0.0001 < 0.20:
						rear_held = true
				previous_rear = distances[0]
			else:
				previous_rear = -1.0
			if saw_two and min_gap < 0.8 and (demo.traffic_was_blocked_for_tests() or rear_held):
				break
		_runner.assert_true(saw_two, "T17 two packets share the wire")
		_runner.assert_true(min_gap < 0.8, "T17 faster packet catches up")
		_runner.assert_true(
			demo.traffic_was_blocked_for_tests() or rear_held,
			"T17 faster packet is held behind",
		)
		demo.reset_demo()
		_runner.assert_eq(demo.get_traffic_packet_count_for_tests(), 0, "T17 packets cleared")
		host.queue_free()
	)


func _make_running_context() -> Dictionary:
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null:
		grid.clear_infrastructure(null)
	var sim = LevelSimulation.new()
	sim.autostart_run = true
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(sim)
	var hud: RunHud = RunHudScene.instantiate() as RunHud
	tree.root.add_child(hud)
	hud.bind_simulation(sim)
	GameState.reset_game_speed()
	return {
		"hud": hud,
		"sim": sim,
		"director": sim.run_director,
	}


func _free_context(ctx: Dictionary) -> void:
	TutorialService.close_active()
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager")
	var sim = ctx.get("sim")
	var hud = ctx.get("hud")
	if grid != null and sim != null:
		grid.clear_infrastructure(sim)
	if hud != null and is_instance_valid(hud):
		hud.queue_free()
	if sim != null and is_instance_valid(sim):
		sim.queue_free()
	GameState.reset_game_speed()
	Engine.time_scale = 1.0
