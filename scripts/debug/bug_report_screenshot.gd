extends RefCounted
## Viewport screenshot helper. Capture is best-effort and must never crash reporting.
## Hides pause/report overlays for one rendered frame, then restores them.
class_name BugReportScreenshot


static func hide_obstructing_ui(report_root: CanvasItem, tree: SceneTree) -> Dictionary:
	var snapshot: Dictionary = {
		"report_root": report_root,
		"report_root_visible": false,
		"overlay": null,
		"overlay_visible": false,
		"hud": null,
		"hud_snapshot": {},
	}
	if report_root != null and is_instance_valid(report_root):
		snapshot["report_root_visible"] = report_root.visible
		var overlay = report_root.get_parent()
		if overlay is CanvasLayer:
			snapshot["overlay"] = overlay
			snapshot["overlay_visible"] = overlay.visible
			overlay.visible = false
		else:
			report_root.visible = false
	var hud = _find_run_hud(tree)
	if hud != null and hud.has_method("hide_pause_overlays_for_screenshot"):
		snapshot["hud"] = hud
		snapshot["hud_snapshot"] = hud.hide_pause_overlays_for_screenshot()
	return snapshot


static func restore_obstructing_ui(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var hud = snapshot.get("hud")
	if hud != null and is_instance_valid(hud) and hud.has_method("restore_pause_overlays_after_screenshot"):
		hud.restore_pause_overlays_after_screenshot(snapshot.get("hud_snapshot", {}))
	var overlay = snapshot.get("overlay")
	if overlay != null and is_instance_valid(overlay):
		overlay.visible = bool(snapshot.get("overlay_visible", true))
	var report_root = snapshot.get("report_root")
	if report_root != null and is_instance_valid(report_root):
		report_root.visible = bool(snapshot.get("report_root_visible", true))


static func capture_viewport(viewport: Viewport) -> Image:
	if viewport == null:
		return null
	var texture := viewport.get_texture()
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image == null or image.get_width() <= 0 or image.get_height() <= 0:
		return null
	return image


static func _find_run_hud(tree: SceneTree):
	if tree == null:
		return null
	return tree.get_first_node_in_group("run_hud")
