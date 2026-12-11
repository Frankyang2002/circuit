extends RefCounted
class_name CampaignStarIcons

const CHARGED: Texture2D = preload(
	"res://assets/icon/endingicon/powergrid_capacitor_charged.png"
)
const EMPTY: Texture2D = preload(
	"res://assets/icon/endingicon/powergrid_capacitor_empty.png"
)
const ACHIEVED_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const UNEARNED_MODULATE := Color(0.52, 0.55, 0.6, 0.45)


static func make_icon(icon_size: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = EMPTY
	set_icon_size(icon, icon_size)
	return icon


static func set_icon_size(icon: TextureRect, icon_size: float) -> void:
	var size := Vector2(icon_size, icon_size)
	icon.custom_minimum_size = size
	icon.size = size


static func ensure_slot_count(row: HBoxContainer, count: int, icon_size: float) -> void:
	if row == null:
		return
	while row.get_child_count() > count:
		var extra: Node = row.get_child(row.get_child_count() - 1)
		row.remove_child(extra)
		extra.queue_free()
	while row.get_child_count() < count:
		row.add_child(make_icon(icon_size))
	for child in row.get_children():
		if child is TextureRect:
			set_icon_size(child as TextureRect, icon_size)


static func apply_earned_slots(
	row: HBoxContainer,
	earned: int,
	icon_size: float,
) -> void:
	ensure_slot_count(row, 3, icon_size)
	var filled: int = clampi(earned, 0, 3)
	for index in range(3):
		var icon := row.get_child(index) as TextureRect
		if icon == null:
			continue
		var achieved: bool = index < filled
		icon.texture = CHARGED if achieved else EMPTY
		icon.modulate = ACHIEVED_MODULATE if achieved else UNEARNED_MODULATE


static func apply_threshold_icons(
	row: HBoxContainer,
	star: int,
	achieved: bool,
	icon_size: float,
	modulate: Color,
) -> void:
	ensure_slot_count(row, clampi(star, 1, 3), icon_size)
	var texture: Texture2D = CHARGED if achieved else EMPTY
	for child in row.get_children():
		if child is TextureRect:
			var icon := child as TextureRect
			icon.texture = texture
			icon.modulate = modulate
