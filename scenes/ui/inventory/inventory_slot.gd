extends Control
class_name InventorySlot

const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

signal slot_pressed(slot_id: String)
signal slot_drag_started(slot_id: String, slot: InventorySlot)
signal slot_drag_moved(slot_id: String, global_position: Vector2)
signal slot_drag_ended(slot_id: String, global_position: Vector2)

@onready var background: Panel = $Background
@onready var icon_rect: TextureRect = $Icon
@onready var count_label: Label = $CountBadge/CountLabel
@onready var count_badge: PanelContainer = $CountBadge
@onready var hotkey_label: Label = $HotkeyBadge/HotkeyLabel
@onready var hotkey_badge: PanelContainer = $HotkeyBadge

var slot_id: String = ""
var slot_description: String = ""
var is_building_slot: bool = false
var is_draggable: bool = false
var _dragging: bool = false
var _drag_started: bool = false
var _press_global_pos: Vector2 = Vector2.ZERO
var _selected: bool = false
var _hovered: bool = false

const DRAG_THRESHOLD_PX := 8.0
const ICON_SIZE := Vector2(40, 40)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_ensure_nodes()
	_style_badges()
	_apply_slot_style()


func configure(data: Dictionary) -> void:
	slot_id = String(data.get("slot_id", ""))
	slot_description = String(data.get("description", ""))
	is_building_slot = bool(data.get("is_building", false))
	is_draggable = bool(data.get("is_draggable", is_building_slot))
	_ensure_nodes()
	var icon: Texture2D = data.get("icon") as Texture2D
	if icon == null and not slot_id.is_empty():
		var InventoryCatalog = preload("res://scripts/ui/inventory/inventory_catalog.gd")
		icon = InventoryCatalog.icon_for_slot(slot_id)
	if icon_rect != null:
		icon_rect.texture = icon
		icon_rect.visible = icon != null
		icon_rect.custom_minimum_size = ICON_SIZE
		icon_rect.size = ICON_SIZE
		icon_rect.modulate = Color.WHITE
		icon_rect.self_modulate = Color.WHITE
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.z_index = 2
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count: int = int(data.get("count", 0))
	if count_label != null:
		count_label.text = str(count)
		count_label.add_theme_color_override("font_color", GlobalColoursScript.TEXT_PRIMARY)
	if count_badge != null:
		count_badge.visible = true
		count_badge.z_index = 3
	var hotkey: String = String(data.get("hotkey", ""))
	if hotkey_label != null:
		hotkey_label.text = hotkey
		hotkey_label.add_theme_color_override("font_color", GlobalColoursScript.TEXT_SECONDARY)
	if hotkey_badge != null:
		hotkey_badge.visible = not hotkey.is_empty()
		hotkey_badge.z_index = 3
	tooltip_text = slot_description
	_apply_slot_style()


func set_selected(selected: bool) -> void:
	_selected = selected
	modulate = Color.WHITE
	_apply_slot_style()


func restore_after_cancelled_drag() -> void:
	modulate = Color.WHITE
	_apply_slot_style()


func _ensure_nodes() -> void:
	if background == null or not is_instance_valid(background):
		background = get_node_or_null("Background") as Panel
	if icon_rect == null or not is_instance_valid(icon_rect):
		icon_rect = get_node_or_null("Icon") as TextureRect
	if count_badge == null or not is_instance_valid(count_badge):
		count_badge = get_node_or_null("CountBadge") as PanelContainer
	if count_label == null or not is_instance_valid(count_label):
		count_label = get_node_or_null("CountBadge/CountLabel") as Label
	if hotkey_badge == null or not is_instance_valid(hotkey_badge):
		hotkey_badge = get_node_or_null("HotkeyBadge") as PanelContainer
	if hotkey_label == null or not is_instance_valid(hotkey_label):
		hotkey_label = get_node_or_null("HotkeyBadge/HotkeyLabel") as Label


func _on_mouse_entered() -> void:
	_hovered = true
	_apply_slot_style()


func _on_mouse_exited() -> void:
	_hovered = false
	_apply_slot_style()


func _style_badges() -> void:
	if count_badge != null:
		var count_style := StyleBoxFlat.new()
		count_style.bg_color = Color(13.0 / 255.0, 20.0 / 255.0, 31.0 / 255.0, 0.92)
		count_style.border_color = GlobalColoursScript.SLOT_BADGE_BORDER
		count_style.set_border_width_all(1)
		count_style.set_corner_radius_all(5)
		count_style.content_margin_left = 4
		count_style.content_margin_right = 4
		count_style.content_margin_top = 1
		count_style.content_margin_bottom = 1
		count_badge.add_theme_stylebox_override("panel", count_style)
	if hotkey_badge != null:
		var hotkey_style := StyleBoxFlat.new()
		hotkey_style.bg_color = Color(11.0 / 255.0, 17.0 / 255.0, 27.0 / 255.0, 0.65)
		hotkey_style.border_color = Color(120.0 / 255.0, 140.0 / 255.0, 160.0 / 255.0, 0.2)
		hotkey_style.set_border_width_all(1)
		hotkey_style.set_corner_radius_all(4)
		hotkey_style.content_margin_left = 3
		hotkey_style.content_margin_right = 3
		hotkey_style.content_margin_top = 0
		hotkey_style.content_margin_bottom = 0
		hotkey_badge.add_theme_stylebox_override("panel", hotkey_style)


func _apply_slot_style() -> void:
	if background == null:
		return
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(9)
	## Background only — never drawn over the icon sibling.
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	if _selected:
		style.bg_color = GlobalColoursScript.SLOT_BG_SELECTED
		style.border_color = GlobalColoursScript.ACCENT_GREEN
		style.set_border_width_all(1)
		style.shadow_color = Color(GlobalColoursScript.ACCENT_GREEN.r, GlobalColoursScript.ACCENT_GREEN.g, GlobalColoursScript.ACCENT_GREEN.b, 0.10)
		style.shadow_size = 4
	elif _hovered:
		style.bg_color = GlobalColoursScript.SLOT_BG_HOVER
		style.border_color = GlobalColoursScript.SLOT_BORDER_HOVER
		style.set_border_width_all(1)
	else:
		style.bg_color = GlobalColoursScript.SLOT_BG
		style.border_color = GlobalColoursScript.SLOT_BORDER
		style.set_border_width_all(1)
		style.shadow_color = Color(0, 0, 0, 0.22)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 2)
	background.add_theme_stylebox_override("panel", style)
	background.z_index = 0
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_rect != null:
		icon_rect.z_index = 2
	if hotkey_badge != null:
		hotkey_badge.z_index = 3
	if count_badge != null:
		count_badge.z_index = 3


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = is_draggable
			_drag_started = false
			_press_global_pos = event.global_position
			slot_pressed.emit(slot_id)
			get_viewport().set_input_as_handled()
		elif _dragging:
			if _drag_started:
				slot_drag_ended.emit(slot_id, event.global_position)
			_dragging = false
			_drag_started = false
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		if not _drag_started:
			if event.global_position.distance_to(_press_global_pos) < DRAG_THRESHOLD_PX:
				return
			_drag_started = true
			slot_drag_started.emit(slot_id, self)
		slot_drag_moved.emit(slot_id, event.global_position)
