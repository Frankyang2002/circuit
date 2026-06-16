extends Resource
class_name UpgradeBalanceConfig

@export var standard_wire_bundle_amount: int = 10
@export var fast_wire_bundle_amount: int = 4
@export var starting_standard_wire_length: int = 20
@export var fast_wire_speed_multiplier: float = 1.5

@export var local_production_speed_bonus: float = 0.20
@export var max_local_speed_tokens_per_building: int = 3

@export var tier_duration_bonus_per_level: float = 0.15
@export var max_tier_duration_level: int = 5

@export var tier_packet_speed_bonus_per_level: float = 0.15
@export var max_tier_packet_speed_level: int = 5

@export var global_production_speed_bonus_per_level: float = 0.15
@export var max_global_production_speed_level: int = 5

@export var global_packet_speed_bonus_per_level: float = 0.15
@export var max_global_packet_speed_level: int = 5

@export var universal_generator_duration_multiplier: float = 1.25
