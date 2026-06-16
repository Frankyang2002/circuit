extends CanvasLayer
## HUD for spending upgrade inventory during RUNNING.
## Listens to UpgradeService.summary_changed and inventory_changed; emits no sim signals.
## Buttons call begin_*_placement / begin_speed_token_mode / cancel_placement_mode only.
class_name UpgradeToolsPanel

@onready var summary_label: Label = $Panel/VBox/SummaryLabel
@onready var standard_wire_button: Button = $Panel/VBox/StandardWireButton
@onready var fast_wire_button: Button = $Panel/VBox/FastWireButton
@onready var speed_token_button: Button = $Panel/VBox/SpeedTokenButton
@onready var step_up_button: Button = $Panel/VBox/StepUpButton
@onready var step_down_button: Button = $Panel/VBox/StepDownButton
@onready var universal_gen_button: Button = $Panel/VBox/UniversalGenButton
@onready var cancel_button: Button = $Panel/VBox/CancelButton

var _sim = null


func _ready() -> void:
	layer = 12
	if standard_wire_button != null:
		standard_wire_button.pressed.connect(_on_standard_wire_pressed)
	if fast_wire_button != null:
		fast_wire_button.pressed.connect(_on_fast_wire_pressed)
	if speed_token_button != null:
		speed_token_button.pressed.connect(_on_speed_token_pressed)
	if step_up_button != null:
		step_up_button.pressed.connect(_on_step_up_pressed)
	if step_down_button != null:
		step_down_button.pressed.connect(_on_step_down_pressed)
	if universal_gen_button != null:
		universal_gen_button.pressed.connect(_on_universal_gen_pressed)
	if cancel_button != null:
		cancel_button.pressed.connect(_on_cancel_pressed)


## Wires UpgradeService placement signals to button handlers (see _ready connections).
func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	if _sim == null or _sim.upgrade_service == null:
		return
	var service = _sim.upgrade_service
	if not service.summary_changed.is_connected(_refresh_summary):
		service.summary_changed.connect(_refresh_summary)
	if not service.inventory_changed.is_connected(_refresh_summary):
		service.inventory_changed.connect(_refresh_summary)
	_refresh_summary()


func _refresh_summary() -> void:
	if summary_label == null or _sim == null or _sim.upgrade_service == null:
		return
	var summary: Dictionary = _sim.upgrade_service.get_upgrade_summary()
	var mode: String = String(summary.get("placement_mode", "none"))
	var speed_mode: bool = bool(summary.get("speed_token_mode_active", false))
	summary_label.text = (
		"Std wire: %d | Fast wire: %d | Speed tokens: %d\n"
		% [
			int(summary.get("standard_wire_length", 0)),
			int(summary.get("fast_wire_length", 0)),
			int(summary.get("production_speed_tokens", 0)),
		]
		+ "Mode: %s%s"
		% [mode, " (click generator/transformer)" if speed_mode else ""]
	)


func _on_standard_wire_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_wire_placement(0)
	_refresh_summary()


func _on_fast_wire_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_wire_placement(1)
	_refresh_summary()


func _on_speed_token_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_speed_token_mode()
	_refresh_summary()


func _on_step_up_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_transformer_placement("up")
	_refresh_summary()


func _on_step_down_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_transformer_placement("down")
	_refresh_summary()


func _on_universal_gen_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.begin_generator_placement(0, true)
	_refresh_summary()


func _on_cancel_pressed() -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_sim.upgrade_service.cancel_placement_mode()
	_refresh_summary()
