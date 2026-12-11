extends RefCounted
class_name UpgradeIcons

const TIER_PREFIX: Dictionary = {
	1: "gr",
	2: "blu",
	3: "cy",
	4: "or",
	5: "red",
}


static func duration_upgrade_icon(tier: int = 0) -> Texture2D:
	if tier > 0:
		return _load_colour_icon("icon/powerup/Duration", "duration", tier)
	return _load_by_prefix("icon/powerup/Duration", "duration")


static func production_upgrade_icon(tier: int = 0) -> Texture2D:
	if tier > 0:
		return _load_colour_icon("icon/powerup/Production", "production", tier)
	return _load_by_prefix("icon/powerup/Production", "production")


static func transport_upgrade_icon(tier: int = 0) -> Texture2D:
	if tier > 0:
		return _load_colour_icon("icon/powerup/spdicon", "packet", tier)
	return _load_by_prefix("icon/powerup/spdicon", "packet")


static func super_power_duration_icon() -> Texture2D:
	return _load("icon/powerup/supericon/pwduricon.png")


static func super_production_speed_icon() -> Texture2D:
	return _load("icon/powerup/supericon/pwpdtspdicon.png")


static func super_packet_speed_icon() -> Texture2D:
	return _load("icon/powerup/supericon/pwrpcktspdicon.png")


static func power_line_icon() -> Texture2D:
	return _load("icon/infraicon/pgicon.png")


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


static func _load_by_prefix(folder: String, prefix: String) -> Texture2D:
	var matches: Array[String] = _list_prefix_matches(folder, prefix)
	if matches.is_empty():
		return null
	for file_name in matches:
		if file_name.find("green") >= 0:
			return _load("%s/%s" % [folder, file_name])
	return _load("%s/%s" % [folder, matches[0]])


static func _list_prefix_matches(folder: String, prefix: String) -> Array[String]:
	var matches: Array[String] = []
	var res_dir := "res://assets/%s" % folder
	var dir := DirAccess.open(res_dir)
	if dir != null:
		dir.list_dir_begin()
		var file_name := dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and _is_prefix_png(file_name, prefix):
				matches.append(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()
	if not matches.is_empty():
		matches.sort()
		return matches
	var project_root: String = ProjectSettings.globalize_path("res://")
	var filesystem_dir: String = project_root.path_join("assets").path_join(folder)
	dir = DirAccess.open(filesystem_dir)
	if dir == null:
		return matches
	dir.list_dir_begin()
	var disk_name := dir.get_next()
	while disk_name != "":
		if not dir.current_is_dir() and _is_prefix_png(disk_name, prefix):
			matches.append(disk_name)
		disk_name = dir.get_next()
	dir.list_dir_end()
	matches.sort()
	return matches


static func _load_colour_icon(folder: String, prefix: String, tier: int) -> Texture2D:
	var colour_keys: Dictionary = {
		1: ["green", "grdur", "grspd"],
		2: ["blue", "blu"],
		3: ["cyan", "cydur", "cyspd"],
		4: ["orange", "ordur", "orspd"],
		5: ["redhex", "redsink", "hexpow", "red"],
	}
	var keys: Array = colour_keys.get(tier, ["green"])
	var matches: Array[String] = _list_prefix_matches(folder, prefix)
	if matches.is_empty():
		matches = _list_prefix_matches(folder, "")
	for key in keys:
		var needle: String = String(key)
		for file_name in matches:
			if file_name.find(needle) >= 0:
				return _load("%s/%s" % [folder, file_name])
	if matches.is_empty():
		return null
	return _load("%s/%s" % [folder, matches[0]])


static func _is_prefix_png(file_name: String, prefix: String) -> bool:
	if file_name.ends_with(".import"):
		return false
	if not file_name.ends_with(".png"):
		return false
	if prefix == "":
		return true
	return file_name.begins_with(prefix)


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
