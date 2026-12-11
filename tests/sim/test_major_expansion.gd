extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const RewardCandidateSet = preload("res://scripts/upgrades/reward_candidate_set.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_major_expansion_tests()
	_runner.summary("Major expansion tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _harness():
	var sim = ProgressionSimStub.new()
	var GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
	sim.graph = GridGraph.new()
	sim.sinks = SinkSystem.new()
	var service = UpgradeService.new()
	service.configure(sim)
	service.registry = UpgradeDefaults.build_registry()
	sim.upgrade_service = service
	return {"sim": sim, "service": service}


func _major_entry(key: String) -> Dictionary:
	return {
		"milestone_key": key,
		"reward_type": RewardType.Type.MAJOR,
	}


func _minor_entry(key: String) -> Dictionary:
	return {
		"milestone_key": key,
		"reward_type": RewardType.Type.MINOR,
	}


func _apply_major(ctx: Dictionary, key: String) -> bool:
	var service: UpgradeService = ctx.service
	var entry = _major_entry(key)
	var set := RewardCandidateSet.new()
	set.milestone_key = key
	set.candidate_upgrade_ids = ["minor_standard_wire_bundle"]
	service.candidate_sets_by_milestone_key[key] = set
	var result: Dictionary = service.apply_selected_reward("minor_standard_wire_bundle", entry)
	return result.get("ok", false)


func _run_major_expansion_tests() -> void:
	_runner.run_case("each_major_expands_once", func() -> void:
		var ctx = _harness()
		_runner.assert_true(_apply_major(ctx, "cycle_01:major_1"), "ME1 major applies")
		_runner.assert_eq(ctx.sim.playfield_expansions.size(), 1, "ME1 one expansion")
		_runner.assert_eq(ctx.sim.playfield_expansions[0], 1, "ME1 major adds one")
	)

	_runner.run_case("two_majors_expand_twice", func() -> void:
		var ctx = _harness()
		_apply_major(ctx, "cycle_01:major_1")
		_apply_major(ctx, "cycle_02:major_1")
		_runner.assert_eq(ctx.sim.playfield_expansions.size(), 2, "ME2 two expansions")
	)

	_runner.run_case("major_after_three_star_expands", func() -> void:
		var GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
		var system = ProgressionSystem.new()
		var sim = ProgressionSimStub.new()
		sim.graph = GridGraph.new()
		sim.sinks = SinkSystem.new()
		var service = UpgradeService.new()
		service.configure(sim)
		service.registry = UpgradeDefaults.build_registry()
		sim.upgrade_service = service
		system.configure(sim, RewardProgressionConfig.build_library(), null)
		system.set_campaign_star_thresholds(35, 60, 90)
		system.super_rewards_enabled = false
		var old_progress: int = system.total_progress
		system.total_progress = 215
		system.refresh_campaign_stars()
		system.call("_evaluate_progress_change", old_progress, system.total_progress)
		while int(system.get_snapshot().get("pending_reward_count", 0)) > 0:
			var entry = system.peek_current_reward_entry()
			if entry == null:
				break
			if entry.reward_type == RewardType.Type.MAJOR:
				var candidates: Array = service.get_candidates_for_entry(entry)
				system.resolve_current_reward_by_upgrade_id(String(candidates[0]))
				break
			var candidates_b: Array = service.get_candidates_for_entry(entry)
			if candidates_b.is_empty():
				system.resolve_current_reward(0)
			else:
				system.resolve_current_reward_by_upgrade_id(String(candidates_b[0]))
		_runner.assert_true(sim.playfield_expansions.size() >= 1, "ME3 major expands after 3-star score")
	)

	_runner.run_case("major_after_1000_expands", func() -> void:
		var GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
		var system = ProgressionSystem.new()
		var sim = ProgressionSimStub.new()
		sim.graph = GridGraph.new()
		sim.sinks = SinkSystem.new()
		var service = UpgradeService.new()
		service.configure(sim)
		service.registry = UpgradeDefaults.build_registry()
		sim.upgrade_service = service
		system.configure(sim, RewardProgressionConfig.build_library(), null)
		var old_progress: int = system.total_progress
		system.total_progress = 1100
		system.call("_evaluate_progress_change", old_progress, system.total_progress)
		while int(system.get_snapshot().get("pending_reward_count", 0)) > 0:
			var entry = system.peek_current_reward_entry()
			if entry == null:
				break
			if entry.reward_type == RewardType.Type.MAJOR:
				var candidates: Array = service.get_candidates_for_entry(entry)
				system.resolve_current_reward_by_upgrade_id(String(candidates[0]))
				break
			var candidates_b: Array = service.get_candidates_for_entry(entry)
			system.resolve_current_reward_by_upgrade_id(String(candidates_b[0]))
		_runner.assert_true(sim.playfield_expansions.size() >= 1, "ME4 major expands after 1000")
	)

	_runner.run_case("double_resolve_does_not_expand_twice", func() -> void:
		var ctx = _harness()
		var key := "cycle_01:major_1"
		_apply_major(ctx, key)
		ctx.service.apply_selected_reward("minor_standard_wire_bundle", _major_entry(key))
		_runner.assert_eq(ctx.sim.playfield_expansions.size(), 1, "ME5 deduped expansion")
	)

	_runner.run_case("minor_does_not_expand", func() -> void:
		var ctx = _harness()
		var key := "cycle_01:minor_1"
		var set := RewardCandidateSet.new()
		set.milestone_key = key
		set.candidate_upgrade_ids = ["minor_standard_wire_bundle"]
		ctx.service.candidate_sets_by_milestone_key[key] = set
		ctx.service.apply_selected_reward("minor_standard_wire_bundle", _minor_entry(key))
		_runner.assert_eq(ctx.sim.playfield_expansions.size(), 0, "ME6 minor no expansion")
	)

	_runner.run_case("reset_clears_expansion_tracking", func() -> void:
		var ctx = _harness()
		_apply_major(ctx, "cycle_01:major_1")
		ctx.service.reset_for_run()
		_runner.assert_true(ctx.service._playfield_expanded_milestone_keys.is_empty(), "ME7 reset clears keys")
	)

	_runner.run_case("save_load_does_not_repeat_expansion", func() -> void:
		var ctx = _harness()
		_apply_major(ctx, "cycle_01:major_1")
		var save_data: Dictionary = ctx.service.to_dictionary()
		ctx.service.reset_for_run()
		ctx.service.load_from_dictionary(save_data)
		var before: int = ctx.sim.playfield_expansions.size()
		ctx.service.apply_selected_reward("minor_standard_wire_bundle", _major_entry("cycle_01:major_1"))
		_runner.assert_eq(ctx.sim.playfield_expansions.size(), before, "ME8 load does not re-expand")
	)
