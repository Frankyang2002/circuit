extends RefCounted
class_name MapPresets

## Map geometry lookup. Campaign levels and Free Play / Daily share these IDs.

const MapPresetSmallOpen = preload("presets/map_small_open.gd")
const MapPresetSeparateSupplies = preload("presets/map_separate_supplies.gd")
const MapPresetGrowingGrid = preload("presets/map_growing_grid.gd")
const MapPresetSharedLoad = preload("presets/map_shared_load.gd")
const MapPresetMediumBlocked = preload("presets/map_medium_blocked.gd")
const MapPresetRiverDivide = preload("presets/map_river_divide.gd")
const MapPresetTwoBanks = preload("presets/map_two_banks.gd")
const MapPresetUnevenShores = preload("presets/map_uneven_shores.gd")
const MapPresetThreeRegions = preload("presets/map_three_regions.gd")
const MapPresetFourDistricts = preload("presets/map_four_districts.gd")
const MapPresetColourCycle = preload("presets/map_colour_cycle.gd")
const MapPresetPatchwork = preload("presets/map_patchwork.gd")
const MapPresetIslandPlanner = preload("presets/map_island_planner.gd")
const MapPresetConverterRing = preload("presets/map_converter_ring.gd")
const MapPresetFiveDemands = preload("presets/map_five_demands.gd")
const MapPresetRiverDelta = preload("presets/map_river_delta.gd")
const MapPresetTwinRivers = preload("presets/map_twin_rivers.gd")
const MapPresetConcentricMoats = preload("presets/map_concentric_moats.gd")
const MapPresetRiverLabyrinth = preload("presets/map_river_labyrinth.gd")


static func small_open() -> MapDefinition:
	return MapPresetSmallOpen.build()

static func separate_supplies() -> MapDefinition:
	return MapPresetSeparateSupplies.build()

static func growing_grid() -> MapDefinition:
	return MapPresetGrowingGrid.build()

static func shared_load() -> MapDefinition:
	return MapPresetSharedLoad.build()

static func medium_blocked() -> MapDefinition:
	return MapPresetMediumBlocked.build()

static func river_divide() -> MapDefinition:
	return MapPresetRiverDivide.build()

static func two_banks() -> MapDefinition:
	return MapPresetTwoBanks.build()

static func uneven_shores() -> MapDefinition:
	return MapPresetUnevenShores.build()

static func three_regions() -> MapDefinition:
	return MapPresetThreeRegions.build()

static func four_districts() -> MapDefinition:
	return MapPresetFourDistricts.build()

static func colour_cycle() -> MapDefinition:
	return MapPresetColourCycle.build()

static func patchwork() -> MapDefinition:
	return MapPresetPatchwork.build()

static func island_planner() -> MapDefinition:
	return MapPresetIslandPlanner.build()

static func converter_ring() -> MapDefinition:
	return MapPresetConverterRing.build()

static func five_demands() -> MapDefinition:
	return MapPresetFiveDemands.build()

static func river_delta() -> MapDefinition:
	return MapPresetRiverDelta.build()

static func twin_rivers() -> MapDefinition:
	return MapPresetTwinRivers.build()

static func concentric_moats() -> MapDefinition:
	return MapPresetConcentricMoats.build()

static func river_labyrinth() -> MapDefinition:
	return MapPresetRiverLabyrinth.build()


static func get_by_id(map_id: StringName) -> MapDefinition:
	match map_id:
		&"small_open":
			return small_open()
		&"separate_supplies":
			return separate_supplies()
		&"growing_grid":
			return growing_grid()
		&"shared_load":
			return shared_load()
		&"medium_blocked":
			return medium_blocked()
		&"river_divide":
			return river_divide()
		&"two_banks":
			return two_banks()
		&"uneven_shores":
			return uneven_shores()
		&"three_regions":
			return three_regions()
		&"four_districts", &"marked_ground":
			return four_districts()
		&"colour_cycle":
			return colour_cycle()
		&"patchwork", &"split_demand":
			return patchwork()
		&"transformer_spine":
			return five_demands()
		&"tier_cascade":
			return river_delta()
		&"crossflow":
			return concentric_moats()
		&"final_grid", &"spiral_grid":
			return river_labyrinth()
		&"island_planner", &"zoned_grid":
			return island_planner()
		&"converter_ring", &"first_steps":
			return converter_ring()
		&"five_demands", &"tier_bridge":
			return five_demands()
		&"river_delta", &"open_grid", &"full_spectrum":
			return river_delta()
		&"twin_rivers":
			return twin_rivers()
		&"concentric_moats":
			return concentric_moats()
		&"river_labyrinth":
			return river_labyrinth()
		_:
			return null
