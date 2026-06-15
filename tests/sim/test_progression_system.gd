extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var ProgressionSystem
var ProgressionDefaults
var ProgressionValidator
var ProgressionCycleLibrary
var ProgressionCycleConfig
var ProgressMilestoneConfig
var RewardType
var ProgressionSimStub
var SinkSystem


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_system_tests()
	_runner.summary("Progression system tests")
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
	ProgressionValidator = load(prog_dir.path_join("progression_validator.gd"))
	ProgressionCycleLibrary = load(prog_dir.path_join("progression_cycle_library.gd"))
	ProgressionCycleConfig = load(prog_dir.path_join("progression_cycle_config.gd"))
	ProgressMilestoneConfig = load(prog_dir.path_join("progress_milestone_config.gd"))
	RewardType = load(prog_dir.path_join("reward_type.gd"))
	ProgressionSimStub = load("res://sim/stubs/progression_sim_stub.gd")
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))


func _make_system(library = null):
	var sim = ProgressionSimStub.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	var system = ProgressionSystem.new()
	var lib = library if library != null else ProgressionDefaults.build_default_library()
	system.configure(sim, lib)
	return system


func _grant_progress(system, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _run_system_tests() -> void:
	_runner.run_case("progression_system", func() -> void:
		var system = _make_system()
		_runner.assert_true(system.active, "PS1 configure activates")

		var invalid = ProgressionCycleLibrary.new()
		var bad = ProgressionSystem.new()
		bad.configure(ProgressionSimStub.new(), invalid)
		_runner.assert_false(bad.active, "PS2 invalid library inactive")

		_grant_progress(system, 12)
		var snap: Dictionary = system.get_snapshot()
		_runner.assert_eq(int(snap.get("pending_reward_count", 0)), 1, "PS3 minor triggers reward")

		var pending_key: String = ""
		for milestone in snap.get("milestones", []):
			if milestone.get("milestone_id", "") == "minor_1":
				pending_key = String(milestone.get("milestone_key", ""))
		_runner.assert_eq(pending_key, "cycle_01:minor_1", "PS4 cycle-qualified key")
		system.resolve_current_reward(0)

		var order_system = _make_system()
		_grant_progress(order_system, 100)
		var thresholds: Array[int] = []
		var queue = order_system.get("_reward_queue")
		for entry in queue.duplicate_entries():
			thresholds.append(entry.threshold)
		var ordered: bool = true
		for i in range(1, thresholds.size()):
			if thresholds[i] < thresholds[i - 1]:
				ordered = false
		_runner.assert_true(ordered, "PS5 rewards ordered by threshold")
		_runner.assert_true(thresholds.size() >= 3, "PS6 multiple rewards queued at once")

		var cycle_system = _make_system()
		_grant_progress(cycle_system, 100)
		_runner.assert_eq(cycle_system.current_cycle_index, 0, "PS7 super trigger does not advance cycle")
		while int(cycle_system.get_snapshot().get("pending_reward_count", 0)) > 0:
			var peek = cycle_system.get("_reward_queue").peek()
			if peek.reward_type == RewardType.Type.SUPER:
				break
			cycle_system.resolve_current_reward(0)
		_runner.assert_eq(cycle_system.current_cycle_index, 0, "PS8 old cycle active until super resolved")
		cycle_system.resolve_current_reward(0)
		_runner.assert_eq(cycle_system.current_cycle_index, 1, "PS9 cycle advances once after super resolved")
		_runner.assert_eq(cycle_system.current_super_target, 250, "PS10 cycle2 target loaded")
		_runner.assert_eq(cycle_system.cycle_start_progress, 100, "PS11 cycle2 start progress")
		_runner.assert_eq(cycle_system.cycle_entry_progress, 100, "PS12 cycle entry progress stored")
		_runner.assert_eq(
			int(cycle_system.get_snapshot().get("pending_reward_count", 0)),
			0,
			"PS13 no immediate cycle2 rewards",
		)

		_grant_progress(cycle_system, 18)
		var c2_snap: Dictionary = cycle_system.get_snapshot()
		_runner.assert_eq(int(c2_snap.get("pending_reward_count", 0)), 1, "PS14 cycle2 first minor at 118")

		var c2_first_threshold: int = 0
		for milestone in c2_snap.get("milestones", []):
			if milestone.get("milestone_id", "") == "minor_1":
				c2_first_threshold = int(milestone.get("absolute_threshold", 0))
		_runner.assert_eq(c2_first_threshold, 118, "PS15 cycle2 threshold relative")

		var copy = cycle_system.get_snapshot()
		copy["total_progress"] = 9999
		var fresh: Dictionary = cycle_system.get_snapshot()
		_runner.assert_true(int(fresh.get("total_progress", 0)) != 9999, "PS16 snapshot defensive copy")
		_runner.assert_true(fresh.has("display_ratio"), "PS17 snapshot has display_ratio")
		_runner.assert_true(fresh.has("cycle_start_progress"), "PS18 snapshot has cycle_start")

		var system_c = _make_system()
		_grant_progress(system_c, 12)
		_grant_progress(system_c, 1)
		var dup_snap: Dictionary = system_c.get_snapshot()
		_runner.assert_eq(int(dup_snap.get("pending_reward_count", 0)), 1, "PS19 claimed not retriggered")

		var key_a: String = ProgressionValidator.milestone_key("cycle_01", "minor_1")
		var key_b: String = ProgressionValidator.milestone_key("cycle_02", "minor_1")
		_runner.assert_true(key_a != key_b, "PS20 reused ids do not collide")

		var save_data: Dictionary = cycle_system.to_dictionary()
		_runner.assert_true(save_data.has("claimed_milestone_keys"), "PS21 serialization keys preserved")
	)
