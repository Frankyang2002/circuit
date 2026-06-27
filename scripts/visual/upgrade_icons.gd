extends RefCounted
class_name UpgradeIcons

const TIER_PREFIX: Dictionary = {
	1: "gr",
	2: "blu",
	3: "cy",
	4: "or",
	5: "red",
}


static func tier_duration_icon(tier: int) -> Texture2D:
	return _load("icon/powerup/Duration/%sdur.png" % TIER_PREFIX.get(tier, "gr"))


static func tier_packet_speed_icon(tier: int) -> Texture2D:
	return _load("icon/powerup/spdicon/%sspd.png" % TIER_PREFIX.get(tier, "gr"))


static func super_power_duration_icon() -> Texture2D:
	return _load("icon/powerup/supericon/p	wduricon.png")


static func super_production_speed_icon() -> Texture2D:
	return _load("icon/powerup/supericon/pwpdtspdicon.png")


static func super_packet_speed_icon() -> Texture2D:
	return _load("icon/powerup/supericon/pwrpcktspdicon.png")


static func wire_icon() -> Texture2D:
	return _load("icon/infraicon/wireicon.png")


static func token_icon() -> Texture2D:
	return _load("icon/powerup/tokenicon.png")


static func demolish_icon() -> Texture2D:
	return _load("icon/powerup/dmlicon.png")


static func universal_generator_icon() -> Texture2D:
	return _load("icon/genicon/unigenicon.png")


static func generator_icon(tier: int) -> Texture2D:
	var prefix: String = TIER_PREFIX.get(tier, "gr")
	return _load("icon/genicon/%sgenicon.png" % prefix)


static func transformer_up_icon() -> Texture2D:
	return _load("icon/infraicon/uptranicon.png")


static func transformer_down_icon() -> Texture2D:
	return _load("icon/infraicon/downtranicon.png")


static func zone_icon(tier: int) -> Texture2D:
	var prefix: String = TIER_PREFIX.get(tier, "gr")
	return _load("icon/zoneicon/%szoneicon.png" % prefix)


static func _load(relative_path: String) -> Texture2D:
	var res_path: String = "res://assets/%s" % relative_path
	var texture: Texture2D = load(res_path) as Texture2D
	if texture != null:
		return texture
	var project_root: String = ProjectSettings.globalize_path("res://")
	var parent_assets: String = project_root.path_join("../assets")
	var filesystem_path: String = (
		parent_assets.path_join(relative_path)
		if DirAccess.dir_exists_absolute(parent_assets)
		else project_root.path_join("assets").path_join(relative_path)
	)
	if not FileAccess.file_exists(filesystem_path):
		return null
	var image := Image.load_from_file(filesystem_path)
	if image == null:
		return null
	return ImageTexture.create_from_image(image)
