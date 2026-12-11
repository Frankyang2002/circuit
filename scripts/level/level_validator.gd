extends RefCounted
class_name LevelValidator

const LevelDefinitionScript = preload("level_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const MapDefinitionScript = preload("../map/map_definition.gd")
const MapCellRulesScript = preload("../map/map_cell_rules.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const TransformerRules = preload("../sim/transformer/transformer_rules.gd")
const CampaignStarMath = preload("campaign_star_math.gd")
const MapTerrainValidator = preload("../map/map_terrain_validator.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const MIN_STARTING_INFRASTRUCTURE_DISTANCE := 2


static func validate(level: LevelDefinition) -> Dictionary:
	if level == null:
		return {"ok": false, "reason": "level_is_null"}
	if not level.is_playable:
		return {"ok": true, "reason": "placeholder"}
	if level.map_definition == null:
		return {"ok": false, "reason": "level_has_no_map"}
	if level.phases.is_empty():
		return {"ok": false, "reason": "level_has_no_phases"}
	if not CampaignStarMath.validate_thresholds(level.star_1_score, level.star_2_score, level.star_3_score):
		return {"ok": false, "reason": "invalid_star_thresholds"}
	var first_phase: LevelPhaseDefinition = level.phases[0]
	if first_phase.begins_at_progress != 0:
		return {"ok": false, "reason": "first_phase_must_begin_at_zero"}
	for phase_index in range(level.phases.size()):
		var phase: LevelPhaseDefinition = level.phases[phase_index]
		var tier_check := _validate_phase_tiers(phase)
		if not tier_check.get("ok", false):
			return tier_check
		var zone_check := _validate_phase_zones(level.map_definition, phase)
		if not zone_check.get("ok", false):
			return zone_check
		if phase.allowed_upgrade_ids.is_empty():
			return {"ok": false, "reason": "phase_has_no_allowed_upgrades", "phase_id": phase.phase_id}
	var entity_check := _validate_starting_entities(level, level.map_definition)
	if not entity_check.get("ok", false):
		return entity_check
	var sink_check := validate_preset_sinks(level)
	if not sink_check.get("ok", false):
		return sink_check
	var spawn_check := _validate_spawn_zones(level)
	if not spawn_check.get("ok", false):
		return spawn_check
	return {"ok": true}


static func _validate_phase_tiers(phase: LevelPhaseDefinition) -> Dictionary:
	var weights: Dictionary = phase.get_tier_weights()
	var has_positive: bool = false
	for tier_key in weights.keys():
		if float(weights[tier_key]) > 0.0:
			has_positive = true
			break
	if not has_positive:
		return {"ok": false, "reason": "phase_has_no_tier_weights", "phase_id": phase.phase_id}
	return {"ok": true}


static func _validate_phase_zones(map_def: MapDefinition, phase: LevelPhaseDefinition) -> Dictionary:
	if phase.active_zone_ids.is_empty():
		return {"ok": true}
	var known: Dictionary = {}
	for zone in map_def.sink_spawn_zones:
		if zone != null:
			known[zone.zone_id] = true
	for zone_id in phase.active_zone_ids:
		if not known.has(zone_id):
			return {"ok": false, "reason": "unknown_zone", "zone_id": zone_id}
	return {"ok": true}


static func _validate_starting_entities(level: LevelDefinition, map_def: MapDefinition) -> Dictionary:
	var occupied: Dictionary = {}
	for entity in level.starting_entities:
		if entity == null:
			continue
		var cell: Vector3i = entity.get_cell()
		if not MapTerrainValidator._cell_inside_stage0(map_def, Vector2i(cell.x, cell.y)):
			return {"ok": false, "reason": "starting_entity_outside_map", "cell": cell}
		var key := "%d,%d,%d" % [cell.x, cell.y, cell.z]
		if occupied.has(key):
			return {"ok": false, "reason": "starting_entities_overlap", "cell": cell}
		occupied[key] = true
		var obstacle_rules := map_def.get_cell_rules_at(Vector2i(cell.x, cell.y))
		if entity.entity_type != StartingEntityPlacementScript.EntityType.SINK:
			if obstacle_rules != null and (
				obstacle_rules.blocks_entities or obstacle_rules.blocks_infrastructure
			):
				return {"ok": false, "reason": "starting_entity_on_obstacle", "cell": cell}
		elif obstacle_rules != null and obstacle_rules.blocks_entities:
			return {"ok": false, "reason": "starting_entity_on_obstacle", "cell": cell}
		if map_def.is_water_cell(Vector2i(cell.x, cell.y)):
			return {"ok": false, "reason": "starting_entity_on_river", "cell": cell}
		if entity.entity_type == StartingEntityPlacementScript.EntityType.TRANSFORMER:
			if entity.transformer_direction not in [
				TransformerRules.Direction.STEP_UP,
				TransformerRules.Direction.STEP_DOWN,
			]:
				return {"ok": false, "reason": "invalid_transformer_direction", "cell": cell}
	return {"ok": true}


static func validate_preset_sinks(level: LevelDefinition) -> Dictionary:
	if level == null:
		return {"ok": false, "reason": "level_is_null", "failures": []}
	var map_def: MapDefinition = level.map_definition
	if map_def == null:
		return {"ok": false, "reason": "level_has_no_map", "failures": []}
	var failures: Array = []
	for entity in level.starting_entities:
		if entity == null:
			continue
		if entity.entity_type != StartingEntityPlacementScript.EntityType.SINK:
			continue
		var result: Dictionary = validate_preset_sink(level, entity)
		if not result.get("ok", false):
			failures.append(result)
	if failures.is_empty():
		return {"ok": true, "failures": []}
	return {
		"ok": false,
		"reason": str(failures[0].get("message", failures[0].get("reason", "preset_sink_invalid"))),
		"failures": failures,
	}


static func validate_preset_sink(level: LevelDefinition, entity) -> Dictionary:
	var map_def: MapDefinition = level.map_definition
	var cell := Vector2i(entity.cell_x, entity.cell_y)
	var sink_tier: int = int(entity.tier)
	var zone_tier: int = map_def.get_zone_tier_at(cell)
	var label := _level_label(level)
	var base := {
		"ok": false,
		"level": label,
		"level_id": level.level_id,
		"level_number": level.level_number,
		"sink_tier": sink_tier,
		"cell": cell,
		"zone_tier": zone_tier,
	}
	if not MapTerrainValidator._cell_inside_maximum(map_def, cell):
		return _preset_sink_fail(base, "coordinate_missing", "coordinate is outside the authored map")
	if not MapTerrainValidator._cell_inside_stage0(map_def, cell):
		return _preset_sink_fail(base, "outside_stage0", "locked tile; starting sinks must be inside Stage 0")
	if map_def.is_water_cell(cell):
		return _preset_sink_fail(base, "on_water", "river/water is not a valid sink tile")
	if not map_def.is_land_cell(cell):
		return _preset_sink_fail(base, "not_land", "tile is not buildable land")
	var obstacle_rules := map_def.get_cell_rules_at(cell)
	if obstacle_rules != null and (
		obstacle_rules.blocks_entities or obstacle_rules.blocks_sink_spawn
	):
		return _preset_sink_fail(base, "blocked", "tile blocks sink placement")
	var occupants := 0
	for other in level.starting_entities:
		if other == null:
			continue
		if (
			other.cell_x == entity.cell_x
			and other.cell_y == entity.cell_y
			and other.cell_layer == entity.cell_layer
		):
			occupants += 1
	if occupants > 1:
		return _preset_sink_fail(base, "occupied", "conflicting starting infrastructure occupies this tile")
	for other in level.starting_entities:
		if other == null or other == entity:
			continue
		var dist: int = absi(other.cell_x - entity.cell_x) + absi(other.cell_y - entity.cell_y)
		if dist >= MIN_STARTING_INFRASTRUCTURE_DISTANCE:
			continue
		if other.entity_type == StartingEntityPlacementScript.EntityType.GENERATOR:
			return _preset_sink_fail(base, "too_close", "too close to starting generator")
		if other.entity_type == StartingEntityPlacementScript.EntityType.SINK:
			return _preset_sink_fail(base, "too_close", "too close to another starting sink")
	if not EnergyTier.is_sink_zone_compatible(sink_tier, zone_tier):
		return _preset_sink_fail(
			base,
			"zone_mismatch",
			"conflicts with TIER_%d zone" % zone_tier,
		)
	return {
		"ok": true,
		"level": label,
		"sink_tier": sink_tier,
		"cell": cell,
		"zone_tier": zone_tier,
	}


static func _level_label(level: LevelDefinition) -> String:
	if level.level_number > 0:
		return "%d %s" % [level.level_number, level.display_name]
	return String(level.level_id)


static func _preset_sink_fail(base: Dictionary, reason: String, detail: String) -> Dictionary:
	var result := base.duplicate()
	result["ok"] = false
	result["reason"] = reason
	var cell: Vector2i = result.get("cell", Vector2i.ZERO)
	result["message"] = "Level %s preset TIER_%d sink at (%d,%d) %s." % [
		str(result.get("level", "")),
		int(result.get("sink_tier", 0)),
		cell.x,
		cell.y,
		detail,
	]
	return result


static func _rules_at(map_def: MapDefinition, cell: Vector2i) -> MapCellRules:
	return map_def.get_cell_rules_at(cell)


static func _validate_spawn_zones(level: LevelDefinition) -> Dictionary:
	var map_def: MapDefinition = level.map_definition
	var half_w: int = map_def.grid_width / 2
	var half_h: int = map_def.grid_height / 2
	for phase in level.phases:
		if phase.active_zone_ids.is_empty():
			continue
		for zone_id in phase.active_zone_ids:
			var zone_cells: Array[Vector2i] = []
			for zone in map_def.sink_spawn_zones:
				if zone != null and zone.zone_id == zone_id:
					zone_cells = zone.cells
					break
			var valid_count: int = 0
			for cell in zone_cells:
				if absi(cell.x) > half_w or absi(cell.y) > half_h:
					continue
				valid_count += 1
			if valid_count <= 0:
				return {"ok": false, "reason": "zone_has_no_valid_cells", "zone_id": zone_id}
	return {"ok": true}
