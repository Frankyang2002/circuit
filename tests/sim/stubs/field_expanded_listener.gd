extends Node
## Stand-in for a suite-owned listener that is never added to the scene tree.
## Used to prove TestRuntimeReset drops orphaned field_expanded connections.

var received: int = 0


func _on_field_expanded(_new_draw_range: Vector2i) -> void:
	received += 1
