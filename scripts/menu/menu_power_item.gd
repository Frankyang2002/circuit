extends Control
class_name MenuPowerItem

signal activated(item: MenuPowerItem)

@export var item_id: StringName = &""
@export var display_text: String = ""
@export var packet_texture: Texture2D
@export var packet_colour: Color = Color.WHITE
@export var target_screen: int = 0
@export var direct_action: StringName = &""

@onready var wire_visual: Line2D = $WireVisual
@onready var packet_visual: Sprite2D = $PacketVisual
@onready var destination_visual: Sprite2D = $DestinationVisual
@onready var label: Label = $Label
@onready var interaction_area: Control = $InteractionArea

var _home_position: Vector2 = Vector2.ZERO
var _highlighted: bool = false
var _selected: bool = false
var _transition_input_blocked: bool = false
var _packet_original_parent: Node
var _packet_original_index: int = -1
var _packet_home_local_position: Vector2 = Vector2.ZERO
var _packet_home_local_scale: Vector2 = Vector2.ONE
var _packet_home_local_rotation: float = 0.0
var _packet_detached: bool = false


func _ready() -> void:
	_home_position = packet_visual.position
	label.text = display_text
	if packet_texture != null:
		packet_visual.texture = packet_texture
	packet_visual.modulate = packet_colour
	wire_visual.default_color = GlobalColours.WIRE_CORE
	wire_visual.width = 4.0
	wire_visual.points = PackedVector2Array([Vector2(0, 0), Vector2(72, 0)])
	destination_visual.visible = false
	interaction_area.mouse_entered.connect(_on_hover_enter)
	interaction_area.mouse_exited.connect(_on_hover_exit)
	interaction_area.gui_input.connect(_on_gui_input)
	interaction_area.focus_entered.connect(_on_focus_enter)
	interaction_area.focus_exited.connect(_on_focus_exit)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_visual_state()


func configure_from_exports() -> void:
	label.text = display_text
	if packet_texture != null:
		packet_visual.texture = packet_texture
	packet_visual.modulate = packet_colour


func set_transition_input_blocked(blocked: bool) -> void:
	_transition_input_blocked = blocked
	if interaction_area != null:
		interaction_area.disabled = blocked


func get_packet_visual() -> Sprite2D:
	return packet_visual


func detach_packet_for_transition(transition_layer: Node2D) -> Sprite2D:
	if packet_visual == null or transition_layer == null:
		return null
	if _packet_detached:
		return packet_visual
	_packet_original_parent = packet_visual.get_parent()
	_packet_original_index = packet_visual.get_index()
	_packet_home_local_position = packet_visual.position
	_packet_home_local_scale = packet_visual.scale
	_packet_home_local_rotation = packet_visual.rotation
	var preserved_global: Transform2D = packet_visual.global_transform
	_packet_original_parent.remove_child(packet_visual)
	transition_layer.add_child(packet_visual)
	packet_visual.global_transform = preserved_global
	_packet_detached = true
	return packet_visual


func reattach_packet_from_transition() -> void:
	if packet_visual == null or not _packet_detached or _packet_original_parent == null:
		return
	var transition_parent: Node = packet_visual.get_parent()
	if transition_parent != null:
		transition_parent.remove_child(packet_visual)
	_packet_original_parent.add_child(packet_visual)
	if _packet_original_index >= 0:
		_packet_original_parent.move_child(packet_visual, _packet_original_index)
	packet_visual.position = _packet_home_local_position
	packet_visual.scale = _packet_home_local_scale
	packet_visual.rotation = _packet_home_local_rotation
	packet_visual.visible = true
	packet_visual.modulate.a = 1.0
	_packet_detached = false


func get_packet_global_position() -> Vector2:
	if packet_visual == null:
		return global_position
	return packet_visual.global_position


func play_select_animation() -> void:
	if _packet_detached:
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	var target := _home_position + Vector2(48, 0)
	if direct_action == &"quit":
		target = destination_visual.position
		destination_visual.visible = true
	tween.tween_property(packet_visual, "position", target, 0.35)
	await tween.finished


func reset_visual_state() -> void:
	if _packet_detached:
		return
	packet_visual.position = _home_position
	destination_visual.visible = false
	_selected = false
	if packet_visual != null:
		packet_visual.visible = true
		packet_visual.modulate.a = 1.0
	if wire_visual != null:
		wire_visual.modulate = Color.WHITE if not _highlighted else Color(1.2, 1.2, 1.2, 1.0)
	_apply_visual_state()


func _on_hover_enter() -> void:
	_set_highlight(true)


func _on_hover_exit() -> void:
	if not interaction_area.has_focus():
		_set_highlight(false)


func _on_focus_enter() -> void:
	_set_highlight(true)


func _on_focus_exit() -> void:
	if not interaction_area.get_global_rect().has_point(get_global_mouse_position()):
		_set_highlight(false)


func _on_gui_input(event: InputEvent) -> void:
	if _transition_input_blocked:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		activated.emit(self)
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		activated.emit(self)


func _set_highlight(on: bool) -> void:
	_highlighted = on
	_apply_visual_state()


func _apply_visual_state() -> void:
	var scale_value := 1.08 if _highlighted or _selected else 1.0
	packet_visual.scale = Vector2.ONE * scale_value
	wire_visual.modulate = Color(1.2, 1.2, 1.2, 1.0) if _highlighted else Color.WHITE
	label.modulate = GlobalColours.TIER_HIGHLIGHT[1] if _highlighted else Color(0.92, 0.92, 0.92)


func set_selected(on: bool) -> void:
	_selected = on
	_apply_visual_state()
