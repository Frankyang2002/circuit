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
var marker_kind: String = "reward"


func _ready() -> void:
	if line == null:
		line = ColorRect.new()
		line.name = "Line"
		add_child(line)
	_apply_style()


func configure(new_reward_type: int, state: String, kind: String = "reward") -> void:
	reward_type = new_reward_type
	marker_kind = kind
	match state:
		"CLAIMED":
			tick_state = TickState.CLAIMED
		"CROSSED":
			tick_state = TickState.CROSSED
		"PENDING":
			tick_state = TickState.PENDING
		_:
			tick_state = TickState.UPCOMING
	_apply_style()


func _apply_style() -> void:
	if line == null:
		return
	var height: float = 10.0
	var width: float = 2.0
	var color: Color = Color("#8A96A8")
	if marker_kind == "endpoint":
		height = 18.0
		width = 5.0
		if reward_type == RewardType.Type.SUPER:
			color = Color("#C44A4A")
		else:
			color = Color("#E0C65A")
	elif marker_kind == "star":
		height = 14.0
		width = 3.0
		color = Color("#E0C65A")
	match tick_state:
		TickState.CLAIMED:
			if marker_kind == "endpoint":
				color = color.lightened(0.15)
			elif marker_kind == "star":
				color = Color("#E0C65A")
			else:
				color = Color(0.75, 0.78, 0.82, 0.55)
		TickState.PENDING:
			if marker_kind != "endpoint":
				color = Color("#A5C779")
		TickState.CROSSED:
			if marker_kind == "reward":
				color = Color("#98A6B8")
	line.custom_minimum_size = Vector2(width, height)
	line.size = Vector2(width, height)
	line.position = Vector2(-width * 0.5, -height)
	line.color = color
