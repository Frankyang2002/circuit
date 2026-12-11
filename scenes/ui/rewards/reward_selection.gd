extends CanvasLayer
class_name RewardSelection

const RewardType = preload("../../../scripts/progression/reward_type.gd")
const UpgradeRewardCatalog = preload("../../../scripts/ui/rewards/upgrade_reward_catalog.gd")

signal choice_selected(upgrade_id: String)

const OPENING_GUARD_SEC: float = 0.2
const DOUBLE_CLICK_SEC: float = 0.35
const SELECTED_MODULATE := Color(1.15, 1.2, 1.35, 1.0)
const NORMAL_MODULATE := Color(1, 1, 1, 1)

@onready var root: Control = $Root
@onready var dim_overlay: ColorRect = $Root/DimOverlay
@onready var title_label: Label = $Root/TitleLabel
@onready var instruction_label: Label = $Root/InstructionLabel
@onready var columns_row: HBoxContainer = $Root/ColumnsRow
@onready var column_panels: Array = [
	$Root/ColumnsRow/Column0,
	$Root/ColumnsRow/Column1,
	$Root/ColumnsRow/Column2,
]

var _current_entry = null
var _candidate_ids: Array[String] = []
var _registry = null
var _display_context = null
var _selected_index: int = -1
var _confirmed: bool = false
var _opened_at_msec: int = 0
var _last_click_index: int = -1
var _last_click_msec: int = 0
var _upgrades_hidden: bool = false
var _header_fade: TextureRect = null
var _toggle_button: Button = null


func _ready() -> void:
	visible = false
	add_to_group("ui_scale_root")
	var GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
	apply_ui_scale_factor(GameSettingsScript.get_settings().ui_scale)
	if root != null:
		root.mouse_filter = Control.MOUSE_FILTER_STOP
	if dim_overlay != null:
		dim_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_hide_upgrades_controls()
	for i in range(column_panels.size()):
		var panel: PanelContainer = column_panels[i] as PanelContainer
		if panel == null:
			continue
		panel.focus_mode = Control.FOCUS_ALL
		panel.gui_input.connect(_on_column_gui_input.bind(i))
	set_process_input(true)


func apply_ui_scale_factor(factor: float) -> void:
	if root != null:
		root.scale = Vector2(factor, factor)


func show_for_entry(entry, candidate_ids: Array, registry = null, display_context = null) -> void:
	_reset_selection_state()
	_current_entry = entry
	_registry = registry
	_display_context = display_context
	_candidate_ids.clear()
	for raw in candidate_ids:
		_candidate_ids.append(String(raw))

	if entry == null:
		hide_selection()
		return

	var type_name: String = RewardType.type_name(entry.reward_type)
	if title_label != null:
		title_label.text = "%s Reward" % type_name
	if instruction_label != null:
		instruction_label.text = "Click again to confirm."

	for i in range(column_panels.size()):
		_configure_column(i, registry)

	_upgrades_hidden = false
	_apply_hidden_mode()
	_update_selection_visuals()
	_opened_at_msec = Time.get_ticks_msec()
	show()


func hide_selection() -> void:
	_upgrades_hidden = false
	_reset_selection_state()
	_current_entry = null
	_candidate_ids.clear()
	_registry = null
	_display_context = null
	hide()


func get_selected_index() -> int:
	return _selected_index


func is_upgrades_hidden() -> bool:
	return _upgrades_hidden


func is_input_guard_active() -> bool:
	return _is_input_guard_active()


func _reset_selection_state() -> void:
	_selected_index = -1
	_confirmed = false
	_last_click_index = -1
	_last_click_msec = 0
	_update_selection_visuals()


func _input(event: InputEvent) -> void:
	if not visible or _confirmed:
		return
	if _is_input_guard_active():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (
			not _upgrades_hidden
			and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE)
			and _selected_index >= 0
		):
			_confirm_selection()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and _upgrades_hidden:
		# Root still captures clicks; swallow leftover mouse so placement cannot start.
		if not _is_event_on_toggle_button(event):
			get_viewport().set_input_as_handled()


func _configure_column(index: int, registry) -> void:
	if index >= column_panels.size():
		return
	var panel: PanelContainer = column_panels[index] as PanelContainer
	if panel == null:
		return
	var name_label: Label = panel.get_node_or_null("Margin/VBox/NameLabel") as Label
	var icon_rect: TextureRect = panel.get_node_or_null("Margin/VBox/Icon") as TextureRect
	var desc_label: Label = panel.get_node_or_null("Margin/VBox/DescLabel") as Label
	var currently_label: Label = _ensure_currently_label(panel)
	if index >= _candidate_ids.size():
		panel.visible = false
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.focus_mode = Control.FOCUS_NONE
		return
	panel.visible = true
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.focus_mode = Control.FOCUS_ALL
	var upgrade_id: String = _candidate_ids[index]
	var display_name: String = upgrade_id
	var description: String = ""
	var currently_line: String = ""
	var icon: Texture2D = null
	if registry != null:
		if registry.has_method("get_display"):
			var display: Dictionary = registry.get_display(upgrade_id, _display_context)
			display_name = String(display.get("display_name", upgrade_id))
			description = String(display.get("description", ""))
			currently_line = String(display.get("current_inventory_line", ""))
		if registry.has_method("get_definition"):
			var reward_type: int = -1
			if _current_entry != null:
				reward_type = int(_current_entry.reward_type)
			icon = UpgradeRewardCatalog.icon_for_upgrade(
				registry.get_definition(upgrade_id),
				reward_type,
			)
	if name_label != null:
		name_label.text = display_name
	if desc_label != null:
		desc_label.text = description
	if currently_label != null:
		currently_label.text = currently_line
		currently_label.visible = not currently_line.is_empty()
	if icon_rect != null:
		icon_rect.texture = icon
		icon_rect.visible = icon != null


func _ensure_currently_label(panel: PanelContainer) -> Label:
	var vbox: VBoxContainer = panel.get_node_or_null("Margin/VBox") as VBoxContainer
	if vbox == null:
		return null
	var existing: Label = vbox.get_node_or_null("CurrentlyLabel") as Label
	if existing != null:
		return existing
	var label := Label.new()
	label.name = "CurrentlyLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.58, 0.64, 0.74, 1.0))
	label.visible = false
	var desc_label: Node = vbox.get_node_or_null("DescLabel")
	if desc_label != null:
		vbox.add_child(label)
		vbox.move_child(label, desc_label.get_index() + 1)
	else:
		vbox.add_child(label)
	return label


func _on_column_gui_input(event: InputEvent, index: int) -> void:
	if not visible or _confirmed or _upgrades_hidden:
		return
	if _is_input_guard_active():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_on_card_pressed(index)


func _on_card_pressed(index: int) -> void:
	if _is_input_guard_active():
		return
	if index < 0 or index >= _candidate_ids.size():
		return
	var now_msec: int = Time.get_ticks_msec()
	if (
		_selected_index == index
		and _last_click_index == index
		and now_msec - _last_click_msec <= int(DOUBLE_CLICK_SEC * 1000.0)
	):
		_confirm_selection()
		return
	_last_click_index = index
	_last_click_msec = now_msec
	if _selected_index == index:
		_confirm_selection()
		return
	_selected_index = index
	_update_selection_visuals()


func _confirm_selection() -> void:
	if _confirmed or _selected_index < 0 or _selected_index >= _candidate_ids.size():
		return
	_confirmed = true
	var upgrade_id: String = _candidate_ids[_selected_index]
	choice_selected.emit(upgrade_id)


func _update_selection_visuals() -> void:
	for i in range(column_panels.size()):
		var panel: PanelContainer = column_panels[i] as PanelContainer
		if panel == null or not panel.visible:
			continue
		panel.modulate = SELECTED_MODULATE if i == _selected_index else NORMAL_MODULATE
		if i == _selected_index:
			panel.grab_focus()


func _is_input_guard_active() -> bool:
	return Time.get_ticks_msec() - _opened_at_msec < int(OPENING_GUARD_SEC * 1000.0)


func _ensure_hide_upgrades_controls() -> void:
	if root == null:
		return
	if _header_fade == null:
		_header_fade = TextureRect.new()
		_header_fade.name = "HeaderFade"
		_header_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_fade.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_header_fade.offset_left = 0.0
		_header_fade.offset_top = 0.0
		_header_fade.offset_right = 0.0
		_header_fade.offset_bottom = 150.0
		_header_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_header_fade.stretch_mode = TextureRect.STRETCH_SCALE
		_header_fade.texture = _make_header_fade_texture()
		_header_fade.visible = false
		root.add_child(_header_fade)
		root.move_child(_header_fade, 1 if dim_overlay != null else 0)
	if title_label != null:
		title_label.z_index = 1
	if instruction_label != null:
		instruction_label.z_index = 1
	if _toggle_button == null:
		_toggle_button = Button.new()
		_toggle_button.name = "HideUpgradesButton"
		_toggle_button.text = "Hide Upgrades"
		_toggle_button.focus_mode = Control.FOCUS_NONE
		_toggle_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_toggle_button.offset_left = -188.0
		_toggle_button.offset_top = 16.0
		_toggle_button.offset_right = -16.0
		_toggle_button.offset_bottom = 52.0
		_toggle_button.z_index = 2
		_toggle_button.pressed.connect(_on_hide_upgrades_pressed)
		root.add_child(_toggle_button)


func _make_header_fade_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.02, 0.03, 0.06, 0.9),
		Color(0.02, 0.03, 0.06, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 160
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	return texture


func _on_hide_upgrades_pressed() -> void:
	if not visible or _confirmed:
		return
	_upgrades_hidden = not _upgrades_hidden
	_apply_hidden_mode()


func _apply_hidden_mode() -> void:
	if columns_row != null:
		columns_row.visible = not _upgrades_hidden
	if dim_overlay != null:
		dim_overlay.visible = not _upgrades_hidden
	if _header_fade != null:
		_header_fade.visible = _upgrades_hidden
	if _toggle_button != null:
		_toggle_button.text = "Show Upgrades" if _upgrades_hidden else "Hide Upgrades"
	if not _upgrades_hidden:
		_update_selection_visuals()


func _is_event_on_toggle_button(event: InputEvent) -> bool:
	if _toggle_button == null or not event is InputEventMouse:
		return false
	var mouse_event := event as InputEventMouse
	return _toggle_button.get_global_rect().has_point(mouse_event.global_position)
