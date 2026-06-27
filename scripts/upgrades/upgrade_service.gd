extends Node
## Upgrade inventory, modifiers, reward candidates, and placement-mode state.
## Collaborates with ProgressionSystem for reward application; does not own run_state.
class_name UpgradeService

const UpgradeDefaults = preload("upgrade_defaults.gd")
const UpgradeBalanceConfig = preload("upgrade_balance_config.gd")
const UpgradeState = preload("upgrade_state.gd")
const UpgradeInventory = preload("upgrade_inventory.gd")
const UpgradeModifiers = preload("upgrade_modifiers.gd")
const UpgradeRegistry = preload("upgrade_registry.gd")
const RewardGenerator = preload("reward_generator.gd")
const RewardContextBuilder = preload("reward_context_builder.gd")
const RewardWeightConfig = preload("reward_weight_config.gd")
const RewardCandidateSet = preload("reward_candidate_set.gd")
const UpgradeApplicationService = preload("upgrade_application_service.gd")
const UpgradeSerialization = preload("upgrade_serialization.gd")
const RewardType = preload("../progression/reward_type.gd")
const InventoryCatalog = preload("../ui/inventory/inventory_catalog.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")

## Emitted when inventory or upgrade summary changes (HUD/tools refresh).
signal summary_changed()
signal inventory_changed()
## Emitted when wire/generator/transformer/speed placement mode toggles.
signal placement_mode_changed(mode: String)

var state: UpgradeState = UpgradeState.new()
var inventory: UpgradeInventory = UpgradeInventory.new()
var balance: UpgradeBalanceConfig = UpgradeBalanceConfig.new()
var modifiers: UpgradeModifiers = UpgradeModifiers.new()
var registry: UpgradeRegistry = UpgradeRegistry.new()
var weight_config: RewardWeightConfig = RewardWeightConfig.new()

var candidate_sets_by_milestone_key: Dictionary = {}
var selected_upgrade_log: Array = []

var _sim = null
var _context_builder: RewardContextBuilder = RewardContextBuilder.new()
var _reward_generator: RewardGenerator = RewardGenerator.new()
var _application_service: UpgradeApplicationService = UpgradeApplicationService.new()

var placement_mode: String = "none"
var pending_transformer_direction: String = ""
var pending_transformer_pair_tier: int = 0
var pending_generator_tier: int = 0
var pending_zone_tier: int = 0
var speed_token_mode_active: bool = false
var demolish_mode_active: bool = false

var _fresh_inventory_initialized: bool = false


func configure(level_simulation) -> void:
	_sim = level_simulation
	registry = UpgradeDefaults.build_registry()
	modifiers.configure(state, balance, _sim.graph if _sim != null else null)
	_application_service.configure(registry, state, inventory, balance, modifiers, _sim.graph if _sim != null else null)
	if not inventory.inventory_changed.is_connected(_on_inventory_changed):
		inventory.inventory_changed.connect(_on_inventory_changed)


func initialize_fresh_inventory(standard_wire: int) -> void:
	inventory.set_initial_values(standard_wire)
	_fresh_inventory_initialized = true
	inventory.notify_inventory_changed()


func initialize_stage10_fresh_state() -> void:
	if _fresh_inventory_initialized:
		return
	initialize_fresh_inventory(balance.starting_standard_wire_length)


func restart_fresh_inventory() -> void:
	_fresh_inventory_initialized = false
	initialize_fresh_inventory(balance.starting_standard_wire_length)


## Clears upgrade state for a new run. Call set_starting_inventory after, not on load.
func reset_for_run() -> void:
	state = UpgradeState.new()
	inventory.set_initial_values(0)
	candidate_sets_by_milestone_key.clear()
	selected_upgrade_log.clear()
	placement_mode = "none"
	pending_transformer_direction = ""
	pending_transformer_pair_tier = 0
	pending_generator_tier = 0
	pending_zone_tier = 0
	speed_token_mode_active = false
	demolish_mode_active = false
	_fresh_inventory_initialized = false
	modifiers.configure(state, balance, _sim.graph if _sim != null else null)
	_application_service.configure(registry, state, inventory, balance, modifiers, _sim.graph if _sim != null else null)


func set_starting_inventory(standard_wire: int) -> void:
	initialize_fresh_inventory(standard_wire)


## Returns persisted candidate set; generates once per milestone_key (no reroll on reopen).
func ensure_candidates(milestone_key: String, reward_type: int) -> RefCounted:
	if candidate_sets_by_milestone_key.has(milestone_key):
		return candidate_sets_by_milestone_key[milestone_key]
	var context = _context_builder.build(_sim, registry, state, inventory)
	var set = _reward_generator.generate_candidates(
		milestone_key,
		reward_type,
		registry,
		context,
		state,
		weight_config,
		state.reward_generation_counter,
	)
	state.reward_generation_counter += 1
	candidate_sets_by_milestone_key[milestone_key] = set
	return set


func get_candidates_for_entry(entry) -> Array:
	if entry == null:
		return []
	var set = ensure_candidates(entry.milestone_key, entry.reward_type)
	return set.candidate_upgrade_ids.duplicate()


## Applies upgrade effect; caller (ProgressionSystem) resolves reward only on ok result.
func apply_selected_reward(upgrade_id: String, entry) -> Dictionary:
	if entry == null:
		return {"ok": false, "reason": "missing_entry"}
	var set = candidate_sets_by_milestone_key.get(entry.milestone_key)
	if set == null:
		return {"ok": false, "reason": "missing_candidates"}
	if not set.candidate_upgrade_ids.has(upgrade_id):
		return {"ok": false, "reason": "invalid_candidate"}

	var context = _context_builder.build(_sim, registry, state, inventory)
	var def = registry.get_definition(upgrade_id)
	if def != null and not def.repeatable and context.maxed_upgrade_ids.has(upgrade_id):
		return {"ok": false, "reason": "maxed"}

	var result: Dictionary = _application_service.apply(upgrade_id)
	if not result.get("ok", false):
		return result

	selected_upgrade_log.append({
		"milestone_key": entry.milestone_key,
		"upgrade_id": upgrade_id,
		"reward_type": entry.reward_type,
	})
	candidate_sets_by_milestone_key.erase(entry.milestone_key)
	_apply_playfield_expansion_for_reward(entry)
	summary_changed.emit()
	return result


func resolve_reward_completed(entry) -> void:
	if entry != null:
		candidate_sets_by_milestone_key.erase(entry.milestone_key)


func get_upgrade_summary() -> Dictionary:
	return {
		"standard_wire_length": inventory.standard_wire_length,
		"production_speed_tokens": inventory.production_speed_tokens,
		"generator_tokens_by_tier": inventory.generator_tokens_by_tier.duplicate(),
		"generic_step_up_tokens": inventory.generic_step_up_tokens,
		"generic_step_down_tokens": inventory.generic_step_down_tokens,
		"universal_generator_tokens": inventory.universal_generator_tokens,
		"zone_tokens_by_tier": inventory.zone_tokens_by_tier.duplicate(),
		"demolish_tokens": inventory.demolish_tokens,
		"tier_duration_levels": state.tier_duration_level.duplicate(),
		"tier_packet_speed_levels": state.tier_packet_speed_level.duplicate(),
		"global_production_speed_level": state.global_production_speed_level,
		"global_packet_speed_level": state.global_packet_speed_level,
		"local_speed_assignments": state.local_speed_token_count_by_node.duplicate(),
		"placement_mode": placement_mode,
		"speed_token_mode_active": speed_token_mode_active,
	}


func get_wire_length_available() -> int:
	return inventory.get_wire_length()


func get_inventory_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	_append_slot(slots, "wire_standard", inventory.standard_wire_length)
	for tier in EnergyTier.all_tiers():
		var count: int = inventory.get_generator_token_count(tier)
		if count > 0:
			_append_slot(slots, "generator_t%d" % tier, count)
	if inventory.generic_step_up_tokens > 0:
		_append_slot(slots, "transformer_up", inventory.generic_step_up_tokens)
	if inventory.generic_step_down_tokens > 0:
		_append_slot(slots, "transformer_down", inventory.generic_step_down_tokens)
	if inventory.universal_generator_tokens > 0:
		_append_slot(slots, "universal_generator", inventory.universal_generator_tokens)
	if inventory.production_speed_tokens > 0:
		_append_slot(slots, "speed_token", inventory.production_speed_tokens)
	if inventory.demolish_tokens > 0:
		_append_slot(slots, "demolish", inventory.demolish_tokens)
	for tier in EnergyTier.all_tiers():
		var zone_count: int = inventory.get_zone_token_count(tier)
		if zone_count > 0:
			_append_slot(slots, "zone_t%d" % tier, zone_count)
	return slots


func has_inventory_for_slot(slot_id: String) -> bool:
	return _slot_count(slot_id) > 0


func consume_inventory_for_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard":
			return true
		"transformer_up":
			return inventory.consume_step_up_token()
		"transformer_down":
			return inventory.consume_step_down_token()
		"universal_generator":
			return inventory.consume_universal_generator_token()
		"speed_token":
			return true
		"demolish":
			return inventory.consume_demolish_token()
		_:
			if slot_id.begins_with("generator_t"):
				return inventory.consume_generator_token(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return inventory.consume_zone_token(int(slot_id.substr("zone_t".length())))
	return false


func refund_inventory_for_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard", "speed_token":
			return true
		"demolish":
			return false
		"transformer_up":
			inventory.refund_step_up_token()
			return true
		"transformer_down":
			inventory.refund_step_down_token()
			return true
		"universal_generator":
			inventory.refund_universal_generator_token()
			return true
		_:
			if slot_id.begins_with("generator_t"):
				inventory.refund_generator_token(int(slot_id.substr("generator_t".length())))
				return true
			if slot_id.begins_with("zone_t"):
				return false
	return false


func begin_inventory_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard":
			return begin_wire_placement()
		"speed_token":
			begin_speed_token_mode()
			return true
		"demolish":
			return begin_demolish_mode()
		"transformer_up":
			return begin_transformer_placement("up")
		"transformer_down":
			return begin_transformer_placement("down")
		"universal_generator":
			return begin_generator_placement(0, true)
		_:
			if slot_id.begins_with("generator_t"):
				return begin_generator_placement(int(slot_id.substr("generator_t".length())), false)
			if slot_id.begins_with("zone_t"):
				return begin_zone_placement(int(slot_id.substr("zone_t".length())))
	return false


func is_building_slot(slot_id: String) -> bool:
	return (
		slot_id.begins_with("generator_t")
		or slot_id == "universal_generator"
		or slot_id.begins_with("transformer_")
	)


func is_draggable_slot(slot_id: String) -> bool:
	if slot_id == "wire_standard" or slot_id.begins_with("zone_t"):
		return false
	return has_inventory_for_slot(slot_id)


func get_building_slot_id_for_mode() -> String:
	match placement_mode:
		"universal_generator":
			return "universal_generator"
		"dedicated_generator":
			return "generator_t%d" % pending_generator_tier
		"transformer_up":
			return "transformer_up"
		"transformer_down":
			return "transformer_down"
		_:
			return ""


func is_zone_placement_mode() -> bool:
	return placement_mode.begins_with("zone_t")


func get_zone_slot_id_for_mode() -> String:
	if placement_mode.begins_with("zone_t"):
		return placement_mode
	return ""


func get_pending_zone_tier() -> int:
	return pending_zone_tier


func is_building_placement_mode() -> bool:
	return not get_building_slot_id_for_mode().is_empty()


func _append_slot(slots: Array[Dictionary], slot_id: String, count: int) -> void:
	if count <= 0:
		return
	slots.append({
		"slot_id": slot_id,
		"count": count,
		"display_name": InventoryCatalog.display_name_for_slot(slot_id),
		"description": InventoryCatalog.description_for_slot(slot_id),
		"icon": InventoryCatalog.icon_for_slot(slot_id),
		"is_building": is_building_slot(slot_id),
		"is_draggable": is_draggable_slot(slot_id),
	})


func _slot_count(slot_id: String) -> int:
	match slot_id:
		"wire_standard":
			return inventory.standard_wire_length
		"transformer_up":
			return inventory.generic_step_up_tokens
		"transformer_down":
			return inventory.generic_step_down_tokens
		"universal_generator":
			return inventory.universal_generator_tokens
		"speed_token":
			return inventory.production_speed_tokens
		"demolish":
			return inventory.demolish_tokens
		_:
			if slot_id.begins_with("generator_t"):
				return inventory.get_generator_token_count(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return inventory.get_zone_token_count(int(slot_id.substr("zone_t".length())))
	return 0


func _apply_playfield_expansion_for_reward(entry) -> void:
	if entry == null or _sim == null:
		return
	var expansion: int = 0
	match int(entry.reward_type):
		RewardType.Type.MINOR:
			expansion = 0
		RewardType.Type.MAJOR:
			expansion = 1
		RewardType.Type.SUPER:
			expansion = 3
		_:
			return
	if _sim.has_method("expand_playfield"):
		_sim.call_deferred("expand_playfield", expansion)


func on_infrastructure_registered(node_id: int) -> void:
	state.register_infrastructure_node(node_id)


func on_infrastructure_unregistered(node_id: int) -> void:
	# Local speed tokens are not refunded when a building is removed.
	state.remove_infrastructure_node(node_id)


func begin_speed_token_mode() -> void:
	if inventory.production_speed_tokens <= 0:
		return
	speed_token_mode_active = true
	demolish_mode_active = false
	placement_mode = "speed_token"
	placement_mode_changed.emit(placement_mode)


func begin_demolish_mode() -> bool:
	if inventory.demolish_tokens <= 0:
		return false
	demolish_mode_active = true
	speed_token_mode_active = false
	pending_zone_tier = 0
	pending_generator_tier = 0
	pending_transformer_direction = ""
	placement_mode = "demolish"
	placement_mode_changed.emit(placement_mode)
	return true


func cancel_placement_mode() -> void:
	speed_token_mode_active = false
	demolish_mode_active = false
	placement_mode = "none"
	pending_transformer_direction = ""
	pending_generator_tier = 0
	pending_zone_tier = 0
	placement_mode_changed.emit(placement_mode)


func begin_zone_placement(tier: int) -> bool:
	if not EnergyTier.is_valid(tier):
		return false
	if inventory.get_zone_token_count(tier) <= 0:
		return false
	pending_zone_tier = tier
	pending_generator_tier = 0
	pending_transformer_direction = ""
	speed_token_mode_active = false
	demolish_mode_active = false
	placement_mode = "zone_t%d" % tier
	placement_mode_changed.emit(placement_mode)
	return true


func begin_wire_placement() -> bool:
	var available: int = inventory.standard_wire_length
	if available <= 0 and not _sim.placement.placement_debug_free_wires:
		return false
	pending_zone_tier = 0
	pending_generator_tier = 0
	pending_transformer_direction = ""
	speed_token_mode_active = false
	demolish_mode_active = false
	placement_mode = "standard_wire"
	placement_mode_changed.emit(placement_mode)
	return true


func begin_generator_placement(tier: int, universal: bool = false) -> bool:
	if universal:
		if inventory.universal_generator_tokens <= 0:
			return false
		placement_mode = "universal_generator"
	else:
		if inventory.get_generator_token_count(tier) <= 0:
			return false
		placement_mode = "dedicated_generator"
		pending_generator_tier = tier
	placement_mode_changed.emit(placement_mode)
	return true


func begin_transformer_placement(direction: String) -> bool:
	if direction == "up" and inventory.generic_step_up_tokens <= 0:
		return false
	if direction == "down" and inventory.generic_step_down_tokens <= 0:
		return false
	pending_transformer_direction = direction
	placement_mode = "transformer_%s" % direction
	placement_mode_changed.emit(placement_mode)
	return true


func set_transformer_pair_tier(tier: int) -> void:
	pending_transformer_pair_tier = tier


func try_apply_speed_token(node_id: int) -> Dictionary:
	return try_apply_inventory_to_node("speed_token", node_id)


func can_apply_inventory_to_cell(slot_id: String, cell: Vector3i) -> bool:
	if _sim == null or not has_inventory_for_slot(slot_id):
		return false
	match slot_id:
		"speed_token":
			var node = _sim.graph.get_node_at_cell(cell) if _sim.graph != null else null
			return node != null and _is_valid_speed_token_target(node.get_id())
		"demolish":
			var entity: Entity = _get_entity_at_cell(cell)
			if entity == null or _sim.sink_demolish == null:
				return false
			return _sim.sink_demolish.can_demolish(entity)
		"wire_standard":
			return false
		_:
			if is_building_slot(slot_id):
				if _sim.building_placement == null:
					return false
				return bool(_sim.building_placement.can_place_at(cell, slot_id).get("ok", false))
			if slot_id.begins_with("zone_t"):
				return false
	return false


func try_apply_inventory_to_cell(slot_id: String, cell: Vector3i) -> Dictionary:
	if not can_apply_inventory_to_cell(slot_id, cell):
		return {"ok": false, "reason": "invalid_target"}
	match slot_id:
		"speed_token":
			var node = _sim.graph.get_node_at_cell(cell) if _sim.graph != null else null
			if node == null:
				return {"ok": false, "reason": "no_node"}
			return try_apply_inventory_to_node(slot_id, node.get_id())
		"demolish":
			var entity: Entity = _get_entity_at_cell(cell)
			if entity == null or _sim.sink_demolish == null:
				return {"ok": false, "reason": "no_entity"}
			var result: Dictionary = _sim.sink_demolish.try_demolish(entity)
			if result.get("ok", false):
				summary_changed.emit()
				if not has_inventory_for_slot("demolish"):
					cancel_placement_mode()
			return result
		_:
			if is_building_slot(slot_id) and _sim.building_placement != null:
				var result: Dictionary = _sim.building_placement.commit_place(cell, slot_id)
				if result.get("ok", false):
					cancel_placement_mode()
				return result
	return {"ok": false, "reason": "unsupported_slot"}


func try_apply_inventory_to_node(slot_id: String, node_id: int) -> Dictionary:
	if slot_id != "speed_token":
		return {"ok": false, "reason": "unsupported_slot"}
	if inventory.production_speed_tokens <= 0:
		return {"ok": false, "reason": "no_tokens"}
	if _sim == null:
		return {"ok": false, "reason": "no_sim"}
	if not _is_valid_speed_token_target(node_id):
		return {"ok": false, "reason": "invalid_target"}
	var count: int = state.get_local_speed_token_count(node_id)
	if count >= balance.max_local_speed_tokens_per_building:
		return {"ok": false, "reason": "cap_reached"}
	inventory.production_speed_tokens -= 1
	state.add_local_speed_token(node_id)
	inventory.inventory_changed.emit()
	modifiers.configure(state, balance, _sim.graph)
	summary_changed.emit()
	if inventory.production_speed_tokens <= 0:
		cancel_placement_mode()
	return {"ok": true, "reason": ""}


func can_apply_inventory_to_node(slot_id: String, node_id: int) -> bool:
	if slot_id != "speed_token":
		return false
	if inventory.production_speed_tokens <= 0:
		return false
	if not _is_valid_speed_token_target(node_id):
		return false
	return state.get_local_speed_token_count(node_id) < balance.max_local_speed_tokens_per_building


func _get_entity_at_cell(cell: Vector3i) -> Entity:
	var grid = _get_grid_manager()
	if grid == null:
		return null
	return grid.get_infrastructure(cell)


func _get_grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("GridManager")
	return null


func _is_valid_speed_token_target(node_id: int) -> bool:
	if _sim == null or _sim.graph == null:
		return false
	var node = _sim.graph.get_node(node_id)
	if node == null:
		return false
	var kind = node.get_kind()
	const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
	return kind == GraphNodeKind.Kind.GENERATOR or kind == GraphNodeKind.Kind.TRANSFORMER


func to_dictionary() -> Dictionary:
	return UpgradeSerialization.to_dictionary(self)


func load_from_dictionary(data: Dictionary) -> bool:
	var ok: bool = UpgradeSerialization.load_into(self, data)
	if ok:
		_fresh_inventory_initialized = true
	return ok


func _on_inventory_changed() -> void:
	inventory_changed.emit()
	summary_changed.emit()
