extends RefCounted

## Six cumulative playable masks: stage 0 (initial) through stage 5 (after five expansions).

const STAGE_COUNT := 6
const EXPANSION_COUNT := 5

## Array of 6 Dictionaries mapping Vector2i -> true. Each stage contains the previous.
var stage_masks: Array[Dictionary] = []
var regions: Array = []
var uses_custom_regions: bool = false


func stage_count() -> int:
	return stage_masks.size()


func get_mask(stage: int) -> Dictionary:
	if stage < 0 or stage >= stage_masks.size():
		return {}
	return stage_masks[stage]


func has_cell(stage: int, cell: Vector2i) -> bool:
	return get_mask(stage).has(cell)


func next_delta(stage: int) -> Dictionary:
	var current := get_mask(stage)
	var nxt := get_mask(stage + 1)
	var delta: Dictionary = {}
	for cell in nxt.keys():
		if not current.has(cell):
			delta[cell] = true
	return delta


func bounding_rect(stage: int) -> Rect2i:
	var mask := get_mask(stage)
	if mask.is_empty():
		return Rect2i()
	var min_x := 9999
	var max_x := -9999
	var min_y := 9999
	var max_y := -9999
	for cell in mask.keys():
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func is_rectangular_stage(stage: int) -> bool:
	var mask := get_mask(stage)
	var bounds := bounding_rect(stage)
	if bounds.size.x <= 0 or bounds.size.y <= 0:
		return false
	return mask.size() == bounds.size.x * bounds.size.y


func is_monotonic() -> bool:
	if stage_masks.size() < 2:
		return true
	for stage in range(1, stage_masks.size()):
		var previous := stage_masks[stage - 1]
		var current := stage_masks[stage]
		for cell in previous.keys():
			if not current.has(cell):
				return false
	return true


func last_distinct_stage() -> int:
	if stage_masks.is_empty():
		return 0
	var last: int = 0
	for stage in range(1, stage_masks.size()):
		if stage_masks[stage].size() > stage_masks[last].size():
			last = stage
	return last


static func mask_from_cells(cells: Array) -> Dictionary:
	var mask: Dictionary = {}
	for cell in cells:
		if cell is Vector2i:
			mask[cell] = true
	return mask


static func cells_from_mask(mask: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in mask.keys():
		cells.append(cell)
	return cells


static func rect_mask(half: Vector2i, clamp_half: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var hx: int = half.x
	var hy: int = half.y
	if clamp_half.x >= 0:
		hx = mini(hx, clamp_half.x)
		hy = mini(hy, clamp_half.y)
	var mask: Dictionary = {}
	for x in range(-hx, hx + 1):
		for y in range(-hy, hy + 1):
			mask[Vector2i(x, y)] = true
	return mask
