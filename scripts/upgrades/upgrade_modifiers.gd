extends RefCounted
## Derived speed/duration multipliers from UpgradeState. Rebuilt on apply and load.
class_name UpgradeModifiers

const PacketMovementConfig = preload("../sim/packet/packet_movement_config.gd")
const ProductionTimingConfig = preload("../sim/generator/production_timing_config.gd")
const TransformerTimingConfig = preload("../sim/transformer/transformer_timing_config.gd")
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


func get_tier_powered_duration_multiplier(tier: int) -> float:
	return get_tier_power_value_multiplier(tier)


func get_tier_power_value_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	var level: int = _state.get_tier_duration_level(tier)
	return pow(1.0 + _balance.tier_duration_bonus_per_level, level)


func get_tier_packet_speed_multiplier(tier: int) -> float:
	if _state == null or _balance == null:
		return 1.0
	var level: int = _state.get_tier_packet_speed_level(tier)
	return pow(1.0 + _balance.tier_packet_speed_bonus_per_level, level)


func get_local_production_speed_multiplier(node_id: int) -> float:
	if _state == null or _balance == null or node_id <= 0:
		return 1.0
	var count: int = _state.get_local_speed_token_count(node_id)
	return pow(1.0 + _balance.local_production_speed_bonus, count)


## Base tier × global × tier-specific. Shared by movement and route scoring.
func get_effective_packet_speed(tier: int, _edge_id: int = -1) -> float:
	var base_speed: float = PacketMovementConfig.base_speed_cells_per_second(tier)
	return (
		base_speed
		* get_global_packet_speed_multiplier()
		* get_tier_packet_speed_multiplier(tier)
	)


func get_generator_type_duration_multiplier(is_universal: bool) -> float:
	if is_universal and _balance != null:
		return _balance.universal_generator_duration_multiplier
	return 1.0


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
		/ get_tier_packet_speed_multiplier(tier)
		/ get_local_production_speed_multiplier(generator_node_id)
	)


func get_transformer_processing_duration(input_tier: int, transformer_node_id: int) -> float:
	var base_duration: float = TransformerTimingConfig.base_duration_for_input_tier(input_tier)
	return (
		base_duration
		/ get_global_production_speed_multiplier()
		/ get_tier_packet_speed_multiplier(input_tier)
		/ get_local_production_speed_multiplier(transformer_node_id)
	)


func get_edge_travel_time(path: Array, tier: int, edge_id: int = -1) -> float:
	var distance: float = maxf(0.0, float(path.size() - 1)) if path.size() >= 2 else -1.0
	if distance < 0.0:
		return INF
	var speed: float = get_effective_packet_speed(tier, edge_id)
	if speed <= 0.0:
		return INF
	return distance / speed
