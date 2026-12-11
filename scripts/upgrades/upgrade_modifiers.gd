extends RefCounted
## Derived speed/duration multipliers from UpgradeState. Rebuilt on apply and load.
class_name UpgradeModifiers

const PacketMovementConfig = preload("../sim/packet/packet_movement_config.gd")
const ProductionTimingConfig = preload("../sim/generator/production_timing_config.gd")
const TransformerTimingConfig = preload("../sim/transformer/transformer_timing_config.gd")
const PowerLineTimingConfig = preload("../sim/power_line_timing_config.gd")
const SinkPoweredDurationConfig = preload("../sim/sink/sink_powered_duration_config.gd")
const PathInterpolator = preload("../sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("../sim/graph/grid_graph_edge.gd")
const UpgradeBalanceConfig = preload("upgrade_balance_config.gd")
const UpgradeType = preload("upgrade_type.gd")

var _state
var _balance: UpgradeBalanceConfig
var _graph = null


func configure(state, balance: UpgradeBalanceConfig, graph = null) -> void:
	_state = state
	_balance = balance if balance != null else UpgradeBalanceConfig.new()
	_graph = graph


func get_global_production_speed_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(1.0 + _balance.global_production_speed_bonus_per_level, _state.global_production_speed_level)


func get_global_packet_speed_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(1.0 + _balance.global_packet_speed_bonus_per_level, _state.global_packet_speed_level)


func get_transformer_speed_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(1.0 + _balance.global_transformer_speed_bonus_per_level, _state.global_packet_speed_level)


func get_packet_score_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(1.0 + _balance.global_duration_score_bonus_per_level, _state.global_duration_level)


func get_duration_bonus_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(1.0 + _balance.global_duration_bonus_per_level, _state.global_duration_level)


func get_production_sink_duration_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 - _balance.global_production_duration_penalty_per_level,
		_state.global_production_speed_level,
	)


func get_transport_sink_duration_multiplier() -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 - _balance.global_transport_duration_penalty_per_level,
		_state.global_packet_speed_level,
	)


func get_global_powered_duration_multiplier() -> float:
	return (
		get_duration_bonus_multiplier()
		* get_production_sink_duration_multiplier()
		* get_transport_sink_duration_multiplier()
	)


func get_tier_duration_bonus_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 + _balance.global_duration_bonus_per_level,
		_state.get_tier_duration_level(tier),
	)


func get_tier_production_speed_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 + _balance.global_production_speed_bonus_per_level,
		_state.get_tier_production_speed_level(tier),
	)


func get_tier_packet_speed_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 + _balance.global_packet_speed_bonus_per_level,
		_state.get_tier_packet_speed_level(tier),
	)


func get_tier_production_sink_duration_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 - _balance.global_production_duration_penalty_per_level,
		_state.get_tier_production_speed_level(tier),
	)


func get_tier_transport_sink_duration_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 - _balance.infrastructure_efficiency_duration_penalty_per_level,
		_state.get_tier_packet_speed_level(tier),
	)


func get_tier_infrastructure_efficiency(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 + _balance.infrastructure_efficiency_bonus_per_level,
		_state.get_tier_packet_speed_level(tier),
	)


func get_infrastructure_efficiency(tier: int) -> float:
	return get_transformer_speed_multiplier() * get_tier_infrastructure_efficiency(tier)


func get_tier_transformer_speed_multiplier(tier: int) -> float:
	return get_tier_infrastructure_efficiency(tier)


func get_tier_powered_duration_multiplier(tier: int) -> float:
	return (
		get_global_powered_duration_multiplier()
		* get_tier_duration_bonus_multiplier(tier)
		* get_tier_production_sink_duration_multiplier(tier)
		* get_tier_transport_sink_duration_multiplier(tier)
	)


func get_powered_duration_for_tier(tier: int) -> float:
	return SinkPoweredDurationConfig.base_duration_for_tier(tier) * get_tier_powered_duration_multiplier(tier)


func get_score_for_tier(tier: int, base_score: int) -> int:
	return maxi(1, roundi(float(base_score) * get_packet_score_multiplier_for_tier(tier)))


func get_packet_score_multiplier_for_tier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	return pow(
		1.0 + _balance.global_duration_score_bonus_per_level,
		_state.global_duration_level + _state.get_tier_duration_level(tier),
	)


func get_local_production_speed_multiplier(node_id: int) -> float:
	if _state == null or _balance == null or node_id <= 0:
		return 1.0
	var count: int = _state.get_local_speed_token_count(node_id)
	return pow(1.0 + _balance.local_production_speed_bonus, count)


## Base tier × transport. Shared by movement and route scoring.
func get_effective_packet_speed(tier: int, _edge_id: int = -1) -> float:
	var base_speed: float = PacketMovementConfig.base_speed_cells_per_second(tier)
	return base_speed * get_global_packet_speed_multiplier() * get_tier_packet_speed_multiplier(tier)


func get_universal_production_speed_multiplier(is_universal: bool) -> float:
	if is_universal and _balance != null:
		return maxf(0.001, _balance.universal_generator_production_speed_multiplier)
	return 1.0


func get_generator_type_duration_multiplier(is_universal: bool) -> float:
	return 1.0 / get_universal_production_speed_multiplier(is_universal)


func get_production_duration(
	tier: int,
	generator_node_id: int,
	is_universal: bool,
) -> float:
	var base_duration: float = ProductionTimingConfig.base_duration_for_tier(tier)
	return (
		base_duration
		* get_generator_type_duration_multiplier(is_universal)
		/ get_global_production_speed_multiplier()
		/ get_tier_production_speed_multiplier(tier)
		/ get_local_production_speed_multiplier(generator_node_id)
	)


func get_transformer_processing_duration(input_tier: int, transformer_node_id: int) -> float:
	var base_duration: float = TransformerTimingConfig.base_duration_for_input_tier(input_tier)
	return (
		base_duration
		/ maxf(0.001, get_infrastructure_efficiency(input_tier))
		/ get_local_production_speed_multiplier(transformer_node_id)
	)


func get_power_line_load_duration(tier: int) -> float:
	return (
		PowerLineTimingConfig.load_time_for_tier(tier)
		/ maxf(0.001, get_infrastructure_efficiency(tier))
	)


func get_power_line_unload_duration(tier: int) -> float:
	return (
		PowerLineTimingConfig.unload_time_for_tier(tier)
		/ maxf(0.001, get_infrastructure_efficiency(tier))
	)


func get_power_line_processing_duration(tier: int) -> float:
	return get_power_line_load_duration(tier) + get_power_line_unload_duration(tier)


func get_transformer_conversion_duration(
	input_tier: int,
	output_tier: int,
	transformer_node_id: int,
) -> float:
	var total: float = 0.0
	for from_tier in TransformerTimingConfig.hop_from_tiers(input_tier, output_tier):
		total += get_transformer_processing_duration(from_tier, transformer_node_id)
	return total


func get_edge_travel_time(path: Array, tier: int, edge_id: int = -1) -> float:
	var typed_path: Array[Vector3i] = []
	for cell in path:
		typed_path.append(cell)
	if _is_power_line_edge(edge_id):
		var processing: float = get_power_line_processing_duration(tier)
		var length: float = PathInterpolator.edge_length_cells(
			typed_path,
			GridGraphEdge.WireType.POWER_LINE,
		)
		if length < 0.0:
			return INF
		var line_speed: float = PacketMovementConfig.apply_power_line_travel_speed(
			get_effective_packet_speed(tier, edge_id)
		)
		if line_speed <= 0.0:
			return INF
		return processing + (length / line_speed)
	var distance: float = maxf(0.0, float(path.size() - 1)) if path.size() >= 2 else -1.0
	if distance < 0.0:
		return INF
	var speed: float = get_effective_packet_speed(tier, edge_id)
	if speed <= 0.0:
		return INF
	return distance / speed


func _is_power_line_edge(edge_id: int) -> bool:
	if _graph == null or edge_id <= 0:
		return false
	var edge = _graph.get_edge(edge_id)
	if edge == null or not edge.has_method("get_wire_type"):
		return false
	return PathInterpolator.is_power_line_wire_type(int(edge.get_wire_type()))
