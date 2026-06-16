extends CanvasLayer
class_name RunHud

const RunState = preload("res://scripts/run/run_state.gd")

@onready var phase_label: Label = $Panel/VBox/PhaseLabel
@onready var failure_label: Label = $Panel/VBox/FailureLabel
@onready var inventory_label: Label = $Panel/VBox/InventoryLabel
@onready var pause_button: Button = $Panel/VBox/PauseButton
@onready var restart_button: Button = $Panel/VBox/RestartButton
@onready var win_panel: PanelContainer = $WinPanel
@onready var loss_panel: PanelContainer = $LossPanel
@onready var win_label: Label = $WinPanel/VBox/WinLabel
@onready var loss_label: Label = $LossPanel/VBox/LossLabel

var _sim = null
var _director = null


func _ready() -> void:
	layer = 11
	if pause_button != null:
		pause_button.pressed.connect(_on_pause_pressed)
	if restart_button != null:
		restart_button.pressed.connect(_on_restart_pressed)
	if win_panel != null:
		win_panel.hide()
	if loss_panel != null:
		loss_panel.hide()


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


func _refresh(_summary: Dictionary = {}) -> void:
	if _director == null or _director.config == null:
		return
	if phase_label != null:
		phase_label.text = "Phase %d / %d" % [
			_director.phase_index + 1,
			_director.config.phases.size(),
		]
	if failure_label != null:
		failure_label.text = "Failures %d / %d" % [
			_director.failure_count,
			_director.config.failure_limit,
		]
	if inventory_label != null and _sim != null and _sim.upgrade_service != null:
		var inv: Dictionary = _sim.upgrade_service.get_upgrade_summary()
		inventory_label.text = (
			"Std wire: %d | Fast wire: %d | Speed: %d | Uni gen tokens: %d"
			% [
				int(inv.get("standard_wire_length", 0)),
				int(inv.get("fast_wire_length", 0)),
				int(inv.get("production_speed_tokens", 0)),
				int(inv.get("universal_generator_tokens", 0)),
			]
		)
	if pause_button != null:
		pause_button.text = (
			"Resume" if _director.run_state == RunState.State.PAUSED else "Pause"
		)


func _on_phase_changed(_old: int, _new: int) -> void:
	_refresh()


func _on_run_state_changed(_old: int, new_state: int) -> void:
	_refresh()
	if pause_button != null:
		pause_button.disabled = new_state != RunState.State.RUNNING and new_state != RunState.State.PAUSED
	if restart_button != null:
		restart_button.disabled = _director.is_resetting() if _director.has_method("is_resetting") else false


func _on_pause_pressed() -> void:
	if _director == null:
		return
	if _director.run_state == RunState.State.RUNNING:
		_director.player_pause()
	elif _director.run_state == RunState.State.PAUSED:
		_director.player_resume()
	_refresh()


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
