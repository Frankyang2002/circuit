extends RefCounted
class_name MapCatalogEntry

## Geography/layout entry in the shared map catalogue.
## Distinct from campaign levels, Free Play runs, and Daily Challenges.

enum Source {
	CAMPAIGN,
	DAILY,
	FREE_PLAY_ONLY,
}

var map_id: StringName = &""
var display_name: String = ""
var map_definition = null
var source: int = Source.CAMPAIGN
## When false, the map exists in the catalogue but is not offered in Free Play.
var available_in_free_play: bool = true
## Optional entities for menu previews (campaign fixed infrastructure, etc.).
var preview_entities: Array = []
## First campaign level that registered this map (unlock hint / metadata).
var campaign_level_id: StringName = &""
var campaign_level_number: int = 0


func get_display_name() -> String:
	if not display_name.is_empty():
		return display_name
	if map_definition != null and not String(map_definition.display_name).is_empty():
		return String(map_definition.display_name)
	return String(map_id)


func lock_hint() -> String:
	if campaign_level_number > 0:
		return "Complete Level %d" % campaign_level_number
	if campaign_level_id != &"":
		return "Complete campaign level"
	return "Locked"
