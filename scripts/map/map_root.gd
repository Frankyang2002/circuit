extends Node2D
class_name MapRoot

@onready var outside_background: Node2D = $OutsideBackground
@onready var playable_ground: Node2D = $PlayableGround
@onready var river_visual_layer: Node2D = $RiverVisualLayer
@onready var grid_overlay: Node2D = $GridOverlay
@onready var debug_overlay: Node2D = $DebugOverlay


func _ready() -> void:
	z_index = -10
