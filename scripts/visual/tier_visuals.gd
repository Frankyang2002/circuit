extends RefCounted
class_name TierVisuals

const GENERATOR_PATHS: Dictionary = {
	1: "place/gen/placecircgen.png",
	2: "place/gen/placetrigen.png",
	3: "place/gen/placediagen.png",
	4: "place/gen/placepentgen.png",
	5: "place/gen/placehexgen.png",
}

const SINK_PATHS: Dictionary = {
	1: "place/sinks/green/green1.png",
	2: "place/sinks/blue/blue1.png",
	3: "place/sinks/cyan/cyan1.png",
	4: "place/sinks/orange/orange1.png",
	5: "place/sinks/red/redsink1.png",
}

const SINK_FILE_PREFIXES: Dictionary = {
	1: "green",
	2: "blue",
	3: "cyan",
	4: "orange",
	5: "redsink",
}

const SINK_COLOUR_FOLDERS: Dictionary = {
	1: "green",
	2: "blue",
	3: "cyan",
	4: "orange",
	5: "red",
}

const PACKET_PATHS: Dictionary = {
	1: "place/power/circlepower.png",
	2: "place/power/trianglepower.png",
	3: "place/power/diamondpower.png",
	4: "place/power/pentagonpower.png",
	5: "place/power/hexagonpower.png",
}

const UP_TRANSFORMER_PATH := "place/infra/placeuptrans.png"
const DOWN_TRANSFORMER_PATH := "place/infra/placedowntrans.png"

const DEFAULT_CELL_PIXELS: float = 64.0
const BUILDING_TARGET_PIXELS: float = 56.0
const PACKET_TARGET_PIXELS: float = 40.0
const TRANSFORMER_TARGET_PIXELS: float = 56.0


static func generator_texture(tier: int) -> Texture2D:
	return _load_tier_texture(GENERATOR_PATHS, tier)


static func sink_texture(energy_tier: int, visual_tier: int = 1) -> Texture2D:
	var clamped_visual: int = maxi(1, mini(3, visual_tier))
	var folder: String = SINK_COLOUR_FOLDERS.get(energy_tier, "")
	var prefix: String = SINK_FILE_PREFIXES.get(energy_tier, "")
	if folder.is_empty() or prefix.is_empty():
		return _load_tier_texture(SINK_PATHS, energy_tier)
	var relative: String = "place/sinks/%s/%s%d.png" % [folder, prefix, clamped_visual]
	return _load_asset_texture(relative)


static func packet_texture(tier: int) -> Texture2D:
	return _load_tier_texture(PACKET_PATHS, tier)


static func get_light_colour(tier: int) -> Color:
	return GlobalColours.tier_highlight(tier)


static func get_dark_colour(tier: int) -> Color:
	return GlobalColours.tier_outline(tier)


static func get_packet_texture(tier: int) -> Texture2D:
	return packet_texture(tier)


static func transformer_texture(is_upward: bool) -> Texture2D:
	var relative: String = UP_TRANSFORMER_PATH if is_upward else DOWN_TRANSFORMER_PATH
	return _load_asset_texture(relative)


static func fit_sprite_to_cell(
	sprite: Sprite2D,
	target_pixels: float = BUILDING_TARGET_PIXELS,
) -> void:
	if sprite == null or sprite.texture == null:
		return
	var tex_size: Vector2 = sprite.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	var max_dim: float = maxf(tex_size.x, tex_size.y)
	if max_dim <= 0.0:
		return
	var scale_factor: float = target_pixels / max_dim
	sprite.scale = Vector2(scale_factor, scale_factor)


static func apply_generator_sprite(sprite: Sprite2D, tier: int) -> void:
	if sprite == null:
		return
	sprite.texture = generator_texture(tier)
	fit_sprite_to_cell(sprite, BUILDING_TARGET_PIXELS)


static func apply_sink_sprite(sprite: Sprite2D, energy_tier: int, visual_tier: int = 1) -> void:
	if sprite == null:
		return
	sprite.texture = sink_texture(energy_tier, visual_tier)
	fit_sprite_to_cell(sprite, BUILDING_TARGET_PIXELS)


static func apply_packet_sprite(sprite: Sprite2D, tier: int) -> void:
	if sprite == null:
		return
	sprite.texture = packet_texture(tier)
	fit_sprite_to_cell(sprite, PACKET_TARGET_PIXELS)


static func apply_transformer_sprite(sprite: Sprite2D, is_upward: bool) -> void:
	if sprite == null:
		return
	sprite.texture = transformer_texture(is_upward)
	fit_sprite_to_cell(sprite, TRANSFORMER_TARGET_PIXELS)


static func _load_tier_texture(paths: Dictionary, tier: int) -> Texture2D:
	var relative: String = paths.get(tier, "")
	if relative.is_empty():
		return null
	return _load_asset_texture(relative)


static func _load_asset_texture(relative_path: String) -> Texture2D:
	var res_path: String = "res://assets/%s" % relative_path
	var texture: Texture2D = load(res_path) as Texture2D
	if texture != null:
		return texture
	var filesystem_path: String = _asset_filesystem_path(relative_path)
	if not FileAccess.file_exists(filesystem_path):
		return null
	var image := Image.load_from_file(filesystem_path)
	if image == null:
		return null
	return ImageTexture.create_from_image(image)


static func _asset_filesystem_path(relative_path: String) -> String:
	var project_root: String = ProjectSettings.globalize_path("res://")
	var parent_assets: String = project_root.path_join("../assets")
	if DirAccess.dir_exists_absolute(parent_assets):
		return parent_assets.path_join(relative_path)
	return project_root.path_join("assets").path_join(relative_path)
