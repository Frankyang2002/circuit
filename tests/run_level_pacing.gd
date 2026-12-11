extends SceneTree
## Deterministic pacing fixture: one universal generator, six tier-1 sinks, shared trunk network.
## Usage: godot --headless --path <repo> -s res://tests/run_level_pacing.gd

const FIXED_STEP: float = 1.0 / 60.0
const PACING_SEED: int = 4242
const MAX_SIM_SECONDS: float = 900.0
const PROGRESS_TARGETS: Array[int] = [10, 20, 30, 50, 100]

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
var EnergyTier
var ProductionTimingConfig

var TransformerRegistry
var TransformerSystem


func _init() -> void:
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	if not _load_scripts():
		push_error("PACING: failed to load scripts")
		quit(1)
		return
	var summary: Dictionary = _run_pacing_fixture()
	print("PACING_SUMMARY %s" % JSON.stringify(summary))
	_write_summary_file(summary)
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
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	return GridGraph != null and SinkSystem != null and PacketSystemScript != null


func _run_pacing_fixture() -> Dictionary:
	var sim := _build_sim()
	var progression = sim.progression
	var metrics := {
		"seed": PACING_SEED,
		"time_to_first_demand": -1.0,
		"time_to_first_delivery": -1.0,
		"time_to_progress": {},
		"deliveries_per_minute": 0.0,
		"peak_active_sinks": 0,
		"peak_packets_in_transit": 0,
		"peak_packets_on_one_edge": 0,
		"generator_utilisation": 0.0,
		"total_sim_seconds": 0.0,
		"total_deliveries": 0,
	}
	for target in PROGRESS_TARGETS:
		metrics["time_to_progress"][str(target)] = -1.0

	var producing_samples: int = 0
	var total_samples: int = 0
	var deliveries: int = 0
	var sim_time: float = 0.0
	var done: bool = false

	while sim_time < MAX_SIM_SECONDS and not done:
		_tick(sim, FIXED_STEP)
		sim_time += FIXED_STEP
		total_samples += 1

		var active_sinks: int = _count_active_sinks(sim.sinks)
		metrics["peak_active_sinks"] = maxi(metrics["peak_active_sinks"], active_sinks)

		var in_transit: int = sim.sinks.get_in_transit_request_ids().size()
		metrics["peak_packets_in_transit"] = maxi(metrics["peak_packets_in_transit"], in_transit)

		metrics["peak_packets_on_one_edge"] = maxi(
			metrics["peak_packets_on_one_edge"],
			_max_edge_packet_count(sim.packet_system),
		)

		if _any_sink_requesting(sim.sinks) and metrics["time_to_first_demand"] < 0.0:
			metrics["time_to_first_demand"] = sim_time

		if deliveries < progression.total_progress:
			deliveries = progression.total_progress
			if metrics["time_to_first_delivery"] < 0.0:
				metrics["time_to_first_delivery"] = sim_time
			for target in PROGRESS_TARGETS:
				var key := str(target)
				if metrics["time_to_progress"][key] < 0.0 and progression.total_progress >= target:
					metrics["time_to_progress"][key] = sim_time

		if sim.generator_system.get_primary_producing_job(sim.gen_id) != null:
			producing_samples += 1
		elif not sim.generator_system.get_ready_release_candidates().is_empty():
			producing_samples += 1

		if progression.total_progress >= 100:
			done = true

	metrics["total_sim_seconds"] = sim_time
	metrics["total_deliveries"] = progression.total_progress
	if sim_time > 0.0:
		metrics["deliveries_per_minute"] = float(progression.total_progress) / sim_time * 60.0
	if total_samples > 0:
		metrics["generator_utilisation"] = float(producing_samples) / float(total_samples)
	return metrics


func _build_sim() -> Dictionary:
	var graph = GridGraph.new()
	var generators = GeneratorRegistry.new()
	var sinks = SinkSystem.new()
	sinks.timing.powered_duration = 10.0
	sinks.timing.initial_duration_jitter_fraction = 0.0
	sinks.timing.failure_countdown = 20.0
	sinks.random.set_seed(PACING_SEED)

	var sim = {
		"graph": graph,
		"generators": generators,
		"sinks": sinks,
		"binding": null,
		"placement": null,
		"upgrade_service": null,
	}

	var transformer_system = TransformerSystem.new()
	var transformers = TransformerRegistry.new()
	sim["transformers"] = transformers
	sim["transformer_system"] = transformer_system
	transformer_system.configure(sim)

	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system

	var dispatcher = DemandDispatcherScript.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher

	var packet_system = PacketSystemScript.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system

	var score_config = PowerScoreConfig.new()
	if score_config == null:
		score_config = PowerScoreConfig.new()
	var progression = ProgressionSystem.new()
	progression.configure(sim, RewardProgressionConfig.build_library(), score_config)
	sinks.delivery_completed.connect(progression.on_delivery_completed)
	sim["progression"] = progression

	var gen_node = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var hub = graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(1, 0, 0))
	_add_edge(graph, gen_node.node_id, hub.node_id, _orthogonal_path(Vector3i(0, 0, 0), Vector3i(1, 0, 0)))

	var sink_cells: Array[Vector3i] = [
		Vector3i(3, -2, 0),
		Vector3i(3, -1, 0),
		Vector3i(3, 0, 0),
		Vector3i(3, 1, 0),
		Vector3i(3, 2, 0),
		Vector3i(3, 3, 0),
	]
	for cell in sink_cells:
		var sink_node = graph.add_node(GraphNodeKind.Kind.SINK, cell)
		_add_edge(
			graph,
			hub.node_id,
			sink_node.node_id,
			_orthogonal_path(Vector3i(1, 0, 0), cell),
		)
		sinks.register_sink(sink_node.node_id, 1, 0.001)

	generators.register_generator(gen_node.node_id, EnergyTier.all_tiers(), true, 1, true)
	generator_system.on_generator_registered(gen_node.node_id, 1)
	sim["gen_id"] = gen_node.node_id
	return sim


func _orthogonal_path(from_cell: Vector3i, to_cell: Vector3i) -> Array[Vector3i]:
	var path: Array[Vector3i] = [from_cell]
	var cursor := from_cell
	while cursor.x != to_cell.x:
		cursor = Vector3i(
			cursor.x + signi(to_cell.x - cursor.x),
			cursor.y,
			cursor.z,
		)
		path.append(cursor)
	while cursor.y != to_cell.y:
		cursor = Vector3i(
			cursor.x,
			cursor.y + signi(to_cell.y - cursor.y),
			cursor.z,
		)
		path.append(cursor)
	return path


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return graph.add_edge(from_id, to_id, path).edge_id


func _tick(sim: Dictionary, delta: float) -> void:
	sim.sinks.advance(delta)
	sim.dispatcher.advance(delta)
	sim.generator_system.advance(delta)
	sim.packet_system.advance(delta)


func _count_active_sinks(sinks) -> int:
	var count: int = 0
	for sink_id in sinks.get_all_sink_node_ids():
		var runtime = sinks.get_runtime_state(sink_id)
		if runtime == null:
			continue
		if runtime.state != SinkState.State.FAILED:
			count += 1
	return count


func _any_sink_requesting(sinks) -> bool:
	for sink_id in sinks.get_all_sink_node_ids():
		var runtime = sinks.get_runtime_state(sink_id)
		if runtime == null:
			continue
		if runtime.state == SinkState.State.REQUESTING or runtime.state == SinkState.State.CRITICAL:
			return true
	return false


func _max_edge_packet_count(packet_system) -> int:
	var max_count: int = 0
	var snapshot: Dictionary = packet_system.get_congestion_metrics_snapshot()
	for edge_key in snapshot.keys():
		var metrics = snapshot[edge_key]
		if metrics is Dictionary:
			max_count = maxi(max_count, int(metrics.get("packet_count", 0)))
	return max_count


func _write_summary_file(summary: Dictionary) -> void:
	var path := ProjectSettings.globalize_path("res://tests/level_pacing_results.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(summary, "\t"))
	file.close()
