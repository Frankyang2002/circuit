extends CanvasLayer
class_name TutorialPopup

signal closed(tutorial_id: String)

const TutorialDemoControllerScript = preload("tutorial_demo_controller.gd")
const TutorialDefinitionScript = preload("tutorial_definition.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

const PANEL_SIZE := Vector2(560, 420)
const DEMO_SIZE := Vector2(480, 260)

var _definition: TutorialDefinition = null
var _root: Control
var _dim: ColorRect
var _panel: PanelContainer
var _close_button: Button
var _title: Label
var _description: Label
var _demo: TutorialDemoController
var _mark_seen_on_close: bool = true
var _open: bool = false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()
	add_to_group("tutorial_popup")
	add_to_group("ui_scale_root")
	var GameSettingsScript = preload("../settings/game_settings.gd")
	apply_ui_scale_factor(GameSettingsScript.get_settings().ui_scale)


func apply_ui_scale_factor(factor: float) -> void:
	if _panel != null:
		_panel.scale = Vector2(factor, factor)


func is_open() -> bool:
	return _open


func get_tutorial_id() -> String:
	if _definition == null:
		return ""
	return _definition.id


func show_tutorial(definition: TutorialDefinition, mark_seen_on_close: bool = true) -> void:
	if definition == null:
		return
	_definition = definition
	_mark_seen_on_close = mark_seen_on_close
	if _title != null:
		_title.text = definition.title
		_title.visible = not definition.title.is_empty()
	if _description != null:
		_description.text = definition.description
	if _demo != null:
		_demo.setup_demo(definition.demo_type)
	visible = true
	_open = true
	set_process_unhandled_input(true)


func close() -> void:
	if not _open:
		return
	var tutorial_id: String = get_tutorial_id()
	_open = false
	visible = false
	set_process_unhandled_input(false)
	if _demo != null:
		_demo.reset_demo()
	if _mark_seen_on_close and not tutorial_id.is_empty():
		var GameSettingsScript = preload("../settings/game_settings.gd")
		var settings = GameSettingsScript.get_settings()
		settings.mark_tutorial_seen(tutorial_id)
		settings.save()
	closed.emit(tutorial_id)


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	var esc_key: bool = (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and (event as InputEventKey).keycode == KEY_ESCAPE
	)
	if event.is_action_pressed("ui_cancel") or esc_key:
		close()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(GlobalColoursScript.BG_APP.r, GlobalColoursScript.BG_APP.g, GlobalColoursScript.BG_APP.b, 0.72)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	## Do not close on background click.
	_root.add_child(_dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = PANEL_SIZE
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = GlobalColoursScript.BG_PANEL_SECONDARY
	panel_style.border_color = GlobalColoursScript.BORDER
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	panel_style.content_margin_left = 18
	panel_style.content_margin_right = 18
	panel_style.content_margin_top = 16
	panel_style.content_margin_bottom = 18
	_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)

	var top := HBoxContainer.new()
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(top)

	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", GlobalColoursScript.TEXT_PRIMARY)
	_title.text = ""
	_title.visible = false
	top.add_child(_title)

	_close_button = Button.new()
	_close_button.text = "✕"
	_close_button.flat = true
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.custom_minimum_size = Vector2(36, 32)
	_close_button.add_theme_font_size_override("font_size", 20)
	_close_button.add_theme_color_override("font_color", GlobalColoursScript.TEXT_MUTED)
	_close_button.add_theme_color_override("font_hover_color", GlobalColoursScript.TEXT_PRIMARY)
	var close_normal := StyleBoxFlat.new()
	close_normal.bg_color = Color(1, 1, 1, 0.03)
	close_normal.border_color = Color(1, 1, 1, 0.08)
	close_normal.set_border_width_all(1)
	close_normal.set_corner_radius_all(4)
	var close_hover := StyleBoxFlat.new()
	close_hover.bg_color = Color(
		GlobalColoursScript.TIER_FILL[3].r,
		GlobalColoursScript.TIER_FILL[3].g,
		GlobalColoursScript.TIER_FILL[3].b,
		0.18,
	)
	close_hover.border_color = GlobalColoursScript.TIER_FILL[3]
	close_hover.set_border_width_all(1)
	close_hover.set_corner_radius_all(4)
	_close_button.add_theme_stylebox_override("normal", close_normal)
	_close_button.add_theme_stylebox_override("hover", close_hover)
	_close_button.add_theme_stylebox_override("pressed", close_hover)
	_close_button.pressed.connect(close)
	top.add_child(_close_button)

	var demo_frame := PanelContainer.new()
	demo_frame.custom_minimum_size = DEMO_SIZE
	demo_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var demo_style := StyleBoxFlat.new()
	demo_style.bg_color = GlobalColoursScript.BG_PANEL
	demo_style.border_color = GlobalColoursScript.BORDER_SUBTLE
	demo_style.set_border_width_all(1)
	demo_style.set_corner_radius_all(4)
	demo_frame.add_theme_stylebox_override("panel", demo_style)
	column.add_child(demo_frame)

	_demo = TutorialDemoControllerScript.new()
	_demo.name = "TutorialDemo"
	_demo.custom_minimum_size = DEMO_SIZE
	_demo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_demo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	demo_frame.add_child(_demo)

	_description = Label.new()
	_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_font_size_override("font_size", 18)
	_description.add_theme_color_override("font_color", GlobalColoursScript.TEXT_PRIMARY)
	_description.text = ""
	column.add_child(_description)
