extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

const GAME_STATE_NORMAL := 0
const GAME_STATE_CHOOSING := 1
const GAME_STATE_REWARD_SELECT := 2

var _runner: TestSuiteRunner

var ProgressionSystem
var ProgressionDefaults
var SimulationPauseSnapshot
var RewardType
var ProgressionSimStub
var SinkSystem
var GameStateStub


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_pause_tests()
	_runner.summary("Progression pause tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var tests_dir := ProjectSettings.globalize_path("res://")
	var root_dir := tests_dir.path_join("../")
	var prog_dir := root_dir.path_join("scripts/progression/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	ProgressionSystem = load(prog_dir.path_join("progression_system.gd"))
	ProgressionDefaults = load(prog_dir.path_join("progression_defaults.gd"))
	SimulationPauseSnapshot = load(prog_dir.path_join("simulation_pause_snapshot.gd"))
	RewardType = load(prog_dir.path_join("reward_type.gd"))
	ProgressionSimStub = load("res://sim/stubs/progression_sim_stub.gd")
	GameStateStub = load("res://sim/stubs/game_state_stub.gd")
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))


func _make_system():
	var sim = ProgressionSimStub.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	sim.sinks.paused = true
	sim.dispatcher.paused = false
	sim.generator_system.paused = true
	sim.transformer_system.paused = false
	sim.packet_system.paused = true
	sim.game_state_node = GameStateStub.new()
	sim.game_state_node.game_state = GAME_STATE_CHOOSING
	var system = ProgressionSystem.new()
	system.configure(sim, ProgressionDefaults.build_default_library())
	return {"system": system, "sim": sim}


func _grant_progress(system, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _run_pause_tests() -> void:
	_runner.run_case("progression_pause", func() -> void:
		var ctx = _make_system()
		var system = ctx.system
		var sim = ctx.sim
		var gs = sim.game_state_node

		_grant_progress(system, 12)
		_runner.assert_eq(gs.game_state, GAME_STATE_REWARD_SELECT, "PP1 reward select state")
		_runner.assert_true(sim.sinks.paused, "PP2 sinks paused for reward")
		_runner.assert_true(sim.dispatcher.paused, "PP3 dispatcher paused for reward")
		_runner.assert_true(sim.generator_system.paused, "PP4 generator paused for reward")
		_runner.assert_true(sim.transformer_system.paused, "PP5 transformer paused for reward")
		_runner.assert_true(sim.packet_system.paused, "PP6 packet paused for reward")

		var first_snapshot = system.get("_pause_snapshot")
		_runner.assert_not_null(first_snapshot, "PP7 pause snapshot captured")

		system.call("_present_next_reward")
		var second_snapshot = system.get("_pause_snapshot")
		_runner.assert_eq(first_snapshot, second_snapshot, "PP8 snapshot not overwritten")

		system.resolve_current_reward(0)
		_runner.assert_eq(gs.game_state, GAME_STATE_CHOOSING, "PP9 game state restored")
		_runner.assert_true(sim.sinks.paused, "PP10 sink pause restored true")
		_runner.assert_false(sim.dispatcher.paused, "PP11 dispatcher pause restored false")
		_runner.assert_true(sim.generator_system.paused, "PP12 generator pause restored true")
		_runner.assert_false(sim.transformer_system.paused, "PP13 transformer pause restored false")
		_runner.assert_true(sim.packet_system.paused, "PP14 packet pause restored true")

		var system_b = _make_system().system
		_grant_progress(system_b, 12)
		_grant_progress(system_b, 12)
		var pending: int = int(system_b.get_snapshot().get("pending_reward_count", 0))
		_runner.assert_eq(pending, 2, "PP15 multiple rewards queued")
		system_b.resolve_current_reward(0)
		_runner.assert_eq(
			system_b.get("_sim").game_state_node.game_state,
			GAME_STATE_REWARD_SELECT,
			"PP16 still paused with pending rewards",
		)

		var save_data: Dictionary = system_b.to_dictionary()
		_runner.assert_true(save_data.has("pause_snapshot"), "PP17 save includes pause snapshot")

		var system_c = _make_system().system
		system_c.load_from_dictionary(save_data)
		_runner.assert_true(bool(system_c.get("_reward_pause_active")), "PP18 load restores reward pause")
		_runner.assert_eq(
			int(system_c.get_snapshot().get("pending_reward_count", 0)),
			1,
			"PP19 load restores pending reward count",
		)
	)
