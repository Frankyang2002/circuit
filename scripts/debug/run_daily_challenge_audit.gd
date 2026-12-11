extends SceneTree

## Temporary headless dump of 60 Daily Challenge v2 dates.
## godot --headless --path <repo> -s res://scripts/debug/run_daily_challenge_audit.gd

const DailyChallengeGeneratorAudit = preload("res://scripts/debug/daily_challenge_generator_audit.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const DailyMapVariants = preload("res://scripts/run/daily_map_variants.gd")


func _init() -> void:
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	MapCatalog.reset()
	DailyMapVariants.reset()
	print(DailyChallengeGeneratorAudit.build_report())
	quit(0)
