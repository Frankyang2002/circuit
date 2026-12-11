extends RefCounted
## Applies upgrade definitions to UpgradeState and UpgradeInventory transactionally.
## Rebuilds UpgradeModifiers after each successful apply.
class_name UpgradeApplicationService

const UpgradeType = preload("upgrade_type.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")

var _registry
var _state
var _inventory
var _balance
var _modifiers
var _graph = null


func configure(registry, state, inventory, balance, modifiers, graph = null) -> void:
	_registry = registry
	_state = state
	_inventory = inventory
	_balance = balance
	_modifiers = modifiers
	_graph = graph


## Applies one upgrade. Rolls back inventory/state on pair_grant_failed or unsupported effect.
func apply(upgrade_id: String) -> Dictionary:
	var def = _registry.get_definition(upgrade_id) if _registry != null else null
	if def == null:
		return {"ok": false, "reason": "unknown_upgrade"}
	if _is_maxed(def):
		return {"ok": false, "reason": "maxed"}

	var snapshot_inventory = _inventory.to_dictionary() if _inventory != null else {}
	var snapshot_state = _state.to_dictionary() if _state != null else {}

	match def.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			_inventory.grant_wire_length(_inventory_amount_for(def))
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			_inventory.grant_power_line(_inventory_amount_for(def))
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			_inventory.grant_production_speed_tokens(_inventory_amount_for(def))
		UpgradeType.EffectType.GLOBAL_DURATION:
			_state.global_duration_level += 1
		UpgradeType.EffectType.GENERATOR_TOKEN:
			_inventory.grant_generator_token(def.tier, _inventory_amount_for(def))
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			if not _grant_transformer_pairs(_inventory_amount_for(def)):
				_rollback(snapshot_inventory, snapshot_state)
				return {"ok": false, "reason": "pair_grant_failed"}
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			_state.global_production_speed_level += 1
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			_state.global_packet_speed_level += 1
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			_inventory.grant_universal_generator_tokens(_inventory_amount_for(def))
		UpgradeType.EffectType.ZONE_TOKEN:
			_inventory.grant_zone_tokens(def.tier, _inventory_amount_for(def))
			_inventory.grant_wire_length(_zone_bonus_wire_amount())
			_inventory.grant_power_line(_zone_bonus_power_line_amount())
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			_inventory.grant_demolish_tokens(_inventory_amount_for(def))
		UpgradeType.EffectType.INFRASTRUCTURE_BUNDLE:
			_grant_infrastructure_bundle()
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			_state.increment_tier_duration(def.tier)
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			_state.increment_tier_packet_speed(def.tier)
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			_state.increment_tier_production_speed(def.tier)
		_:
			_rollback(snapshot_inventory, snapshot_state)
			return {"ok": false, "reason": "unsupported_effect"}

	if _modifiers != null:
		_modifiers.configure(_state, _balance, _graph)
	return {"ok": true, "reason": ""}


func apply_local_speed_token(node_id: int) -> Dictionary:
	if _inventory == null or _state == null or _balance == null:
		return {"ok": false, "reason": "no_tokens"}
	if _inventory.production_speed_tokens <= 0:
		return {"ok": false, "reason": "no_tokens"}
	var count: int = _state.get_local_speed_token_count(node_id)
	if count >= _balance.max_local_speed_tokens_per_building:
		return {"ok": false, "reason": "cap_reached"}
	_inventory.production_speed_tokens -= 1
	_state.add_local_speed_token(node_id)
	_inventory.inventory_changed.emit()
	if _modifiers != null:
		_modifiers.configure(_state, _balance, _graph)
	return {"ok": true, "reason": ""}


func _inventory_amount_for(def) -> int:
	if def.inventory_amount > 0:
		return def.inventory_amount
	if _balance == null:
		return 1
	match def.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return maxi(1, _balance.standard_wire_bundle_amount)
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			return maxi(1, _balance.power_line_bundle_amount)
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			return maxi(1, _balance.production_speed_tokens_per_reward)
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			return maxi(1, _balance.demolish_tokens_per_reward)
		UpgradeType.EffectType.GENERATOR_TOKEN:
			return maxi(1, _balance.generator_tokens_per_reward)
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			return maxi(1, _balance.transformer_pairs_per_reward)
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			return maxi(1, _balance.universal_generator_tokens_per_reward)
		UpgradeType.EffectType.ZONE_TOKEN:
			return maxi(1, _balance.zone_tokens_per_reward)
	return 1


func _grant_transformer_pairs(pair_count: int) -> bool:
	for _i in range(maxi(1, pair_count)):
		if not _inventory.grant_transformer_pair():
			return false
	return true


func _grant_infrastructure_bundle() -> void:
	_inventory.grant_wire_length(_infrastructure_wire_amount())
	_inventory.grant_power_line(_infrastructure_power_line_amount())
	_inventory.grant_demolish_tokens(_infrastructure_demolish_amount())


func _zone_bonus_wire_amount() -> int:
	if _balance == null:
		return 5
	return maxi(0, _balance.zone_bonus_wire_amount)


func _zone_bonus_power_line_amount() -> int:
	if _balance == null:
		return 1
	return maxi(0, _balance.zone_bonus_power_line_amount)


func _infrastructure_wire_amount() -> int:
	if _balance == null:
		return 10
	return maxi(0, _balance.infrastructure_wire_amount)


func _infrastructure_power_line_amount() -> int:
	if _balance == null:
		return 2
	return maxi(0, _balance.infrastructure_power_line_amount)


func _infrastructure_demolish_amount() -> int:
	if _balance == null:
		return 3
	return maxi(0, _balance.infrastructure_demolish_amount)


func _is_maxed(def) -> bool:
	if def == null:
		return false
	if def.repeatable or def.max_level <= 0 or UpgradeType.is_repeatable_stat_effect(def.effect_type):
		return false
	match def.effect_type:
		UpgradeType.EffectType.GLOBAL_DURATION:
			return _state.global_duration_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return _state.global_production_speed_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return _state.global_packet_speed_level >= def.max_level
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return _state.get_tier_duration_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return _state.get_tier_packet_speed_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			return _state.get_tier_production_speed_level(def.tier) >= def.max_level
	return false


func _rollback(snapshot_inventory: Dictionary, snapshot_state: Dictionary) -> void:
	if _inventory != null:
		_inventory.load_from_dictionary(snapshot_inventory)
	if _state != null:
		_state.load_from_dictionary(snapshot_state)
