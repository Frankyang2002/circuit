extends Node
# Autoload for input gating, game speed, and debug UI.

const BuildConfigScript = preload("res://scripts/build/build_config.gd")

const BASE := 0
const ABOVE := 1
const BELOW := -1

const NORMAL := 0
const REWARD_SELECT := 2

enum GameSpeed {
	SLOW,
	NORMAL,
	FAST,
}

var game_state: int = NORMAL
var game_speed: GameSpeed = GameSpeed.NORMAL
var show_debug_ui: bool = false

var _token_drag_active: bool = false
var _token_drag_slot_id: String = ""

signal game_speed_changed(speed: GameSpeed)


func _ready() -> void:
	## Match map outside fill so resized / letterboxed viewports never show grey.
	RenderingServer.set_default_clear_color(Color("#0F1724"))


func set_game_speed(speed: GameSpeed) -> void:
	var changed := game_speed != speed
	game_speed = speed
	Engine.time_scale = get_time_scale_for_speed(speed)
	if changed:
		game_speed_changed.emit(speed)


func reset_game_speed() -> void:
	set_game_speed(GameSpeed.NORMAL)


func get_time_scale_for_speed(speed: GameSpeed) -> float:
	match speed:
		GameSpeed.SLOW:
			return BuildConfigScript.slow_speed_time_scale()
		GameSpeed.FAST:
			return BuildConfigScript.fast_speed_time_scale()
		_:
			return BuildConfigScript.normal_speed_time_scale()


func set_token_drag_active(active: bool, slot_id: String = "") -> void:
	_token_drag_active = active
	_token_drag_slot_id = slot_id if active else ""


func is_token_drag_active() -> bool:
	return _token_drag_active


func get_token_drag_slot_id() -> String:
	return _token_drag_slot_id
