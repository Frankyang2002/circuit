extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const GameStateStub = preload("res://tests/sim/stubs/game_state_stub.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const ProgressionHudScene = preload("res://scenes/ui/progression/progression_hud.tscn")

const GAME_STATE_NORMAL := 0
const GAME_STATE_REWARD_SELECT := 2

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_major_resume_tests()
	_runner.summary("Major reward resume tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_bound_system() -> Dictionary:
	var sim = ProgressionSimStub.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	sim.game_state_node = GameStateStub.new()
	sim.game_state_node.game_state = GAME_STATE_NORMAL
	var system := ProgressionSystem.new()
	system.configure(sim, RewardProgressionConfig.build_library())
	var director := RunDirector.new()
	director.configure(sim)
	sim.run_director = director
	director.run_state = RunState.State.RUNNING
	director.spawn_paused = false
	if not system.reward_ready.is_connected(director._on_reward_ready):
		system.reward_ready.connect(director._on_reward_ready)
	if not system.reward_resolved.is_connected(director._on_reward_resolved):
		system.reward_resolved.connect(director._on_reward_resolved)
	return {"system": system, "sim": sim, "director": director}


func _grant(system: ProgressionSystem, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _resolve_all(system: ProgressionSystem, limit: int = 64) -> int:
	var resolved: int = 0
	while system.peek_current_reward_entry() != null and resolved < limit:
		system.resolve_current_reward(0)
		resolved += 1
	return resolved


func _major_count(system: ProgressionSystem) -> int:
	var count: int = 0
	for raw in system.get("_resolved_reward_log"):
		if int(raw.get("reward_type", -1)) == RewardType.Type.MAJOR:
			count += 1
	return count


func _assert_gameplay_running(director, sim, system, label: String) -> void:
	_runner.assert_eq(director.run_state, RunState.State.RUNNING, "%s run_state" % label)
	_runner.assert_false(director.spawn_paused, "%s spawn_paused" % label)
	_runner.assert_false(system.get("_reward_pause_active"), "%s reward pause flag" % label)
	_runner.assert_true(system.peek_current_reward_entry() == null, "%s reward queue empty" % label)
	_runner.assert_false(sim.sinks.paused, "%s sim unpaused" % label)
	_runner.assert_eq(sim.game_state_node.game_state, GAME_STATE_NORMAL, "%s GameState" % label)


func _run_major_resume_tests() -> void:
	_runner.run_case("normal_major_threshold_crossing", func() -> void:
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		var width: int = RewardProgressionConfig.cycle_width(0)
		_grant(system, width)
		_runner.assert_eq(int(system.peek_current_reward_entry().reward_type), RewardType.Type.MINOR, "MR1 queue starts at first minor")
		var types: Array[int] = []
		for entry in system.get("_reward_queue").duplicate_entries():
			types.append(int(entry.reward_type))
		_runner.assert_eq(types[types.size() - 1], RewardType.Type.MAJOR, "MR1 last queued is major")
		_runner.assert_eq(ctx.director.run_state, RunState.State.REWARD_SELECT, "MR1 paused for picker")
		_resolve_all(system)
		_runner.assert_eq(_major_count(system), 1, "MR1 major fires once")
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR1")
	)

	_runner.run_case("overshooting_a_major_threshold", func() -> void:
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		var width: int = RewardProgressionConfig.cycle_width(0)
		_grant(system, width + 40)
		_runner.assert_eq(system.total_progress, width + 40, "MR2 excess score kept")
		_runner.assert_eq(system.current_cycle_index, 1, "MR2 cycle advanced")
		_runner.assert_eq(system.cycle_start_progress, width, "MR2 next cycle start")
		_runner.assert_true(system.total_progress > system.cycle_start_progress, "MR2 leftover in next cycle")
		_resolve_all(system)
		_runner.assert_eq(_major_count(system), 1, "MR2 one major from first cycle")
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR2")
	)

	_runner.run_case("gameplay_resumes_after_major_reward_selection", func() -> void:
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		_grant(system, RewardProgressionConfig.cycle_width(0))
		_runner.assert_eq(ctx.director.run_state, RunState.State.REWARD_SELECT, "MR3 picker open")
		_runner.assert_true(ctx.director.spawn_paused, "MR3 spawn paused while picker open")
		_resolve_all(system)
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR3")
	)

	_runner.run_case("progress_continues_after_the_major_reward", func() -> void:
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		var width: int = RewardProgressionConfig.cycle_width(0)
		_grant(system, width + 40)
		_resolve_all(system)
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR4 after major")
		var progress_before: int = system.total_progress
		var cycle_before: int = system.current_cycle_index
		_grant(system, RewardProgressionConfig.cycle_minor_cost(cycle_before, 0))
		_runner.assert_true(system.total_progress > progress_before, "MR4 score still advances")
		_runner.assert_true(system.peek_current_reward_entry() != null, "MR4 later minor queued")
		_runner.assert_eq(ctx.director.run_state, RunState.State.REWARD_SELECT, "MR4 later reward pauses")
		_resolve_all(system)
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR4 after next reward")
	)

	_runner.run_case("large_single_increase_past_major_does_not_lock", func() -> void:
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		_grant(system, 500)
		_runner.assert_eq(ctx.director.run_state, RunState.State.REWARD_SELECT, "MR5 picker for overshoot")
		_resolve_all(system)
		_runner.assert_true(_major_count(system) >= 1, "MR5 at least one major")
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR5")
	)

	_runner.run_case("reward_picker_stays_open_for_queued_major", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null:
			_runner.assert_true(false, "MR6 scene tree missing")
			return
		var ctx := _make_bound_system()
		var system: ProgressionSystem = ctx.system
		var sim = ctx.sim
		sim.upgrade_service = _FakeUpgrades.new()
		sim.progression_system = system
		var hud = ProgressionHudScene.instantiate()
		tree.root.add_child(hud)
		hud._sim = sim
		_grant(system, RewardProgressionConfig.cycle_width(0))
		hud._on_reward_ready(system.peek_current_reward_entry())
		_runner.assert_true(hud._reward_selection.visible, "MR6 first picker visible")
		system.resolve_current_reward(0)
		hud._sync_reward_selection_after_resolve()
		_runner.assert_true(system.peek_current_reward_entry() != null, "MR6 more rewards remain")
		_runner.assert_true(hud._reward_selection.visible, "MR6 next picker stays open")
		_runner.assert_eq(ctx.director.run_state, RunState.State.REWARD_SELECT, "MR6 still in reward select")
		_resolve_all(system)
		hud._sync_reward_selection_after_resolve()
		_runner.assert_false(hud._reward_selection.visible, "MR6 picker closes when empty")
		_assert_gameplay_running(ctx.director, ctx.sim, system, "MR6")
		hud.queue_free()
	)


class _FakeUpgrades:
	var registry = null
	var balance = null
	var state = null
	var modifiers = null

	func get_candidates_for_entry(_entry) -> Array:
		return ["minor_standard_wire_bundle"]

	func apply_selected_reward(_upgrade_id: String, _entry) -> Dictionary:
		return {"ok": true}

	func resolve_reward_completed(_entry) -> void:
		pass
