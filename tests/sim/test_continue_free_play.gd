extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_continue_tests()
	_runner.summary("Continue with Free Play tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_continue_tests() -> void:
	_runner.run_case("typed_empty_zones_array_accepted", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "CFP no scene tree")
			return
		var map_runtime = tree.root.get_node_or_null("MapRuntime")
		_runner.assert_not_null(map_runtime, "CFP MapRuntime exists")
		if map_runtime == null:
			return
		map_runtime.set_active_zones([] as Array[StringName])
		_runner.assert_true(map_runtime.is_spawn_zone_active(Vector2i(0, 0)), "CFP all zones active")
	)

	_runner.run_case("endless_campaign_loss_records_score", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "CFP2 no scene tree")
			return
		var sim_script = load("res://scripts/sim/level_simulation.gd")
		if sim_script == null:
			_runner.assert_true(false, "CFP2 sim script")
			return
		_purge_sims(tree)
		var sim = sim_script.new()
		sim.autostart_run = false
		sim.process_mode = Node.PROCESS_MODE_DISABLED
		tree.root.add_child(sim)
		if sim.run_director == null:
			_runner.assert_true(false, "CFP2 sim ready")
			return
		var bootstrap = RunBootstrap.from_level(LevelPresets.first_connection())
		_runner.assert_true(sim.run_director.start_from_bootstrap(bootstrap), "CFP2 start")
		sim.progression_system.total_progress = 42
		sim.progression_system.refresh_campaign_stars()
		sim.run_director._trigger_loss()
		_runner.assert_eq(sim.run_director.run_state, RunState.State.LOST, "CFP2 lost state")
		_runner.assert_eq(sim.run_director.summary.campaign_score, 42, "CFP2 score recorded")
		_runner.assert_eq(sim.run_director.summary.campaign_stars, 1, "CFP2 one star")
		_purge_sims(tree)
	)


func _purge_sims(tree: SceneTree) -> void:
	for child in tree.root.get_children():
		var script: Script = child.get_script()
		if script != null and script.resource_path.ends_with("level_simulation.gd"):
			child.get_parent().remove_child(child)
			child.free()
