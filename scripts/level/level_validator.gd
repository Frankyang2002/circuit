extends RefCounted
class_name LevelValidator

const LevelDefinitionScript = preload("level_definition.gd")
const LevelPhaseDefinitionScript = preload("level_phase_definition.gd")
const MapDefinitionScript = preload("../map/map_definition.gd")
const MapCellRulesScript = preload("../map/map_cell_rules.gd")
const CampaignStarMath = preload("campaign_star_math.gd")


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
	if first_phase.begins_at_power_delivered != 0:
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
	var half_w: int = map_def.grid_width / 2
	var half_h: int = map_def.grid_height / 2
	var occupied: Dictionary = {}
	for entity in level.starting_entities:
		if entity == null:
			continue
		var cell: Vector3i = entity.get_cell()
		if absi(cell.x) > half_w or absi(cell.y) > half_h:
			return {"ok": false, "reason": "starting_entity_outside_map", "cell": cell}
		var key := "%d,%d,%d" % [cell.x, cell.y, cell.z]
		if occupied.has(key):
			return {"ok": false, "reason": "starting_entities_overlap", "cell": cell}
		occupied[key] = true
		var obstacle_rules := _rules_at(map_def, Vector2i(cell.x, cell.y))
		if obstacle_rules != null and obstacle_rules.blocks_entities:
			return {"ok": false, "reason": "starting_entity_on_obstacle", "cell": cell}
		if Vector2i(cell.x, cell.y) in map_def.river_cells:
			return {"ok": false, "reason": "starting_entity_on_river", "cell": cell}
	return {"ok": true}


static func _rules_at(map_def: MapDefinition, cell: Vector2i) -> MapCellRules:
	for obstacle in map_def.obstacle_cells:
		if obstacle == null:
			continue
		if obstacle.get_cell() == cell:
			if obstacle.rules != null:
				return obstacle.rules
			return map_def.default_obstacle_rules
	return null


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
