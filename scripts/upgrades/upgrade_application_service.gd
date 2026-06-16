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
	if not def.repeatable and _is_maxed(def):
		return {"ok": false, "reason": "maxed"}

	var snapshot_inventory = _inventory.to_dictionary() if _inventory != null else {}
	var snapshot_state = _state.to_dictionary() if _state != null else {}

	match def.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			_inventory.grant_wire_length(0, _balance.standard_wire_bundle_amount)
		UpgradeType.EffectType.WIRE_BUNDLE_FAST:
			_inventory.grant_wire_length(1, _balance.fast_wire_bundle_amount)
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			_inventory.production_speed_tokens += 1
			_inventory.inventory_changed.emit()
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			_state.increment_tier_duration_level(def.tier)
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			_state.increment_tier_packet_speed_level(def.tier)
		UpgradeType.EffectType.GENERATOR_TOKEN:
			_inventory.grant_generator_token(def.tier, 1)
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			# Grants one step-up and one step-down token atomically.
			if not _inventory.grant_transformer_pair():
				_rollback(snapshot_inventory, snapshot_state)
				return {"ok": false, "reason": "pair_grant_failed"}
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			_state.global_production_speed_level += 1
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			_state.global_packet_speed_level += 1
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			_inventory.universal_generator_tokens += 1
			_inventory.inventory_changed.emit()
		_:
			_rollback(snapshot_inventory, snapshot_state)
			return {"ok": false, "reason": "unsupported_effect"}

	if _modifiers != null:
		_modifiers.configure(_state, _balance, _graph)
	return {"ok": true, "reason": ""}


func _is_maxed(def) -> bool:
	if def.repeatable:
		return false
	# Repeatable inventory rewards (wire bundles, tokens) are never max-level blocked here.
	match def.effect_type:
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return _state.get_tier_duration_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return _state.get_tier_packet_speed_level(def.tier) >= def.max_level
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return _state.global_production_speed_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return _state.global_packet_speed_level >= def.max_level
	return false


func _rollback(snapshot_inventory: Dictionary, snapshot_state: Dictionary) -> void:
	if _inventory != null:
		_inventory.load_from_dictionary(snapshot_inventory)
	if _state != null:
		_state.load_from_dictionary(snapshot_state)
