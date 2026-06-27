extends Control
class_name LifeDisplay

@export var maximum_hearts := 5
@export var full_heart_texture: Texture2D
@export var empty_heart_texture: Texture2D

@onready var hearts_row: HBoxContainer = $HBoxContainer

var _heart_icons: Array[TextureRect] = []


func _ready() -> void:
	_build_hearts()


func configure(max_hearts: int) -> void:
	maximum_hearts = maxi(1, max_hearts)
	_build_hearts()


func update_hearts(current_life: int) -> void:
	var clamped_life: int = clampi(current_life, 0, maximum_hearts)
	for index in _heart_icons.size():
		var heart: TextureRect = _heart_icons[index]
		if heart == null:
			continue
		if index < clamped_life:
			heart.texture = full_heart_texture
			heart.modulate = Color.WHITE
		elif empty_heart_texture != null:
			heart.texture = empty_heart_texture
			heart.modulate = Color.WHITE
		else:
			heart.texture = full_heart_texture
			heart.modulate = Color(0.25, 0.25, 0.25, 0.85)


func _build_hearts() -> void:
	if hearts_row == null:
		return
	for child in hearts_row.get_children():
		child.queue_free()
	_heart_icons.clear()
	for i in maximum_hearts:
		var heart := TextureRect.new()
		heart.name = "Heart%d" % (i + 1)
		heart.custom_minimum_size = Vector2(24, 24)
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart.texture = full_heart_texture
		hearts_row.add_child(heart)
		_heart_icons.append(heart)
