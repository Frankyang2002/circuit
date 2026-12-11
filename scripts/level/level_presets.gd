extends RefCounted
class_name LevelPresets

## Compatibility façade. Campaign identity, order, and retired-ID lookup live in
## `CampaignLevelCatalog`. Preset content stays in `scripts/level/presets/`.

const CampaignLevelCatalog = preload("campaign_level_catalog.gd")


static func first_connection() -> LevelDefinition:
	return CampaignLevelCatalog.first_connection()

static func separate_supplies() -> LevelDefinition:
	return CampaignLevelCatalog.separate_supplies()

static func growing_grid() -> LevelDefinition:
	return CampaignLevelCatalog.growing_grid()

static func two_banks() -> LevelDefinition:
	return CampaignLevelCatalog.two_banks()

static func uneven_shores() -> LevelDefinition:
	return CampaignLevelCatalog.uneven_shores()

static func three_regions() -> LevelDefinition:
	return CampaignLevelCatalog.three_regions()

static func four_districts() -> LevelDefinition:
	return CampaignLevelCatalog.four_districts()

static func colour_cycle() -> LevelDefinition:
	return CampaignLevelCatalog.colour_cycle()

static func patchwork() -> LevelDefinition:
	return CampaignLevelCatalog.patchwork()

static func island_planner() -> LevelDefinition:
	return CampaignLevelCatalog.island_planner()

static func converter_ring() -> LevelDefinition:
	return CampaignLevelCatalog.converter_ring()

static func five_demands() -> LevelDefinition:
	return CampaignLevelCatalog.five_demands()

static func river_delta() -> LevelDefinition:
	return CampaignLevelCatalog.river_delta()

static func twin_rivers() -> LevelDefinition:
	return CampaignLevelCatalog.twin_rivers()

static func concentric_moats() -> LevelDefinition:
	return CampaignLevelCatalog.concentric_moats()

static func river_labyrinth() -> LevelDefinition:
	return CampaignLevelCatalog.river_labyrinth()


static func all_levels() -> Array[LevelDefinition]:
	return CampaignLevelCatalog.all_levels()


static func get_all_levels() -> Array[LevelDefinition]:
	return CampaignLevelCatalog.get_all_levels()


static func get_by_id(level_id: StringName) -> LevelDefinition:
	return CampaignLevelCatalog.get_by_id(level_id)


static func get_playable_level_by_number(level_number: int) -> LevelDefinition:
	return CampaignLevelCatalog.get_playable_level_by_number(level_number)
