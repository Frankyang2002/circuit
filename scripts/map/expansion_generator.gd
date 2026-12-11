extends RefCounted

const ExpansionStageSetScript = preload("expansion_stage_set.gd")
const MapExpansionRegionScript = preload("map_expansion_region.gd")

const STAGE_COUNT := ExpansionStageSetScript.STAGE_COUNT
const EXPANSION_COUNT := ExpansionStageSetScript.EXPANSION_COUNT


static func build_stage_set(map_def: MapDefinition):
	var stages = ExpansionStageSetScript.new()
	if map_def == null:
		return stages
	if _has_authored_stage_cells(map_def):
		stages.uses_custom_regions = true
		stages.stage_masks = _masks_from_authored_cells(map_def)
	else:
		stages.uses_custom_regions = false
		stages.stage_masks = _masks_from_rectangles(map_def)
	_copy_regions(map_def, stages)
	_ensure_six_stages(stages, map_def)
	return stages


static func default_half_extents_for_stage(start_half: Vector2i, max_half: Vector2i, stage: int) -> Vector2i:
	var grown := Vector2i(start_half.x + stage, start_half.y + stage)
	return Vector2i(mini(grown.x, max_half.x), mini(grown.y, max_half.y))


static func generate_rect_unlock_steps(start_half: Vector2i, max_half: Vector2i) -> Array[Vector2i]:
	var steps: Array[Vector2i] = []
	for stage in range(1, EXPANSION_COUNT + 1):
		steps.append(default_half_extents_for_stage(start_half, max_half, stage))
	return steps


static func _has_authored_stage_cells(map_def: MapDefinition) -> bool:
	return map_def.expansion_stage_cells.size() >= 1


static func _masks_from_authored_cells(map_def: MapDefinition) -> Array[Dictionary]:
	var masks: Array[Dictionary] = []
	var previous: Dictionary = {}
	for stage_index in range(STAGE_COUNT):
		var cells: Array = []
		if stage_index < map_def.expansion_stage_cells.size():
			cells = map_def.expansion_stage_cells[stage_index]
		var mask := ExpansionStageSetScript.mask_from_cells(cells)
		if mask.is_empty() and not previous.is_empty():
			mask = previous.duplicate()
		for cell in previous.keys():
			mask[cell] = true
		masks.append(mask)
		previous = mask
	return masks


static func _masks_from_rectangles(map_def: MapDefinition) -> Array[Dictionary]:
	var max_half: Vector2i = map_def.get_maximum_half_extents()
	var start_half: Vector2i = max_half
	if map_def.starting_grid_half_extents.x >= 0:
		start_half = map_def.starting_grid_half_extents
	var masks: Array[Dictionary] = []
	for stage in range(STAGE_COUNT):
		var half: Vector2i = default_half_extents_for_stage(start_half, max_half, stage)
		masks.append(ExpansionStageSetScript.rect_mask(half, max_half))
	return masks


static func _ensure_six_stages(stages, map_def: MapDefinition) -> void:
	if stages.stage_masks.is_empty():
		var max_half: Vector2i = map_def.get_maximum_half_extents() if map_def != null else Vector2i.ZERO
		var full := ExpansionStageSetScript.rect_mask(max_half)
		for _i in range(STAGE_COUNT):
			stages.stage_masks.append(full.duplicate())
		return
	while stages.stage_masks.size() < STAGE_COUNT:
		var last: Dictionary = stages.stage_masks[stages.stage_masks.size() - 1]
		stages.stage_masks.append(last.duplicate())
	if stages.stage_masks.size() > STAGE_COUNT:
		stages.stage_masks.resize(STAGE_COUNT)


static func _copy_regions(map_def: MapDefinition, stages) -> void:
	for region in map_def.expansion_regions:
		if region is MapExpansionRegionScript:
			stages.regions.append(region.duplicate_region())
