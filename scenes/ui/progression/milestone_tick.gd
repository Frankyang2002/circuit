extends Control
class_name MilestoneTick

const RewardType = preload("../../../scripts/progression/reward_type.gd")

enum TickState {
	UPCOMING,
	CROSSED,
	PENDING,
	CLAIMED,
}

@onready var line: ColorRect = $Line

var reward_type: int = RewardType.Type.MINOR
var tick_state: TickState = TickState.UPCOMING


func _ready() -> void:
	if line == null:
		line = ColorRect.new()
		line.name = "Line"
		add_child(line)
	_apply_style()


func configure(new_reward_type: int, state: String) -> void:
	reward_type = new_reward_type
	match state:
		"CLAIMED":
			tick_state = TickState.CLAIMED
		"PENDING", "CROSSED":
			tick_state = TickState.PENDING
		_:
			tick_state = TickState.UPCOMING
	_apply_style()


func _apply_style() -> void:
	if line == null:
		return
	var height: float = 10.0
	var width: float = 2.0
	match reward_type:
		RewardType.Type.MAJOR:
			height = 16.0
			width = 4.0
		RewardType.Type.SUPER:
			height = 22.0
			width = 6.0
	line.custom_minimum_size = Vector2(width, height)
	line.size = Vector2(width, height)
	line.position = Vector2(-width * 0.5, -height)

	var color: Color = Color(0.45, 0.45, 0.5, 0.8)
	match tick_state:
		TickState.CLAIMED:
			color = Color(0.95, 0.85, 0.35, 1.0)
		TickState.PENDING:
			color = Color(0.55, 0.85, 1.0, 1.0)
		TickState.CROSSED:
			color = Color(0.55, 0.85, 1.0, 1.0)
	line.color = color
