extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const RunState = preload("res://scripts/run/run_state.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")

const CAPACITOR_CHARGED := preload("res://assets/icon/endingicon/powergrid_capacitor_charged.png")
const CAPACITOR_EMPTY := preload("res://assets/icon/endingicon/powergrid_capacitor_empty.png")
const POWER_FAILURE_ICON := preload("res://assets/icon/endingicon/powerfailure.png")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_structure_tests()
	_run_loss_flow_tests()
	_run_rating_polish_tests()
	_runner.summary("Run HUD loss screen tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_structure_tests() -> void:
	_runner.run_case("loss_overlay_structure", func() -> void:
		var hud := _make_hud()
		_runner.assert_not_null(hud.get_node_or_null("LossOverlay"), "RL1 overlay exists")
		_runner.assert_not_null(hud.loss_failure_icon, "RL2 failure icon")
		_runner.assert_eq(hud.loss_failure_icon.texture, POWER_FAILURE_ICON, "RL3 failure icon asset")
		_runner.assert_eq(hud.loss_title_label.text, "POWER FAILURE", "RL4 title")
		_runner.assert_not_null(hud.get_node_or_null("LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow"), "RL5 stats row")
		_runner.assert_null(hud.get_node_or_null("LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow/ScoreColumn/FailuresCaption"), "RL5b no failures stat")
		_runner.assert_true(hud.loss_failure_icon.custom_minimum_size.y >= 56.0, "RL5c failure icon sized")
		_runner.assert_true(hud.loss_capacitor_slots[0].custom_minimum_size.y >= 100.0, "RL5d large capacitors")
		_runner.assert_not_null(hud.loss_rating_progress_label, "RL5e progress label")
		_runner.assert_null(hud.get_node_or_null("LossPanel"), "RL6 legacy panel removed")
		_free_hud(hud)
	)


func _run_loss_flow_tests() -> void:
	_runner.run_case("campaign_loss_shows_capacitors_and_restart", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		hud._on_loss({
			"campaign_score": 12,
			"campaign_stars": 2,
			"sink_failures": 5,
			"elapsed_time": 198.0,
		})
		_runner.assert_true(hud.loss_overlay.visible, "RL7 overlay visible")
		_runner.assert_true(hud.loss_rating_section.visible, "RL8 rating section visible")
		_runner.assert_eq(hud.loss_grid_rating_label.text, "GRID RATING", "RL8b grid rating label")
		_runner.assert_eq(hud.loss_capacitor_slots[0].texture, CAPACITOR_CHARGED, "RL9 slot 0 charged")
		_runner.assert_eq(hud.loss_capacitor_slots[1].texture, CAPACITOR_CHARGED, "RL10 slot 1 charged")
		_runner.assert_eq(hud.loss_capacitor_slots[2].texture, CAPACITOR_EMPTY, "RL11 slot 2 empty")
		_runner.assert_eq(hud.loss_score_value.text, "12", "RL12 score")
		_runner.assert_eq(hud.loss_time_value.text, "03:18", "RL13 elapsed time")
		_runner.assert_true(hud.retry_button.visible, "RL15 restart visible")
		_runner.assert_eq(hud.retry_button.text, "Restart Level", "RL16 restart label")
		_runner.assert_eq(hud.free_play_map_button.text, "Level Select", "RL17 level select")
		_runner.assert_false(hud.next_level_button.visible, "RL18 no next level on failure")
		_free_context(ctx)
	)

	_runner.run_case("free_play_loss_shows_stats_and_play_again", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		_set_director_mode(ctx.director, RunBootstrap.Mode.FREE_PLAY)
		hud._on_loss({
			"free_play_score": 8420,
			"free_play_best_score": 10750,
			"free_play_is_new_best": false,
			"sink_failures": 5,
			"elapsed_time": 95.0,
		})
		_runner.assert_false(hud.loss_rating_section.visible, "RL19 no campaign rating")
		_runner.assert_eq(hud.loss_score_value.text, "8,420", "RL20 formatted score")
		_runner.assert_eq(hud.loss_best_value.text, "10,750", "RL21 formatted best")
		_runner.assert_eq(hud.loss_time_value.text, "01:35", "RL22 time")
		_runner.assert_eq(hud.retry_button.text, "Play Again", "RL23 play again label")
		_runner.assert_eq(hud.free_play_map_button.text, "Map Selection", "RL24 map select")
		_free_context(ctx)
	)

	_runner.run_case("new_best_indicator_only_when_flagged", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		_set_director_mode(ctx.director, RunBootstrap.Mode.FREE_PLAY)
		hud._on_loss({
			"free_play_score": 100,
			"free_play_best_score": 100,
			"free_play_is_new_best": true,
			"sink_failures": 5,
			"elapsed_time": 10.0,
		})
		_runner.assert_true(hud.loss_new_best_label.visible, "RL25 new best shown")
		_runner.assert_eq(hud.loss_new_best_label.get_parent().name, "BestColumn", "RL25b new best under best")
		_free_context(ctx)
	)

	_runner.run_case("retry_uses_director_restart", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		_set_director_mode(ctx.director, RunBootstrap.Mode.FREE_PLAY)
		hud._on_loss({"free_play_score": 10, "free_play_best_score": 0, "elapsed_time": 1.0, "sink_failures": 5})
		var before_seed: int = ctx.director.config.run_seed
		hud._on_restart_confirmed()
		_runner.assert_false(hud.loss_overlay.visible, "RL26 overlay hidden on retry")
		_runner.assert_eq(ctx.director.run_state, RunState.State.RUNNING, "RL27 restarted")
		_runner.assert_true(
			ctx.director.config.run_seed != before_seed or ctx.director.summary.restart_count > 0,
			"RL28 restart invoked",
		)
		_free_context(ctx)
	)

	_runner.run_case("campaign_level_select_sets_pending_screen", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		var scene_manager = RunTestContext.scene_tree.root.get_node_or_null("SceneManager")
		if scene_manager == null:
			scene_manager = load("res://autoloader/SceneManager.gd").new()
			scene_manager.name = "SceneManager"
			RunTestContext.scene_tree.root.add_child(scene_manager)
		hud._on_loss({"campaign_score": 0, "campaign_stars": 0, "sink_failures": 5, "elapsed_time": 1.0})
		hud._on_free_play_map_pressed()
		_runner.assert_eq(scene_manager.pending_menu_screen, &"level_select", "RL29 level select pending")
		if scene_manager.get_parent() == RunTestContext.scene_tree.root and scene_manager.get_script() != null:
			scene_manager.queue_free()
		_free_context(ctx)
	)


func _run_rating_polish_tests() -> void:
	_test_rating_progress_message(0, "Next rating at 35")
	_test_rating_progress_message(1, "Next rating at 70")
	_test_rating_progress_message(2, "Next rating at 120")
	_test_rating_progress_message(3, "Maximum rating")

	_runner.run_case("unachieved_capacitors_are_dimmed", func() -> void:
		var ctx := _make_running_context()
		_ensure_test_star_thresholds(ctx)
		var hud: RunHud = ctx.hud
		hud._on_loss({"campaign_score": 10, "campaign_stars": 1, "elapsed_time": 30.0})
		_runner.assert_eq(hud.loss_capacitor_slots[0].modulate.a, 1.0, "RL30 earned slot full opacity")
		_runner.assert_true(hud.loss_capacitor_slots[1].modulate.a < 0.7, "RL30b unearned slot dimmed")
		_free_context(ctx)
	)

	_runner.run_case("long_level_name_remains_visible", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		ctx.director.config.campaign_level_id = &"uneven_shores"
		hud._on_loss({"campaign_score": 50, "campaign_stars": 1, "elapsed_time": 20.0})
		_runner.assert_false(hud.loss_context_label.text.is_empty(), "RL35 level subtitle set")
		_runner.assert_true(hud.loss_context_label.visible, "RL35b subtitle visible")
		_free_context(ctx)
	)

	_runner.run_case("large_next_threshold_formats_with_commas", func() -> void:
		var ctx := _make_running_context()
		var hud: RunHud = ctx.hud
		ctx.director.config.star_1_score = 1400
		ctx.director.config.star_2_score = 2800
		ctx.director.config.star_3_score = 4500
		hud._on_loss({"campaign_score": 1500, "campaign_stars": 1, "elapsed_time": 20.0})
		_runner.assert_eq(hud.loss_rating_progress_label.text, "Next rating at 2,800", "RL36 comma formatted next threshold")
		_free_context(ctx)
	)


func _test_rating_progress_message(star_count: int, expected_text: String) -> void:
	_runner.run_case("rating_progress_%d_stars" % star_count, func() -> void:
		var ctx := _make_running_context()
		_ensure_test_star_thresholds(ctx)
		var hud: RunHud = ctx.hud
		hud._on_loss({
			"campaign_score": 10,
			"campaign_stars": star_count,
			"elapsed_time": 60.0,
		})
		_runner.assert_eq(hud.loss_rating_progress_label.text, expected_text, "RL31 progress stars=%d" % star_count)
		for index in range(3):
			var slot: TextureRect = hud.loss_capacitor_slots[index]
			var expected := CAPACITOR_CHARGED if star_count >= index + 1 else CAPACITOR_EMPTY
			_runner.assert_eq(slot.texture, expected, "RL31 icon stars=%d tier=%d" % [star_count, index + 1])
		_free_context(ctx)
	)


func _ensure_test_star_thresholds(ctx: Dictionary) -> void:
	var director = ctx.get("director")
	if director == null or director.config == null:
		return
	director.config.star_1_score = 35
	director.config.star_2_score = 70
	director.config.star_3_score = 120


func _set_director_mode(director, mode: int) -> void:
	if director == null:
		return
	if director._run_bootstrap == null:
		director._run_bootstrap = RunBootstrap.new()
	director._run_bootstrap.mode = mode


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
