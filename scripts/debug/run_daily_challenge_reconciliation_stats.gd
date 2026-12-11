extends SceneTree

## Headless 365-day Daily v2 reconciliation statistics.
## godot --headless --path <repo> -s res://scripts/debug/run_daily_challenge_reconciliation_stats.gd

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
	print(DailyChallengePlayabilityAudit.build_reconciliation_stats_report())
	quit(0)
