extends CanvasLayer
class_name RunHud

const RunState = preload("res://scripts/run/run_state.gd")
const OptionsSetupPanelScript = preload("res://scripts/menu/options_setup_panel.gd")
const BugReportPanelScript = preload("res://scripts/menu/bug_report_panel.gd")
const PauseRunReferenceScript = preload("res://scripts/ui/run/pause_run_reference.gd")
const UiTypeScale = preload("res://scripts/ui/ui_type_scale.gd")
const TierVisuals = preload("res://scripts/visual/tier_visuals.gd")
const BuildConfigScript = preload("res://scripts/build/build_config.gd")

enum PauseUiState {
	CLOSED,
	MENU,
	OPTIONS,
	CONFIRM_RESTART,
	CONFIRM_MAIN_MENU,
}

const _PANEL_BG := Color("#151E2D")
const _TEXT := Color("#E6EBF2")
const _MUTED := Color("#98A6B8")
const _ACCENT := Color("#5B7FA3")
const _ACCENT_DIM := Color("#243140")
const _BORDER := Color("#344154")
const _OVERLAY := Color(0.07, 0.09, 0.15, 0.62)
const _PAUSE_OPEN_DURATION := 0.18
const _PAUSE_CLOSE_DURATION := 0.14
const _LOSS_OPEN_DURATION := 0.22
const _LOSS_FAIL_ACCENT := Color("#C44A4A")
const _LOSS_FAIL_GLOW := Color(0.77, 0.29, 0.29, 0.35)
const _LOSS_ICON_POWER_FAILURE := preload("res://assets/icon/endingicon/powerfailure.png")
const _LOSS_ICON_CAPACITOR_CHARGED := preload("res://assets/icon/endingicon/powergrid_capacitor_charged.png")
const _LOSS_ICON_CAPACITOR_EMPTY := preload("res://assets/icon/endingicon/powergrid_capacitor_empty.png")
const _LOSS_CAPACITOR_ACHIEVED_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const _LOSS_CAPACITOR_UNACHIEVED_MODULATE := Color(0.52, 0.55, 0.6, 0.45)

@onready var top_bar_root: Control = $TopBarRoot
@onready var top_bar_panel: PanelContainer = $TopBarRoot/Margin/TopBarPanel
@onready var progress_slot: Control = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ProgressSlot
@onready var phase_caption: Label = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/LeftGroup/PhaseBlock/PhaseCaption
@onready var phase_label: Label = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/LeftGroup/PhaseBlock/PhaseLabel
@onready var life_display: LifeDisplay = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/LeftGroup/LifeDisplay
@onready var half_speed_button: Button = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ControlGroup/SpeedSelector/HalfSpeedButton
@onready var normal_speed_button: Button = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ControlGroup/SpeedSelector/NormalSpeedButton
@onready var fast_speed_button: Button = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ControlGroup/SpeedSelector/FastSpeedButton
@onready var pause_button: Button = $TopBarRoot/Margin/TopBarPanel/InnerMargin/Content/ControlGroup/PauseButton
@onready var win_panel: PanelContainer = $WinPanel
@onready var loss_overlay: Control = $LossOverlay
@onready var loss_dim: ColorRect = $LossOverlay/LossDim
@onready var loss_panel: PanelContainer = $LossOverlay/LossCenter/LossPanel
@onready var loss_title_label: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/TitleRow/LossTitleLabel
@onready var loss_failure_icon: TextureRect = $LossOverlay/LossCenter/LossPanel/Margin/VBox/TitleRow/FailureIcon
@onready var loss_context_label: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/LossContextLabel
@onready var loss_rating_section: VBoxContainer = $LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection
@onready var loss_grid_rating_label: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/GridRatingLabel
@onready var loss_capacitor_row: HBoxContainer = $LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/CapacitorRow
@onready var loss_rating_progress_label: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/RatingProgressLabel
@onready var loss_capacitor_slots: Array[TextureRect] = [
	$LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/CapacitorRow/CapacitorSlot0,
	$LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/CapacitorRow/CapacitorSlot1,
	$LossOverlay/LossCenter/LossPanel/Margin/VBox/RatingSection/CapacitorRow/CapacitorSlot2,
]
@onready var loss_score_value: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow/ScoreColumn/ScoreValue
@onready var loss_best_value: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow/BestColumn/BestValue
@onready var loss_time_value: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow/TimeColumn/TimeValue
@onready var loss_new_best_label: Label = $LossOverlay/LossCenter/LossPanel/Margin/VBox/StatsRow/BestColumn/NewBestLabel
@onready var win_label: Label = $WinPanel/VBox/WinLabel
@onready var continue_button: Button = $WinPanel/VBox/ContinueButton
@onready var next_level_button: Button = $LossOverlay/LossCenter/LossPanel/Margin/VBox/ButtonStack/NextLevelButton
@onready var free_play_map_button: Button = $LossOverlay/LossCenter/LossPanel/Margin/VBox/ButtonStack/FreePlayMapButton
@onready var retry_button: Button = $LossOverlay/LossCenter/LossPanel/Margin/VBox/ButtonStack/RetryButton
@onready var objective_label: Label = $ObjectiveLabel
@onready var output_root: Control = $OutputRoot
@onready var output_caption: Label = $OutputRoot/OutputBlock/OutputCaption
@onready var output_value: Label = $OutputRoot/OutputBlock/OutputValue

var _sim = null
var _director = null
var _progression_bar: ProgressionBar = null
var _life_loss_dim: ColorRect = null
var _shake_tween: Tween = null
var _objective_tween: Tween = null
var _debug_pacing_label: Label = null
var _pause_ui_state: PauseUiState = PauseUiState.CLOSED
var _pause_layer: CanvasLayer = null
var _pause_root: Control = null
var _pause_dim: ColorRect = null
var _pause_center: CenterContainer = null
var _paused_due_to_focus_loss: bool = false
var _pause_panel: PanelContainer = null
var _pause_stack: VBoxContainer = null
var _pause_title: Label = null
var _pause_reference = null
var _resume_button: Button = null
var _restart_button: Button = null
var _options_button: Button = null
var _report_bug_button: Button = null
var _main_menu_button: Button = null
var _confirm_label: Label = null
var _confirm_cancel_button: Button = null
var _confirm_accept_button: Button = null
var _confirm_row: HBoxContainer = null
var _options_host: Control = null
var _options_panel: OptionsSetupPanel = null
var _pause_tween: Tween = null
var _loss_tween: Tween = null
var _pause_menu_buttons: Array[Button] = []
var _saved_time_scale_for_pause: float = 1.0
var _pause_close_callback: Callable = Callable()
var _next_sink_root: Control = null
var _next_sink_icon: TextureRect = null
var _next_sink_bar: ProgressBar = null
var _next_sink_preview_tier: int = 0


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("run_hud")
	add_to_group("ui_scale_root")
	_style_top_bar()
	_style_output_block()
	_ensure_next_sink_hud()
	_style_loss_panel()
	_ensure_life_loss_dim()
	_build_pause_layer()
	var GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
	apply_ui_scale_factor(GameSettingsScript.get_settings().ui_scale)
	if half_speed_button != null:
		half_speed_button.pressed.connect(_on_half_speed_pressed)
	if normal_speed_button != null:
		normal_speed_button.pressed.connect(_on_normal_speed_pressed)
	if fast_speed_button != null:
		fast_speed_button.pressed.connect(_on_fast_speed_pressed)
	if pause_button != null:
		pause_button.pressed.connect(_on_pause_button_pressed)
	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)
	if next_level_button != null:
		next_level_button.pressed.connect(_on_next_level_pressed)
	if free_play_map_button != null:
		free_play_map_button.pressed.connect(_on_free_play_map_pressed)
	if retry_button != null:
		retry_button.pressed.connect(_on_restart_confirmed)
	if win_panel != null:
		win_panel.hide()
	if loss_overlay != null:
		loss_overlay.hide()
	if free_play_map_button != null:
		free_play_map_button.hide()
	if retry_button != null:
		retry_button.hide()
	if objective_label != null:
		objective_label.hide()
	var game_state = get_node_or_null("/root/GameState")
	if game_state != null and not game_state.game_speed_changed.is_connected(_refresh_speed_buttons):
		game_state.game_speed_changed.connect(_refresh_speed_buttons)
	_refresh_speed_buttons(GameState.game_speed)


func mount_progression_bar(bar: ProgressionBar) -> void:
	if bar == null or progress_slot == null:
		return
	if _progression_bar != null and is_instance_valid(_progression_bar) and _progression_bar != bar:
		_progression_bar.queue_free()
	_progression_bar = bar
	bar.configure_embedded()
	if bar.get_parent() != progress_slot:
		if bar.get_parent() != null:
			bar.get_parent().remove_child(bar)
		progress_slot.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_EXPAND_FILL


func get_progression_bar() -> ProgressionBar:
	return _progression_bar


func get_top_reserved_height() -> float:
	var height: float = 0.0
	if top_bar_root != null and top_bar_root.visible:
		height = top_bar_root.position.y + top_bar_root.size.y
	if output_root != null and output_root.visible:
		height = maxf(height, output_root.position.y + output_root.size.y)
	return height


func is_pause_menu_open() -> bool:
	return _pause_ui_state != PauseUiState.CLOSED


func hide_pause_overlays_for_screenshot() -> Dictionary:
	var snapshot: Dictionary = {
		"used_layer": false,
		"pause_layer_visible": false,
		"pause_root_visible": false,
	}
	if _pause_layer != null:
		snapshot["used_layer"] = true
		snapshot["pause_layer_visible"] = _pause_layer.visible
		_pause_layer.visible = false
	elif _pause_root != null:
		snapshot["pause_root_visible"] = _pause_root.visible
		_pause_root.visible = false
	return snapshot


func restore_pause_overlays_after_screenshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	if bool(snapshot.get("used_layer", false)):
		if _pause_layer != null:
			_pause_layer.visible = bool(snapshot.get("pause_layer_visible", true))
		return
	if _pause_root != null:
		_pause_root.visible = bool(snapshot.get("pause_root_visible", false))


func get_pause_ui_state() -> int:
	return _pause_ui_state


func bind_simulation(level_simulation) -> void:
	_disconnect_progression_snapshot()
	if _sim != null and _sim.sinks != null and _sim.sinks.sink_failed.is_connected(_on_sink_failed):
		_sim.sinks.sink_failed.disconnect(_on_sink_failed)
	_sim = level_simulation
	if _sim == null:
		return
	_director = _sim.get_run_director() if _sim.has_method("get_run_director") else _sim.run_director
	if _director == null:
		return
	if _sim.sinks != null and not _sim.sinks.sink_failed.is_connected(_on_sink_failed):
		_sim.sinks.sink_failed.connect(_on_sink_failed)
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
	_connect_progression_snapshot()
	_refresh()
	_refresh_speed_buttons(GameState.game_speed)
	_show_objective_hint()
	_refresh_output()
	_refresh_next_sink()


## Test helper: bind director/sim without full LevelSimulation wiring.
func bind_for_test(director, simulation = null) -> void:
	_director = director
	_sim = simulation
	_refresh()
	_refresh_speed_buttons(GameState.game_speed)
	_refresh_output()
	_refresh_next_sink()


func _style_top_bar() -> void:
	if top_bar_panel == null:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = _PANEL_BG
	style.set_corner_radius_all(0)
	style.border_width_bottom = 1
	style.border_color = _BORDER
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	top_bar_panel.add_theme_stylebox_override("panel", style)
	_style_control_button(pause_button, false)


func _style_output_block() -> void:
	if output_caption != null:
		output_caption.add_theme_font_size_override("font_size", UiTypeScale.META)
		output_caption.add_theme_color_override("font_color", _MUTED)
		output_caption.text = "PPS"
		output_caption.tooltip_text = "Points Per Second"
		output_caption.mouse_filter = Control.MOUSE_FILTER_STOP
	if output_value != null:
		output_value.add_theme_font_size_override("font_size", UiTypeScale.LABEL)
		output_value.add_theme_color_override("font_color", _TEXT)
		output_value.text = "0.0/s"
		output_value.tooltip_text = "Points Per Second"
	if output_root != null:
		output_root.tooltip_text = "Points Per Second"


func _process(_delta: float) -> void:
	_refresh_output()
	_refresh_next_sink()


func _refresh_output() -> void:
	if output_value == null:
		return
	var rate: float = 0.0
	if _sim != null and _sim.progression_system != null:
		if _sim.progression_system.has_method("get_score_output_per_second"):
			rate = float(_sim.progression_system.get_score_output_per_second())
	output_value.text = "%.1f/s" % rate
	if output_root != null:
		output_root.visible = true


func _ensure_next_sink_hud() -> void:
	if _next_sink_root != null or output_root == null:
		return
	_next_sink_root = Control.new()
	_next_sink_root.name = "NextSinkRoot"
	_next_sink_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_sink_root.anchor_left = 0.5
	_next_sink_root.anchor_right = 0.5
	_next_sink_root.anchor_top = 0.0
	_next_sink_root.anchor_bottom = 0.0
	_next_sink_root.offset_left = 86.0
	_next_sink_root.offset_right = 162.0
	_next_sink_root.offset_top = 2.0
	_next_sink_root.offset_bottom = 42.0
	output_root.add_child(_next_sink_root)
	_next_sink_icon = TextureRect.new()
	_next_sink_icon.name = "NextSinkIcon"
	_next_sink_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_sink_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_next_sink_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_next_sink_icon.anchor_left = 0.5
	_next_sink_icon.anchor_right = 0.5
	_next_sink_icon.anchor_top = 0.0
	_next_sink_icon.anchor_bottom = 0.0
	_next_sink_icon.offset_left = -14.0
	_next_sink_icon.offset_right = 14.0
	_next_sink_icon.offset_top = 0.0
	_next_sink_icon.offset_bottom = 28.0
	_next_sink_root.add_child(_next_sink_icon)
	_next_sink_bar = ProgressBar.new()
	_next_sink_bar.name = "NextSinkBar"
	_next_sink_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_sink_bar.min_value = 0.0
	_next_sink_bar.max_value = 1.0
	_next_sink_bar.value = 1.0
	_next_sink_bar.show_percentage = false
	_next_sink_bar.custom_minimum_size = Vector2(76.0, 5.0)
	_next_sink_bar.anchor_left = 0.5
	_next_sink_bar.anchor_right = 0.5
	_next_sink_bar.anchor_top = 1.0
	_next_sink_bar.anchor_bottom = 1.0
	_next_sink_bar.offset_left = -38.0
	_next_sink_bar.offset_right = 38.0
	_next_sink_bar.offset_top = -5.0
	_next_sink_bar.offset_bottom = 0.0
	_next_sink_bar.modulate = Color(1.0, 1.0, 1.0, 0.85)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = _ACCENT_DIM
	bar_bg.set_corner_radius_all(2)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = _ACCENT
	bar_fill.set_corner_radius_all(2)
	_next_sink_bar.add_theme_stylebox_override("background", bar_bg)
	_next_sink_bar.add_theme_stylebox_override("fill", bar_fill)
	_next_sink_root.add_child(_next_sink_bar)
	_next_sink_root.visible = false


func get_next_sink_bar() -> ProgressBar:
	return _next_sink_bar


func get_next_sink_icon() -> TextureRect:
	return _next_sink_icon


func _refresh_next_sink() -> void:
	if _next_sink_root == null:
		_ensure_next_sink_hud()
	if _next_sink_root == null or _next_sink_bar == null:
		return
	var preview: Dictionary = {}
	if _director != null and _director.has_method("get_next_sink_preview"):
		preview = _director.get_next_sink_preview()
	var tier: int = int(preview.get("tier", 0))
	if tier <= 0:
		_next_sink_root.visible = false
		return
	_next_sink_root.visible = true
	var fill: float = float(preview.get("fill", 0.0))
	_next_sink_bar.value = fill
	if fill <= 0.18:
		var pulse: float = 0.55 + 0.30 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
		_next_sink_bar.modulate = Color(1.0, 1.0, 1.0, pulse)
	else:
		_next_sink_bar.modulate = Color(1.0, 1.0, 1.0, 0.85)
	if tier != _next_sink_preview_tier and _next_sink_icon != null:
		_next_sink_preview_tier = tier
		_next_sink_icon.texture = TierVisuals.sink_texture(tier, 1)


func _show_objective_hint() -> void:
	if objective_label == null or _director == null or _director.config == null:
		return
	if _objective_tween != null and _objective_tween.is_valid():
		_objective_tween.kill()
	var hint: String = String(_director.config.objective_hint).strip_edges()
	if hint.is_empty():
		objective_label.hide()
		return
	objective_label.text = hint
	objective_label.modulate = Color(1, 1, 1, 1)
	objective_label.show()
	_objective_tween = create_tween()
	_objective_tween.tween_interval(8.0)
	_objective_tween.tween_property(objective_label, "modulate:a", 0.0, 2.0)
	_objective_tween.tween_callback(func() -> void:
		if objective_label != null:
			objective_label.hide()
	)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (
		event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	):
		var TutorialServiceScript = preload("res://scripts/tutorial/tutorial_service.gd")
		if TutorialServiceScript.is_open():
			return
		if _handle_escape():
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if is_pause_menu_open():
		return
	match event.keycode:
		KEY_1:
			_on_half_speed_pressed()
		KEY_2:
			_on_normal_speed_pressed()
		KEY_3:
			_on_fast_speed_pressed()


func _handle_escape() -> bool:
	match _pause_ui_state:
		PauseUiState.OPTIONS:
			_close_options_to_pause_menu()
			return true
		PauseUiState.CONFIRM_RESTART, PauseUiState.CONFIRM_MAIN_MENU:
			_show_pause_menu_buttons()
			return true
		PauseUiState.MENU:
			request_resume()
			return true
		_:
			if _can_open_pause():
				request_pause()
				return true
	return false


func _can_open_pause() -> bool:
	if _director == null:
		return false
	if win_panel != null and win_panel.visible:
		return false
	if loss_overlay != null and loss_overlay.visible:
		return false
	return _director.run_state == RunState.State.RUNNING


func request_pause() -> void:
	if is_pause_menu_open() or not _can_open_pause():
		return
	_paused_due_to_focus_loss = false
	if _director != null and _director.has_method("player_pause"):
		_director.player_pause()
	_saved_time_scale_for_pause = Engine.time_scale
	Engine.time_scale = 1.0
	_pause_ui_state = PauseUiState.MENU
	_show_pause_menu_buttons()
	_animate_pause_open()


func request_resume() -> void:
	if _pause_ui_state == PauseUiState.CLOSED:
		return
	_paused_due_to_focus_loss = false
	_pause_ui_state = PauseUiState.CLOSED
	_animate_pause_close(_finish_resume)


func apply_ui_scale_factor(factor: float) -> void:
	var scale_vec := Vector2(factor, factor)
	if top_bar_root != null:
		top_bar_root.scale = scale_vec
	if output_root != null:
		output_root.scale = scale_vec
	if objective_label != null:
		objective_label.scale = scale_vec
	if win_panel != null:
		win_panel.scale = scale_vec
	if loss_overlay != null:
		loss_overlay.scale = scale_vec
	if _pause_root != null:
		_pause_root.scale = scale_vec


## Called by SceneManager when the window loses focus.
## Returns true only if this call newly paused an active run.
func pause_for_focus_loss() -> bool:
	if is_pause_menu_open() or not _can_open_pause():
		return false
	_paused_due_to_focus_loss = true
	if _director != null and _director.has_method("player_pause"):
		_director.player_pause()
	_saved_time_scale_for_pause = Engine.time_scale
	Engine.time_scale = 1.0
	_pause_ui_state = PauseUiState.MENU
	_show_pause_menu_buttons()
	_animate_pause_open()
	return true


func resume_from_focus_loss() -> void:
	if not _paused_due_to_focus_loss:
		return
	_paused_due_to_focus_loss = false
	if _pause_ui_state == PauseUiState.CLOSED:
		return
	complete_resume_now()


## Silent pause for tutorials (no pause menu UI). Returns true if this call paused.
func pause_for_tutorial() -> bool:
	if _director == null:
		return false
	var RunStateScript = preload("res://scripts/run/run_state.gd")
	if _director.run_state != RunStateScript.State.RUNNING:
		return false
	if _director.has_method("player_pause"):
		_director.player_pause()
		return true
	return false


func resume_from_tutorial() -> void:
	if _director != null and _director.has_method("player_resume"):
		_director.player_resume()



func _finish_resume() -> void:
	_restore_time_scale_after_pause()
	if _director != null and _director.has_method("player_resume"):
		_director.player_resume()


## Completes any in-flight pause close and resumes immediately (tests / hard close).
func complete_resume_now() -> void:
	_kill_pause_tween()
	_pause_ui_state = PauseUiState.CLOSED
	if _pause_root != null:
		_pause_root.hide()
	if _options_host != null:
		_options_host.hide()
	_finish_resume()


func _restore_time_scale_after_pause() -> void:
	var game_state = get_node_or_null("/root/GameState")
	if game_state != null and game_state.has_method("get_time_scale_for_speed"):
		Engine.time_scale = game_state.get_time_scale_for_speed(game_state.game_speed)
	else:
		Engine.time_scale = _saved_time_scale_for_pause


func _on_pause_button_pressed() -> void:
	if is_pause_menu_open():
		request_resume()
	else:
		request_pause()


func _refresh(_summary: Dictionary = {}) -> void:
	if _director == null or _director.config == null:
		return
	if phase_caption != null:
		phase_caption.visible = false
	if phase_label != null:
		phase_label.text = "PHASE %d" % _display_phase_number()
	if life_display != null:
		var max_life: int = _director.get_starting_lives()
		if life_display.maximum_hearts != max_life:
			life_display.configure(max_life)
		life_display.update_hearts(_director.get_lives_remaining())
	_refresh_debug_pacing()


func _display_phase_number() -> int:
	var progression = _progression_system()
	if progression != null and progression.has_method("get_display_phase_number"):
		return int(progression.get_display_phase_number())
	if progression != null:
		return maxi(1, int(progression.current_cycle_index) + 1)
	return 1


func _progression_system():
	if _sim == null:
		return null
	if not ("progression_system" in _sim):
		return null
	return _sim.progression_system


func _disconnect_progression_snapshot() -> void:
	var progression = _progression_system()
	if progression == null or not progression.has_signal("snapshot_changed"):
		return
	if progression.snapshot_changed.is_connected(_refresh):
		progression.snapshot_changed.disconnect(_refresh)


func _connect_progression_snapshot() -> void:
	var progression = _progression_system()
	if progression == null or not progression.has_signal("snapshot_changed"):
		return
	if not progression.snapshot_changed.is_connected(_refresh):
		progression.snapshot_changed.connect(_refresh)


func _refresh_debug_pacing() -> void:
	var game_state = get_node_or_null("/root/GameState")
	var show_debug: bool = game_state != null and bool(game_state.show_debug_ui)
	if not show_debug:
		if _debug_pacing_label != null:
			_debug_pacing_label.hide()
		return
	if _debug_pacing_label == null:
		_debug_pacing_label = Label.new()
		_debug_pacing_label.name = "DebugPacingLabel"
		_debug_pacing_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_debug_pacing_label.add_theme_font_size_override("font_size", UiTypeScale.META)
		add_child(_debug_pacing_label)
	if _director == null or not _director.has_method("get_debug_pacing_snapshot"):
		return
	var snap: Dictionary = _director.get_debug_pacing_snapshot()
	_debug_pacing_label.text = (
		"PACING t=%.1fs prog=%d phase=%d active=%d req=%d crit=%d fail=%d transit=%d queue=%d spawn=%.1fs wire=%d"
		% [
			float(snap.get("elapsed_time", 0.0)),
			int(snap.get("progress", 0)),
			int(snap.get("phase_index", 0)) + 1,
			int(snap.get("active_sinks", 0)),
			int(snap.get("requesting_sinks", 0)),
			int(snap.get("critical_sinks", 0)),
			int(snap.get("failed_sinks", 0)),
			int(snap.get("packets_in_transit", 0)),
			int(snap.get("generator_queue_count", 0)),
			float(snap.get("next_spawn_timer", 0.0)),
			int(snap.get("wire_inventory", 0)),
		]
	)
	_debug_pacing_label.position = Vector2(16, get_top_reserved_height() + 8.0)
	_debug_pacing_label.size = Vector2(420, 80)
	_debug_pacing_label.show()


func _refresh_speed_buttons(speed: GameState.GameSpeed = GameState.game_speed) -> void:
	if half_speed_button != null:
		half_speed_button.visible = false
	if normal_speed_button != null:
		normal_speed_button.text = BuildConfigScript.normal_speed_label()
	if fast_speed_button != null:
		fast_speed_button.text = BuildConfigScript.fast_speed_label()
	_apply_segment_style(normal_speed_button, speed == GameState.GameSpeed.NORMAL, true, false)
	_apply_segment_style(fast_speed_button, speed == GameState.GameSpeed.FAST, false, true)
	_style_control_button(pause_button, false)


func _apply_segment_style(button: Button, active: bool, is_left: bool, is_right: bool) -> void:
	if button == null:
		return
	var normal := _segment_style(active, is_left, is_right)
	var hover := _segment_style(true if active else false, is_left, is_right)
	if not active:
		hover.bg_color = Color(0.24, 0.3, 0.4, 0.95)
	var pressed := _segment_style(true, is_left, is_right)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.add_theme_color_override("font_color", _TEXT if active else _MUTED)
	button.add_theme_color_override("font_hover_color", _TEXT)
	button.add_theme_font_size_override("font_size", UiTypeScale.BODY)


func _segment_style(active: bool, is_left: bool, is_right: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = _ACCENT if active else _ACCENT_DIM
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	style.corner_radius_top_left = 4 if is_left else 0
	style.corner_radius_bottom_left = 4 if is_left else 0
	style.corner_radius_top_right = 4 if is_right else 0
	style.corner_radius_bottom_right = 4 if is_right else 0
	if not is_right:
		style.border_width_right = 1
		style.border_color = Color(0.1, 0.12, 0.18, 0.9)
	return style


func _style_control_button(button: Button, active: bool) -> void:
	if button == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = _ACCENT if active else _ACCENT_DIM
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var hover := normal.duplicate()
	hover.bg_color = Color(0.42, 0.68, 0.9, 0.95) if active else Color(0.28, 0.34, 0.46, 0.95)
	var pressed := normal.duplicate()
	pressed.bg_color = _ACCENT
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.add_theme_color_override("font_color", _TEXT if active else _MUTED)
	button.add_theme_color_override("font_hover_color", _TEXT)
	button.add_theme_font_size_override("font_size", UiTypeScale.LABEL)


func _on_phase_changed(_old: int, _new: int) -> void:
	_refresh()


func _on_run_state_changed(_old: int, new_state: int) -> void:
	_refresh()
	if _restart_button != null:
		_restart_button.disabled = _director.is_resetting() if _director != null and _director.has_method("is_resetting") else false
	if new_state == RunState.State.WON or new_state == RunState.State.LOST:
		if is_pause_menu_open():
			_force_close_pause_ui()
		if _sim != null:
			_sim.set_simulation_paused(true, "run_end")


func _force_close_pause_ui() -> void:
	_kill_pause_tween()
	_pause_ui_state = PauseUiState.CLOSED
	if _pause_root != null:
		_pause_root.hide()
		_pause_root.modulate = Color(1, 1, 1, 1)
	if _pause_dim != null:
		_pause_dim.color = Color(_OVERLAY.r, _OVERLAY.g, _OVERLAY.b, 0.0)
	if _options_host != null:
		_options_host.hide()
	_restore_time_scale_after_pause()


func _on_half_speed_pressed() -> void:
	if _can_change_speed():
		GameState.set_game_speed(GameState.GameSpeed.SLOW)


func _on_normal_speed_pressed() -> void:
	if _can_change_speed():
		GameState.set_game_speed(GameState.GameSpeed.NORMAL)


func _on_fast_speed_pressed() -> void:
	if _can_change_speed():
		GameState.set_game_speed(GameState.GameSpeed.FAST)


func _can_change_speed() -> bool:
	if is_pause_menu_open():
		return false
	if _director == null:
		return true
	return _director.run_state == RunState.State.RUNNING


func _on_sink_failed(_sink_node_id: int, _request_id: int) -> void:
	play_life_loss_feedback()


func play_life_loss_feedback() -> void:
	_play_life_loss_dim()
	_play_camera_shake()


func _ensure_life_loss_dim() -> void:
	if _life_loss_dim != null:
		return
	_life_loss_dim = ColorRect.new()
	_life_loss_dim.name = "LifeLossDim"
	_life_loss_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_life_loss_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_life_loss_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_life_loss_dim.visible = false
	add_child(_life_loss_dim)
	move_child(_life_loss_dim, 0)


func _play_life_loss_dim() -> void:
	_ensure_life_loss_dim()
	_life_loss_dim.visible = true
	_life_loss_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	var tween := create_tween()
	tween.tween_property(_life_loss_dim, "color", Color(0.0, 0.0, 0.0, 0.38), 0.07)
	tween.tween_property(_life_loss_dim, "color", Color(0.0, 0.0, 0.0, 0.0), 0.32)
	tween.tween_callback(func() -> void:
		if _life_loss_dim != null:
			_life_loss_dim.visible = false
	)


func _play_camera_shake() -> void:
	var camera := _get_camera()
	if camera == null:
		return
	var GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
	var shake_mult: float = GameSettingsScript.get_settings().get_screen_shake_multiplier()
	if shake_mult <= 0.0:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	for _i in range(7):
		_shake_tween.tween_property(
			camera,
			"offset",
			Vector2(
				randf_range(-7.0, 7.0) * shake_mult,
				randf_range(-5.0, 5.0) * shake_mult,
			),
			0.028,
		)
	_shake_tween.tween_property(camera, "offset", Vector2.ZERO, 0.04)


func _get_camera() -> Camera2D:
	var main := get_tree().current_scene
	if main != null:
		return main.get_node_or_null("Camera2D") as Camera2D
	return null


func _build_pause_layer() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.layer = 20
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)

	_pause_root = Control.new()
	_pause_root.name = "PauseRoot"
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.visible = false
	_pause_layer.add_child(_pause_root)

	_pause_dim = ColorRect.new()
	_pause_dim.name = "DimOverlay"
	_pause_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_dim.color = Color(_OVERLAY.r, _OVERLAY.g, _OVERLAY.b, 0.0)
	_pause_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.add_child(_pause_dim)

	_pause_center = CenterContainer.new()
	_pause_center.name = "PauseCenter"
	_pause_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_root.add_child(_pause_center)

	_pause_panel = PanelContainer.new()
	_pause_panel.name = "PausePanel"
	_pause_panel.custom_minimum_size = Vector2(800, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#1B2534")
	panel_style.border_color = _BORDER
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 22
	panel_style.content_margin_right = 22
	panel_style.content_margin_top = 24
	panel_style.content_margin_bottom = 24
	_pause_panel.add_theme_stylebox_override("panel", panel_style)
	_pause_center.add_child(_pause_panel)

	_pause_stack = VBoxContainer.new()
	_pause_stack.name = "PauseStack"
	_pause_stack.add_theme_constant_override("separation", 12)
	_pause_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_panel.add_child(_pause_stack)

	_pause_title = Label.new()
	_pause_title.text = "PAUSED"
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title.add_theme_font_size_override("font_size", UiTypeScale.HEADING)
	_pause_title.add_theme_color_override("font_color", _TEXT)
	_pause_stack.add_child(_pause_title)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color(1, 1, 1, 0.12)
	_pause_stack.add_child(divider)

	_pause_reference = PauseRunReferenceScript.new()
	_pause_reference.name = "PauseRunReference"
	_pause_reference.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_stack.add_child(_pause_reference)

	_resume_button = _make_pause_button("Resume", true)
	_restart_button = _make_pause_button("Restart", false)
	_options_button = _make_pause_button("Options", false)
	_report_bug_button = _make_pause_button("Report Bug", false)
	_main_menu_button = _make_pause_button("Main Menu", false)
	_pause_menu_buttons = [_resume_button, _restart_button, _options_button, _report_bug_button, _main_menu_button]
	_pause_stack.add_child(_resume_button)
	_pause_stack.add_child(_restart_button)
	_pause_stack.add_child(_options_button)
	_pause_stack.add_child(_report_bug_button)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	_pause_stack.add_child(spacer)
	_pause_stack.add_child(_main_menu_button)

	_confirm_label = Label.new()
	_confirm_label.visible = false
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_label.add_theme_font_size_override("font_size", UiTypeScale.LABEL)
	_confirm_label.add_theme_color_override("font_color", _TEXT)
	_pause_stack.add_child(_confirm_label)

	_confirm_row = HBoxContainer.new()
	_confirm_row.visible = false
	_confirm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_row.add_theme_constant_override("separation", 12)
	_pause_stack.add_child(_confirm_row)
	_confirm_cancel_button = _make_pause_button("Cancel", false)
	_confirm_accept_button = _make_pause_button("Confirm", true)
	_confirm_cancel_button.custom_minimum_size = Vector2(110, 36)
	_confirm_accept_button.custom_minimum_size = Vector2(110, 36)
	_confirm_row.add_child(_confirm_cancel_button)
	_confirm_row.add_child(_confirm_accept_button)

	_resume_button.pressed.connect(request_resume)
	_restart_button.pressed.connect(_on_restart_pressed)
	_options_button.pressed.connect(_on_options_pressed)
	_report_bug_button.pressed.connect(_on_report_bug_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_confirm_cancel_button.pressed.connect(_show_pause_menu_buttons)
	_confirm_accept_button.pressed.connect(_on_confirm_accept)

	_options_host = Control.new()
	_options_host.name = "OptionsHost"
	_options_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options_host.visible = false
	_options_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.add_child(_options_host)
	var options_bg := ColorRect.new()
	options_bg.name = "OptionsBackground"
	options_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	options_bg.color = Color(0.05, 0.06, 0.1, 0.97)
	options_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_options_host.add_child(options_bg)


func _make_pause_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", UiTypeScale.BUTTON_PRIMARY if primary else UiTypeScale.BUTTON)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.4, 0.58, 0.95) if primary else Color(0.14, 0.16, 0.22, 0.95)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate()
	hover.bg_color = Color(0.32, 0.52, 0.72, 0.95) if primary else Color(0.2, 0.24, 0.32, 0.95)
	var pressed := normal.duplicate()
	pressed.bg_color = _ACCENT if primary else Color(0.18, 0.22, 0.3, 0.95)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", _TEXT if primary else Color(0.82, 0.85, 0.9, 1.0))
	button.add_theme_color_override("font_hover_color", _TEXT)
	return button


func _animate_pause_open() -> void:
	_kill_pause_tween()
	if _pause_root == null:
		return
	_pause_root.show()
	if _pause_center != null:
		_pause_center.show()
	_pause_panel.show()
	if _options_host != null:
		_options_host.hide()
	_pause_dim.color = Color(_OVERLAY.r, _OVERLAY.g, _OVERLAY.b, 0.0)
	_pause_panel.modulate = Color(1, 1, 1, 0)
	_pause_tween = create_tween()
	_pause_tween.set_parallel(true)
	_pause_tween.set_ignore_time_scale(true)
	_pause_tween.tween_property(_pause_dim, "color:a", _OVERLAY.a, _PAUSE_OPEN_DURATION)
	_pause_tween.tween_property(_pause_panel, "modulate:a", 1.0, _PAUSE_OPEN_DURATION)


func _animate_pause_close(on_done: Callable) -> void:
	_kill_pause_tween()
	_pause_close_callback = on_done
	if _pause_root == null or not _pause_root.visible:
		if on_done.is_valid():
			on_done.call()
		return
	if _options_host != null:
		_options_host.hide()
	_pause_tween = create_tween()
	_pause_tween.set_parallel(true)
	_pause_tween.set_ignore_time_scale(true)
	_pause_tween.tween_property(_pause_dim, "color:a", 0.0, _PAUSE_CLOSE_DURATION)
	_pause_tween.tween_property(_pause_panel, "modulate:a", 0.0, _PAUSE_CLOSE_DURATION)
	_pause_tween.chain().tween_callback(func() -> void:
		if _pause_root != null:
			_pause_root.hide()
		var cb := _pause_close_callback
		_pause_close_callback = Callable()
		if cb.is_valid():
			cb.call()
	)


func _kill_pause_tween() -> void:
	if _pause_tween != null and _pause_tween.is_valid():
		_pause_tween.kill()
	_pause_tween = null


func _show_pause_menu_buttons() -> void:
	_pause_ui_state = PauseUiState.MENU
	_pause_title.text = "PAUSED"
	_pause_title.show()
	_refresh_pause_reference()
	if _pause_reference != null:
		_pause_reference.show()
	for button in _pause_menu_buttons:
		if button != null:
			button.show()
	if _confirm_label != null:
		_confirm_label.hide()
	if _confirm_row != null:
		_confirm_row.hide()
	if _confirm_cancel_button != null:
		_confirm_cancel_button.text = "Cancel"
	if _confirm_accept_button != null:
		_confirm_accept_button.text = "Confirm"
	if _options_host != null:
		_options_host.hide()
	if _pause_center != null:
		_pause_center.show()
	if _pause_panel != null:
		_pause_panel.show()


func _refresh_pause_reference() -> void:
	if _pause_reference == null:
		return
	_pause_reference.refresh_from_simulation(_sim)


func _on_restart_pressed() -> void:
	_pause_ui_state = PauseUiState.CONFIRM_RESTART
	_pause_title.text = "PAUSED"
	for button in _pause_menu_buttons:
		if button != null:
			button.hide()
	if _pause_reference != null:
		_pause_reference.hide()
	if _director != null and _director.has_method("is_campaign_run") and _director.is_campaign_run():
		_confirm_label.text = "Restart run?\nThe current saved run will be lost."
	else:
		_confirm_label.text = "Restart run?\nCurrent run will be lost."
	_confirm_label.show()
	_confirm_accept_button.text = "Restart"
	_confirm_cancel_button.text = "Cancel"
	_confirm_row.show()


func _on_main_menu_pressed() -> void:
	_pause_ui_state = PauseUiState.CONFIRM_MAIN_MENU
	for button in _pause_menu_buttons:
		if button != null:
			button.hide()
	if _pause_reference != null:
		_pause_reference.hide()
	if _director != null and _director.has_method("is_campaign_run") and _director.is_campaign_run():
		_confirm_label.text = "Return to Main Menu?\nYour run will be saved."
	else:
		_confirm_label.text = "Return to Main Menu?\nCurrent run will be lost."
	_confirm_label.show()
	_confirm_accept_button.text = "Leave"
	_confirm_cancel_button.text = "Stay"
	_confirm_row.show()


func _on_confirm_accept() -> void:
	match _pause_ui_state:
		PauseUiState.CONFIRM_RESTART:
			_on_restart_confirmed()
		PauseUiState.CONFIRM_MAIN_MENU:
			_on_main_menu_confirmed()
		_:
			_show_pause_menu_buttons()


func _on_restart_confirmed() -> void:
	if _director == null:
		return
	_force_close_pause_ui()
	if win_panel != null:
		win_panel.hide()
	if loss_overlay != null:
		_hide_loss_overlay()
	_director.restart_run()


func _on_main_menu_confirmed() -> void:
	_force_close_pause_ui()
	if _director != null and _director.has_method("abandon_run_to_menu"):
		_director.abandon_run_to_menu()
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager != null and scene_manager.has_method("return_to_main_menu"):
		scene_manager.return_to_main_menu()


func _on_report_bug_pressed() -> void:
	BugReportPanelScript.present(get_tree())


func _on_options_pressed() -> void:
	_pause_ui_state = PauseUiState.OPTIONS
	if _pause_center != null:
		_pause_center.hide()
	if _pause_panel != null:
		_pause_panel.hide()
	if _options_host == null:
		return
	if _options_panel == null:
		_options_panel = OptionsSetupPanelScript.new() as OptionsSetupPanel
		_options_panel.embedded_in_pause = true
		_options_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_options_panel.back_requested.connect(_close_options_to_pause_menu)
		_options_host.add_child(_options_panel)
	else:
		_options_panel.reload_from_disk()
	_options_host.show()
	_options_panel.show()


func _close_options_to_pause_menu() -> void:
	if _options_host != null:
		_options_host.hide()
	if _pause_center != null:
		_pause_center.show()
	if _pause_panel != null:
		_pause_panel.show()
	_show_pause_menu_buttons()


func _on_continue_pressed() -> void:
	if _director == null or not _director.continue_as_free_play():
		return
	if win_panel != null:
		win_panel.hide()
	if objective_label != null:
		objective_label.hide()
	if _objective_tween != null and _objective_tween.is_valid():
		_objective_tween.kill()
	_refresh()


func _on_win(summary: Dictionary) -> void:
	if _director != null and _director.config != null and _director.config.star_3_score > 0:
		return
	if win_panel != null:
		win_panel.show()
	if win_label != null:
		win_label.text = "You won! Delivered: %d" % int(summary.get("demands_delivered", 0))
	if continue_button != null:
		continue_button.visible = (
			_director != null
			and _director.has_method("can_continue_as_free_play")
			and _director.can_continue_as_free_play()
		)


func _on_loss(summary: Dictionary) -> void:
	var is_free_play: bool = _is_free_play_loss()
	var is_daily: bool = _is_daily_loss()
	var is_campaign: bool = not is_free_play and not is_daily
	var run_score: int = _resolve_loss_run_score(summary, is_free_play, is_daily)
	var best_score: int = _resolve_loss_best_score(summary, is_free_play, is_daily, is_campaign)
	var stars: int = _resolve_loss_stars(summary, is_campaign)
	var is_new_best: bool = _resolve_loss_is_new_best(summary, is_free_play, is_daily, is_campaign, run_score, best_score)
	_populate_loss_content(
		summary,
		is_campaign,
		is_free_play,
		is_daily,
		run_score,
		best_score,
		stars,
		is_new_best,
	)
	_configure_loss_buttons(is_campaign, is_free_play, is_daily)
	_show_loss_overlay(is_campaign, is_free_play or is_daily)


func _populate_loss_content(
	summary: Dictionary,
	is_campaign: bool,
	is_free_play: bool,
	is_daily: bool,
	run_score: int,
	best_score: int,
	stars: int,
	is_new_best: bool,
) -> void:
	if loss_title_label != null:
		loss_title_label.text = "POWER FAILURE"
	if loss_failure_icon != null:
		loss_failure_icon.texture = _LOSS_ICON_POWER_FAILURE
	if loss_context_label != null:
		var context_title: String = _resolve_loss_context_title(is_daily, is_free_play)
		loss_context_label.text = context_title
		loss_context_label.visible = not context_title.is_empty()
	_update_loss_rating_section(is_campaign, stars)
	if loss_score_value != null:
		loss_score_value.text = _format_loss_score(run_score)
	if loss_best_value != null:
		loss_best_value.text = _format_loss_score(best_score) if best_score > 0 else "—"
	if loss_time_value != null:
		loss_time_value.text = _format_loss_elapsed(float(summary.get("elapsed_time", 0.0)))
	if loss_new_best_label != null:
		loss_new_best_label.visible = is_new_best


func _update_loss_rating_section(is_campaign: bool, stars: int) -> void:
	if loss_rating_section != null:
		loss_rating_section.visible = is_campaign
	if not is_campaign:
		return
	if loss_grid_rating_label != null:
		loss_grid_rating_label.text = "GRID RATING"
	var clamped_stars: int = clampi(stars, 0, 3)
	for index in range(loss_capacitor_slots.size()):
		var slot: TextureRect = loss_capacitor_slots[index]
		if slot == null:
			continue
		var achieved: bool = index < clamped_stars
		slot.texture = _LOSS_ICON_CAPACITOR_CHARGED if achieved else _LOSS_ICON_CAPACITOR_EMPTY
		slot.modulate = (
			_LOSS_CAPACITOR_ACHIEVED_MODULATE
			if achieved
			else _LOSS_CAPACITOR_UNACHIEVED_MODULATE
		)
	var thresholds: PackedInt32Array = _resolve_loss_star_thresholds()
	_update_loss_rating_progress(clamped_stars, thresholds)


func _update_loss_rating_progress(stars: int, thresholds: PackedInt32Array) -> void:
	if loss_rating_progress_label == null:
		return
	var progress_text: String = _resolve_loss_rating_progress_text(stars, thresholds)
	loss_rating_progress_label.text = progress_text
	loss_rating_progress_label.visible = not progress_text.is_empty()


func _resolve_loss_rating_progress_text(stars: int, thresholds: PackedInt32Array) -> String:
	if thresholds.size() != 3 or thresholds[0] <= 0 or thresholds[1] <= 0 or thresholds[2] <= 0:
		return ""
	if stars >= 3:
		return "Maximum rating"
	var next_index: int = clampi(stars, 0, 2)
	return "Next rating at %s" % _format_loss_score(thresholds[next_index])


func _resolve_loss_star_thresholds() -> PackedInt32Array:
	if _director == null or _director.config == null:
		return PackedInt32Array()
	var config = _director.config
	return PackedInt32Array([
		int(config.star_1_score),
		int(config.star_2_score),
		int(config.star_3_score),
	])


func _resolve_loss_run_score(summary: Dictionary, is_free_play: bool, is_daily: bool) -> int:
	if is_free_play or is_daily:
		return int(summary.get("free_play_score", 0))
	var campaign_score: int = int(summary.get("campaign_score", 0))
	if campaign_score > 0:
		return campaign_score
	if _sim != null and _sim.progression_system != null:
		return int(_sim.progression_system.total_progress)
	return int(summary.get("demands_delivered", 0))


func _resolve_loss_best_score(
	summary: Dictionary,
	is_free_play: bool,
	is_daily: bool,
	is_campaign: bool,
) -> int:
	if is_free_play or is_daily:
		return int(summary.get("free_play_best_score", 0))
	if not is_campaign:
		return 0
	var level_id := _current_campaign_level_id()
	if level_id.is_empty():
		return 0
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager != null and scene_manager.has_method("get_level_best_score"):
		return int(scene_manager.get_level_best_score(level_id))
	return 0


func _resolve_loss_stars(summary: Dictionary, is_campaign: bool) -> int:
	if not is_campaign:
		return 0
	var stars: int = int(summary.get("campaign_stars", 0))
	if stars > 0:
		return stars
	if _sim != null and _sim.progression_system != null:
		return int(_sim.progression_system.campaign_stars_earned)
	return 0


func _resolve_loss_is_new_best(
	summary: Dictionary,
	is_free_play: bool,
	is_daily: bool,
	is_campaign: bool,
	run_score: int,
	best_score: int,
) -> bool:
	if run_score <= 0:
		return false
	if is_free_play or is_daily:
		return bool(summary.get("free_play_is_new_best", false))
	if not is_campaign:
		return false
	if _is_endless_campaign_loss():
		return run_score > 0 and run_score == best_score
	return run_score > best_score


func _is_endless_campaign_loss() -> bool:
	return (
		_director != null
		and _director.config != null
		and int(_director.config.star_3_score) > 0
		and not _is_free_play_loss()
		and not _is_daily_loss()
	)


func _is_free_play_loss() -> bool:
	return _director != null and _director.has_method("is_free_play_run") and _director.is_free_play_run()


func _is_daily_loss() -> bool:
	return _director != null and _director.has_method("is_daily_run") and _director.is_daily_run()


func _current_campaign_level_id() -> StringName:
	if _director == null or _director.config == null:
		return &""
	return StringName(_director.config.campaign_level_id)


func _format_loss_score(value: int) -> String:
	var safe_value: int = maxi(0, value)
	var text := str(safe_value)
	if safe_value < 1000:
		return text
	var parts: PackedStringArray = PackedStringArray()
	while text.length() > 3:
		parts.insert(0, text.substr(text.length() - 3, 3))
		text = text.substr(0, text.length() - 3)
	if not text.is_empty():
		parts.insert(0, text)
	return ",".join(parts)


func _format_loss_elapsed(seconds: float) -> String:
	var total: int = maxi(0, int(seconds))
	var mins: int = total / 60
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]


func _resolve_loss_context_title(is_daily: bool, is_free_play: bool) -> String:
	if _director == null or _director.config == null:
		return ""
	const MapCatalog = preload("res://scripts/map/map_catalog.gd")
	if is_daily:
		var map_id := StringName(_director.config.free_play_map_id)
		var entry = MapCatalog.get_entry(map_id)
		if entry != null and not entry.get_display_name().is_empty():
			return entry.get_display_name()
		return "Daily Challenge"
	if is_free_play:
		var map_id := StringName(_director.config.free_play_map_id)
		var entry = MapCatalog.get_entry(map_id)
		if entry != null:
			return entry.get_display_name()
		return "Free Play"
	const LevelPresets = preload("res://scripts/level/level_presets.gd")
	var level_id := StringName(_director.config.campaign_level_id)
	if level_id.is_empty():
		return ""
	var level = LevelPresets.get_by_id(level_id)
	if level != null and not level.display_name.is_empty():
		return level.display_name
	return String(level_id)


func _configure_loss_buttons(is_campaign: bool, is_free_play: bool, is_daily: bool) -> void:
	if retry_button != null:
		retry_button.visible = true
		if is_campaign:
			retry_button.text = "Restart Level"
		else:
			retry_button.text = "Play Again"
		_style_loss_action_button(retry_button, true)
	if next_level_button != null:
		next_level_button.visible = false
	if free_play_map_button != null:
		free_play_map_button.visible = true
		if is_daily:
			free_play_map_button.text = "Daily Challenge"
		elif is_free_play:
			free_play_map_button.text = "Map Selection"
		else:
			free_play_map_button.text = "Level Select"
		_style_loss_action_button(free_play_map_button, false)


func _show_loss_overlay(is_campaign: bool, is_score_run: bool) -> void:
	if loss_overlay == null:
		return
	if top_bar_root != null:
		top_bar_root.modulate = Color(0.72, 0.76, 0.82, 1.0)
	loss_overlay.show()
	if loss_dim != null:
		loss_dim.color = Color(_OVERLAY.r, _OVERLAY.g, _OVERLAY.b, 0.0)
	if loss_panel != null:
		loss_panel.modulate = Color(1, 1, 1, 0)
	_kill_loss_tween()
	_loss_tween = create_tween()
	_loss_tween.set_parallel(true)
	_loss_tween.set_ignore_time_scale(true)
	_loss_tween.tween_property(loss_dim, "color:a", _OVERLAY.a + 0.08, _LOSS_OPEN_DURATION)
	_loss_tween.tween_property(loss_panel, "modulate:a", 1.0, _LOSS_OPEN_DURATION)
	var focus_button: Button = _first_visible_loss_button(is_campaign, is_score_run)
	if focus_button != null:
		focus_button.call_deferred("grab_focus")


func _hide_loss_overlay() -> void:
	if loss_overlay != null:
		loss_overlay.hide()
	if top_bar_root != null:
		top_bar_root.modulate = Color.WHITE
	_kill_loss_tween()


func _first_visible_loss_button(is_campaign: bool, is_score_run: bool) -> Button:
	if retry_button != null and retry_button.visible:
		return retry_button
	if free_play_map_button != null and free_play_map_button.visible:
		return free_play_map_button
	return null


func _kill_loss_tween() -> void:
	if _loss_tween != null and _loss_tween.is_valid():
		_loss_tween.kill()
	_loss_tween = null


func _style_loss_panel() -> void:
	if loss_panel == null:
		return
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#1B2534")
	panel_style.border_color = _LOSS_FAIL_ACCENT.darkened(0.35)
	panel_style.border_width_top = 2
	panel_style.border_width_left = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.shadow_color = _LOSS_FAIL_GLOW
	panel_style.shadow_size = 10
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 0
	panel_style.content_margin_right = 0
	panel_style.content_margin_top = 0
	panel_style.content_margin_bottom = 0
	loss_panel.add_theme_stylebox_override("panel", panel_style)
	if loss_title_label != null:
		loss_title_label.add_theme_font_size_override("font_size", UiTypeScale.DISPLAY)
		loss_title_label.add_theme_color_override("font_color", _LOSS_FAIL_ACCENT.lightened(0.12))
	if loss_context_label != null:
		loss_context_label.add_theme_font_size_override("font_size", UiTypeScale.LABEL)
		loss_context_label.add_theme_color_override("font_color", _TEXT)
		_apply_loss_bold_font(loss_context_label)
	if loss_grid_rating_label != null:
		loss_grid_rating_label.add_theme_font_size_override("font_size", UiTypeScale.META)
		loss_grid_rating_label.add_theme_color_override("font_color", _MUTED)
	if loss_rating_progress_label != null:
		loss_rating_progress_label.add_theme_font_size_override("font_size", UiTypeScale.META)
		loss_rating_progress_label.add_theme_color_override("font_color", _MUTED)
	var score_value: Label = loss_panel.get_node_or_null(
		"Margin/VBox/StatsRow/ScoreColumn/ScoreValue"
	) as Label
	if score_value != null:
		score_value.add_theme_font_size_override("font_size", UiTypeScale.TITLE)
		score_value.add_theme_color_override("font_color", _TEXT)
		_apply_loss_bold_font(score_value)
	for label_path in [
		"Margin/VBox/StatsRow/BestColumn/BestValue",
		"Margin/VBox/StatsRow/TimeColumn/TimeValue",
	]:
		var value_label: Label = loss_panel.get_node_or_null(label_path) as Label
		if value_label != null:
			value_label.add_theme_font_size_override("font_size", UiTypeScale.TITLE)
			value_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 1.0))
			_apply_loss_bold_font(value_label)
	for label_path in [
		"Margin/VBox/StatsRow/ScoreColumn/ScoreCaption",
		"Margin/VBox/StatsRow/BestColumn/BestCaption",
		"Margin/VBox/StatsRow/TimeColumn/TimeCaption",
	]:
		var caption_label: Label = loss_panel.get_node_or_null(label_path) as Label
		if caption_label != null:
			caption_label.add_theme_font_size_override("font_size", UiTypeScale.META)
			caption_label.add_theme_color_override("font_color", _MUTED)
	if loss_new_best_label != null:
		loss_new_best_label.add_theme_font_size_override("font_size", UiTypeScale.META)
		loss_new_best_label.add_theme_color_override("font_color", Color(0.88, 0.78, 0.28))
		_apply_loss_bold_font(loss_new_best_label)
	if loss_dim != null:
		loss_dim.color = Color(_OVERLAY.r, _OVERLAY.g, _OVERLAY.b, 0.0)
	if retry_button != null:
		_style_loss_action_button(retry_button, true)
	if next_level_button != null:
		_style_loss_action_button(next_level_button, false)
	if free_play_map_button != null:
		_style_loss_action_button(free_play_map_button, false)


func _apply_loss_bold_font(label: Label) -> void:
	if label == null:
		return
	var base_font: Font = label.get_theme_font("font")
	if base_font == null:
		return
	var bold_font := FontVariation.new()
	bold_font.base_font = base_font
	bold_font.variation_embolden = 1.0
	label.add_theme_font_override("font", bold_font)


func _style_loss_action_button(button: Button, primary: bool) -> void:
	if button == null:
		return
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, 42)
	button.add_theme_font_size_override("font_size", UiTypeScale.BUTTON_PRIMARY if primary else UiTypeScale.BUTTON)
	var normal := StyleBoxFlat.new()
	if primary:
		normal.bg_color = Color(0.58, 0.24, 0.24, 0.96)
	else:
		normal.bg_color = Color(0.14, 0.16, 0.22, 0.95)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 9
	normal.content_margin_bottom = 9
	normal.border_width_bottom = 1 if primary else 0
	normal.border_color = Color(0.82, 0.34, 0.34, 0.55)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.72, 0.32, 0.32, 0.98) if primary else Color(0.2, 0.24, 0.32, 0.95)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.48, 0.18, 0.18, 0.98) if primary else Color(0.18, 0.22, 0.3, 0.95)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.add_theme_color_override("font_color", _TEXT)
	button.add_theme_color_override("font_hover_color", _TEXT)


func _format_elapsed(seconds: float) -> String:
	var total: int = maxi(0, int(seconds))
	var mins: int = total / 60
	var secs: int = total % 60
	return "%d:%02d" % [mins, secs]


func _on_free_play_map_pressed() -> void:
	_hide_loss_overlay()
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager == null:
		return
	if _director != null and _director.has_method("abandon_run_to_menu"):
		_director.abandon_run_to_menu()
	if _director != null and _director.has_method("is_daily_run") and _director.is_daily_run():
		if scene_manager.has_method("return_to_daily_challenge"):
			scene_manager.return_to_daily_challenge()
		return
	if _director != null and _director.has_method("is_free_play_run") and _director.is_free_play_run():
		if scene_manager.has_method("return_to_free_play_map_select"):
			scene_manager.return_to_free_play_map_select()
		return
	if scene_manager.has_method("return_to_level_select"):
		scene_manager.return_to_level_select()


func _on_next_level_pressed() -> void:
	if _director == null or _director.config == null:
		return
	var current_level_id := StringName(_director.config.campaign_level_id)
	if current_level_id.is_empty():
		return
	var scene_manager = get_node_or_null("/root/SceneManager")
	if scene_manager == null:
		return
	_hide_loss_overlay()
	if win_panel != null:
		win_panel.hide()
	if scene_manager.has_method("start_next_campaign_level"):
		scene_manager.start_next_campaign_level(current_level_id)
