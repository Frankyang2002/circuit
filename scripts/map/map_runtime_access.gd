extends RefCounted

## Resolves the MapRuntime autoload without using its global identifier.
## class_name scripts compiled as -s test dependencies cannot see autoload names.


static func get_runtime():
	var tree := Engine.get_main_loop()
	if not (tree is SceneTree) or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")
