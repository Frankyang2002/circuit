extends RefCounted
class_name LevelPresetHelpers

const LevelPhaseDefinition = preload("level_phase_definition.gd")
const StartingEntityPlacement = preload("../map/starting_entity_placement.gd")
const TransformerRules = preload("../sim/transformer/transformer_rules.gd")


static func universal_generator(x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacement.new()
	entity.entity_type = StartingEntityPlacement.EntityType.GENERATOR
	entity.is_universal = true
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func dedicated_generator(tier: int, x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacement.new()
	entity.entity_type = StartingEntityPlacement.EntityType.GENERATOR
	entity.tier = tier
	entity.is_universal = false
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func fixed_step_up_transformer(x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacement.new()
	entity.entity_type = StartingEntityPlacement.EntityType.TRANSFORMER
	entity.transformer_direction = TransformerRules.Direction.STEP_UP
	entity.is_fixed_infrastructure = true
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func power_line_link(from_cell: Vector2i, to_cell: Vector2i) -> Vector4i:
	return Vector4i(from_cell.x, from_cell.y, to_cell.x, to_cell.y)


static func starting_step_up_transformer(x: int, y: int) -> StartingEntityPlacement:
	var entity := StartingEntityPlacement.new()
	entity.entity_type = StartingEntityPlacement.EntityType.TRANSFORMER
	entity.transformer_direction = TransformerRules.Direction.STEP_UP
	entity.cell_x = x
	entity.cell_y = y
	return entity


static func starting_sink(
	tier: int,
	x: int,
	y: int,
	first_deadline: float = 30.0,
	demand_delay: float = 0.0,
) -> StartingEntityPlacement:
	var entity := StartingEntityPlacement.new()
	entity.entity_type = StartingEntityPlacement.EntityType.SINK
	entity.tier = tier
	entity.cell_x = x
	entity.cell_y = y
	entity.initial_powered_duration = 0.0
	entity.initial_request_deadline = first_deadline
	entity.initial_demand_delay = demand_delay
	return entity


static func spawn_phase(spec: Dictionary) -> LevelPhaseDefinition:
	var phase := LevelPhaseDefinition.new()
	phase.phase_id = spec.get("id", &"")
	phase.begins_at_progress = int(spec.get("begins_at", 0))
	phase.active_zone_ids.clear()
	for zone_id in spec.get("zones", [&"all"]):
		phase.active_zone_ids.append(zone_id)
	phase.tier_1_weight = float(spec.get("t1", 0.0))
	phase.tier_2_weight = float(spec.get("t2", 0.0))
	phase.tier_3_weight = float(spec.get("t3", 0.0))
	phase.tier_4_weight = float(spec.get("t4", 0.0))
	phase.tier_5_weight = float(spec.get("t5", 0.0))
	phase.maximum_active_sinks = int(spec.get("max_sinks", 256))
	phase.continuous_sink_spawning = bool(spec.get("continuous", true))
	phase.powered_duration_multiplier = float(spec.get("powered_mult", 1.0))
	phase.request_deadline_multiplier = float(spec.get("deadline_mult", 1.0))
	phase.allowed_upgrade_ids.clear()
	for upgrade_id in spec.get("upgrades", []):
		phase.allowed_upgrade_ids.append(upgrade_id)
	return phase


static func with_infrastructure(upgrades: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = upgrades.duplicate()
	if not result.has(&"major_infrastructure"):
		result.append(&"major_infrastructure")
	return result


static func minor_stat_ids_for_tiers(
	tiers: Array[int],
	include_packet_speed: bool = true,
) -> Array[StringName]:
	var ids: Array[StringName] = []
	for tier in tiers:
		ids.append(StringName("minor_tier_production_t%d" % tier))
		ids.append(StringName("minor_tier_duration_t%d" % tier))
		if include_packet_speed:
			ids.append(StringName("minor_tier_packet_speed_t%d" % tier))
	return ids


static func with_core_minors(
	extra: Array[StringName],
	tiers: Array[int],
	include_infrastructure: bool = true,
	include_packet_speed: bool = true,
) -> Array[StringName]:
	var result: Array[StringName] = [
		&"minor_standard_wire_bundle",
		&"minor_demolish_token",
	]
	for upgrade_id in extra:
		if not result.has(upgrade_id):
			result.append(upgrade_id)
	for upgrade_id in minor_stat_ids_for_tiers(tiers, include_packet_speed):
		if not result.has(upgrade_id):
			result.append(upgrade_id)
	if include_infrastructure:
		return with_infrastructure(result)
	return result


static func level1_upgrades() -> Array[StringName]:
	return with_core_minors([&"major_generator_t1"], [1], false, false)


static func level2_upgrades() -> Array[StringName]:
	return with_core_minors([&"major_generator_t1", &"major_generator_t2"], [1, 2], false, false)


static func level3_upgrades() -> Array[StringName]:
	return with_core_minors(
		[&"major_generator_t1", &"major_generator_t2", &"super_universal_generator"],
		[1, 2],
		false,
		false,
	)


static func chapter_green_blue_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"major_generator_t1",
			&"major_generator_t2",
			&"super_universal_generator",
		],
		[1, 2],
	)


static func chapter_green_blue_cyan_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"super_universal_generator",
		],
		[1, 2, 3],
	)


static func chapter_zoning_four_tier_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"major_generator_t4",
			&"super_universal_generator",
		],
		[1, 2, 3, 4],
	)


static func chapter_zoning_green_upgrades() -> Array[StringName]:
	return with_core_minors(
		[&"minor_zone_t1", &"major_generator_t1", &"super_universal_generator"],
		[1],
	)


static func chapter_zoning_green_blue_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_zone_t1",
			&"minor_zone_t2",
			&"major_generator_t1",
			&"major_generator_t2",
			&"super_universal_generator",
		],
		[1, 2],
	)


static func chapter_zoning_green_blue_cyan_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_zone_t1",
			&"minor_zone_t2",
			&"minor_zone_t3",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"super_universal_generator",
		],
		[1, 2, 3],
	)


static func chapter_transformer_green_blue_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_transformer_pair",
			&"major_generator_t1",
			&"major_generator_t2",
			&"super_universal_generator",
		],
		[1, 2],
	)


static func chapter_transformer_green_blue_cyan_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_transformer_pair",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"super_universal_generator",
		],
		[1, 2, 3],
	)


static func chapter_transformer_green_blue_cyan_orange_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"minor_transformer_pair",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"major_generator_t4",
			&"super_universal_generator",
		],
		[1, 2, 3, 4],
	)


static func chapter_green_red_gen_only() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"minor_transformer_pair",
			&"major_generator_t1",
			&"major_generator_t5",
		],
		[1, 5],
	)


static func chapter_transformer_full_upgrades() -> Array[StringName]:
	return with_core_minors(
		[
			&"minor_power_line_bundle",
			&"minor_transformer_pair",
			&"major_generator_t1",
			&"major_generator_t2",
			&"major_generator_t3",
			&"major_generator_t4",
			&"major_generator_t5",
			&"super_universal_generator",
		],
		[1, 2, 3, 4, 5],
	)
