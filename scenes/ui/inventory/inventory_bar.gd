extends CanvasLayer
class_name InventoryBar

const InventorySlotScene = preload("res://scenes/ui/inventory/inventory_slot.tscn")
const InventoryCatalog = preload("res://scripts/ui/inventory/inventory_catalog.gd")

@onready var slots_row: HBoxContainer = $Root/BottomPanel/Margin/Content/SlotsRow
@onready var title_label: Label = $Root/BottomPanel/Margin/Content/TitleLabel
@onready var tooltip_panel: PanelContainer = $Root/TooltipPanel
@onready var tooltip_label: Label = $Root/TooltipPanel/Margin/TooltipLabel
@onready var drag_preview: TextureRect = $Root/DragPreview

var _sim = null
var _slot_nodes: Dictionary = {}
var _selected_slot_id: String = ""
var _active_building_slot_id: String = ""


func _ready() -> void:
	layer = 16
	if tooltip_panel != null:
		tooltip_panel.visible = false
	if drag_preview != null:
		drag_preview.visible = false
	if title_label != null:
		title_label.text = "Inventory"


func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	if _sim == null or _sim.upgrade_service == null:
		return
	var service = _sim.upgrade_service
	if not service.inventory_changed.is_connected(_refresh_slots):
		service.inventory_changed.connect(_refresh_slots)
	if not service.summary_changed.is_connected(_refresh_slots):
		service.summary_changed.connect(_refresh_slots)
	_refresh_slots()


func _refresh_slots() -> void:
	if slots_row == null or _sim == null or _sim.upgrade_service == null:
		return
	for child in slots_row.get_children():
		child.queue_free()
	_slot_nodes.clear()
	var slots: Array = _sim.upgrade_service.get_inventory_slots()
	for slot_data in slots:
		var slot = InventorySlotScene.instantiate() as InventorySlot
		slots_row.add_child(slot)
		slot.configure(slot_data)
		slot.slot_pressed.connect(_on_slot_pressed)
		slot.slot_drag_started.connect(_on_slot_drag_started)
		slot.slot_drag_ended.connect(_on_slot_drag_ended)
		slot.mouse_entered.connect(_on_slot_mouse_entered.bind(slot))
		slot.mouse_exited.connect(_on_slot_mouse_exited)
		_slot_nodes[slot_data.get("slot_id", "")] = slot
	_update_selection_highlight()


func _on_slot_pressed(slot_id: String) -> void:
	if _sim == null or _sim.upgrade_service == null:
		return
	_selected_slot_id = slot_id
	_sim.upgrade_service.begin_inventory_slot(slot_id)
	_update_selection_highlight()


func _on_slot_drag_started(slot_id: String) -> void:
	_active_building_slot_id = slot_id
	if drag_preview == null:
		return
	drag_preview.texture = InventoryCatalog.icon_for_slot(slot_id)
	drag_preview.visible = true


func _on_slot_drag_ended(slot_id: String, global_pos: Vector2) -> void:
	_active_building_slot_id = ""
	if drag_preview != null:
		drag_preview.visible = false
	if _sim == null or _sim.upgrade_service == null or not _sim.upgrade_service.is_building_slot(slot_id):
		return
	var cell: Vector3i = _world_to_grid(global_pos)
	if _sim.building_placement != null:
		_sim.building_placement.commit_place(cell, slot_id)


func _process(_delta: float) -> void:
	if drag_preview != null and drag_preview.visible:
		drag_preview.global_position = get_viewport().get_mouse_position() - Vector2(20, 20)


func _on_slot_mouse_entered(slot: InventorySlot) -> void:
	if tooltip_panel == null or tooltip_label == null:
		return
	if slot.slot_description.is_empty():
		tooltip_panel.visible = false
		return
	tooltip_label.text = slot.slot_description
	tooltip_panel.visible = true
	tooltip_panel.global_position = slot.global_position + Vector2(0, -tooltip_panel.size.y - 8)


func _on_slot_mouse_exited() -> void:
	if tooltip_panel != null:
		tooltip_panel.visible = false


func _update_selection_highlight() -> void:
	for slot_id in _slot_nodes.keys():
		var slot = _slot_nodes[slot_id]
		if slot != null:
			slot.set_selected(slot_id == _selected_slot_id)


func _world_to_grid(global_pos: Vector2) -> Vector3i:
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return Vector3i.ZERO
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	var world_pos: Vector2 = canvas_transform.affine_inverse() * global_pos
	return grid.world_to_grid(world_pos, GameState.BASE)
