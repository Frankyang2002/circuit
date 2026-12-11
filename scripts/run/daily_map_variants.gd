extends RefCounted
class_name DailyMapVariants

## Hand-authored Daily starting layouts keyed by existing MapCatalog ids.
## Does not mutate map geometry.

const DailyMapVariantScript = preload("daily_map_variant.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const MapPresetColourCycle = preload("../map/presets/map_colour_cycle.gd")
const MapPresetRiverLabyrinth = preload("../map/presets/map_river_labyrinth.gd")

static var _variants_by_map: Dictionary = {}
static var _ready: bool = false


static func reset() -> void:
	_variants_by_map.clear()
	_ready = false


static func variants_for(map_id: StringName) -> Array:
	_ensure_built()
	var list = _variants_by_map.get(map_id, [])
	return list if list is Array else []


static func get_variant(map_id: StringName, variant_id: StringName):
	for variant in variants_for(map_id):
		if variant != null and variant.variant_id == variant_id:
			return variant
	return null


static func pick_variant(map_id: StringName, variant_seed: int):
	var list: Array = variants_for(map_id)
	if list.is_empty():
		return null
	return list[posmod(variant_seed, list.size())]


static func has_variants(map_id: StringName) -> bool:
	return not variants_for(map_id).is_empty()


static func has_variant_within_power_line_budget(map_id: StringName, max_power_lines: int) -> bool:
	for variant in variants_for(map_id):
		if variant == null:
			continue
		if int(variant.min_power_lines) <= max_power_lines:
			return true
	return false


static func _ensure_built() -> void:
	if _ready:
		return
	_ready = true
	_register_open_maps()
	_register_river_maps()
	_register_district_maps()
	_register_special_maps()


static func _register_open_maps() -> void:
	_add(&"small_open", &"east_west", [[-3, 0], [3, 0]])
	_add(&"small_open", &"north_south", [[0, 2], [0, -2]])
	_add(&"small_open", &"corners", [[-4, 2], [4, -2]])

	_add(&"growing_grid", &"near_pair", [[-2, 0], [2, 0]])
	_add(&"growing_grid", &"north_south", [[0, 2], [0, -2]])
	_add(&"growing_grid", &"corners", [[-4, 2], [4, -2]])

	_add(&"shared_load", &"east_west", [[-4, 0], [4, 0]])
	_add(&"shared_load", &"north_south", [[0, 3], [0, -3]])
	_add(&"shared_load", &"diagonal", [[-5, 3], [5, -3]])

	_add(&"separate_supplies", &"staggered", [[-2, -1], [2, 1]])
	_add(&"separate_supplies", &"east_west", [[-4, 0], [4, 0]])
	_add(&"separate_supplies", &"wide", [[-5, 2], [5, -2]])


static func _register_river_maps() -> void:
	_add(&"river_divide", &"both_banks", [[-3, 0], [3, 0]], {"min_pl": 1})
	_add(&"river_divide", &"diagonal_banks", [[-4, 2], [4, -2]], {"min_pl": 1})
	_add(&"river_divide", &"far_banks", [[-6, 1], [6, -1]], {"min_pl": 1})

	_add(&"two_banks", &"near_shores", [[-3, -1], [3, 1]], {"min_pl": 1})
	_add(&"two_banks", &"north_south", [[-4, 3], [4, -3]], {"min_pl": 1})
	_add(&"two_banks", &"close_banks", [[-2, 2], [2, -2]], {"min_pl": 1})

	_add(&"uneven_shores", &"large_shore", [[2, -2], [2, 2]])
	_add(&"uneven_shores", &"inner_pair", [[0, 1], [0, -1]])
	_add(&"uneven_shores", &"both_shores", [[-5, 0], [3, 0]], {"min_pl": 1})

	_add(&"three_regions", &"outer_cores", [[-5, 0], [5, 0]], {"min_pl": 2})
	_add(&"three_regions", &"mid_and_east", [[0, 0], [5, 0]], {"min_pl": 1})
	_add(&"three_regions", &"diagonal_outers", [[-5, 3], [5, -3]], {"min_pl": 2})

	_add(&"twin_rivers", &"corridor_hubs", [[0, -4], [0, 4]])
	_add(&"twin_rivers", &"west_east", [[-4, 2], [4, -2]], {"min_pl": 2})
	_add(&"twin_rivers", &"west_pair", [[-4, 3], [-4, -3]])

	_add(&"patchwork", &"west_east", [[-2, 2], [3, -2]], {"min_pl": 1})
	_add(&"patchwork", &"far_banks", [[-4, 0], [4, 0]], {"min_pl": 1})
	_add(&"patchwork", &"diagonal", [[-4, 3], [4, -3]], {"min_pl": 1})


static func _register_district_maps() -> void:
	_add(&"four_districts", &"opposite", [[3, 3], [-3, -3]], {"min_pl": 1})
	_add(&"four_districts", &"adjacent_east", [[3, 3], [3, -3]], {"min_pl": 1})
	_add(&"four_districts", &"far_diagonal", [[4, 2], [-4, -2]], {"min_pl": 1})

	_add(&"five_demands", &"east_bank", [[7, 1], [7, -1]], {"min_pl": 1})
	_add(&"five_demands", &"west_bank", [[-6, 1], [-6, -1]], {"min_pl": 1})
	_add(&"five_demands", &"spine", [[0, 1], [0, -1]], {"min_pl": 1})

	_add(&"converter_ring", &"inner_pair", [[-1, 1], [1, -1]])
	_add(&"converter_ring", &"inner_cardinal", [[-1, 0], [1, 0]])
	_add(&"converter_ring", &"inner_and_outer", [[1, 1], [4, 0]])

	_add(&"concentric_moats", &"north_pair", [[6, 6], [-6, 6]])
	_add(&"concentric_moats", &"south_pair", [[6, -6], [-6, -6]])
	_add(&"concentric_moats", &"inner_corners", [[5, 5], [-5, -5]])

	_add(&"river_delta", &"inner_east", [[2, 1], [6, 1]])
	_add(&"river_delta", &"inner_west", [[-2, 1], [-2, -1]])
	_add(&"river_delta", &"north_south", [[0, 2], [0, -2]])


static func _register_special_maps() -> void:
	_add(&"island_planner", &"grove_quay", [[-8, -4], [9, 4]])
	_add(&"island_planner", &"hub_pair", [[-1, -4], [1, 0]])
	_add(&"island_planner", &"knoll_spit", [[-7, 3], [8, -4]])

	var colour_map = MapPresetColourCycle.build()
	var green := MapPresetColourCycle.nearest_land(colour_map, Vector2i(-6, 3), 0)
	var blue := MapPresetColourCycle.nearest_land(colour_map, Vector2i(0, -6), 1, [green], 2)
	var cyan := MapPresetColourCycle.nearest_land(colour_map, Vector2i(6, 3), 2, [green, blue], 2)
	_add(&"colour_cycle", &"green_blue", [[green.x, green.y], [blue.x, blue.y]], {"min_pl": 1})
	_add(&"colour_cycle", &"blue_cyan", [[blue.x, blue.y], [cyan.x, cyan.y]], {"min_pl": 1})
	_add(&"colour_cycle", &"green_cyan", [[green.x, green.y], [cyan.x, cyan.y]], {"min_pl": 1})

	var labyrinth = MapPresetRiverLabyrinth.build()
	var sink_a := MapPresetRiverLabyrinth.nearest_land(labyrinth, Vector2i(-5, 1), [], 2, 1)
	var sink_b := MapPresetRiverLabyrinth.nearest_land(labyrinth, Vector2i(6, -1), [sink_a], 2, 2)
	var sink_c := MapPresetRiverLabyrinth.nearest_land(labyrinth, Vector2i(3, 5), [sink_a, sink_b], 2, 3)
	_add(&"river_labyrinth", &"inner_pair", [[sink_a.x, sink_a.y], [sink_b.x, sink_b.y]])
	_add(&"river_labyrinth", &"outer_pair", [[sink_b.x, sink_b.y], [sink_c.x, sink_c.y]])
	_add(&"river_labyrinth", &"span_pair", [[sink_a.x, sink_a.y], [sink_c.x, sink_c.y]])


static func _add(map_id: StringName, variant_id: StringName, sink_cells: Array, extra: Dictionary = {}) -> void:
	var variant = DailyMapVariantScript.new()
	variant.map_id = map_id
	variant.variant_id = variant_id
	for cell in sink_cells:
		variant.starting_entities.append(_sink(int(cell[0]), int(cell[1])))
	variant.min_power_lines = maxi(0, int(extra.get("min_pl", 0)))
	variant.override_starting_wire = int(extra.get("wire", -1))
	variant.override_generator_tokens_t1 = int(extra.get("gen_t1", -1))
	variant.override_generator_tokens_t2 = int(extra.get("gen_t2", -1))
	variant.override_power_line_count = int(extra.get("power_lines", -1))
	variant.override_step_up_transformer_tokens = int(extra.get("step_up", -1))
	variant.override_step_down_transformer_tokens = int(extra.get("step_down", -1))
	variant.override_demolish_tokens = int(extra.get("removers", -1))
	if not _variants_by_map.has(map_id):
		_variants_by_map[map_id] = []
	_variants_by_map[map_id].append(variant)


static func _sink(cell_x: int, cell_y: int, deadline: float = 35.0):
	var entity = StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.SINK
	entity.tier = 1
	entity.cell_x = cell_x
	entity.cell_y = cell_y
	entity.initial_powered_duration = 0.0
	entity.initial_request_deadline = deadline
	return entity


static func land_cells_invalid(map_id: StringName, variant) -> Array[Vector2i]:
	var invalid: Array[Vector2i] = []
	var entry = MapCatalog.get_entry(map_id)
	if entry == null or entry.map_definition == null or variant == null:
		invalid.append(Vector2i.ZERO)
		return invalid
	var map_def = entry.map_definition
	for entity in variant.starting_entities:
		if entity == null:
			continue
		var cell := Vector2i(int(entity.cell_x), int(entity.cell_y))
		if map_def.has_method("is_land_cell") and not map_def.is_land_cell(cell):
			invalid.append(cell)
	return invalid
