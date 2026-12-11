extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const CampaignAutosaveStore = preload("res://scripts/run/campaign_autosave_store.gd")
const CampaignRunSnapshot = preload("res://scripts/run/campaign_run_snapshot.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelSelectLogic = preload("res://scripts/menu/level_select_logic.gd")
const LevelCarouselScript = preload("res://scripts/menu/level_select/level_carousel.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	CampaignAutosaveStore.use_test_path()
	CampaignAutosaveStore.reset_for_tests()
	_run_store_and_lifecycle_tests()
	_run_carousel_tests()
	CampaignAutosaveStore.reset_for_tests()
	_runner.summary("Campaign autosave tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_store_and_lifecycle_tests() -> void:
	_runner.run_case("phase_autosave_once", func() -> void:
		var ctx := _make_campaign_director()
		var director = ctx.director
		CampaignAutosaveStore.reset_debug_counters()
		director.phase_elapsed = 999.0
		director._try_advance_phase()
		_runner.assert_eq(CampaignAutosaveStore.debug_save_count, 1, "A one autosave")
		_runner.assert_eq(CampaignAutosaveStore.get_saved_phase(), 1, "A saved phase 1")
		director.phase_elapsed = 0.0
		director._try_advance_phase()
		_runner.assert_eq(CampaignAutosaveStore.debug_save_count, 1, "A no extra save without commit")
		_teardown_director(ctx)
	)

	_runner.run_case("quit_save_active_run", func() -> void:
		var ctx := _make_campaign_director()
		var director = ctx.director
		CampaignAutosaveStore.reset_debug_counters()
		_runner.assert_true(director.save_campaign_autosave_on_quit(), "B quit save ok")
		_runner.assert_eq(CampaignAutosaveStore.debug_save_count, 1, "B quit save counted")
		_runner.assert_true(CampaignAutosaveStore.has_active_run(), "B save exists")
		_teardown_director(ctx)
	)

	_runner.run_case("loss_clears_autosave", func() -> void:
		var ctx := _make_campaign_director()
		var director = ctx.director
		director.save_campaign_autosave("seed")
		_runner.assert_true(CampaignAutosaveStore.has_active_run(), "C save before loss")
		director._trigger_loss()
		_runner.assert_false(CampaignAutosaveStore.has_active_run(), "C loss deletes save")
		_teardown_director(ctx)
	)

	_runner.run_case("win_clears_autosave_and_records_progress", func() -> void:
		var ctx := _make_campaign_director()
		var director = ctx.director
		director.save_campaign_autosave("seed")
		if director._sim != null and director._sim.progression_system != null:
			director._sim.progression_system.total_progress = 80
			director._sim.progression_system.campaign_stars_earned = 2
		var scene_manager = _scene_manager()
		var before_stars: int = 0
		if scene_manager != null:
			before_stars = int(scene_manager.get_level_best_stars(&"first_connection"))
		director._trigger_win()
		_runner.assert_false(CampaignAutosaveStore.has_active_run(), "D win deletes save")
		if scene_manager != null:
			_runner.assert_true(
				int(scene_manager.get_level_best_stars(&"first_connection")) >= before_stars,
				"D permanent stars updated",
			)
		_teardown_director(ctx)
	)

	_runner.run_case("graph_snapshot_roundtrip", func() -> void:
		var graph = GridGraph.new()
		var gen = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		graph.add_edge(gen.node_id, sink.node_id, [
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		])
		var captured: Dictionary = CampaignRunSnapshot._capture_graph(graph)
		var restored = GridGraph.new()
		restored.restore_from_snapshot(captured)
		_runner.assert_eq(restored.get_all_node_ids().size(), 2, "graph nodes restored")
		_runner.assert_eq(restored.get_all_edge_ids().size(), 1, "graph edges restored")
		_runner.assert_eq(restored.get_next_node_id(), graph.get_next_node_id(), "next node id")
	)

	_runner.run_case("resume_restores_saved_phase", func() -> void:
		var ctx := _make_campaign_director()
		var director = ctx.director
		director.phase_elapsed = 999.0
		director._try_advance_phase()
		_runner.assert_eq(director.phase_index, 1, "H advanced to phase 1")
		var snapshot: Dictionary = CampaignAutosaveStore.load_snapshot()
		_runner.assert_false(snapshot.is_empty(), "H snapshot present")
		director.phase_index = 0
		_runner.assert_true(
			director.resume_from_snapshot(director._run_bootstrap, snapshot),
			"H resume loads snapshot",
		)
		_runner.assert_eq(director.phase_index, 1, "H resumed phase")
		_teardown_director(ctx)
	)

	_runner.run_case("corrupt_save_falls_back", func() -> void:
		CampaignAutosaveStore.reset_for_tests()
		var file := FileAccess.open(CampaignAutosaveStore.save_path, FileAccess.WRITE)
		file.store_string("{not-json")
		file.close()
		CampaignAutosaveStore.invalidate_cache()
		var meta: Dictionary = CampaignAutosaveStore.get_metadata()
		_runner.assert_false(bool(meta.get("has_active_run", true)), "N no resumable save")
		_runner.assert_true(CampaignAutosaveStore.debug_corrupt_count >= 1, "N corrupt logged")
		CampaignAutosaveStore.reset_debug_counters()
		var meta2: Dictionary = CampaignAutosaveStore.get_metadata()
		_runner.assert_false(bool(meta2.get("has_active_run", true)), "N cached fallback")
		_runner.assert_eq(CampaignAutosaveStore.debug_file_read_count, 0, "N no reread corrupt file")
	)


func _run_carousel_tests() -> void:
	_runner.run_case("saved_level_becomes_front_card", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		_runner.assert_true(levels.size() > 3, "E enough levels")
		var saved_level = levels[3]
		_write_meta_snapshot(String(saved_level.level_id), 2)
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		var carousel = _make_carousel()
		_runner.assert_eq(carousel.get_selected_level_id(), saved_level.level_id, "E front is saved level")
		carousel.queue_free()
	)

	_runner.run_case("no_save_keeps_default_selection", func() -> void:
		CampaignAutosaveStore.reset_for_tests()
		LevelSelectLogic.set_last_selected_level_id(&"first_connection")
		var carousel = _make_carousel()
		_runner.assert_eq(carousel.get_selected_level_id(), &"first_connection", "F default front")
		carousel.queue_free()
	)

	_runner.run_case("saved_card_indicator", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		var saved_level = levels[2]
		_write_meta_snapshot(String(saved_level.level_id), 2)
		var carousel = _make_carousel()
		_runner.assert_true(
			carousel._center_card.get_saved_run_text().find("SAVED RUN") >= 0,
			"G center shows saved run",
		)
		_runner.assert_eq(carousel._left_card.get_saved_run_text(), "", "G left not saved")
		_runner.assert_eq(carousel._right_card.get_saved_run_text(), "", "G right not saved")
		carousel.queue_free()
	)

	_runner.run_case("resume_button_loads_saved_run", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		var saved_level = levels[1]
		_write_meta_snapshot(String(saved_level.level_id), 1)
		var carousel = _make_carousel()
		_runner.assert_eq(carousel.get_play_button_text(), "Resume", "H Resume label")
		var resumed: Array = []
		var launched: Array = []
		carousel.level_resume_requested.connect(func(level) -> void: resumed.append(level))
		carousel.level_launch_requested.connect(func(level) -> void: launched.append(level))
		carousel.launch_selected_level()
		_runner.assert_eq(resumed.size(), 1, "H resume emitted")
		_runner.assert_eq(launched.size(), 0, "H no fresh launch")
		_runner.assert_false(carousel.is_overwrite_warning_visible(), "L no warning on resume")
		carousel.queue_free()
	)

	_runner.run_case("other_level_play_warns", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		_write_meta_snapshot(String(levels[3].level_id), 2)
		var carousel = _make_carousel()
		carousel.select_level_index(0)
		_runner.assert_eq(carousel.get_play_button_text(), "Play", "I Play on other level")
		var launched: Array = []
		carousel.level_launch_requested.connect(func(level) -> void: launched.append(level))
		var selected_before: StringName = carousel.get_selected_level_id()
		carousel.launch_selected_level()
		_runner.assert_true(carousel.is_overwrite_warning_visible(), "I warning opens")
		_runner.assert_eq(launched.size(), 0, "I level not started")
		carousel.cancel_overwrite_warning()
		_runner.assert_false(carousel.is_overwrite_warning_visible(), "J warning closed")
		_runner.assert_true(CampaignAutosaveStore.has_active_run(), "J save intact")
		_runner.assert_eq(carousel.get_selected_level_id(), selected_before, "J selection kept")
		carousel.queue_free()
	)

	_runner.run_case("confirm_warning_starts_fresh", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		_write_meta_snapshot(String(levels[3].level_id), 2)
		var carousel = _make_carousel()
		carousel.select_level_index(0)
		var launched: Array = []
		carousel.level_launch_requested.connect(func(level) -> void: launched.append(level))
		carousel.launch_selected_level()
		carousel.confirm_overwrite_new_run()
		_runner.assert_eq(launched.size(), 1, "K fresh launch")
		_runner.assert_eq(launched[0].level_id, levels[0].level_id, "K selected level")
		_runner.assert_false(carousel.is_overwrite_warning_visible(), "K warning closed")
		carousel.queue_free()
	)

	_runner.run_case("carousel_movement_does_not_reread_save", func() -> void:
		var levels: Array = LevelSelectLogic.get_playable_levels()
		_write_meta_snapshot(String(levels[2].level_id), 1)
		CampaignAutosaveStore.invalidate_cache()
		CampaignAutosaveStore.reset_debug_counters()
		var carousel = _make_carousel()
		_runner.assert_eq(CampaignAutosaveStore.debug_file_read_count, 1, "M one file read on rebuild")
		CampaignAutosaveStore.reset_debug_counters()
		for _step in range(4):
			carousel.debug_simulate_incoming_side_setup(1)
		_runner.assert_eq(CampaignAutosaveStore.debug_file_read_count, 0, "M no file reads while moving")
		_runner.assert_eq(CampaignAutosaveStore.debug_metadata_access_count, 0, "M no metadata lookups while moving")
		carousel.queue_free()
	)


func _write_meta_snapshot(level_id: String, phase: int) -> void:
	CampaignAutosaveStore.reset_for_tests()
	CampaignAutosaveStore.save_snapshot({
		"snapshot_version": CampaignRunSnapshot.SAVE_VERSION,
		"level_id": level_id,
		"phase": phase,
		"timestamp": 1.0,
		"run": {"save_version": 1, "phase_index": phase},
		"simulation": {"graph": {"nodes": [], "edges": []}},
	})


func _make_carousel():
	var carousel = LevelCarouselScript.new()
	carousel.size = Vector2(1920, 1080)
	if RunTestContext.scene_tree != null and RunTestContext.scene_tree.root != null:
		RunTestContext.scene_tree.root.add_child(carousel)
	carousel.rebuild()
	if carousel.has_method("_layout_static"):
		carousel._layout_static()
	return carousel


func _make_campaign_director() -> Dictionary:
	var tree: SceneTree = RunTestContext.scene_tree
	var sim = LevelSimulation.new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(sim)
	var level = LevelPresets.get_by_id(&"first_connection")
	var bootstrap := RunBootstrap.from_level(level)
	var director = sim.run_director
	director.start_from_bootstrap(bootstrap)
	director.run_state = RunState.State.RUNNING
	director.spawn_paused = false
	_ensure_two_immediate_phases(director)
	return {"sim": sim, "director": director}


func _ensure_two_immediate_phases(director) -> void:
	if director.config == null:
		director.config = RunDefaults.mvp_config()
	director.config.campaign_level_id = "first_connection"
	while director.config.phases.size() < 2:
		var phase := SpawnPhaseConfig.new()
		phase.trigger_type = SpawnPhaseConfig.TriggerType.IMMEDIATE
		phase.min_duration = 0.0
		director.config.phases.append(phase)
	while director.config.phases.size() > 2:
		director.config.phases.remove_at(director.config.phases.size() - 1)
	for phase in director.config.phases:
		phase.trigger_type = SpawnPhaseConfig.TriggerType.IMMEDIATE
		phase.min_duration = 0.0
	director.phase_index = 0
	director.phase_elapsed = 0.0


func _teardown_director(ctx: Dictionary) -> void:
	CampaignAutosaveStore.reset_for_tests()
	var sim = ctx.get("sim")
	if sim != null and is_instance_valid(sim):
		if sim.run_director != null:
			sim.run_director._disconnect_run_signals()
		sim.queue_free()


func _scene_manager():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/SceneManager")
