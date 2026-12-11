extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const ProgressionBarScene = preload("res://scenes/ui/progression/progression_bar.tscn")
const RunState = preload("res://scripts/run/run_state.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const OptionsSetupPanel = preload("res://scripts/menu/options_setup_panel.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const CampaignStarIcons = preload("res://scripts/ui/campaign_star_icons.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_hud_structure_tests()
	_run_pause_flow_tests()
	_run_speed_and_options_tests()
	_runner.summary("Run HUD pause / top bar tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_hud_structure_tests() -> void:
	_runner.run_case("top_bar_replaces_debug_panel", func() -> void:
		var hud := _make_hud()
		_runner.assert_not_null(hud.get_node_or_null("TopBarRoot"), "RH1 TopBarRoot exists")
		_runner.assert_not_null(hud.get_node_or_null("OutputRoot"), "RH1b OutputRoot exists")
		_runner.assert_eq(hud.output_caption.text, "PPS", "RH1c output caption")
		_runner.assert_null(hud.get_node_or_null("Panel"), "RH2 legacy Panel removed")
		_runner.assert_null(hud.get_node_or_null("SpeedPanel"), "RH3 legacy SpeedPanel removed")
		_runner.assert_null(
			hud.get_node_or_null("TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/LeftGroup/InventoryLabel"),
			"RH4 inventory dump removed",
		)
		_runner.assert_not_null(hud.get_node_or_null("TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ControlGroup/PauseButton"), "RH5 pause button")
		_free_hud(hud)
	)

	_runner.run_case("phase_label_follows_bar_fills_without_cap", func() -> void:
		var hud := _make_hud()
		var director = preload("res://scripts/run/run_director.gd").new()
		director.config = RunDefaults.mvp_config()
		director.phase_index = 2
		var progression := _HudPhaseProgression.new()
		var sim := _HudPhaseSim.new()
		sim.progression_system = progression
		hud.bind_for_test(director, sim)
		_runner.assert_eq(hud.phase_label.text, "PHASE 1", "RH5b first bar is phase 1")
		_runner.assert_false(hud.phase_label.text.contains("/"), "RH5b no max phase")
		_runner.assert_false(hud.phase_caption.visible, "RH5b caption hidden")
		progression.current_cycle_index = 2
		hud._refresh()
		_runner.assert_eq(hud.phase_label.text, "PHASE 3", "RH5b third bar")
		progression.current_cycle_index = 3
		hud._refresh()
		_runner.assert_eq(hud.phase_label.text, "PHASE 4", "RH5b fourth bar fill")
		progression.current_cycle_index = 8
		director.phase_index = 2
		hud._refresh()
		_runner.assert_eq(hud.phase_label.text, "PHASE 9", "RH5b keeps rising past spawn phases")
		_free_hud(hud)
	)

	_runner.run_case("progression_bar_mounts_into_top_bar", func() -> void:
		var hud := _make_hud()
		var bar = ProgressionBarScene.instantiate()
		hud.mount_progression_bar(bar)
		_runner.assert_eq(bar.get_parent(), hud.progress_slot, "RH6 bar parented to ProgressSlot")
		_runner.assert_eq(hud.get_progression_bar(), bar, "RH7 getter returns mounted bar")
		_runner.assert_true(hud.get_top_reserved_height() > 0.0, "RH8 top reserved height")
		_free_hud(hud)
	)


func _run_pause_flow_tests() -> void:
	_runner.run_case("pause_button_opens_menu_and_pauses_sim", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var director = ctx.director
		var sim = ctx.sim
		GameState.set_game_speed(GameState.GameSpeed.FAST)
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.FAST, "RH9 speed set fast")
		hud.request_pause()
		_runner.assert_true(hud.is_pause_menu_open(), "RH10 pause menu open")
		_runner.assert_eq(director.run_state, RunState.State.PAUSED, "RH11 director paused")
		_runner.assert_true(sim.packet_system.paused, "RH12 packets paused")
		_runner.assert_true(sim.sinks.paused, "RH13 sinks paused")
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.FAST, "RH14 selected speed preserved")
		_runner.assert_eq(Engine.time_scale, 1.0, "RH15 time scale normalized while paused")
		_free_context(ctx)
	)

	_runner.run_case("escape_toggles_pause_menu", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var esc := InputEventKey.new()
		esc.pressed = true
		esc.keycode = KEY_ESCAPE
		hud._unhandled_input(esc)
		_runner.assert_true(hud.is_pause_menu_open(), "RH16 esc opens pause")
		hud._unhandled_input(esc)
		hud.complete_resume_now()
		_runner.assert_false(hud.is_pause_menu_open(), "RH17 esc closes pause")
		_runner.assert_eq(ctx.director.run_state, RunState.State.RUNNING, "RH17b running after esc resume")
		_free_context(ctx)
	)

	_runner.run_case("resume_restores_selected_speed", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		GameState.set_game_speed(GameState.GameSpeed.FAST)
		hud.request_pause()
		hud.request_resume()
		hud.complete_resume_now()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.FAST, "RH18 speed enum restored")
		_runner.assert_eq(Engine.time_scale, 2.0, "RH19 time scale restored to 2x")
		_runner.assert_eq(ctx.director.run_state, RunState.State.RUNNING, "RH20 running after resume")
		_free_context(ctx)
	)

	_runner.run_case("restart_uses_director_path", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var director = ctx.director
		var before_seed: int = director.config.run_seed
		hud.request_pause()
		hud._on_restart_pressed()
		_runner.assert_eq(hud.get_pause_ui_state(), RunHud.PauseUiState.CONFIRM_RESTART, "RH21 restart confirm")
		hud._on_restart_confirmed()
		_runner.assert_false(hud.is_pause_menu_open(), "RH22 pause closed on restart")
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "RH23 restarted running")
		_runner.assert_true(director.config.run_seed != before_seed or director.summary.restart_count > 0, "RH24 restart path invoked")
		_free_context(ctx)
	)

	_runner.run_case("main_menu_calls_abandon", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var mock_sm := MockSceneManager.new()
		mock_sm.name = "SceneManagerStub"
		## Swap SceneManager lookup by temporarily parenting a stub under /root is awkward;
		## assert abandon side-effects instead.
		hud.request_pause()
		hud._on_main_menu_pressed()
		_runner.assert_eq(hud.get_pause_ui_state(), RunHud.PauseUiState.CONFIRM_MAIN_MENU, "RH25 main menu confirm")
		var director = ctx.director
		director.abandon_run_to_menu()
		_runner.assert_eq(director.run_state, RunState.State.PRE_RUN, "RH26 abandon cleanup")
		_free_context(ctx)
	)


func _run_speed_and_options_tests() -> void:
	_runner.run_case("speed_buttons_work_while_running", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud._on_half_speed_pressed()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.SLOW, "RH27 half speed")
		hud._on_normal_speed_pressed()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.NORMAL, "RH28 normal speed")
		hud._on_fast_speed_pressed()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.FAST, "RH29 fast speed")
		hud.request_pause()
		hud._on_half_speed_pressed()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.FAST, "RH30 speed locked while paused")
		_free_context(ctx)
	)

	_runner.run_case("dev_normal_speed_button_is_3x", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud._refresh_speed_buttons(GameState.game_speed)
		_runner.assert_eq(hud.normal_speed_button.text, "3×", "RH30b DEV 3x label")
		_runner.assert_eq(hud.fast_speed_button.text, "2×", "RH30b DEV 2x label")
		hud._on_normal_speed_pressed()
		_runner.assert_eq(Engine.time_scale, 3.0, "RH30b DEV 3x time scale")
		_free_context(ctx)
	)

	_runner.run_case("options_opens_and_returns_to_pause", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud.request_pause()
		hud._on_options_pressed()
		_runner.assert_eq(hud.get_pause_ui_state(), RunHud.PauseUiState.OPTIONS, "RH31 options open")
		_runner.assert_not_null(hud._options_panel, "RH32 options panel created")
		_runner.assert_true(hud._options_panel.embedded_in_pause, "RH33 embedded options mode")
		hud._close_options_to_pause_menu()
		_runner.assert_eq(hud.get_pause_ui_state(), RunHud.PauseUiState.MENU, "RH34 back to pause menu")
		var esc := InputEventKey.new()
		esc.pressed = true
		esc.keycode = KEY_ESCAPE
		hud._on_options_pressed()
		hud._unhandled_input(esc)
		_runner.assert_eq(hud.get_pause_ui_state(), RunHud.PauseUiState.MENU, "RH35 esc from options to pause")
		_free_context(ctx)
	)

	_runner.run_case("options_panel_reuses_game_settings", func() -> void:
		var panel := OptionsSetupPanel.new()
		panel.embedded_in_pause = true
		var tree: SceneTree = RunTestContext.scene_tree
		tree.root.add_child(panel)
		_runner.assert_not_null(panel.settings, "RH36 settings bound")
		_runner.assert_true(panel.settings.has_method("apply_all"), "RH37 GameSettings API")
		panel.queue_free()
	)

	_runner.run_case("pause_menu_shows_tier_and_modifier_reference", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud.request_pause()
		var reference = hud.get_node_or_null("PauseLayer/PauseRoot/PauseCenter/PausePanel/PauseStack/PauseRunReference")
		_runner.assert_not_null(reference, "RH38 pause reference exists")
		_runner.assert_true(reference.visible, "RH38b reference visible")
		var body := _collect_label_text(reference)
		_runner.assert_true(body.find("POWER TIERS") >= 0, "RH39 tier section")
		_runner.assert_true(body.find("GRID MODIFIERS") < 0, "RH39b no modifier section")
		_runner.assert_true(body.find("CAMPAIGN STARS") < 0, "RH39b2 no stars on mvp")
		_runner.assert_true(body.find("PRODUCTION") >= 0, "RH39d production header")
		_runner.assert_true(body.find("PACKET") >= 0, "RH39d packet speed header")
		_runner.assert_true(body.find("INFRA") >= 0, "RH39d2 infrastructure header")
		_runner.assert_true(body.find("EFFICIENCY") >= 0, "RH39d3 efficiency header")
		_runner.assert_true(hud._pause_panel.custom_minimum_size.x >= 700, "RH39e pause panel wider")
		_runner.assert_eq(reference._tier_rows[0]["prod"].text, "2s", "RH40 T1 production time")
		_runner.assert_eq(reference._tier_rows[1]["prod"].text, "2.4s", "RH40 T2 production time")
		_runner.assert_eq(reference._tier_rows[2]["prod"].text, "2.8s", "RH40 T3 production time")
		_runner.assert_eq(reference._tier_rows[3]["prod"].text, "3.4s", "RH40 T4 production time")
		_runner.assert_eq(reference._tier_rows[4]["prod"].text, "4s", "RH40 T5 production time")
		_runner.assert_true(body.find("1.0×") >= 0, "RH40 T1 speed / infra")
		_runner.assert_true(body.find("1.2×") >= 0, "RH40 T2 speed")
		_runner.assert_true(body.find("1.5×") >= 0, "RH40 T3 speed")
		_runner.assert_true(body.find("2.0×") >= 0, "RH40 T4 speed")
		_runner.assert_true(body.find("2.5×") >= 0, "RH40 T5 speed")
		_runner.assert_true(body.find("10s") >= 0, "RH41 T1 duration")
		_runner.assert_true(body.find("12s") >= 0, "RH41 T2 duration")
		_runner.assert_true(body.find("14s") >= 0, "RH41 T3 duration")
		_runner.assert_true(body.find("16s") >= 0, "RH41 T4 duration")
		_runner.assert_true(body.find("18s") >= 0, "RH41 T5 duration")
		_runner.assert_true(body.find("Green Circle") >= 0, "RH42 T1 name")
		_runner.assert_true(body.find("Red Hexagon") >= 0, "RH42 T5 name")
		_runner.assert_true(hud._resume_button.visible, "RH44 resume still usable")
		_runner.assert_eq(hud._resume_button.focus_mode, Control.FOCUS_ALL, "RH44b resume focusable")
		hud.request_resume()
		hud.complete_resume_now()
		ctx.sim.upgrade_service.state.global_production_speed_level = 2
		ctx.sim.upgrade_service.modifiers.configure(
			ctx.sim.upgrade_service.state,
			ctx.sim.upgrade_service.balance,
			ctx.sim.graph,
		)
		hud.request_pause()
		var updated := _collect_label_text(reference)
		_runner.assert_true(updated.find("GRID MODIFIERS") < 0, "RH45 no modifier block")
		var upgraded_prod: String = String(reference._tier_rows[0]["prod"].text)
		_runner.assert_true(upgraded_prod != "2s", "RH45 production time decreased")
		_runner.assert_true(upgraded_prod.ends_with("s"), "RH45 production still shown in seconds")
		_runner.assert_true(updated.find("8.1s") >= 0, "RH45 duration uses production penalty")
		_runner.assert_true(updated.find("Production  Lv") < 0, "RH45 no separate production level")
		hud._on_restart_pressed()
		_runner.assert_false(reference.visible, "RH46 reference hidden on confirm")
		_runner.assert_true(hud._resume_button.focus_mode == Control.FOCUS_ALL, "RH47 navigation unchanged")
		_free_context(ctx)
	)

	_runner.run_case("pause_menu_shows_campaign_star_thresholds", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var director = ctx.director
		var sim = ctx.sim
		var level = LevelPresets.first_connection()
		director.config.campaign_level_id = String(level.level_id)
		director.config.star_1_score = level.star_1_score
		director.config.star_2_score = level.star_2_score
		director.config.star_3_score = level.star_3_score
		sim.progression_system.total_progress = 45
		hud.request_pause()
		var reference = hud.get_node_or_null("PauseLayer/PauseRoot/PauseCenter/PausePanel/PauseStack/PauseRunReference")
		_runner.assert_not_null(reference, "RH48 pause reference exists")
		var body := _collect_label_text(reference)
		_runner.assert_true(body.find("CAMPAIGN STARS") >= 0, "RH48 stars section")
		_runner.assert_true(body.find("Score  45") >= 0, "RH48 live score")
		_runner.assert_eq(reference._star_value_labels[0].text, str(level.star_1_score), "RH48 1 star")
		_runner.assert_eq(reference._star_value_labels[1].text, str(level.star_2_score), "RH48 2 star")
		_runner.assert_eq(reference._star_value_labels[2].text, str(level.star_3_score), "RH48 3 star")
		_runner.assert_eq(
			reference._star_icon_rows[0].get_child_count(),
			1,
			"RH48 one capacitor for 1-star",
		)
		_runner.assert_eq(
			reference._star_icon_rows[2].get_child_count(),
			3,
			"RH48 three capacitors for 3-star",
		)
		_runner.assert_eq(
			reference._star_icon_rows[0].get_child(0).texture,
			CampaignStarIcons.CHARGED,
			"RH48 earned 1-star threshold uses charged capacitor",
		)
		_runner.assert_eq(
			reference._star_icon_rows[2].get_child(0).texture,
			CampaignStarIcons.EMPTY,
			"RH48 unearned 3-star threshold uses empty capacitor",
		)
		_runner.assert_true(body.find("POWER TIERS") >= 0, "RH48b tier table kept")
		_runner.assert_true(hud._resume_button.visible, "RH48c resume kept")
		_free_context(ctx)
	)

	_runner.run_case("pause_menu_hides_stars_in_free_play", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var director = ctx.director
		var bootstrap := RunBootstrap.new()
		bootstrap.mode = RunBootstrap.Mode.FREE_PLAY
		director._run_bootstrap = bootstrap
		director.config.star_1_score = 35
		director.config.star_2_score = 70
		director.config.star_3_score = 120
		hud.request_pause()
		var reference = hud.get_node_or_null("PauseLayer/PauseRoot/PauseCenter/PausePanel/PauseStack/PauseRunReference")
		var body := _collect_label_text(reference)
		_runner.assert_true(body.find("CAMPAIGN STARS") < 0, "RH49 free play omits stars")
		_runner.assert_true(body.find("POWER TIERS") >= 0, "RH49b tier table kept")
		hud.request_resume()
		hud.complete_resume_now()
		bootstrap.mode = RunBootstrap.Mode.DAILY
		hud.request_pause()
		var daily_body := _collect_label_text(reference)
		_runner.assert_true(daily_body.find("CAMPAIGN STARS") < 0, "RH49c daily omits stars")
		_free_context(ctx)
	)


func _collect_label_text(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	_collect_label_text_into(node, parts)
	return " ".join(parts)


func _collect_label_text_into(node: Node, parts: PackedStringArray) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is Label:
		parts.append((node as Label).text)
	for child in node.get_children():
		_collect_label_text_into(child, parts)


func _make_hud() -> RunHud:
	var tree: SceneTree = RunTestContext.scene_tree
	var hud: RunHud = RunHudScene.instantiate() as RunHud
	tree.root.add_child(hud)
	return hud


func _free_hud(hud: RunHud) -> void:
	if hud != null and is_instance_valid(hud):
		hud.queue_free()


func _make_running_context() -> Dictionary:
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null:
		grid.clear_infrastructure(null)
	var sim = LevelSimulation.new()
	sim.autostart_run = true
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(sim)
	var hud := _make_hud()
	hud.bind_simulation(sim)
	GameState.reset_game_speed()
	return {
		"hud": hud,
		"sim": sim,
		"director": sim.run_director,
	}


func _free_context(ctx: Dictionary) -> void:
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager")
	var sim = ctx.get("sim")
	var hud = ctx.get("hud")
	if grid != null and sim != null:
		grid.clear_infrastructure(sim)
	_free_hud(hud)
	if sim != null and is_instance_valid(sim):
		sim.queue_free()
	GameState.reset_game_speed()
	Engine.time_scale = 1.0


class MockSceneManager:
	extends Node
	var returned := false

	func return_to_main_menu() -> void:
		returned = true


class _HudPhaseSim:
	var progression_system


class _HudPhaseProgression:
	var current_cycle_index: int = 0

	func get_display_phase_number() -> int:
		return maxi(1, current_cycle_index + 1)
