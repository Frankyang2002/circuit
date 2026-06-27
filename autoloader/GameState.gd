extends Node
# Autoload for input gating, game speed, and fallback wire inventory.

const BASE := 0
const ABOVE := 1
const BELOW := -1

const NORMAL := 0
const REWARD_SELECT := 2

enum GameSpeed {
	PAUSED,
	NORMAL,
	FAST,
}

var game_state: int = NORMAL
var game_speed: GameSpeed = GameSpeed.NORMAL
var show_debug_ui: bool = false

var _token_drag_active: bool = false
var _token_drag_slot_id: String = ""

var wire_inventory: Dictionary = {
	BASE: 10,
}

signal game_speed_changed(speed: GameSpeed)


func set_game_speed(speed: GameSpeed) -> void:
	if game_speed == speed:
		return
	game_speed = speed
	match speed:
		GameSpeed.PAUSED:
			Engine.time_scale = 1.0
		GameSpeed.NORMAL:
			Engine.time_scale = 1.0
		GameSpeed.FAST:
			Engine.time_scale = 2.0
	game_speed_changed.emit(speed)


func reset_game_speed() -> void:
	set_game_speed(GameSpeed.NORMAL)


func is_gameplay_paused() -> bool:
	return game_speed == GameSpeed.PAUSED


func set_token_drag_active(active: bool, slot_id: String = "") -> void:
	_token_drag_active = active
	_token_drag_slot_id = slot_id if active else ""


func is_token_drag_active() -> bool:
	return _token_drag_active


func get_token_drag_slot_id() -> String:
	return _token_drag_slot_id
