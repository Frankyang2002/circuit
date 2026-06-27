extends RefCounted
class_name UpgradeState

const EnergyTier = preload("../sim/energy/energy_tier.gd")

var tier_duration_level: Dictionary = {}
var tier_packet_speed_level: Dictionary = {}
var global_production_speed_level: int = 0
var global_packet_speed_level: int = 0
var local_speed_token_count_by_node: Dictionary = {}
var local_assignment_generation_by_node: Dictionary = {}
var _next_infrastructure_generation: int = 1

var run_seed: int = 12345
var reward_generation_counter: int = 0
var zone_tier_by_cell: Dictionary = {}


static func cell_key(cell: Vector3i) -> String:
	return "%d,%d,%d" % [cell.x, cell.y, cell.z]


func get_zone_tier(cell: Vector3i) -> int:
	return int(zone_tier_by_cell.get(cell_key(cell), 0))


func set_zone_tier(cell: Vector3i, tier: int) -> void:
	if tier <= 0:
		zone_tier_by_cell.erase(cell_key(cell))
	else:
		zone_tier_by_cell[cell_key(cell)] = tier


func clear_zones() -> void:
	zone_tier_by_cell.clear()


func register_infrastructure_node(node_id: int) -> int:
	var generation: int = _next_infrastructure_generation
	_next_infrastructure_generation += 1
	local_assignment_generation_by_node[node_id] = generation
	return generation


func remove_infrastructure_node(node_id: int) -> void:
	# Local speed token counts are discarded on unregister; tokens are not refunded.
	local_speed_token_count_by_node.erase(node_id)
	local_assignment_generation_by_node.erase(node_id)


func get_tier_duration_level(tier: int) -> int:
	return int(tier_duration_level.get(tier, 0))


func get_tier_packet_speed_level(tier: int) -> int:
	return int(tier_packet_speed_level.get(tier, 0))


func increment_tier_duration_level(tier: int) -> void:
	tier_duration_level[tier] = get_tier_duration_level(tier) + 1


func increment_tier_packet_speed_level(tier: int) -> void:
	tier_packet_speed_level[tier] = get_tier_packet_speed_level(tier) + 1


func get_local_speed_token_count(node_id: int) -> int:
	return int(local_speed_token_count_by_node.get(node_id, 0))


func add_local_speed_token(node_id: int) -> void:
	local_speed_token_count_by_node[node_id] = get_local_speed_token_count(node_id) + 1


func to_dictionary() -> Dictionary:
	return {
		"tier_duration_level": tier_duration_level.duplicate(),
		"tier_packet_speed_level": tier_packet_speed_level.duplicate(),
		"global_production_speed_level": global_production_speed_level,
		"global_packet_speed_level": global_packet_speed_level,
		"local_speed_token_count_by_node": local_speed_token_count_by_node.duplicate(),
		"local_assignment_generation_by_node": local_assignment_generation_by_node.duplicate(),
		"next_infrastructure_generation": _next_infrastructure_generation,
		"run_seed": run_seed,
		"reward_generation_counter": reward_generation_counter,
		"zone_tier_by_cell": zone_tier_by_cell.duplicate(),
	}


func load_from_dictionary(data: Dictionary) -> void:
	tier_duration_level = data.get("tier_duration_level", {}).duplicate()
	tier_packet_speed_level = data.get("tier_packet_speed_level", {}).duplicate()
	global_production_speed_level = int(data.get("global_production_speed_level", 0))
	global_packet_speed_level = int(data.get("global_packet_speed_level", 0))
	local_speed_token_count_by_node = data.get("local_speed_token_count_by_node", {}).duplicate()
	local_assignment_generation_by_node = data.get(
		"local_assignment_generation_by_node", {}
	).duplicate()
	_next_infrastructure_generation = int(data.get("next_infrastructure_generation", 1))
	run_seed = int(data.get("run_seed", 12345))
	reward_generation_counter = int(data.get("reward_generation_counter", 0))
	zone_tier_by_cell = data.get("zone_tier_by_cell", {}).duplicate()
