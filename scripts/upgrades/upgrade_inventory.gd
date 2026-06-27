extends RefCounted
class_name UpgradeInventory

signal inventory_changed()

var standard_wire_length: int = 0
var production_speed_tokens: int = 0
var generator_tokens_by_tier: Dictionary = {}
var generic_step_up_tokens: int = 0
var generic_step_down_tokens: int = 0
var universal_generator_tokens: int = 0
var zone_tokens_by_tier: Dictionary = {}
var demolish_tokens: int = 0


func get_wire_length() -> int:
	return standard_wire_length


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
	return int(generator_tokens_by_tier.get(tier, 0))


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
	return int(zone_tokens_by_tier.get(tier, 0))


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


func to_dictionary() -> Dictionary:
	return {
		"standard_wire_length": standard_wire_length,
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
	production_speed_tokens = int(data.get("production_speed_tokens", 0))
	generator_tokens_by_tier = data.get("generator_tokens_by_tier", {}).duplicate()
	generic_step_up_tokens = int(data.get("generic_step_up_tokens", 0))
	generic_step_down_tokens = int(data.get("generic_step_down_tokens", 0))
	universal_generator_tokens = int(data.get("universal_generator_tokens", 0))
	zone_tokens_by_tier = data.get("zone_tokens_by_tier", {}).duplicate()
	demolish_tokens = int(data.get("demolish_tokens", 0))
