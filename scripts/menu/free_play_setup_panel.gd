extends Control
class_name FreePlaySetupPanel

signal back_requested
signal start_requested(settings: FreePlaySettings)

const FreePlaySettingsScript = preload("../run/free_play_settings.gd")
const FreePlayMapPreviewScript = preload("free_play_map_preview.gd")
const FreePlayMapSelectOverlayScript = preload("free_play_map_select_overlay.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const RunModifierScript = preload("../run/run_modifier.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
const _ACCENT := GlobalColoursScript.TIER_FILL[2]
const _ACCENT_DIM := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22)
const _DISABLED := Color(0.38, 0.39, 0.46, 0.85)
const _ROW_FOCUS := Color(1.0, 1.0, 1.0, 0.06)
const _LABEL_WIDTH := 100.0
const _VALUE_MIN_WIDTH := 108.0
const _OPTION_ROW_PAD_H := 16
const _OPTION_ROW_PAD_V := 6
const _POWER_ABOVE_START := 96.0

var settings: FreePlaySettings = FreePlaySettingsScript.standard_defaults()
var _catalog_entries: Array = []
var _map_index: int = 0
var _value_labels: Dictionary = {}
var _option_rows: Dictionary = {}
var _preset_buttons: Dictionary = {}
var _custom_preset_chip: Button
var _modifier_buttons: Dictionary = {}
var _map_name_label: Label
var _best_label: Label
var _preview = null
var _select_map_button: Button
var _map_select_overlay = null
var _start_button: Button
var _power_anchor: Control
var _start_area: VBoxContainer
var _back_button: Button
var _focused_row_key: String = "demand"
var _starting: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reload_map_pool()
	_sync_map_index_from_settings()
	_build_ui()
	_refresh_all()


func _reload_map_pool() -> void:
	_catalog_entries = MapCatalog.get_free_play_entries()


func is_map_select_open() -> bool:
	return _map_select_overlay != null and _map_select_overlay.is_open()


func handle_back_input() -> bool:
	if is_map_select_open():
		_map_select_overlay.close(true)
		return true
	return false


func reset_to_defaults() -> void:
	settings = FreePlaySettingsScript.standard_defaults()
	_reload_map_pool()
	_sync_map_index_from_settings()
	_focused_row_key = "demand"
	_set_starting(false)
	if is_map_select_open():
		_map_select_overlay.close(false)
	_refresh_all()


func is_starting() -> bool:
	return _starting


func get_start_anchor_global() -> Vector2:
	return get_power_anchor_global()


func get_power_anchor_global() -> Vector2:
	if _power_anchor != null:
		return _power_anchor.get_global_rect().get_center()
	if _start_button != null:
		var rect := _start_button.get_global_rect()
		return Vector2(rect.get_center().x, rect.position.y - _POWER_ABOVE_START)
	return global_position + size * Vector2(0.5, 0.88)


func get_power_drop_target_global() -> Vector2:
	if _start_button != null:
		return _start_button.get_global_rect().get_center()
	return get_power_anchor_global()


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	var margin := MarginContainer.new()
	margin.name = "Root"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	column.add_child(_make_label("FREE PLAY", 38, _TEXT))

	var map_block := VBoxContainer.new()
	map_block.add_theme_constant_override("separation", 10)
	column.add_child(map_block)

	var map_nav := HBoxContainer.new()
	map_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	map_nav.add_theme_constant_override("separation", 14)
	map_block.add_child(map_nav)

	map_nav.add_child(_make_arrow_button("<", _on_prev_map))

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(720, 360)
	preview_frame.clip_contents = true
	preview_frame.add_theme_stylebox_override("panel", _card_style(_ACCENT_DIM, _ACCENT, 1.0))
	map_nav.add_child(preview_frame)

	var preview_margin := MarginContainer.new()
	preview_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_margin.add_theme_constant_override("margin_left", 12)
	preview_margin.add_theme_constant_override("margin_top", 12)
	preview_margin.add_theme_constant_override("margin_right", 12)
	preview_margin.add_theme_constant_override("margin_bottom", 12)
	preview_frame.add_child(preview_margin)

	_preview = FreePlayMapPreviewScript.new()
	_preview.custom_minimum_size = Vector2.ZERO
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.draw_border = false
	_preview.padding = 6.0
	preview_margin.add_child(_preview)

	map_nav.add_child(_make_arrow_button(">", _on_next_map))

	var map_meta := VBoxContainer.new()
	map_meta.add_theme_constant_override("separation", 4)
	map_block.add_child(map_meta)

	_map_name_label = _make_label("Map: —", 24, _TEXT)
	map_meta.add_child(_map_name_label)
	_best_label = _make_label("Best: —", 18, _MUTED)
	map_meta.add_child(_best_label)

	var select_row := HBoxContainer.new()
	select_row.alignment = BoxContainer.ALIGNMENT_CENTER
	map_block.add_child(select_row)
	_select_map_button = _make_select_map_button()
	select_row.add_child(_select_map_button)

	var settings_block := VBoxContainer.new()
	settings_block.add_theme_constant_override("separation", 6)
	column.add_child(settings_block)

	settings_block.add_child(_make_section_label("SETTINGS"))

	var settings_rows := VBoxContainer.new()
	settings_rows.add_theme_constant_override("separation", 4)
	settings_block.add_child(settings_rows)

	var settings_row_top := HBoxContainer.new()
	settings_row_top.add_theme_constant_override("separation", 16)
	settings_row_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_rows.add_child(settings_row_top)
	settings_row_top.add_child(_make_option_row("Demand", "demand", _on_prev_demand, _on_next_demand))
	settings_row_top.add_child(_make_option_row("Resources", "resources", _on_prev_resource, _on_next_resource))

	var settings_row_bottom := HBoxContainer.new()
	settings_row_bottom.add_theme_constant_override("separation", 16)
	settings_row_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_rows.add_child(settings_row_bottom)
	settings_row_bottom.add_child(_make_option_row("Lives", "lives", _on_prev_lives, _on_next_lives))
	settings_row_bottom.add_child(_make_option_row("Grid", "grid", _on_prev_grid, _on_next_grid))

	var secondary_block := HBoxContainer.new()
	secondary_block.add_theme_constant_override("separation", 16)
	secondary_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(secondary_block)

	var preset_col := VBoxContainer.new()
	preset_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_col.add_theme_constant_override("separation", 6)
	secondary_block.add_child(preset_col)
	preset_col.add_child(_make_section_label("PRESET"))

	var preset_rows := VBoxContainer.new()
	preset_rows.add_theme_constant_override("separation", 6)
	preset_col.add_child(preset_rows)

	var preset_row_top := HBoxContainer.new()
	preset_row_top.add_theme_constant_override("separation", 8)
	preset_row_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_rows.add_child(preset_row_top)
	for preset_id in [
		FreePlaySettingsScript.QuickPreset.STANDARD,
		FreePlaySettingsScript.QuickPreset.RELAXED,
	]:
		var chip := _make_chip_button(FreePlaySettingsScript.quick_preset_label(preset_id))
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.pressed.connect(_on_preset_pressed.bind(preset_id))
		preset_row_top.add_child(chip)
		_preset_buttons[preset_id] = chip

	var preset_row_bottom := HBoxContainer.new()
	preset_row_bottom.add_theme_constant_override("separation", 8)
	preset_row_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_rows.add_child(preset_row_bottom)
	var chaos_chip := _make_chip_button(
		FreePlaySettingsScript.quick_preset_label(FreePlaySettingsScript.QuickPreset.CHAOS),
	)
	chaos_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chaos_chip.pressed.connect(_on_preset_pressed.bind(FreePlaySettingsScript.QuickPreset.CHAOS))
	preset_row_bottom.add_child(chaos_chip)
	_preset_buttons[FreePlaySettingsScript.QuickPreset.CHAOS] = chaos_chip
	_custom_preset_chip = _make_chip_button("Custom", true)
	_custom_preset_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_preset_chip.disabled = true
	_custom_preset_chip.focus_mode = Control.FOCUS_NONE
	preset_row_bottom.add_child(_custom_preset_chip)

	var modifiers_col := VBoxContainer.new()
	modifiers_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifiers_col.add_theme_constant_override("separation", 6)
	secondary_block.add_child(modifiers_col)
	modifiers_col.add_child(_make_section_label("MODIFIERS"))

	var modifier_rows := VBoxContainer.new()
	modifier_rows.add_theme_constant_override("separation", 6)
	modifiers_col.add_child(modifier_rows)

	var modifier_types: Array[int] = RunModifierScript.all_types()
	var modifier_row_top := HBoxContainer.new()
	modifier_row_top.add_theme_constant_override("separation", 8)
	modifier_row_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifier_rows.add_child(modifier_row_top)
	for modifier_type in modifier_types.slice(0, 2):
		var chip := _make_chip_button("%s — Soon" % RunModifierScript.display_name(modifier_type), true)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.disabled = true
		modifier_row_top.add_child(chip)
		_modifier_buttons[modifier_type] = chip

	var modifier_row_bottom := HBoxContainer.new()
	modifier_row_bottom.add_theme_constant_override("separation", 8)
	modifier_row_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifier_rows.add_child(modifier_row_bottom)
	if modifier_types.size() > 2:
		var last_chip := _make_chip_button(
			"%s — Soon" % RunModifierScript.display_name(modifier_types[2]),
			true,
		)
		last_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		last_chip.disabled = true
		modifier_row_bottom.add_child(last_chip)
		_modifier_buttons[modifier_types[2]] = last_chip
	var modifier_spacer := Control.new()
	modifier_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifier_row_bottom.add_child(modifier_spacer)

	## Keep Start/actions packed under settings, with room above Start for the power token.
	var actions_gap := Control.new()
	actions_gap.custom_minimum_size = Vector2(0, 8)
	column.add_child(actions_gap)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 0)
	column.add_child(actions)

	var action_spacer := Control.new()
	action_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(action_spacer)

	_start_area = VBoxContainer.new()
	_start_area.alignment = BoxContainer.ALIGNMENT_CENTER
	_start_area.add_theme_constant_override("separation", 24)
	actions.add_child(_start_area)

	_power_anchor = Control.new()
	_power_anchor.name = "PowerAnchor"
	_power_anchor.custom_minimum_size = Vector2(32, 64)
	_power_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_area.add_child(_power_anchor)

	_start_button = _make_start_button()
	_start_area.add_child(_start_button)

	var action_spacer_b := Control.new()
	action_spacer_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(action_spacer_b)

	_back_button = _make_text_button("BACK >", 22, _MUTED)
	_back_button.pressed.connect(func() -> void:
		if not _starting:
			back_requested.emit()
	)
	actions.add_child(_back_button)

	_map_select_overlay = FreePlayMapSelectOverlayScript.new()
	_map_select_overlay.name = "MapSelectOverlay"
	_map_select_overlay.configure_providers(
		Callable(self, "_provider_best_score"),
		Callable(self, "_provider_is_unlocked"),
	)
	_map_select_overlay.map_selected.connect(_on_overlay_map_selected)
	_map_select_overlay.closed.connect(_on_overlay_closed)
	add_child(_map_select_overlay)


func _provider_best_score(map_id: StringName) -> int:
	var scene_manager = _scene_manager()
	if scene_manager != null:
		return int(scene_manager.get_free_play_best_score(map_id))
	return 0


func _provider_is_unlocked(entry) -> bool:
	return MapCatalog.is_entry_unlocked(entry, _scene_manager())


func _make_section_label(text: String) -> Label:
	return _make_label(text, 17, _MUTED)


func _make_option_row(
	label_text: String,
	key: String,
	prev_callable: Callable,
	next_callable: Callable,
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, 48)
	panel.add_theme_stylebox_override("panel", _card_style(_ROW_FOCUS, Color(1, 1, 1, 0.0), 0.0))

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", _OPTION_ROW_PAD_H)
	margin.add_theme_constant_override("margin_right", _OPTION_ROW_PAD_H)
	margin.add_theme_constant_override("margin_top", _OPTION_ROW_PAD_V)
	margin.add_theme_constant_override("margin_bottom", _OPTION_ROW_PAD_V)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var label := _make_label(label_text.to_upper(), 18, _MUTED)
	label.custom_minimum_size = Vector2(_LABEL_WIDTH, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)

	row.add_child(_make_arrow_button("<", prev_callable))

	var value_panel := PanelContainer.new()
	value_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	value_panel.custom_minimum_size = Vector2(_VALUE_MIN_WIDTH, 0)
	var value_style := _card_style(_ACCENT_DIM, _ACCENT, 1.0)
	value_style.content_margin_left = 12
	value_style.content_margin_right = 12
	value_style.content_margin_top = 4
	value_style.content_margin_bottom = 4
	value_panel.add_theme_stylebox_override("panel", value_style)
	row.add_child(value_panel)

	var value_label := _make_label("—", 22, _TEXT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	value_panel.add_child(value_label)

	row.add_child(_make_arrow_button(">", next_callable))

	_value_labels[key] = value_label
	_option_rows[key] = panel
	panel.gui_input.connect(_on_row_gui_input.bind(key))
	return panel


func _on_row_gui_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_focused_row_key = key
		_refresh_row_highlights()


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _make_text_button(text: String, font_size: int, colour: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", colour)
	button.add_theme_color_override("font_hover_color", _TEXT)
	button.add_theme_stylebox_override(
		"normal",
		_card_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1.0),
	)
	button.add_theme_stylebox_override(
		"hover",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.18), _ACCENT, 1.5),
	)
	button.add_theme_stylebox_override(
		"pressed",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.26), _ACCENT, 1.5),
	)
	return button


func _make_arrow_button(text: String, callback: Callable) -> Button:
	var button := _make_text_button(text, 24, _ACCENT)
	button.custom_minimum_size = Vector2(40, 40)
	button.pressed.connect(callback)
	return button


func _make_select_map_button() -> Button:
	var button := Button.new()
	button.text = "SELECT MAP"
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(180, 40)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", _TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	var normal := _card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.12), _ACCENT, 1.0)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.24)
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.34)
	button.add_theme_stylebox_override("pressed", pressed)
	button.pressed.connect(_on_select_map_pressed)
	return button


func _make_chip_button(text: String, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	button.toggle_mode = not disabled
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _chip_style(false, disabled))
	button.add_theme_stylebox_override("hover", _chip_style(true, disabled))
	button.add_theme_stylebox_override("pressed", _chip_style(true, disabled))
	button.add_theme_stylebox_override("disabled", _chip_style(false, true))
	button.add_theme_color_override("font_color", _TEXT if not disabled else _DISABLED)
	button.add_theme_color_override("font_disabled_color", _DISABLED)
	return button


func _make_start_button() -> Button:
	var button := Button.new()
	button.name = "StartButton"
	button.text = "START   △"
	button.custom_minimum_size = Vector2(260, 58)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_color_override("font_color", _TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	var normal := _card_style(_ACCENT_DIM, _ACCENT, 2.0)
	normal.corner_radius_top_left = 6
	normal.corner_radius_top_right = 6
	normal.corner_radius_bottom_left = 6
	normal.corner_radius_bottom_right = 6
	normal.content_margin_left = 24
	normal.content_margin_right = 24
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.34)
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.48)
	button.add_theme_stylebox_override("pressed", pressed)
	button.pressed.connect(_on_start_pressed)
	return button


func _card_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(border_width))
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style


func _chip_style(hover: bool, disabled: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if disabled:
		style.bg_color = Color(0.12, 0.11, 0.16, 0.65)
		style.border_color = Color(0.28, 0.29, 0.36, 0.55)
	else:
		style.bg_color = _ACCENT_DIM if not hover else Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.32)
		style.border_color = _ACCENT if not hover else Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.85)
	style.set_border_width_all(1)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _sync_map_index_from_settings() -> void:
	_map_index = 0
	for i in range(_catalog_entries.size()):
		if _catalog_entries[i].map_id == settings.map_id:
			_map_index = i
			return


func _current_map_config():
	return MapCatalog.config_from_entry(_current_catalog_entry())


func _refresh_all() -> void:
	var map_config = _current_map_config()
	var entry = _current_catalog_entry()
	if map_config != null:
		settings.map_id = map_config.map_id
		if _map_name_label != null:
			_map_name_label.text = "Map: %s" % map_config.get_display_name()
		if _preview != null and map_config.map_definition != null:
			var preview_entities: Array = []
			if entry != null:
				preview_entities = entry.preview_entities
			_preview.configure(map_config.map_definition, preview_entities)
	var best: int = 0
	var scene_manager = _scene_manager()
	if scene_manager != null and map_config != null:
		best = scene_manager.get_free_play_best_score(map_config.map_id)
	if _best_label != null:
		_best_label.text = "Best: %s" % (_format_score(best) if best > 0 else "—")
	if _value_labels.has("demand"):
		_value_labels["demand"].text = FreePlaySettingsScript.demand_label(settings.demand_preset)
	if _value_labels.has("resources"):
		_value_labels["resources"].text = FreePlaySettingsScript.resource_label(settings.resource_preset)
	if _value_labels.has("lives"):
		_value_labels["lives"].text = FreePlaySettingsScript.lives_label(settings.lives_mode)
	if _value_labels.has("grid"):
		_value_labels["grid"].text = FreePlaySettingsScript.grid_label(settings.grid_mode)
	_refresh_preset_chips()
	_refresh_row_highlights()


func _scene_manager() -> Object:
	var tree := get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("/root/SceneManager")


func _current_catalog_entry():
	if _catalog_entries.is_empty():
		return null
	if _map_index < 0 or _map_index >= _catalog_entries.size():
		return null
	return _catalog_entries[_map_index]


func _refresh_preset_chips() -> void:
	var active_preset: int = settings.detect_quick_preset()
	var is_custom: bool = active_preset == FreePlaySettingsScript.QuickPreset.CUSTOM
	for preset_id in _preset_buttons.keys():
		var button: Button = _preset_buttons[preset_id]
		var selected: bool = not is_custom and preset_id == active_preset
		button.button_pressed = selected
		button.add_theme_stylebox_override("normal", _chip_style(false, false))
		if selected:
			button.add_theme_stylebox_override("normal", _chip_style(true, false))
	if _custom_preset_chip != null:
		_custom_preset_chip.button_pressed = is_custom
		_custom_preset_chip.add_theme_stylebox_override(
			"disabled",
			_chip_style(is_custom, not is_custom),
		)


func _refresh_row_highlights() -> void:
	for key in _option_rows.keys():
		var panel: PanelContainer = _option_rows[key]
		var focused: bool = key == _focused_row_key
		panel.add_theme_stylebox_override(
			"panel",
			_card_style(
				Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.14 if focused else 0.04),
				_ACCENT if focused else Color(1, 1, 1, 0.0),
				1.0 if focused else 0.0,
			),
		)


func _format_score(score: int) -> String:
	var text := str(score)
	if text.length() <= 3:
		return text
	var parts: PackedStringArray = []
	while text.length() > 3:
		parts.insert(0, text.substr(text.length() - 3, 3))
		text = text.substr(0, text.length() - 3)
	if not text.is_empty():
		parts.insert(0, text)
	return ",".join(parts)


func _on_prev_map() -> void:
	if _starting or is_map_select_open() or _catalog_entries.is_empty():
		return
	_map_index = posmod(_map_index - 1, _catalog_entries.size())
	_refresh_all()


func _on_next_map() -> void:
	if _starting or is_map_select_open() or _catalog_entries.is_empty():
		return
	_map_index = posmod(_map_index + 1, _catalog_entries.size())
	_refresh_all()


func _on_select_map_pressed() -> void:
	if _starting or is_map_select_open():
		return
	if _map_select_overlay == null:
		return
	_set_setup_interactable(false)
	_map_select_overlay.open(settings.map_id, _catalog_entries)


func _on_overlay_map_selected(map_id: StringName) -> void:
	_select_map_id(map_id)
	_set_setup_interactable(true)


func _on_overlay_closed() -> void:
	_set_setup_interactable(true)


func _select_map_id(map_id: StringName) -> void:
	for i in range(_catalog_entries.size()):
		if _catalog_entries[i].map_id == map_id:
			_map_index = i
			settings.map_id = map_id
			_refresh_all()
			return


func _set_setup_interactable(enabled: bool) -> void:
	if _starting:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	if _select_map_button != null:
		_select_map_button.disabled = not enabled
	if _start_button != null:
		_start_button.disabled = not enabled
	if _back_button != null:
		_back_button.disabled = not enabled
	for button in _preset_buttons.values():
		if button is Button:
			button.disabled = not enabled
	for panel in _option_rows.values():
		if panel is PanelContainer:
			panel.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE


func _on_prev_demand() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "demand"
	settings.cycle_demand(-1)
	_refresh_all()


func _on_next_demand() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "demand"
	settings.cycle_demand(1)
	_refresh_all()


func _on_prev_resource() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "resources"
	settings.cycle_resource(-1)
	_refresh_all()


func _on_next_resource() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "resources"
	settings.cycle_resource(1)
	_refresh_all()


func _on_next_lives() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "lives"
	settings.cycle_lives(1)
	_refresh_all()


func _on_prev_lives() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "lives"
	settings.cycle_lives(-1)
	_refresh_all()


func _on_prev_grid() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "grid"
	settings.cycle_grid(-1)
	_refresh_all()


func _on_next_grid() -> void:
	if _starting or is_map_select_open():
		return
	_focused_row_key = "grid"
	settings.cycle_grid(1)
	_refresh_all()


func _on_preset_pressed(preset_id: int) -> void:
	if _starting or is_map_select_open():
		return
	settings.apply_quick_preset(preset_id)
	_refresh_all()


func _on_start_pressed() -> void:
	if _starting or is_map_select_open():
		return
	_set_starting(true)
	start_requested.emit(settings.duplicate_settings())


func _set_starting(starting: bool) -> void:
	_starting = starting
	if _start_button != null:
		_start_button.disabled = starting
	if _back_button != null:
		_back_button.disabled = starting
	for button in _preset_buttons.values():
		if button is Button:
			button.disabled = starting
	for button in _option_rows.values():
		if button is PanelContainer:
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE if starting else Control.MOUSE_FILTER_STOP
	mouse_filter = Control.MOUSE_FILTER_IGNORE if starting else Control.MOUSE_FILTER_STOP
