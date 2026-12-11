extends RefCounted
class_name CampaignLevelCatalog

## Canonical campaign identity: playable IDs, order, retired-ID lookup, hidden defs.
##
## A campaign level ID names a campaign scenario. A map ID names geometry that
## Campaign, Free Play, or Daily may share. The two namespaces are independent:
## campaign lookup of `shared_load` resolves to `separate_supplies`, while
## `MapPresets.get_by_id(&"shared_load")` is a distinct Free Play / Daily map.
## Aliases here are runtime lookup only — not map aliases and not save migration.
##
## Level content (map, phases, stars, inventory) stays in `scripts/level/presets/`.

const LevelPresetFirstConnection = preload("presets/level_first_connection.gd")
const LevelPresetSeparateSupplies = preload("presets/level_separate_supplies.gd")
const LevelPresetGrowingGrid = preload("presets/level_growing_grid.gd")
const LevelPresetTwoBanks = preload("presets/level_two_banks.gd")
const LevelPresetUnevenShores = preload("presets/level_uneven_shores.gd")
const LevelPresetThreeRegions = preload("presets/level_three_regions.gd")
const LevelPresetFourDistricts = preload("presets/level_four_districts.gd")
const LevelPresetColourCycle = preload("presets/level_colour_cycle.gd")
const LevelPresetPatchwork = preload("presets/level_patchwork.gd")
const LevelPresetIslandPlanner = preload("presets/level_island_planner.gd")
const LevelPresetConverterRing = preload("presets/level_converter_ring.gd")
const LevelPresetFiveDemands = preload("presets/level_five_demands.gd")
const LevelPresetRiverDelta = preload("presets/level_river_delta.gd")
const LevelPresetTwinRivers = preload("presets/level_twin_rivers.gd")
const LevelPresetConcentricMoats = preload("presets/level_concentric_moats.gd")
const LevelPresetRiverLabyrinth = preload("presets/level_river_labyrinth.gd")

const ID_FIRST_CONNECTION := &"first_connection"
const ID_SEPARATE_SUPPLIES := &"separate_supplies"
const ID_GROWING_GRID := &"growing_grid"
const ID_TWO_BANKS := &"two_banks"
const ID_UNEVEN_SHORES := &"uneven_shores"
const ID_THREE_REGIONS := &"three_regions"
const ID_COLOUR_CYCLE := &"colour_cycle"
const ID_FOUR_DISTRICTS := &"four_districts"
const ID_ISLAND_PLANNER := &"island_planner"
const ID_CONVERTER_RING := &"converter_ring"
const ID_FIVE_DEMANDS := &"five_demands"
const ID_RIVER_DELTA := &"river_delta"
const ID_TWIN_RIVERS := &"twin_rivers"
const ID_CONCENTRIC_MOATS := &"concentric_moats"
const ID_RIVER_LABYRINTH := &"river_labyrinth"

## Hidden compatibility definition: resolvable, not in the playable 15.
const ID_PATCHWORK := &"patchwork"

## Retired campaign lookup keys. Not map IDs (see `MapPresets` for that namespace).
const RETIRED_ID_SHARED_LOAD := &"shared_load"
const RETIRED_ID_ACROSS_THE_DIVIDE := &"across_the_divide"
const RETIRED_ID_MARKED_GROUND := &"marked_ground"
const RETIRED_ID_SPLIT_DEMAND := &"split_demand"
const RETIRED_ID_ZONED_GRID := &"zoned_grid"
const RETIRED_ID_FIRST_STEPS := &"first_steps"
const RETIRED_ID_TIER_BRIDGE := &"tier_bridge"
const RETIRED_ID_OPEN_GRID := &"open_grid"
const RETIRED_ID_FULL_SPECTRUM := &"full_spectrum"

## Playable campaign order. Must match `all_levels()`. `patchwork` is intentionally absent.
const PLAYABLE_CAMPAIGN_IDS: Array[StringName] = [
	ID_FIRST_CONNECTION,
	ID_SEPARATE_SUPPLIES,
	ID_GROWING_GRID,
	ID_TWO_BANKS,
	ID_UNEVEN_SHORES,
	ID_THREE_REGIONS,
	ID_COLOUR_CYCLE,
	ID_FOUR_DISTRICTS,
	ID_ISLAND_PLANNER,
	ID_CONVERTER_RING,
	ID_FIVE_DEMANDS,
	ID_RIVER_DELTA,
	ID_TWIN_RIVERS,
	ID_CONCENTRIC_MOATS,
	ID_RIVER_LABYRINTH,
]

## Runtime campaign lookup aliases, including the hidden `patchwork` id itself.
const RETIRED_CAMPAIGN_LOOKUP_IDS := {
	RETIRED_ID_SHARED_LOAD: ID_SEPARATE_SUPPLIES,
	RETIRED_ID_ACROSS_THE_DIVIDE: ID_GROWING_GRID,
	RETIRED_ID_MARKED_GROUND: ID_FOUR_DISTRICTS,
	ID_PATCHWORK: ID_PATCHWORK,
	RETIRED_ID_SPLIT_DEMAND: ID_PATCHWORK,
	RETIRED_ID_ZONED_GRID: ID_ISLAND_PLANNER,
	RETIRED_ID_FIRST_STEPS: ID_CONVERTER_RING,
	RETIRED_ID_TIER_BRIDGE: ID_FIVE_DEMANDS,
	RETIRED_ID_OPEN_GRID: ID_RIVER_DELTA,
	RETIRED_ID_FULL_SPECTRUM: ID_RIVER_DELTA,
}


static func first_connection() -> LevelDefinition:
	return LevelPresetFirstConnection.build()

static func separate_supplies() -> LevelDefinition:
	return LevelPresetSeparateSupplies.build()

static func growing_grid() -> LevelDefinition:
	return LevelPresetGrowingGrid.build()

static func two_banks() -> LevelDefinition:
	return LevelPresetTwoBanks.build()

static func uneven_shores() -> LevelDefinition:
	return LevelPresetUnevenShores.build()

static func three_regions() -> LevelDefinition:
	return LevelPresetThreeRegions.build()

static func four_districts() -> LevelDefinition:
	return LevelPresetFourDistricts.build()

static func colour_cycle() -> LevelDefinition:
	return LevelPresetColourCycle.build()

static func patchwork() -> LevelDefinition:
	return LevelPresetPatchwork.build()

static func island_planner() -> LevelDefinition:
	return LevelPresetIslandPlanner.build()

static func converter_ring() -> LevelDefinition:
	return LevelPresetConverterRing.build()

static func five_demands() -> LevelDefinition:
	return LevelPresetFiveDemands.build()

static func river_delta() -> LevelDefinition:
	return LevelPresetRiverDelta.build()

static func twin_rivers() -> LevelDefinition:
	return LevelPresetTwinRivers.build()

static func concentric_moats() -> LevelDefinition:
	return LevelPresetConcentricMoats.build()

static func river_labyrinth() -> LevelDefinition:
	return LevelPresetRiverLabyrinth.build()


static func all_levels() -> Array[LevelDefinition]:
	return [
		first_connection(),
		separate_supplies(),
		growing_grid(),
		two_banks(),
		uneven_shores(),
		three_regions(),
		colour_cycle(),
		four_districts(),
		island_planner(),
		converter_ring(),
		five_demands(),
		river_delta(),
		twin_rivers(),
		concentric_moats(),
		river_labyrinth(),
	]


static func get_all_levels() -> Array[LevelDefinition]:
	return all_levels()


static func is_playable_campaign_id(level_id: StringName) -> bool:
	return PLAYABLE_CAMPAIGN_IDS.has(level_id)


static func get_by_id(level_id: StringName) -> LevelDefinition:
	for level in all_levels():
		if level.level_id == level_id:
			return level
	var runtime_id: StringName = RETIRED_CAMPAIGN_LOOKUP_IDS.get(level_id, &"")
	if runtime_id == &"":
		return null
	return _definition_for_runtime_id(runtime_id)


static func get_playable_level_by_number(level_number: int) -> LevelDefinition:
	for level in all_levels():
		if level.is_playable and level.level_number == level_number:
			return level
	return null


static func _definition_for_runtime_id(runtime_id: StringName) -> LevelDefinition:
	if runtime_id == ID_PATCHWORK:
		return patchwork()
	for level in all_levels():
		if level.level_id == runtime_id:
			return level
	return null
