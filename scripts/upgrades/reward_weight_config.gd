extends Resource
class_name RewardWeightConfig
## Runtime copy of reward weights. Canonical values live on GameBalance.

@export var minor_tier_baseline: float = 1.0
@export var minor_tier_exponent: float = 0.8
@export var major_generator_baseline: float = 2.0
@export var major_generator_exponent: float = 0.6

@export var powered_sink_weight: float = 10.0
@export var requesting_sink_weight: float = 10.0
@export var critical_sink_weight: float = 15.0

@export var minority_baseline_chance: float = 0.0

@export var inventory_power_line_discourage_threshold: int = 5
@export var inventory_wire_discourage_threshold: int = 30
@export var inventory_surplus_weight_multiplier: float = 0.25
