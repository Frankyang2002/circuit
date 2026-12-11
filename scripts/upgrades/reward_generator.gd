extends RefCounted
## RewardGenerator(reward_type, RewardContext) → up to three weighted candidate ids.
## Candidate persistence is owned by UpgradeService.candidate_sets_by_milestone_key.
class_name RewardGenerator

const RewardType = preload("../progression/reward_type.gd")
const UpgradeType = preload("upgrade_type.gd")
const RewardCandidateSet = preload("reward_candidate_set.gd")
const RewardWeightConfig = preload("reward_weight_config.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")


func generate_candidates(
	milestone_key: String,
	reward_type: int,
	registry,
	context,
	state,
	weight_config: RewardWeightConfig,
	generation_index: int,
) -> RefCounted:
	var set := RewardCandidateSet.new()
	set.milestone_key = milestone_key
	set.reward_type = reward_type
	set.reward_generation_index = generation_index
	var rng := RandomNumberGenerator.new()
	set.rng_seed_used = _seed_for(state.run_seed, milestone_key, generation_index)
	rng.seed = set.rng_seed_used

	var chosen: Array[String] = []
	match reward_type:
		RewardType.Type.MINOR:
			_fill_minor_slots(chosen, registry, context, weight_config, rng)
		RewardType.Type.MAJOR:
			_fill_major_slots(chosen, registry, context, weight_config, rng)
		RewardType.Type.SUPER:
			_fill_super_slots(chosen, registry, context, rng)
		_:
			pass

	if chosen.size() < 3:
		_relax_fill(chosen, registry, context, reward_type, rng)
	if chosen.size() < 3:
		_ensure_repeatable_stat_choices(chosen, registry, context, reward_type, rng)
	set.candidate_upgrade_ids = chosen
	return set


func _seed_for(run_seed: int, milestone_key: String, generation_index: int) -> int:
	return hash("%d:%s:%d" % [run_seed, milestone_key, generation_index])


func _fill_minor_slots(
	chosen: Array,
	registry,
	context,
	weight_config: RewardWeightConfig,
	rng: RandomNumberGenerator,
) -> void:
	var slot1 := _pick_from_tags(
		registry, context, ["connectivity"], chosen, rng, RewardType.Type.MINOR, weight_config
	)
	if slot1 != "":
		chosen.append(slot1)
	var slot2 := _pick_complete_minor(registry, context, weight_config, chosen, rng)
	if slot2 != "":
		chosen.append(slot2)
	var slot3 := _pick_complete_minor(registry, context, weight_config, chosen, rng)
	if slot3 != "":
		chosen.append(slot3)


func _fill_major_slots(
	chosen: Array,
	registry,
	context,
	weight_config: RewardWeightConfig,
	rng: RandomNumberGenerator,
) -> void:
	var slot1 := _pick_major_placement(registry, context, weight_config, chosen, rng)
	if slot1 != "":
		chosen.append(slot1)
	var slot2 := _pick_major_placement(registry, context, weight_config, chosen, rng)
	if slot2 != "" and not chosen.has(slot2):
		chosen.append(slot2)
	var slot3 := _pick_major_placement(registry, context, weight_config, chosen, rng)
	if slot3 != "" and not chosen.has(slot3):
		chosen.append(slot3)


func _pick_major_placement(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	if rng.randf() < 0.22:
		var infrastructure_pick := _pick_infrastructure(registry, context, excluded)
		if infrastructure_pick != "":
			return infrastructure_pick
	return _pick_generator(registry, context, weight_config, excluded, rng)


func _pick_infrastructure(registry, context, excluded: Array) -> String:
	var upgrade_id := "major_infrastructure"
	if excluded.has(upgrade_id) or context.maxed_upgrade_ids.has(upgrade_id):
		return ""
	var def = registry.get_definition(upgrade_id)
	if def == null or not _upgrade_allowed(def, context):
		return ""
	return upgrade_id


func _pick_zone(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	var pool: Array[String] = []
	for tier in context.relevant_tiers:
		var id: String = "minor_zone_t%d" % tier
		if excluded.has(id) or context.maxed_upgrade_ids.has(id):
			continue
		var def = registry.get_definition(id)
		if def == null or not _upgrade_allowed(def, context):
			continue
		pool.append(id)
	if pool.is_empty():
		return ""
	return _weighted_pick(pool, context, weight_config.major_generator_baseline, weight_config.major_generator_exponent, rng)


func _fill_super_slots(chosen: Array, registry, context, rng: RandomNumberGenerator) -> void:
	for upgrade_id in [
		"super_universal_generator",
		"minor_global_production",
		"minor_global_duration",
		"minor_global_transport",
	]:
		if chosen.size() >= 3:
			break
		if context.maxed_upgrade_ids.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def != null and _upgrade_allowed(def, context) and not chosen.has(upgrade_id):
			chosen.append(upgrade_id)


func _pick_from_tags(
	registry,
	context,
	tags: Array,
	excluded: Array,
	rng: RandomNumberGenerator,
	reward_type: int,
	weight_config = null,
) -> String:
	var pool: Array[String] = []
	for upgrade_id in registry.get_ids_for_reward_type(reward_type):
		if excluded.has(upgrade_id) or context.maxed_upgrade_ids.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def == null:
			continue
		if not _upgrade_allowed(def, context):
			continue
		for tag in tags:
			if tag in def.tags:
				pool.append(upgrade_id)
				break
	if pool.is_empty():
		return ""
	if weight_config == null:
		return pool[rng.randi_range(0, pool.size() - 1)]
	return _weighted_pick(
		pool,
		context,
		weight_config.minor_tier_baseline,
		weight_config.minor_tier_exponent,
		rng,
	)


func _pick_power_or_sink_stat(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	var pool: Array[String] = _collect_stat_upgrade_ids(registry, context, excluded)
	if pool.is_empty():
		return ""
	return _weighted_pick(
		pool,
		context,
		weight_config.minor_tier_baseline,
		weight_config.minor_tier_exponent,
		rng,
	)


func _collect_stat_upgrade_ids(registry, context, excluded: Array) -> Array[String]:
	var pool: Array[String] = []
	for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MINOR):
		if excluded.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def == null or not _upgrade_allowed(def, context):
			continue
		if (
			context.maxed_upgrade_ids.has(upgrade_id)
			and not UpgradeType.is_repeatable_stat_effect(def.effect_type)
		):
			continue
		if def.effect_type in [
			UpgradeType.EffectType.TIER_POWERED_DURATION,
			UpgradeType.EffectType.TIER_PACKET_SPEED,
			UpgradeType.EffectType.TIER_PRODUCTION_SPEED,
		]:
			pool.append(upgrade_id)
	return pool


func _pick_generator(registry, context, weight_config, excluded: Array, rng: RandomNumberGenerator) -> String:
	var pool: Array[String] = []
	for tier in context.relevant_tiers:
		var id: String = "major_generator_t%d" % tier
		if excluded.has(id) or context.maxed_upgrade_ids.has(id):
			continue
		var def = registry.get_definition(id)
		if def == null or not _upgrade_allowed(def, context):
			continue
		pool.append(id)
	if pool.is_empty():
		return ""
	return _weighted_major_pick(pool, context, weight_config, rng)


func _weighted_major_pick(
	pool: Array[String],
	context,
	weight_config: RewardWeightConfig,
	rng: RandomNumberGenerator,
) -> String:
	var weights: Array[float] = []
	var total: float = 0.0
	for upgrade_id in pool:
		var tier: int = _tier_from_id(upgrade_id)
		var demand: float = float(context.weighted_demand_by_tier.get(tier, 0.0))
		var w: float = weight_config.major_generator_baseline + pow(demand, weight_config.major_generator_exponent)
		weights.append(w)
		total += w
	if total <= 0.0:
		return pool[rng.randi_range(0, pool.size() - 1)]
	var roll: float = rng.randf() * total
	var accum: float = 0.0
	for i in range(pool.size()):
		accum += weights[i]
		if roll <= accum:
			return pool[i]
	return pool[pool.size() - 1]


func _pick_complete_minor(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	var pool: Array[String] = _collect_valid_minor_ids(registry, context, excluded)
	if pool.is_empty():
		return ""
	return _weighted_pick(
		pool,
		context,
		weight_config.minor_tier_baseline,
		weight_config.minor_tier_exponent,
		rng,
	)


func _collect_valid_minor_ids(registry, context, excluded: Array) -> Array[String]:
	var pool: Array[String] = []
	for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MINOR):
		if excluded.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def == null:
			continue
		if def.effect_type in [
			UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED,
			UpgradeType.EffectType.GLOBAL_DURATION,
			UpgradeType.EffectType.GLOBAL_PACKET_SPEED,
		]:
			continue
		if not _upgrade_allowed(def, context):
			continue
		if (
			context.maxed_upgrade_ids.has(upgrade_id)
			and not def.repeatable
			and not UpgradeType.is_repeatable_stat_effect(def.effect_type)
		):
			continue
		pool.append(upgrade_id)
	return pool


func _weighted_pick(
	pool: Array[String],
	context,
	baseline: float,
	exponent: float,
	rng: RandomNumberGenerator,
) -> String:
	var weights: Array[float] = []
	var total: float = 0.0
	for upgrade_id in pool:
		var tier: int = _tier_from_id(upgrade_id)
		var demand: float = float(context.weighted_demand_by_tier.get(tier, 0.0))
		var w: float = baseline + pow(demand, exponent)
		w *= context.selection_weight_multiplier_for_id(upgrade_id)
		weights.append(w)
		total += w
	if total <= 0.0:
		return pool[rng.randi_range(0, pool.size() - 1)]
	var roll: float = rng.randf() * total
	var accum: float = 0.0
	# Tier weights use current sink-demand distribution from RewardContext.
	for i in range(pool.size()):
		accum += weights[i]
		if roll <= accum:
			return pool[i]
	return pool[pool.size() - 1]


func _tier_from_id(upgrade_id: String) -> int:
	var parts: PackedStringArray = upgrade_id.split("_t")
	if parts.size() < 2:
		return 1
	return int(parts[parts.size() - 1])


func _upgrade_allowed(def, context) -> bool:
	if def == null or context == null:
		return false
	if not context.allowed_upgrade_ids.is_empty():
		if StringName(def.upgrade_id) not in context.allowed_upgrade_ids:
			return false
	if def.tier <= 0:
		return true
	if def.effect_type == UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
		return def.tier in context.spawnable_tiers and def.tier in context.owned_producible_tiers
	if def.effect_type == UpgradeType.EffectType.TIER_POWERED_DURATION:
		return def.tier in context.spawnable_tiers
	if def.effect_type == UpgradeType.EffectType.TIER_PACKET_SPEED:
		if not context.infrastructure_available:
			return false
		return def.tier in context.spawnable_tiers
	var tier_gated: Array = [
		UpgradeType.EffectType.GENERATOR_TOKEN,
		UpgradeType.EffectType.ZONE_TOKEN,
	]
	if def.effect_type in tier_gated:
		return def.tier in context.spawnable_tiers
	return true


func _uses_strict_reward_pool(context) -> bool:
	return context != null and context.strict_reward_pool


func _relax_fill(
	chosen: Array,
	registry,
	context,
	reward_type: int,
	rng: RandomNumberGenerator,
) -> void:
	var pool: Array[String] = []
	for upgrade_id in registry.get_ids_for_reward_type(reward_type):
		if chosen.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def == null:
			continue
		if (
			reward_type == RewardType.Type.MINOR
			and def.effect_type in [
				UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED,
				UpgradeType.EffectType.GLOBAL_DURATION,
				UpgradeType.EffectType.GLOBAL_PACKET_SPEED,
			]
		):
			continue
		if (
			reward_type == RewardType.Type.MAJOR
			and def.effect_type == UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN
		):
			continue
		if not _upgrade_allowed(def, context):
			continue
		if def.repeatable or not context.maxed_upgrade_ids.has(upgrade_id):
			pool.append(upgrade_id)
	while chosen.size() < 3 and not pool.is_empty():
		var pick: String = pool[rng.randi_range(0, pool.size() - 1)]
		if not chosen.has(pick):
			chosen.append(pick)
		pool.erase(pick)
	if (
		not _uses_strict_reward_pool(context)
		and chosen.is_empty()
		and reward_type == RewardType.Type.MINOR
	):
		if not chosen.has("minor_standard_wire_bundle"):
			chosen.append("minor_standard_wire_bundle")


func _ensure_repeatable_stat_choices(
	chosen: Array,
	registry,
	context,
	reward_type: int,
	rng: RandomNumberGenerator,
) -> void:
	if reward_type != RewardType.Type.MINOR or chosen.size() >= 3:
		return
	var unused: Array[String] = _collect_stat_upgrade_ids(registry, context, chosen)
	while chosen.size() < 3 and not unused.is_empty():
		var pick: String = unused[rng.randi_range(0, unused.size() - 1)]
		chosen.append(pick)
		unused.erase(pick)
	if chosen.size() >= 3:
		return
	var any_stats: Array[String] = _collect_stat_upgrade_ids(registry, context, [])
	while chosen.size() < 3 and not any_stats.is_empty():
		chosen.append(any_stats[rng.randi_range(0, any_stats.size() - 1)])
