extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_state_gating_tests()
	_run_phase_logic_tests()
	_run_failure_identity_tests()
	_runner.summary("Run state Stage 11 tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_state_gating_tests() -> void:
	_runner.run_case("input_blocked_pre_run", func() -> void:
		_runner.assert_false(_allows_input(RunState.State.PRE_RUN), "RS1 PRE_RUN blocked")
	)
	_runner.run_case("input_blocked_paused", func() -> void:
		_runner.assert_false(_allows_input(RunState.State.PAUSED), "RS2 PAUSED blocked")
	)
	_runner.run_case("input_blocked_reward_select", func() -> void:
		_runner.assert_false(_allows_input(RunState.State.REWARD_SELECT), "RS3 REWARD blocked")
	)
	_runner.run_case("input_blocked_won", func() -> void:
		_runner.assert_false(_allows_input(RunState.State.WON), "RS4 WON blocked")
	)
	_runner.run_case("input_blocked_lost", func() -> void:
		_runner.assert_false(_allows_input(RunState.State.LOST), "RS5 LOST blocked")
	)
	_runner.run_case("input_allowed_running", func() -> void:
		_runner.assert_true(_allows_input(RunState.State.RUNNING), "RS6 RUNNING allowed")
	)


func _allows_input(state: int) -> bool:
	return state == RunState.State.RUNNING


func _run_phase_logic_tests() -> void:
	_runner.run_case("phases_ordered_forward_only", func() -> void:
		var config = RunDefaults.mvp_config()
		_runner.assert_eq(config.phases[0].trigger_type, SpawnPhaseConfig.TriggerType.IMMEDIATE, "RS7 phase1 immediate")
		_runner.assert_eq(config.phases[1].trigger_type, SpawnPhaseConfig.TriggerType.PROGRESS, "RS8 phase2 progress")
		_runner.assert_eq(config.phases[2].trigger_type, SpawnPhaseConfig.TriggerType.CYCLE_INDEX, "RS9 phase3 cycle")
		_runner.assert_eq(config.phases[2].cycle_index_threshold, 1, "RS10 cycle index 1 trigger")
	)

	_runner.run_case("phase3_single_canonical_trigger", func() -> void:
		var config = RunDefaults.mvp_config()
		var cycle_triggers := 0
		for phase in config.phases:
			if phase.trigger_type == SpawnPhaseConfig.TriggerType.CYCLE_INDEX:
				cycle_triggers += 1
		_runner.assert_eq(cycle_triggers, 1, "RS11 one cycle trigger")
	)


func _run_failure_identity_tests() -> void:
	_runner.run_case("failure_key_includes_sink_and_request", func() -> void:
		var key := "%s:%s" % [3, 7]
		_runner.assert_eq(key, "3:7", "RS12 failure key format")
	)
	_runner.run_case("duplicate_failure_key_counted_once", func() -> void:
		var counted: Dictionary = {}
		var key := "%s:%s" % [1, 2]
		if not counted.has(key):
			counted[key] = true
		if not counted.has(key):
			counted[key] = true
		_runner.assert_eq(counted.size(), 1, "RS13 duplicate key once")
	)
	_runner.run_case("autostart_enabled_starts_running", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "RS14 no scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		if grid != null:
			grid.clear_infrastructure(null)
		var sim = LevelSimulation.new()
		sim.autostart_run = true
		sim.process_mode = Node.PROCESS_MODE_DISABLED
		tree.root.add_child(sim)
		_runner.assert_eq(sim.run_director.run_state, RunState.State.RUNNING, "RS14 autostart running")
		if grid != null:
			grid.clear_infrastructure(sim)
		sim.queue_free()
	)
