extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const SpawnPositionFinder = preload("res://scripts/run/spawn_position_finder.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_recovery_tests()
	_runner.summary("Sink spawn recovery tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	GridGraph = load(root_dir.path_join("scripts/sim/graph/grid_graph.gd"))
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))


func _sim_with_graph() -> Dictionary:
	var graph = GridGraph.new()
	graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	return {"graph": graph, "sinks": _SinkRegistryStub.new()}


func _green_phase() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.tier_1_weight = 1.0
	return phase


func _mixed_phase() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.tier_1_weight = 1.0
	phase.tier_5_weight = 1.0
	return phase


func _red_phase() -> SpawnPhaseConfig:
	var phase := SpawnPhaseConfig.new()
	phase.tier_5_weight = 1.0
	return phase


func _occupy_rect(half_w: int, half_h: int, except: Array = []) -> Dictionary:
	var occupied: Dictionary = {}
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector3i(x, y, 0)
			if cell in except:
				continue
			occupied[cell] = true
	return occupied


func _run_recovery_tests() -> void:
	_runner.run_case("normal_spawn_succeeds", func() -> void:
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph(), RunDefaults.mvp_config())
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, {}, {})
		_runner.assert_true(bool(result.get("ok", false)), "SR1 spawn ok")
		_runner.assert_eq(int(result.get("tier", 0)), 1, "SR1 green tier")
		_runner.assert_true(result.get("cell") != null, "SR1 has cell")
	)

	_runner.run_case("empty_candidate_set_does_not_consume_spawn", func() -> void:
		var spawn = SinkSpawnSystem.new()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		spawn.configure(_sim_with_graph(), config)
		spawn.queued_sink_tier = 1
		spawn.queued_sink_revision = 4
		var occupied: Dictionary = _occupy_rect(20, 20)
		var rng := RandomNumberGenerator.new()
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, occupied, {})
		_runner.assert_false(bool(result.get("ok", false)), "SR2 spawn fails")
		_runner.assert_eq(String(result.get("reason", "")), "no_valid_cell", "SR2 no valid cell")
		_runner.assert_eq(spawn.queued_sink_tier, 1, "SR2 queued tier kept")
		_runner.assert_eq(spawn.queued_sink_revision, 4, "SR2 revision kept")
	)

	_runner.run_case("director_retries_when_no_valid_cell", func() -> void:
		var director = RunDirector.new()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		config.spawn_retry_delay = 1.5
		director.config = config
		director.run_state = RunState.State.RUNNING
		director.configure(_sim_with_graph())
		director.refresh_spawn_grid_bounds()
		director._spawn_system.queued_sink_tier = 1
		var occupied: Dictionary = _occupy_rect(20, 20)
		var result: Dictionary = director._spawn_system.try_spawn_dynamic_sink(
			_green_phase(),
			director.rng,
			occupied,
			{},
		)
		_runner.assert_false(bool(result.get("ok", false)), "SR3 no cell")
		director._schedule_spawn_retry()
		_runner.assert_true(director.spawn_retry_in > 0.0, "SR3 retry scheduled")
		_runner.assert_eq(director._spawn_system.queued_sink_tier, 1, "SR3 pending kept")
		var preview: Dictionary = director.get_next_sink_preview()
		_runner.assert_true(float(preview.get("remaining", 0.0)) > 0.0, "SR3 HUD shows retry")
		_runner.assert_eq(int(preview.get("tier", 0)), 1, "SR3 HUD still shows pending type")
	)

	_runner.run_case("red_tier_spawns_on_unzoned_land", func() -> void:
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph(), RunDefaults.mvp_config())
		spawn.queued_sink_tier = EnergyTier.MAX_TIER
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_red_phase(), rng, {}, {})
		_runner.assert_true(bool(result.get("ok", false)), "SR4 red spawn ok")
		_runner.assert_eq(int(result.get("tier", 0)), EnergyTier.MAX_TIER, "SR4 red tier")
	)

	_runner.run_case("impossible_red_retargets_to_placeable_tier", func() -> void:
		var sim = _sim_with_graph()
		var upgrade_state := UpgradeState.new()
		upgrade_state.set_zone_tier(Vector3i(3, 0, 0), 1)
		var service := _UpgradeServiceStub.new()
		service.state = upgrade_state
		sim["upgrade_service"] = service
		var config = RunDefaults.mvp_config()
		config.spawn_requires_placed_zone = true
		config.min_building_distance = 1
		var spawn = SinkSpawnSystem.new()
		spawn.configure(sim, config)
		spawn.queued_sink_tier = EnergyTier.MAX_TIER
		spawn.queued_sink_revision = 2
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var occupied: Dictionary = _occupy_rect(20, 20, [Vector3i(3, 0, 0)])
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_mixed_phase(), rng, occupied, {})
		_runner.assert_true(bool(result.get("ok", false)), "SR5 retarget spawn ok")
		_runner.assert_eq(int(result.get("tier", 0)), 1, "SR5 retargeted to green")
		_runner.assert_eq(result.get("cell"), Vector3i(3, 0, 0), "SR5 used the zoned cell")
		_runner.assert_eq(spawn.queued_sink_tier, 1, "SR5 queue updated")
		_runner.assert_true(spawn.queued_sink_revision > 2, "SR5 HUD revision bumps")
	)

	_runner.run_case("expansion_unlocks_later_spawns", func() -> void:
		var tree := Engine.get_main_loop()
		if not (tree is SceneTree) or tree.root == null:
			_runner.assert_true(false, "SR6 scene tree missing")
			return
		var grid = tree.root.get_node_or_null("/root/GridManager")
		if grid == null:
			_runner.assert_true(false, "SR6 GridManager missing")
			return
		var original_range: Vector2i = grid.draw_range
		grid.draw_range = Vector2i(11, 7)
		grid.initialize_grid()
		var sim = _sim_with_graph()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		var spawn = SinkSpawnSystem.new()
		spawn.configure(sim, config)
		var inner: Dictionary = _occupy_rect(5, 3)
		var rng := RandomNumberGenerator.new()
		var blocked: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, inner, {})
		_runner.assert_false(bool(blocked.get("ok", false)), "SR6 inner full fails")
		grid.expand_field(2, 2)
		spawn.configure(sim, config)
		var still_inner: Dictionary = _occupy_rect(5, 3)
		var expanded: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, still_inner, {})
		_runner.assert_true(bool(expanded.get("ok", false)), "SR6 spawn in new territory")
		var cell: Vector3i = expanded.get("cell", Vector3i.ZERO)
		_runner.assert_true(absi(cell.x) > 5 or absi(cell.y) > 3, "SR6 cell is outside old bounds")
		grid.draw_range = original_range
		grid.initialize_grid()
	)

	_runner.run_case("stress_many_consecutive_spawns_then_recover", func() -> void:
		var spawn = SinkSpawnSystem.new()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		spawn.configure(_sim_with_graph(), config)
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var occupied: Dictionary = {Vector3i(0, 0, 0): true}
		var spawned: int = 0
		var last_fail_reason := ""
		for _i in range(80):
			spawn.queued_sink_tier = 0
			spawn.ensure_queued_tier(_green_phase(), rng)
			var result: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, occupied, {})
			if bool(result.get("ok", false)):
				occupied[result.get("cell")] = true
				spawn.consume_queued_tier()
				spawned += 1
			else:
				last_fail_reason = String(result.get("reason", ""))
				_runner.assert_eq(last_fail_reason, "no_valid_cell", "SR7 fail is no_valid_cell")
				_runner.assert_true(spawn.queued_sink_tier > 0, "SR7 does not consume on fail")
				break
		_runner.assert_true(spawned >= 12, "SR7 many consecutive spawns (%d)" % spawned)
		var freed: Array = []
		for cell in occupied.keys():
			if cell == Vector3i(0, 0, 0):
				continue
			freed.append(cell)
			if freed.size() >= 4:
				break
		for cell in freed:
			occupied.erase(cell)
		var recovered: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, occupied, {})
		_runner.assert_true(bool(recovered.get("ok", false)), "SR7 recovers after cells free")
	)

	_runner.run_case("late_endless_spawns_keep_working", func() -> void:
		var spawn = SinkSpawnSystem.new()
		spawn.configure(_sim_with_graph(), RunDefaults.mvp_config())
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		var occupied: Dictionary = {Vector3i(0, 0, 0): true}
		for index in range(24):
			spawn.queued_sink_tier = 0
			spawn.spawn_interval_index = index
			spawn.ensure_queued_tier(_mixed_phase(), rng)
			var result: Dictionary = spawn.try_spawn_dynamic_sink(_mixed_phase(), rng, occupied, {})
			_runner.assert_true(bool(result.get("ok", false)), "SR8 spawn %d ok" % index)
			occupied[result.get("cell")] = true
			spawn.consume_queued_tier()
			spawn.schedule_next(_mixed_phase(), rng, true)
			_runner.assert_true(spawn.next_spawn_in > 0.0, "SR8 next wait scheduled %d" % index)
			_runner.assert_true(spawn.queued_sink_tier > 0, "SR8 next type queued %d" % index)
	)

	_runner.run_case("active_sink_cap_defers_then_retries_when_capacity_frees", func() -> void:
		var director = _director_for_spawn()
		director.config.phases[0].active_sink_cap = 2
		director.config.phases[0].continuous_sink_spawning = false
		director.config.spawn_retry_delay = 1.5
		director._sim.sinks.non_failed_count = 2
		director._spawn_system.queued_sink_tier = 1
		director.next_spawn_in = 0.0
		director.spawn_retry_in = 0.0
		director._advance_spawn_timer(0.05)
		_runner.assert_true(director.spawn_retry_in > 0.0, "SR9 cap defers with retry")
		_runner.assert_eq(director._spawn_system.queued_sink_tier, 1, "SR9 pending spawn kept")
		_runner.assert_false(director.spawn_paused, "SR9 spawning stays enabled")
		director._sim.sinks.non_failed_count = 1
		director._advance_spawn_timer(director.spawn_retry_in + 0.05)
		_runner.assert_false(director.spawn_paused, "SR9 still enabled after drop")
		_runner.assert_true(
			director.next_spawn_in > 0.0 or director.spawn_retry_in > 0.0,
			"SR9 schedule continues after capacity frees",
		)
		_runner.assert_true(director._spawn_system.queued_sink_tier > 0, "SR9 still has a queued sink")
	)

	_runner.run_case("unzoned_requirement_relaxes_when_no_preferred_cell", func() -> void:
		var sim = _sim_with_graph()
		var config = RunDefaults.mvp_config()
		config.spawn_requires_placed_zone = true
		config.min_building_distance = 1
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config)
		var preferred: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, {}, {}, 0)
		_runner.assert_eq(preferred.size(), 0, "SR10 preferred zoned cells empty")
		var relaxed: Array[Dictionary] = finder.collect_spawn_attempts_with_fallback(1, {}, {})
		_runner.assert_true(relaxed.size() > 0, "SR10 fallback still places a sink")
		var spawn = SinkSpawnSystem.new()
		spawn.configure(sim, config)
		spawn.queued_sink_tier = 1
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		var result: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, {}, {})
		_runner.assert_true(bool(result.get("ok", false)), "SR10 spawn succeeds after relax")
	)

	_runner.run_case("building_distance_relaxes_when_only_close_cell_is_free", func() -> void:
		var sim = _sim_with_graph()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 2
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, config)
		var close := Vector3i(1, 0, 0)
		var occupied: Dictionary = _occupy_rect(20, 20, [close])
		var preferred: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(1, occupied, {}, 0)
		_runner.assert_eq(preferred.size(), 0, "SR11 close cell rejected at preferred distance")
		var relaxed: Array[Dictionary] = finder.collect_spawn_attempts_with_fallback(1, occupied, {})
		_runner.assert_eq(relaxed.size(), 1, "SR11 fallback uses the close cell")
		_runner.assert_eq(relaxed[0].get("cell"), close, "SR11 close cell placed")
	)

	_runner.run_case("topology_change_restores_candidates_after_block", func() -> void:
		var sim = _sim_with_graph()
		var graph = sim["graph"]
		var added: Array[int] = _fill_graph_with_sinks(graph, 20)
		_runner.assert_true(added.size() > 10, "SR12 blocked many cells")
		var spawn = SinkSpawnSystem.new()
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		spawn.configure(sim, config)
		spawn.queued_sink_tier = 1
		var rng := RandomNumberGenerator.new()
		var blocked: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, {}, {})
		_runner.assert_false(bool(blocked.get("ok", false)), "SR12 full graph fails")
		_runner.assert_eq(String(blocked.get("reason", "")), "no_valid_cell", "SR12 no cell")
		_runner.assert_eq(spawn.queued_sink_tier, 1, "SR12 queued kept")
		for cell in [Vector3i(2, 0, 0), Vector3i(-2, 0, 0), Vector3i(3, 1, 0), Vector3i(-3, 1, 0)]:
			var node = graph.get_node_at_cell(cell)
			if node != null:
				graph.remove_node(node.get_id())
		spawn.configure(sim, config)
		spawn.queued_sink_tier = 1
		var recovered: Dictionary = spawn.try_spawn_dynamic_sink(_green_phase(), rng, {}, {})
		_runner.assert_true(bool(recovered.get("ok", false)), "SR12 topology opening recovers")
	)

	_runner.run_case("repeated_failed_attempts_keep_retrying", func() -> void:
		var director = _director_for_spawn()
		director.config.spawn_retry_delay = 0.5
		director.config.min_building_distance = 1
		_fill_graph_with_sinks(director._sim.graph, 20)
		director.refresh_spawn_grid_bounds()
		director._spawn_system.queued_sink_tier = 1
		director.next_spawn_in = 0.0
		director.spawn_retry_in = 0.0
		for index in range(6):
			director._advance_spawn_timer(director.spawn_retry_in + 0.05)
			_runner.assert_false(director.spawn_paused, "SR13 spawn stays enabled %d" % index)
			_runner.assert_true(director.spawn_retry_in > 0.0, "SR13 retry scheduled %d" % index)
			_runner.assert_eq(director._spawn_system.queued_sink_tier, 1, "SR13 pending kept %d" % index)
	)


func _director_for_spawn():
	var director = RunDirector.new()
	var config = RunDefaults.mvp_config()
	config.spawn_retry_delay = 1.5
	config.phases[0].continuous_sink_spawning = false
	director.config = config
	director.run_state = RunState.State.RUNNING
	director.configure(_sim_with_graph())
	director.refresh_spawn_grid_bounds()
	return director


func _fill_graph_with_sinks(graph, half: int) -> Array[int]:
	var added: Array[int] = []
	for x in range(-half, half + 1):
		for y in range(-half, half + 1):
			if x == 0 and y == 0:
				continue
			var result = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(x, y, 0))
			if result != null and int(result.node_id) > 0:
				added.append(int(result.node_id))
	return added


class _UpgradeServiceStub:
	var state


class _SinkRegistryStub:
	var _ids: Array[int] = []
	var non_failed_count: int = 0

	func register(node_id: int) -> void:
		if node_id not in _ids:
			_ids.append(node_id)

	func get_all_sink_node_ids() -> Array[int]:
		return _ids

	func get_non_failed_sink_count() -> int:
		return non_failed_count
