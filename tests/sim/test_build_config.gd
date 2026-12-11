extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const BuildConfigScript = preload("res://scripts/build/build_config.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const SceneManagerScript = preload("res://autoloader/SceneManager.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_detection_tests()
	_run_dev_tests()
	_run_demo_tests()
	_run_release_tests()
	_run_save_safety_tests()
	_run_speed_tests()
	_runner.summary("Build config tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_detection_tests() -> void:
	_runner.run_case("editor_feature_detects_as_dev", func() -> void:
		BuildConfigScript.clear_override_for_tests()
		_runner.assert_eq(BuildConfigScript.detect_type(), BuildConfigScript.Type.DEV, "BC1 editor is DEV")
		_runner.assert_true(BuildConfigScript.is_dev(), "BC1 is_dev")
		_runner.assert_eq(BuildConfigScript.DEMO_LEVELS, [1, 7, 14], "BC1 demo whitelist")
		_runner.assert_eq(BuildConfigScript.chapter_capacitor_requirement(2), 3, "BC1 ch2")
		_runner.assert_eq(BuildConfigScript.chapter_capacitor_requirement(3), 6, "BC1 ch3")
		_runner.assert_eq(BuildConfigScript.chapter_capacitor_requirement(4), 12, "BC1 ch4")
		_runner.assert_eq(BuildConfigScript.chapter_capacitor_requirement(5), 24, "BC1 ch5")
	)


func _run_dev_tests() -> void:
	_runner.run_case("dev_unlocks_campaign_without_save_writes", func() -> void:
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.DEV)
		var manager := SceneManagerScript.new()
		_runner.assert_true(manager.is_level_unlocked(&"first_connection"), "BC2 L1")
		_runner.assert_true(manager.is_level_unlocked(&"colour_cycle"), "BC2 L7")
		_runner.assert_true(manager.is_level_unlocked(&"concentric_moats"), "BC2 L14")
		_runner.assert_true(manager.is_level_unlocked(&"river_labyrinth"), "BC2 L15")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(5), "BC2 ch5 unlocked at 0")
		_runner.assert_eq(manager.get_total_capacitors(), 0, "BC2 no capacitors stored")
		_runner.assert_eq(manager.level_best_stars.size(), 0, "BC2 stars dict empty")
		_runner.assert_eq(manager.unlocked_levels.size(), 0, "BC2 unlock dict empty")
		_runner.assert_eq(LevelSelectLogic.get_playable_levels().size(), 15, "BC2 all levels listed")
		manager.free()
	)


func _run_demo_tests() -> void:
	_runner.run_case("demo_whitelist_hides_other_levels", func() -> void:
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.DEMO)
		var manager := SceneManagerScript.new()
		_runner.assert_true(manager.is_level_unlocked(&"first_connection"), "BC3 L1 available")
		_runner.assert_true(manager.is_level_unlocked(&"colour_cycle"), "BC3 L7 available")
		_runner.assert_true(manager.is_level_unlocked(&"concentric_moats"), "BC3 L14 available")
		_runner.assert_false(manager.is_level_unlocked(&"separate_supplies"), "BC3 L2 hidden")
		_runner.assert_false(manager.is_level_unlocked(&"three_regions"), "BC3 L6 hidden")
		_runner.assert_false(manager.is_level_unlocked(&"four_districts"), "BC3 L8 hidden")
		_runner.assert_false(manager.is_level_unlocked(&"twin_rivers"), "BC3 L13 hidden")
		_runner.assert_false(manager.is_level_unlocked(&"river_labyrinth"), "BC3 L15 hidden")
		var playable := LevelSelectLogic.get_playable_levels()
		_runner.assert_eq(playable.size(), 3, "BC3 three selectable levels")
		_runner.assert_eq(playable[0].level_number, 1, "BC3 first")
		_runner.assert_eq(playable[1].level_number, 7, "BC3 seventh")
		_runner.assert_eq(playable[2].level_number, 14, "BC3 fourteenth")
		var next = LevelSelectLogic.get_next_playable_level(&"first_connection")
		_runner.assert_not_null(next, "BC3 next from L1")
		_runner.assert_eq(next.level_number, 7, "BC3 next is L7 not L2")
		_runner.assert_eq(LevelSelectLogic.chapter_capacitor_requirement(2), 3, "BC3 ch2 thresh")
		_runner.assert_eq(LevelSelectLogic.chapter_capacitor_requirement(3), 6, "BC3 ch3 thresh")
		_runner.assert_eq(LevelSelectLogic.chapter_capacitor_requirement(4), 12, "BC3 ch4 thresh")
		_runner.assert_eq(LevelSelectLogic.chapter_capacitor_requirement(5), 24, "BC3 ch5 thresh")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(3, 0), "BC3 ch3 still needs 6")
		_runner.assert_eq(manager.unlocked_levels.size(), 0, "BC3 no lock flags saved")
		manager.free()
	)


func _run_release_tests() -> void:
	_runner.run_case("release_uses_capacitor_thresholds", func() -> void:
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.RELEASE)
		var manager := SceneManagerScript.new()
		_runner.assert_true(manager.is_level_unlocked(&"first_connection"), "BC4 L1 open")
		_runner.assert_true(manager.is_level_unlocked(&"separate_supplies"), "BC4 L2 chapter 1")
		_runner.assert_false(manager.is_level_unlocked(&"two_banks"), "BC4 L4 needs 3 capacitors")
		_runner.assert_false(manager.is_level_unlocked(&"colour_cycle"), "BC4 L7 locked")
		_runner.assert_false(manager.is_level_unlocked(&"river_labyrinth"), "BC4 L15 locked")
		_runner.assert_eq(LevelSelectLogic.get_playable_levels().size(), 15, "BC4 all listed")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(2, 2), "BC4 ch2 needs 3")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(2, 3), "BC4 ch2 at 3")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(3, 5), "BC4 ch3 needs 6")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(3, 6), "BC4 ch3 at 6")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(4, 11), "BC4 ch4 needs 12")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(4, 12), "BC4 ch4 at 12")
		_runner.assert_false(LevelSelectLogic.is_chapter_unlocked(5, 23), "BC4 ch5 needs 24")
		_runner.assert_true(LevelSelectLogic.is_chapter_unlocked(5, 24), "BC4 ch5 at 24")
		manager.record_campaign_level_result(&"first_connection", 100, 3)
		_runner.assert_eq(manager.get_total_capacitors(), 3, "BC4 earned 3")
		_runner.assert_true(manager.is_level_unlocked(&"two_banks"), "BC4 L4 unlocks at 3")
		_runner.assert_false(manager.is_level_unlocked(&"colour_cycle"), "BC4 L7 still locked at 3")
		manager.free()
	)


func _run_save_safety_tests() -> void:
	_runner.run_case("dev_then_release_keeps_real_progression", func() -> void:
		var manager := SceneManagerScript.new()
		manager.record_campaign_level_result(&"first_connection", 40, 2)
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.DEV)
		_runner.assert_true(manager.is_level_unlocked(&"river_labyrinth"), "BC5 DEV opens L15")
		_runner.assert_eq(manager.get_level_best_stars(&"river_labyrinth"), 0, "BC5 L15 not starred")
		_runner.assert_eq(manager.get_level_display_stars(&"river_labyrinth"), 0, "BC5 display not faked")
		_runner.assert_eq(manager.get_level_best_stars(&"first_connection"), 2, "BC5 real stars kept")
		_runner.assert_eq(manager.unlocked_levels.size(), 0, "BC5 no unlock writes")
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.RELEASE)
		_runner.assert_true(manager.is_level_unlocked(&"first_connection"), "BC5 RELEASE L1")
		_runner.assert_false(manager.is_level_unlocked(&"two_banks"), "BC5 RELEASE L4 still locked")
		_runner.assert_false(manager.is_level_unlocked(&"river_labyrinth"), "BC5 RELEASE L15 locked")
		_runner.assert_eq(manager.get_total_capacitors(), 2, "BC5 capacitors unchanged")
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.DEMO)
		_runner.assert_true(manager.is_level_unlocked(&"colour_cycle"), "BC5 DEMO L7 open")
		_runner.assert_false(manager.is_level_unlocked(&"separate_supplies"), "BC5 DEMO L2 not saved-locked")
		_runner.assert_eq(manager.has_level_record(&"separate_supplies"), false, "BC5 L2 record absent")
		manager.free()
	)

	_runner.run_case("campaign_progress_persists_bests_and_release_unlocks", func() -> void:
		var CampaignProgressSaveData = load("res://scripts/run/campaign_progress_save_data.gd")
		CampaignProgressSaveData.use_test_path()
		CampaignProgressSaveData.reset_for_tests()
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.RELEASE)
		var writer := SceneManagerScript.new()
		writer.record_campaign_level_result(&"first_connection", 80, 3)
		writer.record_campaign_level_result(&"separate_supplies", 20, 1)
		writer.free()
		var reloaded := SceneManagerScript.new()
		reloaded.load_campaign_progress()
		_runner.assert_eq(reloaded.get_level_best_stars(&"first_connection"), 3, "BC5b reload stars")
		_runner.assert_eq(reloaded.get_level_best_score(&"first_connection"), 80, "BC5b reload score")
		_runner.assert_eq(reloaded.get_total_capacitors(), 4, "BC5b capacitors from bests")
		_runner.assert_true(reloaded.is_level_unlocked(&"two_banks"), "BC5b chapter 2 from saved stars")
		_runner.assert_false(reloaded.is_level_unlocked(&"colour_cycle"), "BC5b chapter 3 still locked")
		reloaded.record_campaign_level_result(&"first_connection", 10, 1)
		_runner.assert_eq(reloaded.get_level_best_stars(&"first_connection"), 3, "BC5b worse stars kept")
		_runner.assert_eq(reloaded.get_level_best_score(&"first_connection"), 80, "BC5b worse score kept")
		var after_worse := SceneManagerScript.new()
		after_worse.load_campaign_progress()
		_runner.assert_eq(after_worse.get_level_best_stars(&"first_connection"), 3, "BC5b disk keeps best stars")
		_runner.assert_eq(after_worse.get_level_best_score(&"first_connection"), 80, "BC5b disk keeps best score")
		after_worse.free()
		reloaded.free()
		CampaignProgressSaveData.reset_for_tests()
		BuildConfigScript.clear_override_for_tests()
	)


func _run_speed_tests() -> void:
	_runner.run_case("dev_speed_controls_are_pause_2x_3x", func() -> void:
		BuildConfigScript.override_type_for_tests(BuildConfigScript.Type.DEV)
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud._refresh_speed_buttons(GameState.game_speed)
		_runner.assert_false(hud.half_speed_button.visible, "BC6 0.5x hidden")
		_runner.assert_eq(hud.pause_button.text, "||", "BC6 pause control")
		_runner.assert_eq(hud.normal_speed_button.text, "3×", "BC6 3x label")
		_runner.assert_eq(hud.fast_speed_button.text, "2×", "BC6 2x label")
		hud._on_normal_speed_pressed()
		_runner.assert_eq(GameState.game_speed, GameState.GameSpeed.NORMAL, "BC6 3x enum")
		_runner.assert_eq(Engine.time_scale, 3.0, "BC6 3x time scale")
		hud._on_fast_speed_pressed()
		_runner.assert_eq(Engine.time_scale, 2.0, "BC6 2x time scale")
		_free_context(ctx)
	)

	_runner.run_case("demo_and_release_speed_controls_are_pause_1x_2x", func() -> void:
		for build_type in [BuildConfigScript.Type.DEMO, BuildConfigScript.Type.RELEASE]:
			BuildConfigScript.override_type_for_tests(build_type)
			var ctx := _make_running_context()
			var hud: RunHud = ctx.hud
			hud._refresh_speed_buttons(GameState.game_speed)
			_runner.assert_eq(hud.normal_speed_button.text, "1×", "BC7 1x label")
			_runner.assert_eq(hud.fast_speed_button.text, "2×", "BC7 2x label")
			hud._on_normal_speed_pressed()
			_runner.assert_eq(Engine.time_scale, 1.0, "BC7 1x time scale")
			hud._on_fast_speed_pressed()
			_runner.assert_eq(Engine.time_scale, 2.0, "BC7 2x time scale")
			_free_context(ctx)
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
