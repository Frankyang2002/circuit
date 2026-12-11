extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_endless_progression_tests()
	_runner.summary("Endless progression tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_system(super_enabled: bool = true) -> ProgressionSystem:
	var sim = ProgressionSimStub.new()
	var GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
	sim.graph = GridGraph.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	var service = UpgradeService.new()
	service.configure(sim)
	service.registry = UpgradeDefaults.build_registry()
	sim.upgrade_service = service
	var system = ProgressionSystem.new()
	system.configure(sim, RewardProgressionConfig.build_library(), null)
	system.super_rewards_enabled = super_enabled
	return system


func _grant(system: ProgressionSystem, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.refresh_campaign_stars()
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _resolve_all_until_empty(system: ProgressionSystem) -> void:
	var safety: int = 0
	while int(system.get_snapshot().get("pending_reward_count", 0)) > 0 and safety < 64:
		safety += 1
		var entry = system.peek_current_reward_entry()
		if entry == null:
			break
		var candidates: Array = system._sim.upgrade_service.get_candidates_for_entry(entry)
		if candidates.is_empty():
			break
		var result: Dictionary = system.resolve_current_reward_by_upgrade_id(String(candidates[0]))
		if not result.get("ok", false):
			break


func _run_endless_progression_tests() -> void:
	_runner.run_case("rewards_after_three_star_score", func() -> void:
		var system = _make_system(false)
		system.set_campaign_star_thresholds(35, 60, 90)
		_grant(system, 95)
		_runner.assert_eq(system.campaign_stars_earned, 3, "EP1 three stars earned")
		_runner.assert_true(
			int(system.get_snapshot().get("pending_reward_count", 0)) > 0,
			"EP1 rewards still trigger past 3-star score",
		)
	)

	_runner.run_case("rewards_after_score_1000", func() -> void:
		var system = _make_system(false)
		_grant(system, 1000)
		_runner.assert_true(
			int(system.get_snapshot().get("pending_reward_count", 0)) > 0,
			"EP2 rewards queued after 1000",
		)
		_runner.assert_eq(system.current_cycle_index, 2, "EP2 advanced into cycle 3")
		_runner.assert_eq(
			system.current_super_target,
			RewardProgressionConfig.cycle_end_score(2),
			"EP2 cycle 3 target",
		)
	)

	_runner.run_case("multiple_endless_cycles_complete", func() -> void:
		var system = _make_system(false)
		_grant(system, RewardProgressionConfig.cycle_end_score(5) + 10)
		_runner.assert_eq(system.current_cycle_index, 6, "EP3 completed six reward cycles")
		_runner.assert_eq(system.get_display_phase_number(), 7, "EP3 HUD phase follows bar fills")
		_runner.assert_eq(
			system.current_super_target,
			RewardProgressionConfig.cycle_end_score(6),
			"EP3 next cycle target",
		)
	)

	_runner.run_case("super_disabled_levels_still_advance", func() -> void:
		for super_enabled in [false]:
			var system = _make_system(super_enabled)
			system.set_campaign_star_thresholds(35, 60, 90)
			_grant(system, 1100)
			_runner.assert_eq(system.current_cycle_index, 2, "EP4 super-disabled advanced past first two cycles")
			var pending: int = int(system.get_snapshot().get("pending_reward_count", 0))
			_runner.assert_true(pending > 0, "EP4 minor/major rewards pending with super disabled")
			var saw_major: bool = false
			var saw_minor: bool = false
			var queue = system.get("_reward_queue")
			for entry in queue.duplicate_entries():
				if entry.reward_type == RewardType.Type.MAJOR:
					saw_major = true
				if entry.reward_type == RewardType.Type.MINOR:
					saw_minor = true
			_runner.assert_true(saw_minor, "EP4 minor rewards present")
			_runner.assert_true(saw_major, "EP4 major rewards present")
	)

	_runner.run_case("super_enabled_queues_minor_and_major_first", func() -> void:
		var system = _make_system(true)
		_grant(system, 215)
		var saw_minor: bool = false
		var saw_major: bool = false
		var saw_super: bool = false
		var queue = system.get("_reward_queue")
		for entry in queue.duplicate_entries():
			match entry.reward_type:
				RewardType.Type.MINOR:
					saw_minor = true
				RewardType.Type.MAJOR:
					saw_major = true
				RewardType.Type.SUPER:
					saw_super = true
		_runner.assert_true(saw_minor, "EP5 minor queued")
		_runner.assert_true(saw_major, "EP5 major queued")
		_runner.assert_false(saw_super, "EP5 first cycle is not super")
	)

	_runner.run_case("endless_cycle_ids_unique", func() -> void:
		var cycle_a = RewardProgressionConfig.build_cycle(4)
		var cycle_b = RewardProgressionConfig.build_cycle(5)
		_runner.assert_eq(cycle_a.cycle_id, "cycle_05", "EP6 cycle 5 id")
		_runner.assert_eq(cycle_b.cycle_id, "cycle_06", "EP6 cycle 6 id")
		_runner.assert_true(cycle_a.cycle_id != cycle_b.cycle_id, "EP6 unique cycle ids")
	)

	_runner.run_case("serialization_preserves_endless_cycle", func() -> void:
		var system = _make_system(false)
		_grant(system, 1500)
		var save_data: Dictionary = system.to_dictionary()
		var loaded = _make_system(false)
		_runner.assert_true(loaded.load_from_dictionary(save_data), "EP7 endless save loads")
		_runner.assert_eq(loaded.current_cycle_index, system.current_cycle_index, "EP7 cycle index restored")
		_runner.assert_eq(loaded.total_progress, system.total_progress, "EP7 progress restored")
		_runner.assert_eq(loaded.current_super_target, RewardProgressionConfig.cycle_end_score(2), "EP7 cycle target restored")
	)

	_runner.run_case("campaign_bar_caps_stars_not_rewards", func() -> void:
		var system = _make_system(false)
		system.set_campaign_star_thresholds(35, 60, 90)
		_grant(system, 120)
		var snap: Dictionary = system.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "EP8 reward cycle bar after 3 stars")
		_runner.assert_eq(system.campaign_stars_earned, 3, "EP8 stars capped at 3")
		_runner.assert_ne(int(snap.get("reward_cycle_target", 0)), 90, "EP8 reward cycle independent of star bar")
		_runner.assert_true(int(snap.get("pending_reward_count", 0)) > 0, "EP8 rewards continue")
	)
