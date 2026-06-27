extends Resource
class_name UpgradeBalanceConfig

@export var starting_standard_wire_length: int = 20

## Discrete inventory grants when a reward is applied (inventory_amount 0 on definition).
@export var standard_wire_bundle_amount: int = 10
@export var production_speed_tokens_per_reward: int = 1
@export var demolish_tokens_per_reward: int = 3
@export var generator_tokens_per_reward: int = 1
@export var transformer_pairs_per_reward: int = 1
@export var universal_generator_tokens_per_reward: int = 1
@export var zone_tokens_per_reward: int = 10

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
