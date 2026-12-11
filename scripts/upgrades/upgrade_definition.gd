extends Resource
class_name UpgradeDefinition

const RewardType = preload("../progression/reward_type.gd")
const UpgradeType = preload("upgrade_type.gd")

@export var upgrade_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var reward_type: RewardType.Type = RewardType.Type.MINOR
@export var effect_type: UpgradeType.EffectType = UpgradeType.EffectType.WIRE_BUNDLE_STANDARD
@export var target_scope: UpgradeType.TargetScope = UpgradeType.TargetScope.INVENTORY
@export var tier: int = 0
## 0 inherits grant size from GameBalance / UpgradeBalanceConfig.
@export var inventory_amount: int = 0
## 0 means unlimited. Repeatable stat upgrades never use a finite cap.
@export var max_level: int = 0
@export var repeatable: bool = false
@export var tags: Array[String] = []
