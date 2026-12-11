extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GameplaySafeArea = preload("res://scripts/camera/gameplay_safe_area.gd")
const CameraReadability = preload("res://scripts/camera/camera_readability.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const ExpansionGenerator = preload("res://scripts/map/expansion_generator.gd")

const _CELL := Vector2(64.0, 64.0)
const _MARGIN_TOLERANCE_PX := 1.5

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_safe_rect_tests()
	_run_framing_tests()
	_runner.summary("Camera safe area tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_safe_rect_tests() -> void:
	_runner.run_case("safe_rect_reserves_bottom_inventory_space", func() -> void:
		var viewport_size := Vector2(1280.0, 720.0)
		var safe := _safe_rect_for_viewport(viewport_size, 104.0, 0.0)
		var reserved := viewport_size.y - safe.size.y
		_runner.assert_true(
			reserved >= 104.0 + GameplaySafeArea.BOTTOM_MARGIN - 0.01,
			"CSA1 reserves inventory height",
		)
	)

	_runner.run_case("safe_rect_center_is_above_viewport_center", func() -> void:
		var viewport_size := Vector2(1280.0, 720.0)
		var safe := _safe_rect_for_viewport(viewport_size, 104.0, 0.0)
		var viewport_center_y := viewport_size.y * 0.5
		_runner.assert_true(
			safe.get_center().y < viewport_center_y,
			"CSA4 safe center shifted upward",
		)
	)

	_runner.run_case("expanded_bottom_inset_shrinks_safe_height", func() -> void:
		var viewport_size := Vector2(1280.0, 720.0)
		var compact := _safe_rect_for_viewport(viewport_size, 104.0, 0.0)
		var expanded := _safe_rect_for_viewport(viewport_size, 156.0, 0.0)
		_runner.assert_true(
			expanded.size.y < compact.size.y,
			"CSA6 inventory resize reduces safe height",
		)
	)

	_runner.run_case("top_hud_reduces_safe_height", func() -> void:
		var viewport_size := Vector2(1280.0, 720.0)
		var without_top := _safe_rect_for_viewport(viewport_size, 104.0, 0.0)
		var with_top := _safe_rect_for_viewport(viewport_size, 104.0, 60.0)
		_runner.assert_true(
			with_top.size.y < without_top.size.y,
			"CSA top hud inset applied",
		)
	)

	_runner.run_case("camera_shift_formula_moves_target_down_in_world", func() -> void:
		var viewport_size := Vector2(1280.0, 720.0)
		var safe := _safe_rect_for_viewport(viewport_size, 104.0, 0.0)
		var camera_pos: Vector2 = CameraReadability.world_position_for_safe_rect_center(
			Vector2.ZERO, safe, viewport_size, 1.0
		)
		_runner.assert_true(camera_pos.y > 0.0, "CSA4b camera moves down so content sits in safe rect")
		var projected: Vector2 = CameraReadability.project_world_to_screen(
			Vector2.ZERO, camera_pos, 1.0, viewport_size
		)
		_runner.assert_true(
			projected.distance_to(safe.get_center()) < 0.01,
			"CSA4b world origin projects to safe center",
		)
	)

	_runner.run_case("default_bottom_fallback_matches_scene", func() -> void:
		_runner.assert_eq(
			GameplaySafeArea.DEFAULT_BOTTOM_INVENTORY_HEIGHT,
			112.0,
			"CSA fallback inventory height",
		)
	)


func _run_framing_tests() -> void:
	_runner.run_case("square_playable_wide_screen_symmetric", func() -> void:
		_assert_symmetric_framing(
			Vector2i(-5, -5),
			Vector2i(11, 11),
			Vector2(1920.0, 1080.0),
			104.0,
			0.0,
			"CSA square wide",
		)
	)

	_runner.run_case("wide_playable_symmetric", func() -> void:
		_assert_symmetric_framing(
			Vector2i(-10, -3),
			Vector2i(21, 7),
			Vector2(1920.0, 1080.0),
			104.0,
			0.0,
			"CSA wide playable",
		)
	)

	_runner.run_case("tall_playable_symmetric", func() -> void:
		_assert_symmetric_framing(
			Vector2i(-3, -10),
			Vector2i(7, 21),
			Vector2(1920.0, 1080.0),
			104.0,
			0.0,
			"CSA tall playable",
		)
	)

	_runner.run_case("bottom_inventory_keeps_vertical_symmetry", func() -> void:
		_assert_symmetric_framing(
			Vector2i(-7, -7),
			Vector2i(15, 15),
			Vector2(1280.0, 720.0),
			156.0,
			0.0,
			"CSA inventory",
		)
	)

	_runner.run_case("asymmetric_playable_recenters_in_safe_rect", func() -> void:
		var origin := Vector2i(-7, -7)
		var size := Vector2i(21, 15)
		_assert_symmetric_framing(
			origin,
			size,
			Vector2(1920.0, 1080.0),
			104.0,
			0.0,
			"CSA asymmetric east",
		)
		var playable: Rect2 = CameraReadability.playable_world_rect(origin, size, _CELL)
		_runner.assert_true(playable.get_center().x > 0.0, "CSA east playable center is east")
	)

	_runner.run_case("island_planner_stage0_symmetric_and_ignores_outer", func() -> void:
		var map = MapPresets.island_planner()
		var stages = ExpansionGenerator.build_stage_set(map)
		var bounds: Rect2i = stages.bounding_rect(0)
		_runner.assert_eq(bounds.size, Vector2i(22, 15), "CSA island stage0 22x15")
		_assert_symmetric_framing(
			bounds.position,
			bounds.size,
			Vector2(1920.0, 1080.0),
			112.0,
			0.0,
			"CSA island stage0",
		)
		var playable_zoom: float = CameraReadability.required_zoom(bounds.size)
		var full_zoom: float = CameraReadability.required_zoom(Vector2i(map.grid_width, map.grid_height))
		_runner.assert_true(playable_zoom > full_zoom, "CSA island locked terrain ignored for fit")
		var next_delta: Dictionary = stages.next_delta(0)
		_runner.assert_true(next_delta.has(Vector2i(0, -10)), "CSA north is next expansion")
		_runner.assert_false(bounds.has_point(Vector2i(0, -10)), "CSA next island not in playable bounds")
	)

	_runner.run_case("limits_expand_near_visual_boundary_without_breaking_symmetry", func() -> void:
		var origin := Vector2i(-2, -2)
		var size := Vector2i(5, 5)
		var viewport_size := Vector2(1280.0, 720.0)
		var safe := _safe_rect_for_viewport(viewport_size, 112.0, 0.0)
		var frame := _frame_playable(origin, size, viewport_size, safe)
		var visual: Rect2 = CameraReadability.playable_world_rect(origin, size, _CELL)
		var view: Rect2 = CameraReadability.viewport_world_rect(
			frame.camera_pos, viewport_size, frame.zoom
		)
		var limits: Rect2 = CameraReadability.limits_containing_view(visual, view)
		_runner.assert_true(limits.encloses(view.grow(-0.5)), "CSA limits contain intended view")
		_assert_symmetric_margins(frame.margins, "CSA near-boundary")
	)

	_runner.run_case("min_zoom_still_enforced_for_huge_playable", func() -> void:
		var zoom: float = CameraReadability.fit_uniform_zoom(
			Vector2(80.0 * 64.0, 80.0 * 64.0),
			Vector2(1920.0, 944.0),
			CameraReadability.MIN_GAMEPLAY_ZOOM,
			1.0,
		)
		_runner.assert_eq(zoom, CameraReadability.MIN_GAMEPLAY_ZOOM, "CSA min zoom floor")
	)

	_runner.run_case("half_cell_snap_is_stable_for_odd_playable", func() -> void:
		var playable: Rect2 = CameraReadability.playable_world_rect(Vector2i(-7, -7), Vector2i(15, 15), _CELL)
		var snapped: Vector2 = CameraReadability.snap_to_half_cell(playable.get_center(), _CELL)
		_runner.assert_eq(snapped, playable.get_center(), "CSA odd playable already on half-cell")
	)

	_runner.run_case("expansion_zoom_keeps_camera_if_new_frame_already_visible", func() -> void:
		var viewport_size := Vector2(1920.0, 1080.0)
		var safe := _safe_rect_for_viewport(viewport_size, 112.0, 0.0)
		var start := _frame_playable(Vector2i(-5, -5), Vector2i(11, 11), viewport_size, safe)
		var grown: Rect2 = CameraReadability.playable_world_rect(Vector2i(-6, -6), Vector2i(13, 13), _CELL)
		var margin_px: Vector2 = _CELL * float(CameraReadability.PLAYABLE_FRAME_MARGIN_CELLS)
		var frame_world := Rect2(grown.position - margin_px, grown.size + margin_px * 2.0)
		var new_zoom: float = CameraReadability.fit_uniform_zoom(
			frame_world.size,
			safe.size,
			CameraReadability.MIN_GAMEPLAY_ZOOM,
			1.0,
		)
		var kept: Vector2 = CameraReadability.camera_pos_to_cover_world_rect(
			CameraReadability.world_position_for_safe_rect_center(
				CameraReadability.world_point_at_safe_center(
					start.camera_pos, viewport_size, start.zoom, safe
				),
				safe,
				viewport_size,
				new_zoom,
			),
			frame_world,
			viewport_size,
			new_zoom,
			safe,
		)
		_runner.assert_true(new_zoom < start.zoom - 0.001, "CSA expansion zooms out")
		var start_look: Vector2 = CameraReadability.world_point_at_safe_center(
			start.camera_pos, viewport_size, start.zoom, safe
		)
		var kept_look: Vector2 = CameraReadability.world_point_at_safe_center(
			kept, viewport_size, new_zoom, safe
		)
		_runner.assert_true(
			kept_look.distance_to(start_look) < 1.0,
			"CSA centered growth keeps look-at",
		)
	)

	_runner.run_case("expansion_only_pans_when_zoom_cannot_cover_new_land", func() -> void:
		var viewport_size := Vector2(1920.0, 1080.0)
		var safe := _safe_rect_for_viewport(viewport_size, 112.0, 0.0)
		var start := _frame_playable(Vector2i(-4, -4), Vector2i(9, 9), viewport_size, safe)
		var grown: Rect2 = CameraReadability.playable_world_rect(Vector2i(-4, -12), Vector2i(9, 17), _CELL)
		var margin_px: Vector2 = _CELL * float(CameraReadability.PLAYABLE_FRAME_MARGIN_CELLS)
		var frame_world := Rect2(grown.position - margin_px, grown.size + margin_px * 2.0)
		var new_zoom: float = CameraReadability.fit_uniform_zoom(
			frame_world.size,
			safe.size,
			CameraReadability.MIN_GAMEPLAY_ZOOM,
			1.0,
		)
		var panned: Vector2 = CameraReadability.camera_pos_to_cover_world_rect(
			CameraReadability.world_position_for_safe_rect_center(
				CameraReadability.world_point_at_safe_center(
					start.camera_pos, viewport_size, start.zoom, safe
				),
				safe,
				viewport_size,
				new_zoom,
			),
			frame_world,
			viewport_size,
			new_zoom,
			safe,
		)
		_runner.assert_true(new_zoom < start.zoom - 0.001, "CSA north expansion zooms out")
		var start_look: Vector2 = CameraReadability.world_point_at_safe_center(
			start.camera_pos, viewport_size, start.zoom, safe
		)
		var panned_look: Vector2 = CameraReadability.world_point_at_safe_center(
			panned, viewport_size, new_zoom, safe
		)
		_runner.assert_true(panned_look.y < start_look.y - 1.0, "CSA pans north only as needed")
		_runner.assert_true(absf(panned_look.x - start_look.x) < 1.0, "CSA does not pan sideways")
		var visible: Rect2 = CameraReadability.safe_world_rect(panned, viewport_size, new_zoom, safe)
		_runner.assert_true(visible.encloses(frame_world.grow(-0.5)), "CSA panned view covers new frame")
	)


func _assert_symmetric_framing(
	origin: Vector2i,
	size: Vector2i,
	viewport_size: Vector2,
	bottom_height: float,
	top_height: float,
	label: String,
) -> void:
	var safe := _safe_rect_for_viewport(viewport_size, bottom_height, top_height)
	var frame := _frame_playable(origin, size, viewport_size, safe)
	_runner.assert_true(
		frame.zoom >= CameraReadability.MIN_GAMEPLAY_ZOOM - 0.0001,
		"%s min zoom" % label,
	)
	_assert_symmetric_margins(frame.margins, label)
	_runner.assert_true(
		float(frame.margins.top) >= -_MARGIN_TOLERANCE_PX,
		"%s top margin not negative" % label,
	)
	_runner.assert_true(
		float(frame.margins.left) >= -_MARGIN_TOLERANCE_PX,
		"%s left margin not negative" % label,
	)
	var projected_center: Vector2 = CameraReadability.project_world_to_screen(
		frame.playable.get_center(),
		frame.camera_pos,
		frame.zoom,
		viewport_size,
	)
	_runner.assert_true(
		projected_center.distance_to(safe.get_center()) < _MARGIN_TOLERANCE_PX,
		"%s playable center in safe rect" % label,
	)


func _frame_playable(origin: Vector2i, size: Vector2i, viewport_size: Vector2, safe: Rect2) -> Dictionary:
	var playable: Rect2 = CameraReadability.playable_world_rect(origin, size, _CELL)
	var padded: Vector2 = playable.size + _CELL * float(CameraReadability.PLAYABLE_FRAME_MARGIN_CELLS) * 2.0
	var zoom: float = CameraReadability.fit_uniform_zoom(
		padded,
		safe.size,
		CameraReadability.MIN_GAMEPLAY_ZOOM,
		1.0,
	)
	var world_center: Vector2 = CameraReadability.snap_to_half_cell(playable.get_center(), _CELL)
	var camera_pos: Vector2 = CameraReadability.world_position_for_safe_rect_center(
		world_center, safe, viewport_size, zoom
	)
	var margins: Dictionary = CameraReadability.safe_rect_margins(
		playable, camera_pos, zoom, viewport_size, safe
	)
	return {
		"playable": playable,
		"zoom": zoom,
		"camera_pos": camera_pos,
		"margins": margins,
	}


func _assert_symmetric_margins(margins: Dictionary, label: String) -> void:
	_runner.assert_true(
		absf(float(margins.top) - float(margins.bottom)) < _MARGIN_TOLERANCE_PX,
		"%s top %.2f == bottom %.2f" % [label, float(margins.top), float(margins.bottom)],
	)
	_runner.assert_true(
		absf(float(margins.left) - float(margins.right)) < _MARGIN_TOLERANCE_PX,
		"%s left %.2f == right %.2f" % [label, float(margins.left), float(margins.right)],
	)


func _safe_rect_for_viewport(viewport_size: Vector2, bottom_height: float, top_height: float) -> Rect2:
	var bottom_inset := bottom_height + GameplaySafeArea.BOTTOM_MARGIN
	return Rect2(
		Vector2(0.0, top_height),
		Vector2(viewport_size.x, maxf(1.0, viewport_size.y - top_height - bottom_inset)),
	)
