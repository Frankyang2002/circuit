extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_curve_tests()
	_run_hierarchy_tests()
	_run_bar_tests()
	_run_carry_and_state_tests()
	_run_super_cadence_tests()
	_runner.summary("Reward progression tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_system(super_enabled: bool = true) -> ProgressionSystem:
	var sim = ProgressionSimStub.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	var system = ProgressionSystem.new()
	system.configure(sim, RewardProgressionConfig.build_library())
	system.super_rewards_enabled = super_enabled
	return system


func _grant(system: ProgressionSystem, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _queue_types(system: ProgressionSystem) -> Array[int]:
	var types: Array[int] = []
	var queue = system.get("_reward_queue")
	for entry in queue.duplicate_entries():
		types.append(int(entry.reward_type))
	return types


func _queue_ids(system: ProgressionSystem) -> Array[String]:
	var ids: Array[String] = []
	var queue = system.get("_reward_queue")
	for entry in queue.duplicate_entries():
		ids.append(String(entry.milestone_id))
	return ids


func _run_curve_tests() -> void:
	_runner.run_case("listed_minor_costs", func() -> void:
		var expected: Array[int] = [20, 30, 40, 55, 70, 90, 115, 145, 180, 220, 265, 315]
		for index in range(expected.size()):
			_runner.assert_eq(
				RewardProgressionConfig.minor_cost(index),
				expected[index],
				"RP1 listed cost %d" % index,
			)
	)

	_runner.run_case("later_costs_keep_accelerating", func() -> void:
		var previous: int = RewardProgressionConfig.minor_cost(11)
		for index in range(12, 20):
			var cost: int = RewardProgressionConfig.minor_cost(index)
			_runner.assert_true(cost > previous, "RP2 cost %d increases" % index)
			if cost < 250:
				_runner.assert_eq(cost % 5, 0, "RP2 cost %d multiple of 5" % index)
			elif cost < 500:
				_runner.assert_eq(cost % 10, 0, "RP2 cost %d multiple of 10" % index)
			else:
				_runner.assert_eq(cost % 25, 0, "RP2 cost %d multiple of 25" % index)
			previous = cost
		_runner.assert_eq(RewardProgressionConfig.minor_cost(12), 370, "RP2 first generated cost")
	)

	_runner.run_case("first_cycle_width_is_215", func() -> void:
		_runner.assert_eq(RewardProgressionConfig.cycle_width(0), 215, "RP3 first cycle total")
		_runner.assert_eq(RewardProgressionConfig.cycle_end_score(0), 215, "RP3 first cycle end")
		_runner.assert_eq(RewardProgressionConfig.minor_threshold(0, 0), 20, "RP3 minor 1")
		_runner.assert_eq(RewardProgressionConfig.minor_threshold(0, 1), 50, "RP3 minor 2")
		_runner.assert_eq(RewardProgressionConfig.minor_threshold(0, 2), 90, "RP3 minor 3")
		_runner.assert_eq(RewardProgressionConfig.minor_threshold(0, 3), 145, "RP3 minor 4")
		_runner.assert_eq(RewardProgressionConfig.minor_threshold(0, 4), 215, "RP3 minor 5")
	)


func _run_hierarchy_tests() -> void:
	_runner.run_case("first_major_after_five_minors", func() -> void:
		var system = _make_system()
		_grant(system, 215)
		var ids: Array[String] = _queue_ids(system)
		_runner.assert_eq(ids.size(), 6, "RP4 five minors plus major")
		_runner.assert_eq(ids[0], "minor_1", "RP4 first minor")
		_runner.assert_eq(ids[4], "minor_5", "RP4 fifth minor")
		_runner.assert_eq(ids[5], "major", "RP4 endpoint major")
		_runner.assert_eq(system.current_cycle_index, 1, "RP4 bar reset to next cycle")
		_runner.assert_eq(system.majors_earned_toward_super, 1, "RP4 one major earned")
	)

	_runner.run_case("third_major_cycle_becomes_super", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(1))
		_runner.assert_eq(system.majors_earned_toward_super, 2, "RP5 two majors earned")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "SUPER", "RP5 next endpoint super")
		var endpoint_type: int = -1
		for raw in system.get_snapshot().get("milestones", []):
			if String(raw.get("marker_kind", "")) == "endpoint":
				endpoint_type = int(raw.get("reward_type", -1))
		_runner.assert_eq(endpoint_type, RewardType.Type.SUPER, "RP5 endpoint marker is super")
		_runner.assert_eq(
			int(system.get_snapshot().get("endpoint_reward_type", -1)),
			RewardType.Type.SUPER,
			"RP5 endpoint type super",
		)
	)

	_runner.run_case("super_resets_major_to_super_progress", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(2))
		var saw_super := false
		var super_with_major := false
		var majors: int = 0
		var supers: int = 0
		var endpoint_by_cycle: Dictionary = {}
		var queue = system.get("_reward_queue")
		for entry in queue.duplicate_entries():
			if entry.reward_type == RewardType.Type.MAJOR:
				majors += 1
				var existing: int = int(endpoint_by_cycle.get(entry.cycle_index, 0))
				if existing == RewardType.Type.SUPER:
					super_with_major = true
				endpoint_by_cycle[entry.cycle_index] = RewardType.Type.MAJOR
			elif entry.reward_type == RewardType.Type.SUPER:
				supers += 1
				saw_super = true
				var existing_super: int = int(endpoint_by_cycle.get(entry.cycle_index, 0))
				if existing_super == RewardType.Type.MAJOR:
					super_with_major = true
				endpoint_by_cycle[entry.cycle_index] = RewardType.Type.SUPER
		_runner.assert_eq(majors, 2, "RP6 two majors before super")
		_runner.assert_eq(supers, 1, "RP6 one super")
		_runner.assert_true(saw_super, "RP6 super queued")
		_runner.assert_false(super_with_major, "RP6 major and super not same cycle")
		_runner.assert_eq(system.majors_earned_toward_super, 0, "RP6 counter reset after super")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "MAJOR", "RP6 next cycle is major")
	)


func _run_bar_tests() -> void:
	_runner.run_case("bar_does_not_reset_after_minor", func() -> void:
		var system = _make_system()
		_grant(system, 20)
		var snap: Dictionary = system.get_snapshot()
		_runner.assert_eq(int(snap.get("cycle_index", -1)), 0, "RP7 still first cycle")
		_runner.assert_eq(int(snap.get("display_start", -1)), 0, "RP7 bar start unchanged")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "RP7 bar still to major")
		_runner.assert_true(absf(float(snap.get("display_ratio", 0.0)) - (20.0 / 215.0)) < 0.001, "RP7 fill stays")
	)

	_runner.run_case("ticks_follow_cumulative_costs", func() -> void:
		var system = _make_system()
		var snap: Dictionary = system.get_snapshot()
		var positions: Array[float] = []
		for raw in snap.get("milestones", []):
			if String(raw.get("marker_kind", "reward")) != "reward":
				continue
			positions.append(float(raw.get("bar_normalized_position", 0.0)))
		_runner.assert_eq(positions.size(), 5, "RP8 five minor ticks")
		var expected: Array[float] = [20.0 / 215.0, 50.0 / 215.0, 90.0 / 215.0, 145.0 / 215.0, 1.0]
		for index in range(expected.size()):
			_runner.assert_true(
				absf(positions[index] - expected[index]) < 0.001,
				"RP8 tick %d at cumulative ratio" % (index + 1),
			)
		_runner.assert_true(positions[1] - positions[0] < positions[4] - positions[3], "RP8 later gaps larger")
		var endpoint_count: int = 0
		for raw in snap.get("milestones", []):
			if String(raw.get("marker_kind", "")) == "endpoint":
				endpoint_count += 1
				_runner.assert_eq(int(raw.get("reward_type", -1)), RewardType.Type.MAJOR, "RP8 endpoint major")
				_runner.assert_eq(float(raw.get("bar_normalized_position", 0.0)), 1.0, "RP8 endpoint at bar end")
		_runner.assert_eq(endpoint_count, 1, "RP8 one endpoint marker")
	)

	_runner.run_case("campaign_bar_keeps_five_minors_before_stars", func() -> void:
		var system = _make_system()
		system.set_campaign_star_thresholds(35, 70, 120)
		_grant(system, 40)
		var snap: Dictionary = system.get_snapshot()
		var minors: int = 0
		var stars: int = 0
		for raw in snap.get("milestones", []):
			match String(raw.get("marker_kind", "reward")):
				"star":
					stars += 1
				"reward":
					minors += 1
		_runner.assert_eq(stars, 0, "RP8b no star ticks")
		_runner.assert_eq(minors, 5, "RP8b five minors during campaign")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "RP8b target is major cycle")
		_runner.assert_eq(int(snap.get("bar_span", 0)), 215, "RP8b bar span is cycle width")
		_runner.assert_eq(int(snap.get("pending_reward_count", 0)), 1, "RP8b 40 score grants one minor")
		_runner.assert_eq(_queue_ids(system)[0], "minor_1", "RP8b first minor only")
	)


func _run_carry_and_state_tests() -> void:
	_runner.run_case("excess_score_carries_through_minor", func() -> void:
		var system = _make_system()
		_grant(system, 17)
		_grant(system, 10)
		_runner.assert_eq(system.total_progress, 27, "RP9 total keeps leftover")
		_runner.assert_eq(int(system.get_snapshot().get("pending_reward_count", 0)), 1, "RP9 one minor")
		_runner.assert_eq(_queue_ids(system)[0], "minor_1", "RP9 first minor fired")
		var snap: Dictionary = system.get_snapshot()
		_runner.assert_true(absf(float(snap.get("display_ratio", 0.0)) - (27.0 / 215.0)) < 0.001, "RP9 leftover fills bar")
	)

	_runner.run_case("high_value_packet_crosses_multiple_thresholds", func() -> void:
		var system = _make_system()
		_grant(system, 10)
		_runner.assert_eq(int(system.get_snapshot().get("pending_reward_count", 0)), 0, "RP10 10 does not miss score")
		_grant(system, 100)
		var ids: Array[String] = _queue_ids(system)
		_runner.assert_eq(ids, ["minor_1", "minor_2", "minor_3"] as Array[String], "RP10 three minors queued")
		_runner.assert_eq(system.total_progress, 110, "RP10 score preserved")
		_runner.assert_eq(system.current_cycle_index, 0, "RP10 bar does not reset")
	)

	_runner.run_case("new_run_clears_progression_counters", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(1))
		system.reset_for_run()
		_runner.assert_eq(system.total_progress, 0, "RP11 progress reset")
		_runner.assert_eq(system.current_cycle_index, 0, "RP11 cycle reset")
		_runner.assert_eq(system.majors_earned_toward_super, 0, "RP11 major counter reset")
		_runner.assert_eq(int(system.get_snapshot().get("pending_reward_count", 0)), 0, "RP11 queue reset")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "MAJOR", "RP11 endpoint major")
	)

	_runner.run_case("save_load_keeps_major_counter_and_queue", func() -> void:
		var system = _make_system()
		_grant(system, 20)
		_grant(system, 30)
		var save_data: Dictionary = system.to_dictionary()
		_runner.assert_true(save_data.has("majors_earned_toward_super"), "RP12 counter serialized")
		var loaded = _make_system()
		_runner.assert_true(loaded.load_from_dictionary(save_data), "RP12 load ok")
		_runner.assert_eq(loaded.total_progress, 50, "RP12 progress restored")
		_runner.assert_eq(int(loaded.get_snapshot().get("pending_reward_count", 0)), 2, "RP12 queue restored")
		_runner.assert_eq(loaded.current_cycle_index, 0, "RP12 still first cycle")
		_runner.assert_eq(loaded.majors_earned_toward_super, 0, "RP12 majors unrestored as zero")
	)


func _endpoint_entries(system: ProgressionSystem) -> Array:
	var entries: Array = []
	var queue = system.get("_reward_queue")
	for entry in queue.duplicate_entries():
		if String(entry.milestone_id) == "major" or String(entry.milestone_id) == "super":
			entries.append(entry)
	return entries


func _run_super_cadence_tests() -> void:
	_runner.run_case("third_major_is_super_then_cadence_repeats", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(8))
		var endpoints: Array = _endpoint_entries(system)
		_runner.assert_eq(endpoints.size(), 9, "RP13 nine cycle endpoints")
		var expected_super: Array[int] = [2, 5, 8]
		for index in range(endpoints.size()):
			var entry = endpoints[index]
			var want_super: bool = index in expected_super
			if want_super:
				_runner.assert_eq(int(entry.reward_type), RewardType.Type.SUPER, "RP13 major %d is super" % (index + 1))
				_runner.assert_eq(String(entry.milestone_id), "super", "RP13 major %d id super" % (index + 1))
			else:
				_runner.assert_eq(int(entry.reward_type), RewardType.Type.MAJOR, "RP13 major %d is major" % (index + 1))
				_runner.assert_eq(String(entry.milestone_id), "major", "RP13 major %d id major" % (index + 1))
	)

	_runner.run_case("hud_red_super_marker_matches_gameplay_milestone", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(0))
		_runner.assert_eq(system.majors_earned_toward_super, 1, "RP14 major 1 earned")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "MAJOR", "RP14 next is major")
		_grant(system, RewardProgressionConfig.cycle_end_score(1) - system.total_progress)
		_runner.assert_eq(system.majors_earned_toward_super, 2, "RP14 major 2 earned")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "SUPER", "RP14 next is super")
		_runner.assert_eq(
			int(system.get_snapshot().get("endpoint_reward_type", -1)),
			RewardType.Type.SUPER,
			"RP14 HUD endpoint type is super",
		)
		var marker_is_super := false
		for raw in system.get_snapshot().get("milestones", []):
			if String(raw.get("marker_kind", "")) == "endpoint":
				marker_is_super = int(raw.get("reward_type", -1)) == RewardType.Type.SUPER
		_runner.assert_true(marker_is_super, "RP14 red super tick on gameplay milestone")
	)

	_runner.run_case("super_milestone_generates_super_reward_choices", func() -> void:
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(2))
		var super_entry = null
		for entry in _endpoint_entries(system):
			if int(entry.reward_type) == RewardType.Type.SUPER:
				super_entry = entry
				break
		_runner.assert_true(super_entry != null, "RP15 super entry queued")
		var gen := RewardGenerator.new()
		var set = gen.generate_candidates(
			String(super_entry.milestone_key),
			RewardType.Type.SUPER,
			UpgradeDefaults.build_registry(),
			RewardContext.new(),
			UpgradeState.new(),
			RewardWeightConfig.new(),
			0,
		)
		_runner.assert_true(set.candidate_upgrade_ids.size() >= 1, "RP15 super screen has choices")
		var saw_super_def := false
		var registry = UpgradeDefaults.build_registry()
		for upgrade_id in set.candidate_upgrade_ids:
			var def = registry.get_definition(upgrade_id)
			_runner.assert_not_null(def, "RP15 known upgrade %s" % upgrade_id)
			if int(def.reward_type) == RewardType.Type.SUPER or String(upgrade_id).begins_with("super_"):
				saw_super_def = true
		_runner.assert_true(saw_super_def, "RP15 includes a super reward")
	)

	_runner.run_case("phase_change_does_not_reset_super_cadence", func() -> void:
		var tree := Engine.get_main_loop()
		if not (tree is SceneTree) or tree.root == null:
			_runner.assert_true(false, "RP16 scene tree missing")
			return
		var director = RunDirector.new()
		var level = LevelPresets.growing_grid()
		director.config = LevelRunBuilder.build_run_config(level)
		director.run_state = RunState.State.RUNNING
		director._run_bootstrap = RunBootstrap.from_level(level)
		var system = _make_system()
		director._sim = system._sim
		director._sim.progression_system = system
		tree.root.add_child(director)
		_grant(system, RewardProgressionConfig.cycle_end_score(1))
		_runner.assert_eq(system.majors_earned_toward_super, 2, "RP16 two majors before phase")
		director.phase_index = 0
		director._try_advance_phase()
		director._apply_bootstrap_phase(1)
		_runner.assert_eq(system.majors_earned_toward_super, 2, "RP16 phase change keeps super counter")
		_runner.assert_eq(String(system.get_snapshot().get("endpoint_label", "")), "SUPER", "RP16 still super next")
		director.queue_free()
	)
