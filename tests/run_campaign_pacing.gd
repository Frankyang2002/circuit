extends SceneTree
## Deterministic campaign pacing for Levels 1-3 using real level configs and sim subsystems.

const FIXED_STEP: float = 1.0 / 60.0
const PACING_SEED: int = 4242
const MAX_SIM_SECONDS: float = 1200.0

const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var SinkSpawnSystem
var SpawnPositionFinder

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var PacketSystemScript
var ProgressionSystem
var RewardProgressionConfig
var PowerScoreConfig
var SinkState
var TransformerRegistry
var TransformerSystem
var UpgradeServiceScript


func _init() -> void:
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	if not _load_scripts():
		push_error("CAMPAIGN_PACING: failed to load scripts")
		quit(1)
		return
	var summaries: Array[Dictionary] = []
	for level_id in [&"first_connection", &"separate_supplies", &"growing_grid"]:
		var level = LevelPresets.get_by_id(level_id)
		if level == null:
			continue
		summaries.append(_run_level(level))
	for summary in summaries:
		print("CAMPAIGN_PACING %s" % JSON.stringify(summary))
	_write_results(summaries)
	quit(0)


func _load_scripts() -> bool:
	var root_dir := ProjectSettings.globalize_path("res://")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	var prog_dir := root_dir.path_join("scripts/progression/")
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	ProgressionSystem = load(prog_dir.path_join("progression_system.gd"))
	RewardProgressionConfig = load(prog_dir.path_join("reward_progression_config.gd"))
	PowerScoreConfig = load(root_dir.path_join("scripts/balance/power_score_config.gd"))
	SinkState = load(sim_dir.path_join("sink/sink_state.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	UpgradeServiceScript = load(root_dir.path_join("scripts/upgrades/upgrade_service.gd"))
	SinkSpawnSystem = load(root_dir.path_join("scripts/run/sink_spawn_system.gd"))
	SpawnPositionFinder = load(root_dir.path_join("scripts/run/spawn_position_finder.gd"))
	return GridGraph != null and SinkSystem != null and SinkSpawnSystem != null


func _run_level(level) -> Dictionary:
	var config := LevelRunBuilder.build_run_config(level)
	var sim := _build_sim(config, level)
	var progression = sim.progression
	progression.super_rewards_enabled = config.super_rewards_enabled
	var reward_flags := {"minor": false, "major": false}
	progression.milestone_triggered.connect(func(data: Dictionary) -> void:
		var reward_type: int = int(data.get("reward_type", -1))
		if reward_type == RewardType.Type.MINOR:
			reward_flags["minor"] = true
		elif reward_type == RewardType.Type.MAJOR:
			reward_flags["major"] = true
	)
	var metrics := {
		"level_id": String(level.level_id),
		"seed": PACING_SEED,
		"time_to_first_demand": -1.0,
		"time_to_first_delivery": -1.0,
		"time_to_first_minor_reward": -1.0,
		"time_to_first_major_reward": -1.0,
		"phase_transition_times": [],
		"completion_time": -1.0,
		"peak_active_sinks": 0,
		"peak_requesting_sinks": 0,
		"failures": 0,
		"completed": false,
		"total_sim_seconds": 0.0,
	}
	var phase_index: int = 0
	var sim_time: float = 0.0
	var deliveries_seen: int = 0
	sim.sinks.set_run_grace_active(true)
	while sim_time < MAX_SIM_SECONDS:
		sim.sinks.advance(FIXED_STEP)
		sim.dispatcher.advance(FIXED_STEP)
		sim.generator_system.advance(FIXED_STEP)
		sim.packet_system.advance(FIXED_STEP)
		_advance_spawn(sim, config, phase_index, FIXED_STEP)
		_auto_resolve_rewards(sim)
		sim_time += FIXED_STEP
		metrics["peak_active_sinks"] = maxi(
			metrics["peak_active_sinks"],
			sim.sinks.get_non_failed_sink_count(),
		)
		var requesting: int = _count_requesting(sim.sinks)
		metrics["peak_requesting_sinks"] = maxi(metrics["peak_requesting_sinks"], requesting)
		if requesting > 0 and metrics["time_to_first_demand"] < 0.0:
			metrics["time_to_first_demand"] = sim_time
		if progression.total_progress > deliveries_seen:
			deliveries_seen = progression.total_progress
			if metrics["time_to_first_delivery"] < 0.0:
				metrics["time_to_first_delivery"] = sim_time
		if reward_flags["minor"] and metrics["time_to_first_minor_reward"] < 0.0:
			metrics["time_to_first_minor_reward"] = sim_time
		if reward_flags["major"] and metrics["time_to_first_major_reward"] < 0.0:
			metrics["time_to_first_major_reward"] = sim_time
		var next_phase: int = _phase_index_for_progress(config, progression.total_progress)
		if next_phase > phase_index:
			metrics["phase_transition_times"].append(sim_time)
			phase_index = next_phase
			_apply_phase(sim, config, phase_index)
			_schedule_next_spawn(sim, config, phase_index)
		metrics["failures"] = sim.sinks.get_dead_sink_count()
		if progression.total_progress >= config.star_3_score and config.star_3_score > 0:
			metrics["completed"] = true
			metrics["completion_time"] = sim_time
			break
	metrics["total_sim_seconds"] = sim_time
	return metrics


func _build_sim(config, level) -> Dictionary:
	var graph = GridGraph.new()
	var generators = GeneratorRegistry.new()
	var sinks = SinkSystem.new()
	sinks.timing.initial_duration_jitter_fraction = 0.0
	sinks.random.set_seed(PACING_SEED)
	var halves := _grid_half_extents(level)
	var spawn_system = SinkSpawnSystem.new()
	var position_finder = SpawnPositionFinder.new()
	var rng = RandomNumberGenerator.new()
	rng.seed = PACING_SEED
	var sim = {
		"graph": graph,
		"generators": generators,
		"sinks": sinks,
		"binding": null,
		"placement": null,
		"upgrade_service": null,
		"transformers": TransformerRegistry.new(),
		"spawn_system": spawn_system,
		"position_finder": position_finder,
		"spawn_rng": rng,
		"next_spawn_in": 0.0,
		"generators_by_tier": {},
		"universal_gen_id": -1,
	}
	spawn_system.configure(sim, config, halves.x, halves.y)
	position_finder.configure(sim, config, halves.x, halves.y)
	var transformer_system = TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system
	var dispatcher = DemandDispatcherScript.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	var packet_system = PacketSystemScript.new()
	root.add_child(packet_system)
	packet_system.configure(sim)
	sim["packet_system"] = packet_system
	var score_config = PowerScoreConfig.new()
	var progression = ProgressionSystem.new()
	progression.configure(sim, RewardProgressionConfig.build_library(), score_config)
	sinks.delivery_completed.connect(progression.on_delivery_completed)
	sim["progression"] = progression
	var upgrade_service = UpgradeServiceScript.new()
	root.add_child(upgrade_service)
	upgrade_service.configure(sim)
	if not level.phases.is_empty():
		upgrade_service.set_campaign_allowed_upgrades(level.phases[0].allowed_upgrade_ids)
	sim["upgrade_service"] = upgrade_service
	_wire_starting_network(sim, config, level)
	_apply_phase(sim, config, 0)
	_schedule_next_spawn(sim, config, 0)
	return sim


func _grid_half_extents(level) -> Vector2i:
	var map_def = level.map_definition
	if map_def == null:
		return Vector2i(5, 3)
	return Vector2i((map_def.grid_width - 1) / 2, (map_def.grid_height - 1) / 2)


func _wire_starting_network(sim: Dictionary, config, level) -> void:
	match String(level.level_id):
		"first_connection":
			var gen_id := _add_generator(sim, Vector3i(0, 0, 0), true, 1)
			for sink_config in config.starting_sinks:
				_add_sink_from_config(sim, sink_config, gen_id, true)
		_:
			for gen_config in config.starting_generators:
				if gen_config == null:
					continue
				var gen_id := _add_generator(
					sim,
					gen_config.get_cell(),
					gen_config.is_universal,
					gen_config.tier,
				)
				if gen_config.is_universal:
					sim.universal_gen_id = gen_id
				else:
					sim.generators_by_tier[gen_config.tier] = gen_id
			for sink_config in config.starting_sinks:
				if sink_config == null:
					continue
				var gen_id: int = _generator_for_tier(sim, sink_config.tier)
				_add_sink_from_config(sim, sink_config, gen_id, true)


func _add_sink_from_config(sim: Dictionary, sink_config, gen_id: int, is_starting: bool) -> void:
	_add_sink(
		sim,
		sink_config.get_cell(),
		sink_config.tier,
		sink_config.initial_powered_duration,
		is_starting,
		gen_id,
	)


func _generator_for_tier(sim: Dictionary, tier: int) -> int:
	if sim.universal_gen_id >= 0:
		return sim.universal_gen_id
	if sim.generators_by_tier.has(tier):
		return int(sim.generators_by_tier[tier])
	for gen_id in sim.generators_by_tier.values():
		return int(gen_id)
	return -1


func _advance_spawn(sim: Dictionary, config, phase_index: int, delta: float) -> void:
	if phase_index < 0 or phase_index >= config.phases.size():
		return
	var phase = config.phases[phase_index]
	if sim.sinks.get_non_failed_sink_count() >= phase.active_sink_cap:
		return
	sim.next_spawn_in -= delta
	if sim.next_spawn_in > 0.0:
		return
	var occupied := _occupied_cells(sim)
	var spawn_result: Dictionary = sim.spawn_system.try_spawn_dynamic_sink(
		phase,
		sim.spawn_rng,
		occupied,
	)
	if not spawn_result.get("ok", false):
		_schedule_next_spawn(sim, config, phase_index)
		return
	var tier: int = int(spawn_result.get("tier", 1))
	var cell: Vector3i = spawn_result.get("cell", Vector3i.ZERO)
	var gen_id: int = _generator_for_tier(sim, tier)
	if gen_id < 0:
		_schedule_next_spawn(sim, config, phase_index)
		return
	var grace: float = 15.0
	if config.dynamic_sink_initial_powered_duration >= 0.0:
		grace = config.dynamic_sink_initial_powered_duration
	_add_sink(sim, cell, tier, grace, false, gen_id)
	_schedule_next_spawn(sim, config, phase_index)


func _schedule_next_spawn(sim: Dictionary, config, phase_index: int) -> void:
	if phase_index < 0 or phase_index >= config.phases.size():
		return
	var phase = config.phases[phase_index]
	sim.next_spawn_in = sim.spawn_rng.randf_range(phase.spawn_interval_min, phase.spawn_interval_max)


func _occupied_cells(sim: Dictionary) -> Dictionary:
	var occupied: Dictionary = {}
	for node_id in sim.graph.get_all_node_ids():
		var node = sim.graph.get_node(node_id)
		if node == null:
			continue
		var kind = node.get_kind()
		if kind in [GraphNodeKind.Kind.GENERATOR, GraphNodeKind.Kind.SINK, GraphNodeKind.Kind.TRANSFORMER]:
			occupied[node.get_anchor_cell()] = true
	return occupied


func _add_generator(sim: Dictionary, cell: Vector3i, universal: bool, tier: int) -> int:
	var node = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, cell)
	if universal:
		sim.generators.register_universal_generator(node.node_id, true, 1)
	else:
		sim.generators.register_dedicated_generator(node.node_id, tier, true, 1)
	sim.generator_system.on_generator_registered(node.node_id, 1)
	return node.node_id


func _add_sink(
	sim: Dictionary,
	cell: Vector3i,
	tier: int,
	grace: float,
	is_starting: bool,
	gen_id: int,
) -> void:
	var sink_node = sim.graph.add_node(GraphNodeKind.Kind.SINK, cell)
	var gen_cell: Vector3i = sim.graph.get_node(gen_id).get_anchor_cell()
	_connect_orthogonal(sim.graph, gen_id, sink_node.node_id, gen_cell, cell)
	sim.sinks.register_sink(
		sink_node.node_id,
		tier,
		grace,
		{"is_starting_sink": is_starting},
	)


func _connect_orthogonal(graph, from_id: int, to_id: int, from_cell: Vector3i, to_cell: Vector3i) -> void:
	var path: Array[Vector3i] = [from_cell]
	var cursor := from_cell
	while cursor.x != to_cell.x:
		cursor = Vector3i(cursor.x + signi(to_cell.x - cursor.x), cursor.y, cursor.z)
		path.append(cursor)
	while cursor.y != to_cell.y:
		cursor = Vector3i(cursor.x, cursor.y + signi(to_cell.y - cursor.y), cursor.z)
		path.append(cursor)
	graph.add_edge(from_id, to_id, path)


func _apply_phase(sim: Dictionary, config, phase_index: int) -> void:
	if phase_index < 0 or phase_index >= config.phases.size():
		return
	var phase = config.phases[phase_index]
	sim.sinks.set_phase_demand_multipliers(
		phase.sink_powered_duration_multiplier,
		phase.request_deadline_multiplier,
	)


func _phase_index_for_progress(config, progress: int) -> int:
	var index: int = 0
	for i in range(config.phases.size()):
		var phase = config.phases[i]
		if i == 0:
			index = 0
			continue
		if progress >= phase.progress_threshold:
			index = i
	return index


func _count_requesting(sinks) -> int:
	var count: int = 0
	for sink_id in sinks.get_all_sink_node_ids():
		var runtime = sinks.get_runtime_state(sink_id)
		if runtime == null:
			continue
		if runtime.state == SinkState.State.REQUESTING or runtime.state == SinkState.State.CRITICAL:
			count += 1
	return count


func _auto_resolve_rewards(sim: Dictionary) -> void:
	var progression = sim.progression
	var upgrade_service = sim.upgrade_service
	if progression == null or upgrade_service == null:
		return
	var entry = progression.peek_current_reward_entry()
	if entry == null:
		return
	var candidates: Array = upgrade_service.get_candidates_for_entry(entry)
	if candidates.is_empty():
		return
	progression.resolve_current_reward_by_upgrade_id(String(candidates[0]))


func _write_results(summaries: Array[Dictionary]) -> void:
	var path := ProjectSettings.globalize_path("res://tests/campaign_pacing_results.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(summaries, "\t"))
	file.close()
