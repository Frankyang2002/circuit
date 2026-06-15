extends RefCounted
class_name TierVisuals

const GENERATOR_PATHS: Dictionary = {
	1: "circle/circle_generator.png",
	2: "triangle/triangle_generator.png",
	3: "diamond/diamond_generator.png",
	4: "pentagon/pentagon_generator.png",
	5: "hexagon/hexagon_generator.png",
}

const SINK_PATHS: Dictionary = {
	1: "circle/circle_sink.png",
	2: "triangle/triangle_sink.png",
	3: "diamond/diamond_sink.png",
	4: "pentagon/pentagon_sink.png",
	5: "hexagon/hexagon_sink.png",
}

const PACKET_PATHS: Dictionary = {
	1: "circle/circle_power.png",
	2: "triangle/triangle_power.png",
	3: "diamond/diamond_power.png",
	4: "pentagon/pentagon_power.png",
	5: "hexagon/hexagon_power.png",
}

const UP_TRANSFORMER_PATH := "transformers/up_transformer.png"
const DOWN_TRANSFORMER_PATH := "transformers/down_transformer.png"

const DEFAULT_CELL_PIXELS: float = 64.0
const BUILDING_TARGET_PIXELS: float = 56.0
const PACKET_TARGET_PIXELS: float = 40.0
const TRANSFORMER_TARGET_PIXELS: float = 56.0


static func generator_texture(tier: int) -> Texture2D:
	return _load_tier_texture(GENERATOR_PATHS, tier)


static func sink_texture(tier: int) -> Texture2D:
	return _load_tier_texture(SINK_PATHS, tier)


static func packet_texture(tier: int) -> Texture2D:
	return _load_tier_texture(PACKET_PATHS, tier)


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


static func apply_sink_sprite(sprite: Sprite2D, tier: int) -> void:
	if sprite == null:
		return
	sprite.texture = sink_texture(tier)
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
