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
const RewardContext = preload("reward_context.gd")
const RewardWeightConfig = preload("reward_weight_config.gd")
const RewardCandidateSet = preload("reward_candidate_set.gd")
const UpgradeApplicationService = preload("upgrade_application_service.gd")
const UpgradeSerialization = preload("upgrade_serialization.gd")
const RewardType = preload("../progression/reward_type.gd")
const InventoryCatalog = preload("../ui/inventory/inventory_catalog.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const RunConfig = preload("../run/run_config.gd")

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
var _reward_generator: RewardGenerator = RewardGenerator.new()
var _application_service: UpgradeApplicationService = UpgradeApplicationService.new()

var placement_mode: String = "none"
var pending_transformer_direction: String = ""
var pending_transformer_pair_tier: int = 0
var pending_generator_tier: int = 0
var pending_zone_tier: int = 0
var speed_token_mode_active: bool = false
var demolish_mode_active: bool = false
var campaign_allowed_upgrade_ids: Array[StringName] = []

var _fresh_inventory_initialized: bool = false
var _playfield_expanded_milestone_keys: Dictionary = {}


func configure(level_simulation) -> void:
	_sim = level_simulation
	registry = UpgradeDefaults.build_registry()
	var game_balance: GameBalance = GameBalance.load_default()
	game_balance.apply_to_upgrade_balance(balance)
	game_balance.apply_to_reward_weights(weight_config)
	modifiers.configure(state, balance, _sim.graph if _sim != null else null)
	_application_service.configure(registry, state, inventory, balance, modifiers, _sim.graph if _sim != null else null)
	if not inventory.inventory_changed.is_connected(_on_inventory_changed):
		inventory.inventory_changed.connect(_on_inventory_changed)


func initialize_fresh_inventory(standard_wire: int) -> void:
	inventory.set_initial_values(standard_wire)
	_fresh_inventory_initialized = true
	inventory.notify_inventory_changed()


func initialize_fresh_state_if_needed() -> void:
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
	campaign_allowed_upgrade_ids.clear()
	_fresh_inventory_initialized = false
	_playfield_expanded_milestone_keys.clear()
	modifiers.configure(state, balance, _sim.graph if _sim != null else null)
	_application_service.configure(registry, state, inventory, balance, modifiers, _sim.graph if _sim != null else null)


func set_campaign_allowed_upgrades(ids: Array[StringName]) -> void:
	campaign_allowed_upgrade_ids = ids.duplicate()


func clear_campaign_state() -> void:
	campaign_allowed_upgrade_ids.clear()


func set_starting_inventory(standard_wire: int, power_lines: int = 0) -> void:
	initialize_fresh_inventory(standard_wire)
	inventory.power_line_count = maxi(0, power_lines)


func apply_starting_token_inventory(config: RunConfig) -> void:
	inventory.apply_starting_tokens_from_run(config)


## Returns persisted candidate set; generates once per milestone_key (no reroll on reopen).
func ensure_candidates(milestone_key: String, reward_type: int) -> RefCounted:
	if candidate_sets_by_milestone_key.has(milestone_key):
		return candidate_sets_by_milestone_key[milestone_key]
	var context = RewardContext.from_sim(_sim, registry, state, inventory)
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

	var context = RewardContext.from_sim(_sim, registry, state, inventory)
	var def = registry.get_definition(upgrade_id)
	if def != null and context.maxed_upgrade_ids.has(upgrade_id):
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
		"power_line_count": inventory.power_line_count,
		"production_speed_tokens": inventory.production_speed_tokens,
		"generator_tokens_by_tier": inventory.generator_tokens_by_tier.duplicate(),
		"generic_step_up_tokens": inventory.generic_step_up_tokens,
		"generic_step_down_tokens": inventory.generic_step_down_tokens,
		"universal_generator_tokens": inventory.universal_generator_tokens,
		"zone_tokens_by_tier": inventory.zone_tokens_by_tier.duplicate(),
		"demolish_tokens": inventory.demolish_tokens,
		"global_production_speed_level": state.global_production_speed_level,
		"global_duration_level": state.global_duration_level,
		"global_packet_speed_level": state.global_packet_speed_level,
		"local_speed_assignments": state.local_speed_token_count_by_node.duplicate(),
		"placement_mode": placement_mode,
		"speed_token_mode_active": speed_token_mode_active,
	}


func get_wire_length_available() -> int:
	return inventory.get_wire_length()


func get_power_line_available() -> int:
	return inventory.get_power_line_count()


func is_power_line_placement_mode() -> bool:
	return placement_mode == "power_line"


func get_inventory_slots() -> Array[Dictionary]:
	return InventoryCatalog.build_visible_slots(inventory)


func has_inventory_for_slot(slot_id: String) -> bool:
	return inventory.count_for_slot(slot_id) > 0


func consume_inventory_for_slot(slot_id: String) -> bool:
	return inventory.consume_for_slot(slot_id)


func refund_inventory_for_slot(slot_id: String) -> bool:
	return inventory.refund_for_slot(slot_id)


func begin_inventory_slot(slot_id: String) -> bool:
	match slot_id:
		"wire_standard":
			return begin_wire_placement()
		"power_line":
			return begin_power_line_placement()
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
	return InventoryCatalog.is_building_slot(slot_id)


func is_draggable_slot(slot_id: String) -> bool:
	if InventoryCatalog.is_non_draggable_slot(slot_id):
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


func _apply_playfield_expansion_for_reward(entry) -> void:
	if entry == null or _sim == null:
		return
	var milestone_key: String = String(entry.milestone_key)
	if milestone_key.is_empty() or _playfield_expanded_milestone_keys.has(milestone_key):
		return
	var expansion: int = 0
	match int(entry.reward_type):
		RewardType.Type.MINOR:
			expansion = 0
		RewardType.Type.MAJOR:
			expansion = 1
		RewardType.Type.SUPER:
			expansion = 1
		_:
			return
	if expansion <= 0:
		return
	_playfield_expanded_milestone_keys[milestone_key] = true
	if _sim.has_method("unlock_next_playfield_region"):
		_sim.unlock_next_playfield_region(expansion)
	elif _sim.has_method("expand_playfield"):
		_sim.expand_playfield(expansion)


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


func begin_power_line_placement() -> bool:
	if inventory.power_line_count <= 0 and not _sim.placement.placement_debug_free_wires:
		return false
	pending_zone_tier = 0
	pending_generator_tier = 0
	pending_transformer_direction = ""
	speed_token_mode_active = false
	demolish_mode_active = false
	placement_mode = "power_line"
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
		"wire_standard", "power_line":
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
	var result: Dictionary = _application_service.apply_local_speed_token(node_id)
	if not result.get("ok", false):
		return result
	summary_changed.emit()
	if inventory.production_speed_tokens <= 0:
		cancel_placement_mode()
	return result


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
