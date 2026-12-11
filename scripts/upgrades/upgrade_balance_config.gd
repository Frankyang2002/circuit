extends Resource
class_name UpgradeBalanceConfig
## Runtime copy of upgrade amounts. Canonical values live on GameBalance.

@export var starting_standard_wire_length: int = 30

## Discrete inventory grants when a reward is applied (inventory_amount 0 on definition).
@export var standard_wire_bundle_amount: int = 10
@export var power_line_bundle_amount: int = 2
@export var production_speed_tokens_per_reward: int = 1
@export var demolish_tokens_per_reward: int = 3
@export var generator_tokens_per_reward: int = 1
@export var transformer_pairs_per_reward: int = 1
@export var universal_generator_tokens_per_reward: int = 1
@export var zone_tokens_per_reward: int = 10
@export var zone_bonus_wire_amount: int = 5
@export var zone_bonus_power_line_amount: int = 1
@export var infrastructure_wire_amount: int = 10
@export var infrastructure_power_line_amount: int = 2
@export var infrastructure_demolish_amount: int = 3

@export var local_production_speed_bonus: float = 0.20
@export var max_local_speed_tokens_per_building: int = 3

@export var global_production_speed_bonus_per_level: float = 0.15
@export var global_production_duration_penalty_per_level: float = 0.05

@export var global_duration_bonus_per_level: float = 0.15
@export var global_duration_score_bonus_per_level: float = 0.15

@export var global_packet_speed_bonus_per_level: float = 0.15
@export var global_transformer_speed_bonus_per_level: float = 0.15
@export var global_transport_duration_penalty_per_level: float = 0.05
@export var infrastructure_efficiency_bonus_per_level: float = 0.15
@export var infrastructure_efficiency_duration_penalty_per_level: float = 0.10

@export var universal_generator_duration_multiplier: float = 1.0
@export var universal_generator_production_speed_multiplier: float = 2.0
