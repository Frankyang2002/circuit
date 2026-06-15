extends RefCounted
class_name TestProjectRoot


static func root() -> String:
	return ProjectSettings.globalize_path("res://")


static func join(relative_path: String) -> String:
	return root().path_join(relative_path)
