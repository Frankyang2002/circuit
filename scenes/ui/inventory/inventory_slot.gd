extends PanelContainer
class_name InventorySlot

signal slot_pressed(slot_id: String)
signal slot_drag_started(slot_id: String)
signal slot_drag_ended(slot_id: String, global_position: Vector2)

@onready var icon_rect: TextureRect = $Margin/VBox/Icon
@onready var count_label: Label = $Margin/VBox/CountLabel

var slot_id: String = ""
var slot_description: String = ""
var is_building_slot: bool = false
var _dragging: bool = false


func configure(data: Dictionary) -> void:
	slot_id = String(data.get("slot_id", ""))
	slot_description = String(data.get("description", ""))
	is_building_slot = bool(data.get("is_building", false))
	if icon_rect != null:
		var icon: Texture2D = data.get("icon")
		icon_rect.texture = icon
		icon_rect.visible = icon != null
	if count_label != null:
		count_label.text = str(int(data.get("count", 0)))
	tooltip_text = slot_description


func set_selected(selected: bool) -> void:
	if selected:
		modulate = Color(1.15, 1.15, 1.0, 1.0)
	else:
		modulate = Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = is_building_slot
			slot_pressed.emit(slot_id)
			if is_building_slot:
				slot_drag_started.emit(slot_id)
		elif _dragging:
			_dragging = false
			slot_drag_ended.emit(slot_id, get_global_mouse_position())
