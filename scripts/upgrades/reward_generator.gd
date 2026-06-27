extends RefCounted
## Builds deterministic reward candidate sets from registry, demand context, and weights.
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
		registry, context, ["connectivity"], chosen, rng, RewardType.Type.MINOR
	)
	if slot1 != "":
		chosen.append(slot1)
	var slot2 := _pick_tier_specific(registry, context, weight_config, chosen, rng, false)
	if slot2 != "":
		chosen.append(slot2)
	var slot3 := _pick_flexible_minor(registry, context, weight_config, chosen, rng)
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
	if not chosen.has("major_transformer_pair") and not context.maxed_upgrade_ids.has("major_transformer_pair"):
		if registry.get_definition("major_transformer_pair") != null:
			chosen.append("major_transformer_pair")
	var slot3 := _pick_major_placement(registry, context, weight_config, chosen, rng)
	if slot3 != "" and not chosen.has(slot3):
		chosen.append(slot3)
	elif not chosen.has("major_transformer_pair"):
		if registry.get_definition("major_transformer_pair") != null:
			chosen.append("major_transformer_pair")


func _pick_major_placement(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	if rng.randf() < 0.4:
		var zone_pick := _pick_zone(registry, context, weight_config, excluded, rng)
		if zone_pick != "":
			return zone_pick
	return _pick_generator(registry, context, weight_config, excluded, rng)


func _pick_zone(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
) -> String:
	var pool: Array[String] = []
	for tier in context.relevant_tiers:
		var id: String = "major_zone_t%d" % tier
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
		"super_global_production_speed",
		"super_global_packet_speed",
		"super_universal_generator",
	]:
		if context.maxed_upgrade_ids.has(upgrade_id):
			continue
		if registry.get_definition(upgrade_id) != null and not chosen.has(upgrade_id):
			chosen.append(upgrade_id)


func _pick_from_tags(
	registry,
	context,
	tags: Array,
	excluded: Array,
	rng: RandomNumberGenerator,
	reward_type: int,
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
	return pool[rng.randi_range(0, pool.size() - 1)]


func _pick_tier_specific(
	registry,
	context,
	weight_config: RewardWeightConfig,
	excluded: Array,
	rng: RandomNumberGenerator,
	major: bool,
) -> String:
	var pool: Array[String] = []
	for tier in context.relevant_tiers:
		var prefix: String = "major_generator_t" if major else "minor_tier_"
		for suffix in ["duration_t%d" % tier, "packet_speed_t%d" % tier] if not major else ["%d" % tier]:
			var id: String = prefix + suffix if not major else "major_generator_t%d" % tier
			if major:
				id = "major_generator_t%d" % tier
			else:
				id = "minor_tier_duration_t%d" % tier if "duration" in suffix else "minor_tier_packet_speed_t%d" % tier
			if excluded.has(id) or context.maxed_upgrade_ids.has(id):
				continue
			var def = registry.get_definition(id)
			if def == null or not _upgrade_allowed(def, context):
				continue
			pool.append(id)
	if pool.is_empty():
		return ""
	if major:
		return _weighted_pick(pool, context, weight_config.major_generator_baseline, weight_config.major_generator_exponent, rng)
	return _weighted_pick(pool, context, weight_config.minor_tier_baseline, weight_config.minor_tier_exponent, rng)


func _pick_generator(registry, context, weight_config, excluded: Array, rng: RandomNumberGenerator) -> String:
	return _pick_tier_specific(registry, context, weight_config, excluded, rng, true)


func _pick_flexible_minor(registry, context, weight_config, excluded: Array, rng: RandomNumberGenerator) -> String:
	var candidates: Array[String] = []
	if not excluded.has("minor_production_speed_token"):
		candidates.append("minor_production_speed_token")
	if not excluded.has("minor_demolish_token"):
		var demolish_def = registry.get_definition("minor_demolish_token")
		if demolish_def != null and _upgrade_allowed(demolish_def, context):
			candidates.append("minor_demolish_token")
	for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MINOR):
		if excluded.has(upgrade_id) or context.maxed_upgrade_ids.has(upgrade_id):
			continue
		var def = registry.get_definition(upgrade_id)
		if def == null or not _upgrade_allowed(def, context):
			continue
		if def.effect_type == UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			if not excluded.has(upgrade_id):
				candidates.append(upgrade_id)
		elif "tier_specific" in def.tags:
			candidates.append(upgrade_id)
	if candidates.is_empty():
		return ""
	return candidates[rng.randi_range(0, candidates.size() - 1)]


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
		weights.append(w)
		total += w
	if total <= 0.0:
		return pool[rng.randi_range(0, pool.size() - 1)]
	var roll: float = rng.randf() * total
	var accum: float = 0.0
	# Tier weights use current sink-demand distribution from RewardContextBuilder.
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
	if def.tier <= 0:
		return true
	var tier_gated: Array = [
		UpgradeType.EffectType.TIER_POWERED_DURATION,
		UpgradeType.EffectType.TIER_PACKET_SPEED,
		UpgradeType.EffectType.GENERATOR_TOKEN,
		UpgradeType.EffectType.ZONE_TOKEN,
	]
	if def.effect_type in tier_gated:
		return def.tier in context.spawnable_tiers
	return true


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
		if not _upgrade_allowed(def, context):
			continue
		if def.repeatable or not context.maxed_upgrade_ids.has(upgrade_id):
			pool.append(upgrade_id)
	while chosen.size() < 3 and not pool.is_empty():
		var pick: String = pool[rng.randi_range(0, pool.size() - 1)]
		if not chosen.has(pick):
			chosen.append(pick)
		pool.erase(pick)
	if chosen.is_empty() and reward_type == RewardType.Type.MINOR:
		if not chosen.has("minor_standard_wire_bundle"):
			chosen.append("minor_standard_wire_bundle")
