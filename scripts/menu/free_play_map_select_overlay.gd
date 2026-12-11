extends Control
class_name FreePlayMapSelectOverlay

signal map_selected(map_id: StringName)
signal closed

const MapCatalog = preload("../map/map_catalog.gd")
const MapPreviewScript = preload("map_preview.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
const _ACCENT := GlobalColoursScript.TIER_FILL[2]
const _ACCENT_DIM := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22)
const _PANEL_BG := Color(0.12, 0.11, 0.18, 0.98)
const _DIM := Color(0.04, 0.03, 0.08, 0.72)
const _CARD_BG := Color(0.16, 0.15, 0.22, 1.0)
const _CARD_MIN := Vector2(220, 210)
const _GRID_H_SEP := 14
const _GRID_V_SEP := 14

var selected_map_id: StringName = &""
var _entries: Array = []
var _cards: Array = []
var _card_by_id: Dictionary = {}
var _focus_index: int = 0
var _grid: GridContainer
var _scroll: ScrollContainer
var _title_label: Label
var _close_button: Button
var _panel: PanelContainer
var _best_provider: Callable = Callable()
var _unlock_provider: Callable = Callable()


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_unhandled_input(false)


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_unhandled_input(false)
	if _panel == null:
		_build_ui()


func configure_providers(best_provider: Callable, unlock_provider: Callable = Callable()) -> void:
	_best_provider = best_provider
	_unlock_provider = unlock_provider


func open(current_map_id: StringName, entries: Array = []) -> void:
	if _panel == null:
		_build_ui()
	selected_map_id = current_map_id
	_entries.clear()
	if entries.is_empty():
		_entries = MapCatalog.get_free_play_entries()
	else:
		for entry in entries:
			if entry != null:
				_entries.append(entry)
	_rebuild_grid()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_unhandled_input(true)
	_focus_selected_or_first()
	call_deferred("_grab_initial_focus")


func close(emit_closed: bool = true) -> void:
	if not visible:
		return
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_unhandled_input(false)
	if emit_closed:
		closed.emit()


func is_open() -> bool:
	return visible


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = _DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(1100, 720)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 22)
	_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)

	_title_label = _make_label("SELECT MAP", 30, _TEXT)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	_close_button = Button.new()
	_close_button.text = "CLOSE"
	_close_button.flat = true
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.add_theme_font_size_override("font_size", 20)
	_close_button.add_theme_color_override("font_color", _MUTED)
	_close_button.add_theme_color_override("font_hover_color", _TEXT)
	_close_button.pressed.connect(func() -> void: close(true))
	header.add_child(_close_button)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.name = "MapGrid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", _GRID_H_SEP)
	_grid.add_theme_constant_override("v_separation", _GRID_V_SEP)
	_scroll.add_child(_grid)


func _rebuild_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	_cards.clear()
	_card_by_id.clear()
	_grid.columns = _column_count()
	for i in range(_entries.size()):
		var entry = _entries[i]
		var card := _make_map_card(entry, i)
		_grid.add_child(card)
		_cards.append(card)
		_card_by_id[entry.map_id] = card


func _column_count() -> int:
	var width: float = size.x
	if width <= 1.0 and get_viewport() != null:
		width = get_viewport().get_visible_rect().size.x
	var usable: float = clampf(width * 0.72, 720.0, 1400.0)
	var columns: int = int(floor(usable / (_CARD_MIN.x + _GRID_H_SEP)))
	return clampi(columns, 3, 5)


func _make_map_card(entry, index: int) -> Button:
	var unlocked: bool = _is_unlocked(entry)
	var selected: bool = entry.map_id == selected_map_id
	var card := Button.new()
	card.focus_mode = Control.FOCUS_ALL if unlocked else Control.FOCUS_NONE
	card.toggle_mode = false
	card.custom_minimum_size = _CARD_MIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.disabled = not unlocked
	card.add_theme_stylebox_override("normal", _card_style(selected, false, not unlocked))
	card.add_theme_stylebox_override("hover", _card_style(selected, true, not unlocked))
	card.add_theme_stylebox_override("pressed", _card_style(true, true, not unlocked))
	card.add_theme_stylebox_override("disabled", _card_style(false, false, true))
	card.add_theme_stylebox_override("focus", _card_style(selected, true, not unlocked))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(0, 118)
	preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.clip_contents = true
	preview_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.add_theme_stylebox_override("panel", _inner_preview_style())
	column.add_child(preview_frame)

	var preview_margin := MarginContainer.new()
	preview_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_margin.add_theme_constant_override("margin_left", 8)
	preview_margin.add_theme_constant_override("margin_top", 8)
	preview_margin.add_theme_constant_override("margin_right", 8)
	preview_margin.add_theme_constant_override("margin_bottom", 8)
	preview_frame.add_child(preview_margin)

	var preview = MapPreviewScript.new()
	preview.custom_minimum_size = Vector2.ZERO
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.draw_border = false
	preview.padding = 4.0
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.configure(entry.map_definition, entry.preview_entities)
	preview_margin.add_child(preview)

	var name_label := _make_label(entry.get_display_name().to_upper(), 18, _TEXT if unlocked else _MUTED)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(name_label)

	var best_text: String
	if unlocked:
		var best: int = _best_score(entry.map_id)
		best_text = "Best: %s" % (_format_score(best) if best > 0 else "—")
	else:
		best_text = entry.lock_hint()
	var best_label := _make_label(best_text, 15, _MUTED)
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(best_label)

	if unlocked:
		card.pressed.connect(_on_card_pressed.bind(entry.map_id))
	card.focus_entered.connect(func() -> void:
		_focus_index = index
	)
	return card


func _on_card_pressed(map_id: StringName) -> void:
	selected_map_id = map_id
	map_selected.emit(map_id)
	close(true)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close(true)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close(true)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_accept"):
		_activate_focused()
		get_viewport().set_input_as_handled()
		return
	var columns: int = maxi(_grid.columns, 1)
	if event.is_action_pressed("ui_left"):
		_move_focus(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_move_focus(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up"):
		_move_focus(-columns)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		_move_focus(columns)
		get_viewport().set_input_as_handled()


func _move_focus(delta: int) -> void:
	if _cards.is_empty():
		return
	var next: int = clampi(_focus_index + delta, 0, _cards.size() - 1)
	var guard: int = 0
	while guard < _cards.size() and _cards[next].disabled:
		next = clampi(next + (1 if delta >= 0 else -1), 0, _cards.size() - 1)
		guard += 1
	_focus_index = next
	_cards[_focus_index].grab_focus()


func _activate_focused() -> void:
	if _focus_index < 0 or _focus_index >= _entries.size():
		return
	var entry = _entries[_focus_index]
	if not _is_unlocked(entry):
		return
	_on_card_pressed(entry.map_id)


func _focus_selected_or_first() -> void:
	_focus_index = 0
	for i in range(_entries.size()):
		if _entries[i].map_id == selected_map_id:
			_focus_index = i
			return


func _grab_initial_focus() -> void:
	if _focus_index >= 0 and _focus_index < _cards.size():
		if not _cards[_focus_index].disabled:
			_cards[_focus_index].grab_focus()
			return
	for card in _cards:
		if not card.disabled:
			card.grab_focus()
			return
	if _close_button != null:
		_close_button.grab_focus()


func _is_unlocked(entry) -> bool:
	if _unlock_provider.is_valid():
		return bool(_unlock_provider.call(entry))
	return MapCatalog.is_entry_unlocked(entry, _scene_manager())


func _best_score(map_id: StringName) -> int:
	if _best_provider.is_valid():
		return int(_best_provider.call(map_id))
	var scene_manager = _scene_manager()
	if scene_manager != null and scene_manager.has_method("get_free_play_best_score"):
		return int(scene_manager.get_free_play_best_score(map_id))
	return 0


func _scene_manager() -> Object:
	var tree := get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("/root/SceneManager")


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


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = _PANEL_BG
	style.border_color = _ACCENT
	style.set_border_width_all(1)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	return style


func _card_style(selected: bool, hover: bool, locked: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if locked:
		style.bg_color = Color(0.11, 0.10, 0.15, 0.9)
		style.border_color = Color(0.28, 0.29, 0.36, 0.7)
		style.set_border_width_all(1)
	elif selected:
		style.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.28 if hover else 0.20)
		style.border_color = _ACCENT
		style.set_border_width_all(2)
	else:
		style.bg_color = Color(_CARD_BG.r, _CARD_BG.g, _CARD_BG.b, 1.0 if not hover else 0.92)
		style.border_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.55 if hover else 0.28)
		style.set_border_width_all(1)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style


func _inner_preview_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.09, 0.14, 1.0)
	style.set_border_width_all(0)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	return style
