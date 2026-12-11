extends Control
class_name LifeDisplay

const POWERED_LIFE_TEXTURE_PATH := "res://assets/icon/lifeicon/powergrid_life_powered.png"
const UNPOWERED_LIFE_TEXTURE_PATH := "res://assets/icon/lifeicon/powergrid_life_unpowered.png"
const LIFE_ICON_SIZE := Vector2(26, 26)
const LIFE_ICON_SEPARATION := 5

@export var maximum_hearts := 5
@export var powered_life_texture: Texture2D
@export var unpowered_life_texture: Texture2D

@onready var hearts_row: HBoxContainer = $HBoxContainer

var _life_icons: Array[TextureRect] = []


func _ready() -> void:
	_ensure_textures()
	if hearts_row != null:
		hearts_row.add_theme_constant_override("separation", LIFE_ICON_SEPARATION)
	_build_hearts()


func configure(max_hearts: int) -> void:
	maximum_hearts = maxi(1, max_hearts)
	_build_hearts()


func update_hearts(current_life: int) -> void:
	_ensure_textures()
	var clamped_life: int = clampi(current_life, 0, maximum_hearts)
	for index in _life_icons.size():
		var icon: TextureRect = _life_icons[index]
		if icon == null:
			continue
		if index < clamped_life:
			icon.texture = powered_life_texture
		else:
			icon.texture = unpowered_life_texture
		icon.modulate = Color.WHITE


func get_life_icon_texture(index: int) -> Texture2D:
	if index < 0 or index >= _life_icons.size():
		return null
	var icon: TextureRect = _life_icons[index]
	if icon == null:
		return null
	return icon.texture


func animate_lose_life(current_life: int) -> int:
	var new_life: int = maxi(current_life - 1, 0)
	var lost_icon_index: int = new_life
	update_hearts(new_life)
	_pulse_life_icon(lost_icon_index)
	return new_life


func _pulse_life_icon(index: int) -> void:
	if index < 0 or index >= _life_icons.size():
		return
	var icon: TextureRect = _life_icons[index]
	if icon == null:
		return
	icon.modulate = Color(1.35, 1.35, 1.35, 1.0)
	var tween := create_tween()
	tween.tween_property(icon, "modulate", Color.WHITE, 0.2)


func _ensure_textures() -> void:
	if powered_life_texture == null:
		powered_life_texture = load(POWERED_LIFE_TEXTURE_PATH) as Texture2D
	if unpowered_life_texture == null:
		unpowered_life_texture = load(UNPOWERED_LIFE_TEXTURE_PATH) as Texture2D


func _build_hearts() -> void:
	_ensure_textures()
	if hearts_row == null:
		return
	for child in hearts_row.get_children():
		child.queue_free()
	_life_icons.clear()
	for i in maximum_hearts:
		var icon := TextureRect.new()
		icon.name = "Life%d" % (i + 1)
		icon.custom_minimum_size = LIFE_ICON_SIZE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = powered_life_texture
		hearts_row.add_child(icon)
		_life_icons.append(icon)
