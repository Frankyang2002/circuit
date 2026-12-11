extends SceneTree

## Headless Daily v2 playability dump plus 365-day reconciliation statistics.
## godot --headless --path <repo> -s res://scripts/debug/run_daily_challenge_playability_audit.gd

const DailyChallengePlayabilityAudit = preload("res://scripts/debug/daily_challenge_playability_audit.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const DailyMapVariants = preload("res://scripts/run/daily_map_variants.gd")
const DailyChallengeGenerator = preload("res://scripts/run/daily_challenge_generator.gd")


func _init() -> void:
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	MapCatalog.reset()
	DailyMapVariants.reset()
	DailyChallengeGenerator.reset()
	print(DailyChallengePlayabilityAudit.build_report())
	quit(0)
