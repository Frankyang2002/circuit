extends CanvasLayer
class_name RunHud

const RunState = preload("res://scripts/run/run_state.gd")
const LifeDisplayScene = preload("res://scenes/ui/run/life_display.tscn")

@onready var phase_label: Label = $Panel/VBox/PhaseLabel
@onready var life_display: LifeDisplay = $Panel/VBox/LifeDisplay
@onready var inventory_label: Label = $Panel/VBox/InventoryLabel
@onready var pause_speed_button: Button = $Panel/VBox/SpeedControls/PauseSpeedButton
@onready var normal_speed_button: Button = $Panel/VBox/SpeedControls/NormalSpeedButton
@onready var fast_speed_button: Button = $Panel/VBox/SpeedControls/FastSpeedButton
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var win_panel: PanelContainer = $WinPanel
@onready var loss_panel: PanelContainer = $LossPanel
@onready var win_label: Label = $WinPanel/VBox/WinLabel
@onready var loss_label: Label = $LossPanel/VBox/LossLabel

var _sim = null
var _director = null


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_speed_button != null:
		pause_speed_button.pressed.connect(_on_pause_speed_pressed)
	if normal_speed_button != null:
		normal_speed_button.pressed.connect(_on_normal_speed_pressed)
	if fast_speed_button != null:
		fast_speed_button.pressed.connect(_on_fast_speed_pressed)
	if restart_button != null:
		restart_button.pressed.connect(_on_restart_pressed)
	if win_panel != null:
		win_panel.hide()
	if loss_panel != null:
		loss_panel.hide()
	var game_state = get_node_or_null("/root/GameState")
	if game_state != null and not game_state.game_speed_changed.is_connected(_refresh_speed_buttons):
		game_state.game_speed_changed.connect(_refresh_speed_buttons)


func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	if _sim == null:
		return
	_director = _sim.get_run_director() if _sim.has_method("get_run_director") else _sim.run_director
	if _director == null:
		return
	if not _director.summary_changed.is_connected(_refresh):
		_director.summary_changed.connect(_refresh)
	if not _director.phase_changed.is_connected(_on_phase_changed):
		_director.phase_changed.connect(_on_phase_changed)
	if not _director.run_state_changed.is_connected(_on_run_state_changed):
		_director.run_state_changed.connect(_on_run_state_changed)
	if not _director.win_triggered.is_connected(_on_win):
		_director.win_triggered.connect(_on_win)
	if not _director.loss_triggered.is_connected(_on_loss):
		_director.loss_triggered.connect(_on_loss)
	if _sim.upgrade_service != null and not _sim.upgrade_service.summary_changed.is_connected(_refresh):
		_sim.upgrade_service.summary_changed.connect(_refresh)
	_refresh()
	_refresh_speed_buttons(GameState.game_speed)


func _refresh(_summary: Dictionary = {}) -> void:
	if _director == null or _director.config == null:
		return
	if phase_label != null:
		phase_label.text = "Phase %d / %d" % [
			_director.phase_index + 1,
			_director.config.phases.size(),
		]
	if life_display != null:
		var max_life: int = _director.config.failure_limit
		if life_display.maximum_hearts != max_life:
			life_display.configure(max_life)
		var remaining: int = maxi(0, max_life - _director.failure_count)
		life_display.update_hearts(remaining)
	if inventory_label != null and _sim != null and _sim.upgrade_service != null:
		var inv: Dictionary = _sim.upgrade_service.get_upgrade_summary()
		inventory_label.text = (
			"Wire: %d | Speed: %d | Uni gen tokens: %d"
			% [
				int(inv.get("standard_wire_length", 0)),
				int(inv.get("production_speed_tokens", 0)),
				int(inv.get("universal_generator_tokens", 0)),
			]
		)


func _refresh_speed_buttons(speed: int = GameState.game_speed) -> void:
	var paused_style := _button_style_for_active(speed == GameState.GameSpeed.PAUSED)
	var normal_style := _button_style_for_active(speed == GameState.GameSpeed.NORMAL)
	var fast_style := _button_style_for_active(speed == GameState.GameSpeed.FAST)
	if pause_speed_button != null:
		pause_speed_button.add_theme_stylebox_override("normal", paused_style)
	if normal_speed_button != null:
		normal_speed_button.add_theme_stylebox_override("normal", normal_style)
	if fast_speed_button != null:
		fast_speed_button.add_theme_stylebox_override("normal", fast_style)


func _button_style_for_active(active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.35, 0.55, 0.85, 0.95) if active else Color(0.18, 0.18, 0.2, 0.9)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _on_phase_changed(_old: int, _new: int) -> void:
	_refresh()


func _on_run_state_changed(_old: int, new_state: int) -> void:
	_refresh()
	if restart_button != null:
		restart_button.disabled = _director.is_resetting() if _director.has_method("is_resetting") else false
	if new_state == RunState.State.WON or new_state == RunState.State.LOST:
		GameState.set_game_speed(GameState.GameSpeed.PAUSED)


func _on_pause_speed_pressed() -> void:
	GameState.set_game_speed(GameState.GameSpeed.PAUSED)


func _on_normal_speed_pressed() -> void:
	if _director != null and _director.run_state == RunState.State.RUNNING:
		GameState.set_game_speed(GameState.GameSpeed.NORMAL)


func _on_fast_speed_pressed() -> void:
	if _director != null and _director.run_state == RunState.State.RUNNING:
		GameState.set_game_speed(GameState.GameSpeed.FAST)


func _on_restart_pressed() -> void:
	if _director == null:
		return
	if win_panel != null:
		win_panel.hide()
	if loss_panel != null:
		loss_panel.hide()
	_director.restart_run()


func _on_win(summary: Dictionary) -> void:
	if win_panel != null:
		win_panel.show()
	if win_label != null:
		win_label.text = "You won! Delivered: %d" % int(summary.get("demands_delivered", 0))


func _on_loss(summary: Dictionary) -> void:
	if loss_panel != null:
		loss_panel.show()
	if loss_label != null:
		loss_label.text = "Run lost. Failures: %d" % int(summary.get("sink_failures", 0))
