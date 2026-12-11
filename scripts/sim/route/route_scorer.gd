extends RefCounted
class_name RouteScorer

const ProductionTimingConfig = preload("../generator/production_timing_config.gd")
const QueueCostEstimator = preload("../generator/queue_cost_estimator.gd")
const PacketMovementConfig = preload("../packet/packet_movement_config.gd")
const PowerLineTimingConfig = preload("../power_line_timing_config.gd")
const PathInterpolator = preload("../packet/path_interpolator.gd")


static func production_time_estimate(
	tier: int,
	generator_node_id: int = -1,
	modifiers = null,
	is_universal: bool = false,
) -> float:
	if modifiers != null and generator_node_id > 0:
		return modifiers.get_production_duration(tier, generator_node_id, is_universal)
	return ProductionTimingConfig.duration_for_tier(tier)


static func edge_distance_cells(path: Array[Vector3i]) -> int:
	if path.size() < 2:
		return -1
	return path.size() - 1


static func edge_travel_time(
	path: Array[Vector3i],
	tier: int,
	edge_id: int = -1,
	modifiers = null,
	wire_type: int = 0,
) -> float:
	if modifiers != null:
		return modifiers.get_edge_travel_time(path, tier, edge_id)
	if PathInterpolator.is_power_line_wire_type(wire_type):
		var processing: float = PowerLineTimingConfig.total_processing_time_for_tier(tier)
		var length: float = PathInterpolator.edge_length_cells(path, wire_type)
		if length < 0.0:
			return INF
		var speed: float = PacketMovementConfig.apply_power_line_travel_speed(
			PacketMovementConfig.speed_cells_per_second(tier)
		)
		if speed <= 0.0:
			return INF
		return processing + (length / speed)
	var distance: int = edge_distance_cells(path)
	if distance < 0:
		return INF
	var speed: float = PacketMovementConfig.speed_cells_per_second(tier)
	if speed <= 0.0:
		return INF
	return float(distance) / speed


static func total_wire_travel_time(
	graph,
	edge_ids: Array[int],
	tier: int,
	modifiers = null,
) -> float:
	var total: float = 0.0
	for edge_id in edge_ids:
		var edge = graph.get_edge(edge_id)
		if edge == null:
			return INF
		total += edge_travel_time(
			edge.get_grid_path(),
			tier,
			edge_id,
			modifiers,
			int(edge.get_wire_type()) if edge.has_method("get_wire_type") else 0,
		)
	return total


static func queue_start_delay(
	generator_system,
	generator_node_id: int,
	request_deadline: float,
	request_id: int,
	required_tier: int,
	modifiers = null,
	generators = null,
) -> float:
	if generator_system == null:
		return 0.0
	return QueueCostEstimator.estimate_queue_start_delay(
		generator_system,
		generator_node_id,
		request_deadline,
		request_id,
		required_tier,
		modifiers,
		generators,
	)


static func total_score(
	queue_start_delay: float,
	required_tier: int,
	wire_travel_time: float,
	generator_node_id: int = -1,
	modifiers = null,
	is_universal: bool = false,
) -> float:
	return (
		queue_start_delay
		+ production_time_estimate(required_tier, generator_node_id, modifiers, is_universal)
		+ wire_travel_time
	)
