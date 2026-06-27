extends RefCounted
class_name RewardContextBuilder

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const SinkState = preload("../sim/sink/sink_state.gd")
const RewardContext = preload("reward_context.gd")
const RewardWeightConfig = preload("reward_weight_config.gd")
const UpgradeRegistry = preload("upgrade_registry.gd")
const UpgradeState = preload("upgrade_state.gd")
const UpgradeBalanceConfig = preload("upgrade_balance_config.gd")
const UpgradeType = preload("upgrade_type.gd")

var _weight_config: RewardWeightConfig = RewardWeightConfig.new()
var _balance: UpgradeBalanceConfig = UpgradeBalanceConfig.new()


func build(sim, registry: UpgradeRegistry, state: UpgradeState, inventory) -> RefCounted:
	var ctx := RewardContext.new()
	if sim == null:
		ctx.relevant_tiers = [1]
		return ctx
	_build_demand(sim, ctx)
	_build_spawnable_tiers(sim, ctx)
	_build_owned_tiers(sim, ctx)
	_build_transformer_tiers(sim, ctx)
	if inventory != null:
		ctx.has_step_up_token = inventory.generic_step_up_tokens > 0
		ctx.has_step_down_token = inventory.generic_step_down_tokens > 0
	_build_relevant_tiers(ctx, inventory)
	_build_maxed(registry, state, ctx)
	return ctx


func _build_demand(sim, ctx: RewardContext) -> void:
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
		ctx.weighted_demand_by_tier[tier] = (
			float(ctx.weighted_demand_by_tier.get(tier, 0.0)) + weight
		)


func _sink_state_weight(state: int) -> float:
	match state:
		SinkState.State.REQUESTING:
			return _weight_config.requesting_sink_weight
		SinkState.State.CRITICAL:
			return _weight_config.critical_sink_weight
		_:
			return _weight_config.powered_sink_weight


func _build_spawnable_tiers(sim, ctx: RewardContext) -> void:
	ctx.spawnable_tiers = _spawnable_tiers_for_sim(sim)


func _spawnable_tiers_for_sim(sim) -> Array[int]:
	if sim == null or sim.run_director == null or sim.run_director.config == null:
		return [1]
	var phase_index: int = sim.run_director.phase_index
	var phases = sim.run_director.config.phases
	if phase_index < 0 or phase_index >= phases.size():
		return [1]
	var weights: Dictionary = phases[phase_index].get_tier_weights()
	var tiers: Array[int] = []
	for tier_key in weights.keys():
		var tier: int = int(tier_key)
		if float(weights[tier_key]) > 0.0 and EnergyTier.is_valid(tier):
			tiers.append(tier)
	tiers.sort()
	if tiers.is_empty():
		return [1]
	return tiers


func _build_owned_tiers(sim, ctx: RewardContext) -> void:
	if sim.generators == null:
		return
	for node_id in sim.generators.get_generator_node_ids():
		var runtime = sim.generators.get_runtime(node_id)
		if runtime == null or not runtime.enabled:
			continue
		if runtime.is_universal:
			ctx.has_universal_generator = true
			for tier in EnergyTier.all_tiers():
				if tier not in ctx.owned_producible_tiers:
					ctx.owned_producible_tiers.append(tier)
		else:
			for tier in runtime.producible_tiers:
				if tier not in ctx.owned_producible_tiers:
					ctx.owned_producible_tiers.append(tier)


func _build_transformer_tiers(sim, ctx: RewardContext) -> void:
	if sim.transformers == null:
		return
	for node_id in sim.transformers.get_transformer_node_ids():
		var runtime = sim.transformers.get_runtime(node_id)
		if runtime == null or not runtime.enabled:
			continue
		if runtime.input_tier not in ctx.transformer_input_tiers:
			ctx.transformer_input_tiers.append(runtime.input_tier)
		if runtime.output_tier not in ctx.transformer_output_tiers:
			ctx.transformer_output_tiers.append(runtime.output_tier)


func _build_relevant_tiers(ctx: RewardContext, inventory) -> void:
	var tiers: Dictionary = {}
	for tier in ctx.spawnable_tiers:
		tiers[int(tier)] = true
	for tier in ctx.weighted_demand_by_tier.keys():
		var tier_int: int = int(tier)
		if tier_int in ctx.spawnable_tiers:
			tiers[tier_int] = true
	if inventory != null and (inventory.generic_step_up_tokens > 0 or inventory.generic_step_down_tokens > 0):
		for tier in ctx.spawnable_tiers:
			tiers[int(tier)] = true
	if tiers.is_empty():
		ctx.relevant_tiers = ctx.spawnable_tiers.duplicate()
		return
	var sorted: Array[int] = []
	for tier_key in tiers.keys():
		sorted.append(int(tier_key))
	sorted.sort()
	ctx.relevant_tiers = sorted


func _build_maxed(registry: UpgradeRegistry, state: UpgradeState, ctx: RewardContext) -> void:
	for upgrade_id in registry.get_all_ids():
		var def = registry.get_definition(upgrade_id)
		if def == null or def.repeatable:
			continue
		if _is_maxed(def, state):
			ctx.maxed_upgrade_ids[upgrade_id] = true


func _is_maxed(def, state: UpgradeState) -> bool:
	match def.effect_type:
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return state.get_tier_duration_level(def.tier) >= def.max_level
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return state.get_tier_packet_speed_level(def.tier) >= def.max_level
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return state.global_production_speed_level >= def.max_level
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return state.global_packet_speed_level >= def.max_level
	return false
