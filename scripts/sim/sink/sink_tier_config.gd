extends Resource
## Tunable thresholds for sink visual tiers (1–3 per energy colour).
## Upgrades use cumulative stored energy from successful deliveries.
class_name SinkTierConfig

@export var max_visual_tier: int = 3
## Energy credited per successful delivery (added to stored_energy).
@export var energy_per_delivery: float = 1.0
## Cumulative stored energy required to reach visual tier 2, then tier 3.
@export var energy_required_for_upgrade: Array[float] = [20.0, 50.0]
## Minimum stored energy to count as powered at each visual tier (index 0 = tier 1).
@export var power_reserve_required: Array[float] = [0.0, 2.0, 4.0]
## How long powered_remaining lasts after delivery at each visual tier.
@export var powered_duration_by_visual_tier: Array[float] = [10.0, 20.0, 30.0]


func _init() -> void:
	GameBalance.load_default().apply_to_sink_tier_config(self)


static func default_upgrade_thresholds() -> Array[float]:
	return GameBalance.load_default().sink_energy_required_for_upgrade.duplicate()


static func default_config() -> SinkTierConfig:
	return SinkTierConfig.new()


func duplicate_config() -> SinkTierConfig:
	var copy := SinkTierConfig.new()
	copy.max_visual_tier = max_visual_tier
	copy.energy_per_delivery = energy_per_delivery
	copy.energy_required_for_upgrade = energy_required_for_upgrade.duplicate()
	copy.power_reserve_required = power_reserve_required.duplicate()
	copy.powered_duration_by_visual_tier = powered_duration_by_visual_tier.duplicate()
	return copy


func get_power_reserve(visual_tier: int) -> float:
	var index: int = visual_tier - 1
	if index < 0 or index >= power_reserve_required.size():
		return 0.0
	return power_reserve_required[index]


func get_powered_duration(visual_tier: int) -> float:
	var index: int = visual_tier - 1
	if index < 0 or index >= powered_duration_by_visual_tier.size():
		return powered_duration_by_visual_tier[0] if powered_duration_by_visual_tier.size() > 0 else 10.0
	return powered_duration_by_visual_tier[index]


func get_upgrade_threshold(target_visual_tier: int) -> float:
	var index: int = target_visual_tier - 2
	if index < 0 or index >= energy_required_for_upgrade.size():
		return INF
	return energy_required_for_upgrade[index]
