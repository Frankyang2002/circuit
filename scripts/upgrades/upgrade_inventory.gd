extends RefCounted
class_name UpgradeInventory

const EnergyTier = preload("../sim/energy/energy_tier.gd")

signal inventory_changed()

var standard_wire_length: int = 0
var power_line_count: int = 0
var production_speed_tokens: int = 0
var generator_tokens_by_tier: Dictionary = {}
var generic_step_up_tokens: int = 0
var generic_step_down_tokens: int = 0
var universal_generator_tokens: int = 0
var zone_tokens_by_tier: Dictionary = {}
var demolish_tokens: int = 0


func get_wire_length() -> int:
	return standard_wire_length


func get_power_line_count() -> int:
	return power_line_count


func consume_power_line(amount: int = 1) -> bool:
	if amount <= 0:
		return true
	if power_line_count < amount:
		return false
	power_line_count -= amount
	inventory_changed.emit()
	return true


func grant_power_line(amount: int = 1) -> void:
	if amount <= 0:
		return
	power_line_count += amount
	inventory_changed.emit()


func consume_wire_length(amount: int) -> bool:
	if amount <= 0:
		return true
	if standard_wire_length < amount:
		return false
	standard_wire_length -= amount
	inventory_changed.emit()
	return true


func set_initial_values(standard_wire: int) -> void:
	standard_wire_length = maxi(0, standard_wire)


func notify_inventory_changed() -> void:
	inventory_changed.emit()


func grant_wire_length(amount: int) -> void:
	if amount <= 0:
		return
	standard_wire_length += amount
	inventory_changed.emit()


func grant_transformer_pair() -> bool:
	generic_step_up_tokens += 1
	generic_step_down_tokens += 1
	inventory_changed.emit()
	return true


func get_generator_token_count(tier: int) -> int:
	return int(generator_tokens_by_tier.get(tier, generator_tokens_by_tier.get(str(tier), 0)))


func consume_generator_token(tier: int) -> bool:
	var count: int = get_generator_token_count(tier)
	if count <= 0:
		return false
	generator_tokens_by_tier[tier] = count - 1
	inventory_changed.emit()
	return true


func grant_generator_token(tier: int, amount: int = 1) -> void:
	generator_tokens_by_tier[tier] = get_generator_token_count(tier) + amount
	inventory_changed.emit()


func consume_step_up_token() -> bool:
	if generic_step_up_tokens <= 0:
		return false
	generic_step_up_tokens -= 1
	inventory_changed.emit()
	return true


func consume_step_down_token() -> bool:
	if generic_step_down_tokens <= 0:
		return false
	generic_step_down_tokens -= 1
	inventory_changed.emit()
	return true


func consume_universal_generator_token() -> bool:
	if universal_generator_tokens <= 0:
		return false
	universal_generator_tokens -= 1
	inventory_changed.emit()
	return true


func consume_speed_token() -> bool:
	if production_speed_tokens <= 0:
		return false
	production_speed_tokens -= 1
	inventory_changed.emit()
	return true


func grant_production_speed_tokens(amount: int) -> void:
	if amount <= 0:
		return
	production_speed_tokens += amount
	inventory_changed.emit()


func grant_universal_generator_tokens(amount: int) -> void:
	if amount <= 0:
		return
	universal_generator_tokens += amount
	inventory_changed.emit()


func refund_step_up_token() -> void:
	generic_step_up_tokens += 1
	inventory_changed.emit()


func refund_step_down_token() -> void:
	generic_step_down_tokens += 1
	inventory_changed.emit()


func refund_universal_generator_token() -> void:
	universal_generator_tokens += 1
	inventory_changed.emit()


func refund_generator_token(tier: int) -> void:
	grant_generator_token(tier, 1)


func get_zone_token_count(tier: int) -> int:
	return int(zone_tokens_by_tier.get(tier, zone_tokens_by_tier.get(str(tier), 0)))


func consume_zone_token(tier: int) -> bool:
	var count: int = get_zone_token_count(tier)
	if count <= 0:
		return false
	zone_tokens_by_tier[tier] = count - 1
	inventory_changed.emit()
	return true


func grant_zone_tokens(tier: int, amount: int) -> void:
	if amount <= 0:
		return
	zone_tokens_by_tier[tier] = get_zone_token_count(tier) + amount
	inventory_changed.emit()


func consume_demolish_token() -> bool:
	if demolish_tokens <= 0:
		return false
	demolish_tokens -= 1
	inventory_changed.emit()
	return true


func grant_demolish_tokens(amount: int = 1) -> void:
	if amount <= 0:
		return
	demolish_tokens += amount
	inventory_changed.emit()


func refund_speed_token() -> void:
	production_speed_tokens += 1
	inventory_changed.emit()


func count_for_slot(slot_id: String) -> int:
	match slot_id:
		"wire_standard":
			return standard_wire_length
		"power_line":
			return power_line_count
		"transformer_up":
			return generic_step_up_tokens
		"transformer_down":
			return generic_step_down_tokens
		"universal_generator":
			return universal_generator_tokens
		"speed_token":
			return production_speed_tokens
		"demolish":
			return demolish_tokens
		_:
			if slot_id.begins_with("generator_t"):
				return get_generator_token_count(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return get_zone_token_count(int(slot_id.substr("zone_t".length())))
	return 0


func consume_for_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard", "power_line", "speed_token":
			return true
		"transformer_up":
			return consume_step_up_token()
		"transformer_down":
			return consume_step_down_token()
		"universal_generator":
			return consume_universal_generator_token()
		"demolish":
			return consume_demolish_token()
		_:
			if slot_id.begins_with("generator_t"):
				return consume_generator_token(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return consume_zone_token(int(slot_id.substr("zone_t".length())))
	return false


func refund_for_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard", "power_line", "speed_token":
			return true
		"demolish":
			return false
		"transformer_up":
			refund_step_up_token()
			return true
		"transformer_down":
			refund_step_down_token()
			return true
		"universal_generator":
			refund_universal_generator_token()
			return true
		_:
			if slot_id.begins_with("generator_t"):
				refund_generator_token(int(slot_id.substr("generator_t".length())))
				return true
			if slot_id.begins_with("zone_t"):
				return false
	return false


func apply_starting_tokens_from_run(config) -> bool:
	if config == null:
		return false
	var changed: bool = false
	for tier in EnergyTier.all_tiers():
		var count: int = 0
		match tier:
			1:
				count = config.starting_generator_tokens_t1
			2:
				count = config.starting_generator_tokens_t2
			3:
				count = config.starting_generator_tokens_t3
			4:
				count = config.starting_generator_tokens_t4
			5:
				count = config.starting_generator_tokens_t5
		if count > 0:
			grant_generator_token(tier, count)
			changed = true
	if config.starting_universal_generator_tokens > 0:
		grant_universal_generator_tokens(config.starting_universal_generator_tokens)
		changed = true
	for _i in range(maxi(0, config.starting_step_up_transformer_tokens)):
		generic_step_up_tokens += 1
		changed = true
	for _i in range(maxi(0, config.starting_step_down_transformer_tokens)):
		generic_step_down_tokens += 1
		changed = true
	for tier in EnergyTier.all_tiers():
		var zone_count: int = 0
		match tier:
			1:
				zone_count = config.starting_zone_tokens_t1
			2:
				zone_count = config.starting_zone_tokens_t2
			3:
				zone_count = config.starting_zone_tokens_t3
			4:
				zone_count = config.starting_zone_tokens_t4
			5:
				zone_count = config.starting_zone_tokens_t5
		if zone_count > 0:
			grant_zone_tokens(tier, zone_count)
			changed = true
	if int(config.starting_demolish_tokens) > 0:
		grant_demolish_tokens(int(config.starting_demolish_tokens))
		changed = true
	if changed:
		notify_inventory_changed()
	return changed


func to_dictionary() -> Dictionary:
	return {
		"standard_wire_length": standard_wire_length,
		"power_line_count": power_line_count,
		"production_speed_tokens": production_speed_tokens,
		"generator_tokens_by_tier": generator_tokens_by_tier.duplicate(),
		"generic_step_up_tokens": generic_step_up_tokens,
		"generic_step_down_tokens": generic_step_down_tokens,
		"universal_generator_tokens": universal_generator_tokens,
		"zone_tokens_by_tier": zone_tokens_by_tier.duplicate(),
		"demolish_tokens": demolish_tokens,
	}



func load_from_dictionary(data: Dictionary) -> void:
	standard_wire_length = int(data.get("standard_wire_length", 0))
	power_line_count = int(data.get("power_line_count", 0))
	production_speed_tokens = int(data.get("production_speed_tokens", 0))
	generator_tokens_by_tier = data.get("generator_tokens_by_tier", {}).duplicate()
	generic_step_up_tokens = int(data.get("generic_step_up_tokens", 0))
	generic_step_down_tokens = int(data.get("generic_step_down_tokens", 0))
	universal_generator_tokens = int(data.get("universal_generator_tokens", 0))
	zone_tokens_by_tier = data.get("zone_tokens_by_tier", {}).duplicate()
	demolish_tokens = int(data.get("demolish_tokens", 0))
