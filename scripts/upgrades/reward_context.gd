extends RefCounted
class_name RewardContext
## Snapshot of the run used by RewardGenerator (demand, owned tiers, campaign pool).

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const SinkState = preload("../sim/sink/sink_state.gd")
const RewardWeightConfig = preload("reward_weight_config.gd")
const UpgradeType = preload("upgrade_type.gd")
const GraphNodeKind = preload("../sim/graph/graph_node_kind.gd")
const GridGraphEdge = preload("../sim/graph/grid_graph_edge.gd")

const INFRASTRUCTURE_GRANT_IDS: Array[String] = [
	"minor_transformer_pair",
	"minor_power_line_bundle",
	"major_infrastructure",
]

var weighted_demand_by_tier: Dictionary = {}
var relevant_tiers: Array[int] = []
var owned_producible_tiers: Array[int] = []
var has_universal_generator: bool = false
var transformer_input_tiers: Array[int] = []
var transformer_output_tiers: Array[int] = []
var has_step_up_token: bool = false
var has_step_down_token: bool = false
var maxed_upgrade_ids: Dictionary = {}
var spawnable_tiers: Array[int] = [1]
var allowed_upgrade_ids: Array[StringName] = []
var strict_reward_pool: bool = false
var infrastructure_available: bool = true
var inventory_wire_length: int = 0
var inventory_power_line_count: int = 0

var _sink_weights: RewardWeightConfig = RewardWeightConfig.new()


static func from_sim(sim, registry, state, inventory) -> RewardContext:
	var ctx := RewardContext.new()
	GameBalance.load_default().apply_to_reward_weights(ctx._sink_weights)
	if sim == null:
		ctx.relevant_tiers = [1]
		return ctx
	ctx._fill_demand(sim)
	ctx.spawnable_tiers = ctx._spawnable_tiers_for_sim(sim)
	ctx._fill_owned_tiers(sim, inventory)
	ctx._fill_transformer_tiers(sim)
	if inventory != null:
		ctx.has_step_up_token = inventory.generic_step_up_tokens > 0
		ctx.has_step_down_token = inventory.generic_step_down_tokens > 0
		ctx.inventory_wire_length = inventory.get_wire_length()
		ctx.inventory_power_line_count = inventory.get_power_line_count()
	ctx._fill_relevant_tiers(inventory)
	if registry != null and state != null:
		ctx._fill_maxed(registry, state)
	var upgrade_service = null
	if sim is Dictionary:
		upgrade_service = sim.get("upgrade_service", null)
	elif sim != null:
		upgrade_service = sim.get("upgrade_service")
	if upgrade_service != null:
		ctx.allowed_upgrade_ids = upgrade_service.campaign_allowed_upgrade_ids.duplicate()
		ctx.strict_reward_pool = not ctx.allowed_upgrade_ids.is_empty()
	ctx._fill_infrastructure_available(sim, inventory)
	return ctx


func duplicate_context() -> RewardContext:
	var copy := RewardContext.new()
	copy.weighted_demand_by_tier = weighted_demand_by_tier.duplicate()
	copy.relevant_tiers = relevant_tiers.duplicate()
	copy.owned_producible_tiers = owned_producible_tiers.duplicate()
	copy.has_universal_generator = has_universal_generator
	copy.transformer_input_tiers = transformer_input_tiers.duplicate()
	copy.transformer_output_tiers = transformer_output_tiers.duplicate()
	copy.has_step_up_token = has_step_up_token
	copy.has_step_down_token = has_step_down_token
	copy.maxed_upgrade_ids = maxed_upgrade_ids.duplicate()
	copy.spawnable_tiers = spawnable_tiers.duplicate()
	copy.allowed_upgrade_ids = allowed_upgrade_ids.duplicate()
	copy.strict_reward_pool = strict_reward_pool
	copy.infrastructure_available = infrastructure_available
	copy.inventory_wire_length = inventory_wire_length
	copy.inventory_power_line_count = inventory_power_line_count
	copy._sink_weights = _sink_weights
	return copy


func selection_weight_multiplier_for_id(upgrade_id: String) -> float:
	var surplus: float = maxf(0.001, _sink_weights.inventory_surplus_weight_multiplier)
	if upgrade_id == "minor_standard_wire_bundle":
		if inventory_wire_length >= _sink_weights.inventory_wire_discourage_threshold:
			return surplus
		return 1.0
	if upgrade_id == "minor_power_line_bundle":
		if inventory_power_line_count >= _sink_weights.inventory_power_line_discourage_threshold:
			return surplus
		return 1.0
	return 1.0


func _fill_demand(sim) -> void:
	if sim.sinks == null:
		return
	for sink_node_id in sim.sinks.get_all_sink_node_ids():
		var runtime = sim.sinks.get_runtime_state(sink_node_id)
		if runtime == null or runtime.state == SinkState.State.FAILED:
			continue
		var tier: int = runtime.required_energy_tier
		if not EnergyTier.is_valid(tier):
			continue
		var weight: float = _sink_state_weight(runtime.state)
		weighted_demand_by_tier[tier] = float(weighted_demand_by_tier.get(tier, 0.0)) + weight


func _sink_state_weight(state: int) -> float:
	match state:
		SinkState.State.REQUESTING:
			return _sink_weights.requesting_sink_weight
		SinkState.State.CRITICAL:
			return _sink_weights.critical_sink_weight
		_:
			return _sink_weights.powered_sink_weight


func _spawnable_tiers_for_sim(sim) -> Array[int]:
	var seen: Dictionary = {}
	if sim != null and sim.run_director != null and sim.run_director.config != null:
		var config = sim.run_director.config
		for starting_sink in config.starting_sinks:
			var start_tier: int = int(starting_sink.tier)
			if EnergyTier.is_valid(start_tier):
				seen[start_tier] = true
		for phase in config.phases:
			var weights: Dictionary = phase.get_tier_weights()
			for tier_key in weights.keys():
				var tier: int = int(tier_key)
				if float(weights[tier_key]) > 0.0 and EnergyTier.is_valid(tier):
					seen[tier] = true
	if sim != null and sim.sinks != null and sim.sinks.has_method("get_all_sink_node_ids"):
		for sink_node_id in sim.sinks.get_all_sink_node_ids():
			var runtime = sim.sinks.get_runtime_state(sink_node_id)
			if runtime == null:
				continue
			var live_tier: int = int(runtime.required_energy_tier)
			if EnergyTier.is_valid(live_tier):
				seen[live_tier] = true
	var tiers: Array[int] = []
	for tier_key in seen.keys():
		tiers.append(int(tier_key))
	tiers.sort()
	if tiers.is_empty():
		return [1]
	return tiers


func _fill_owned_tiers(sim, inventory) -> void:
	if sim != null and sim.generators != null:
		for node_id in sim.generators.get_generator_node_ids():
			var runtime = sim.generators.get_runtime(node_id)
			if runtime == null or not runtime.enabled:
				continue
			if runtime.is_universal:
				has_universal_generator = true
				for tier in EnergyTier.all_tiers():
					_add_owned_producible_tier(tier)
			else:
				for tier in runtime.producible_tiers:
					_add_owned_producible_tier(int(tier))
	if inventory == null:
		return
	if inventory.universal_generator_tokens > 0:
		has_universal_generator = true
		for tier in EnergyTier.all_tiers():
			_add_owned_producible_tier(tier)
	for tier in EnergyTier.all_tiers():
		if inventory.get_generator_token_count(tier) > 0:
			_add_owned_producible_tier(tier)


func _add_owned_producible_tier(tier: int) -> void:
	if not EnergyTier.is_valid(tier):
		return
	if tier not in owned_producible_tiers:
		owned_producible_tiers.append(tier)


func _fill_transformer_tiers(sim) -> void:
	if sim == null or sim.transformers == null:
		return
	for node_id in sim.transformers.get_transformer_node_ids():
		var runtime = sim.transformers.get_runtime(node_id)
		if runtime == null or not runtime.enabled:
			continue
		if runtime.input_tier not in transformer_input_tiers:
			transformer_input_tiers.append(runtime.input_tier)
		if runtime.output_tier not in transformer_output_tiers:
			transformer_output_tiers.append(runtime.output_tier)


func _fill_relevant_tiers(inventory) -> void:
	var tiers: Dictionary = {}
	for tier in spawnable_tiers:
		tiers[int(tier)] = true
	for tier in weighted_demand_by_tier.keys():
		var tier_int: int = int(tier)
		if tier_int in spawnable_tiers:
			tiers[tier_int] = true
	if inventory != null and (inventory.generic_step_up_tokens > 0 or inventory.generic_step_down_tokens > 0):
		for tier in spawnable_tiers:
			tiers[int(tier)] = true
	if tiers.is_empty():
		relevant_tiers = spawnable_tiers.duplicate()
		return
	var sorted: Array[int] = []
	for tier_key in tiers.keys():
		sorted.append(int(tier_key))
	sorted.sort()
	relevant_tiers = sorted


func _fill_maxed(registry, state) -> void:
	for upgrade_id in registry.get_all_ids():
		var def = registry.get_definition(upgrade_id)
		if def == null or def.repeatable or UpgradeType.is_repeatable_stat_effect(def.effect_type):
			continue
		if _is_maxed(def, state):
			maxed_upgrade_ids[upgrade_id] = true


func _is_maxed(def, state) -> bool:
	if def == null or state == null:
		return false
	if def.repeatable or def.max_level <= 0 or UpgradeType.is_repeatable_stat_effect(def.effect_type):
		return false
	match def.effect_type:
		UpgradeType.EffectType.GLOBAL_DURATION:
			return state.global_duration_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return state.global_production_speed_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return state.global_packet_speed_level >= def.max_level
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return state.get_tier_duration_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return state.get_tier_packet_speed_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			return state.get_tier_production_speed_level(def.tier) >= def.max_level
	return false


func _fill_infrastructure_available(sim, inventory) -> void:
	if _has_usable_infrastructure(sim, inventory):
		infrastructure_available = true
		return
	if not strict_reward_pool:
		infrastructure_available = true
		return
	for upgrade_id in allowed_upgrade_ids:
		if String(upgrade_id) in INFRASTRUCTURE_GRANT_IDS:
			infrastructure_available = true
			return
	infrastructure_available = false


func _has_usable_infrastructure(sim, inventory) -> bool:
	if has_step_up_token or has_step_down_token:
		return true
	if inventory != null and inventory.get_power_line_count() > 0:
		return true
	if sim != null and sim.transformers != null and sim.transformers.has_method("get_transformer_node_ids"):
		if not sim.transformers.get_transformer_node_ids().is_empty():
			return true
	if _graph_has_power_line_or_transformer(sim):
		return true
	var config = _run_config_from_sim(sim)
	if config == null:
		return false
	if int(config.starting_power_line_count) > 0:
		return true
	if not config.starting_power_line_links.is_empty():
		return true
	if not config.starting_transformers.is_empty():
		return true
	if int(config.starting_step_up_transformer_tokens) > 0:
		return true
	if int(config.starting_step_down_transformer_tokens) > 0:
		return true
	return false


func _graph_has_power_line_or_transformer(sim) -> bool:
	if sim == null or sim.graph == null:
		return false
	if sim.graph.has_method("get_all_edge_ids"):
		for edge_id in sim.graph.get_all_edge_ids():
			var edge = sim.graph.get_edge(edge_id)
			if edge != null and edge.has_method("get_wire_type"):
				if int(edge.get_wire_type()) == GridGraphEdge.WireType.POWER_LINE:
					return true
	if sim.graph.has_method("get_all_node_ids"):
		for node_id in sim.graph.get_all_node_ids():
			var node = sim.graph.get_node(node_id)
			if node == null or not node.has_method("get_kind"):
				continue
			var kind: int = int(node.get_kind())
			if kind == GraphNodeKind.Kind.TRANSFORMER or kind == GraphNodeKind.Kind.POWER_LINE_TOWER:
				return true
	return false


func _run_config_from_sim(sim):
	if sim == null:
		return null
	var director = null
	if sim is Dictionary:
		director = sim.get("run_director", null)
	elif "run_director" in sim:
		director = sim.run_director
	if director == null:
		return null
	return director.config
