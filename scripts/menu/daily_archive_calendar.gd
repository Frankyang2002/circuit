extends Control
class_name DailyArchiveCalendar

## Multi-level Daily Challenge archive: Year Overview → Month Calendar → Day.

signal date_selected(date: Dictionary)
signal closed

const DailyChallengeGeneratorScript = preload("../run/daily_challenge_generator.gd")
const DailyChallengeSaveDataScript = preload("../run/daily_challenge_save_data.gd")
const DailyArchiveStatsScript = preload("../run/daily_archive_stats.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

enum ViewMode {
	YEAR_OVERVIEW,
	MONTH_CALENDAR,
}

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
const _ACCENT := GlobalColoursScript.TIER_FILL[3]
const _DIM := Color(0.0, 0.0, 0.0, 0.62)
const _PANEL_BG := Color(0.08, 0.09, 0.12, 0.98)
const _CARD_BG := Color(1.0, 1.0, 1.0, 0.04)
const _CARD_DISABLED_BG := Color(1.0, 1.0, 1.0, 0.018)
const _SUMMARY_BG := Color(1.0, 1.0, 1.0, 0.05)
const _CELL_BG := Color(1.0, 1.0, 1.0, 0.035)
const _CELL_PLAYED_BG := Color(1.0, 1.0, 1.0, 0.07)
const _CELL_TODAY_BG := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.14)
const _CELL_SELECTED_BG := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22)
const _CELL_DISABLED_BG := Color(1.0, 1.0, 1.0, 0.015)
const _WEEKDAYS := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const _MONTH_NAMES := [
	"JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
	"JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER",
]

const _PANEL_SIZE := Vector2(1120, 780)
const _WEEK_ROWS := 6
const _CELL_MIN := Vector2(132, 96)
const _GRID_HEIGHT := 606.0
const _MONTH_CARD_MIN := Vector2(320, 196)

var leaderboard_service = null
var _today: Dictionary = {}
var _selected: Dictionary = {}
var _view_mode: int = ViewMode.YEAR_OVERVIEW
var _view_year: int = 1970
var _view_month: int = 1
var _year_scroll_position: float = 0.0
var _archive_panel: PanelContainer
var _year_page: Control
var _month_page: Control
var _year_label: Label
var _year_prev_button: Button
var _year_next_button: Button
var _year_close_button: Button
var _year_summary_panel: PanelContainer
var _year_stat_labels: Dictionary = {}
var _month_scroll: ScrollContainer
var _month_grid: GridContainer
var _month_card_data: Array = []
var _month_back_button: Button
var _month_title_label: Label
var _month_prev_button: Button
var _month_next_button: Button
var _month_close_button: Button
var _day_grid: GridContainer
var _day_grid_host: Control
var _day_cell_data: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func open_for(selected_date: Dictionary, today: Dictionary = {}) -> void:
	_today = today if not today.is_empty() else DailyChallengeGeneratorScript.local_date_dict()
	_selected = {
		"year": int(selected_date.get("year", _today.get("year", 1970))),
		"month": int(selected_date.get("month", _today.get("month", 1))),
		"day": int(selected_date.get("day", _today.get("day", 1))),
	}
	_view_year = int(_selected.get("year", 1970))
	_view_month = int(_selected.get("month", 1))
	_clamp_year()
	_year_scroll_position = 0.0
	visible = true
	_show_year_overview(false)


func close_calendar() -> void:
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func handle_back() -> bool:
	## Returns true if the archive consumed the back action.
	if not visible:
		return false
	if _view_mode == ViewMode.MONTH_CALENDAR:
		_show_year_overview(true)
		return true
	close_calendar()
	return true


func get_view_mode_for_tests() -> int:
	return _view_mode


func get_view_year_for_tests() -> int:
	return _view_year


func get_view_year_month_for_tests() -> Vector2i:
	return Vector2i(_view_year, _view_month)


func get_panel_size_for_tests() -> Vector2:
	return _PANEL_SIZE


func get_month_card_count_for_tests() -> int:
	return _month_card_data.size()


func get_grid_slot_count_for_tests() -> int:
	return _day_grid.get_child_count() if _day_grid != null else 0


func get_year_scroll_for_tests() -> float:
	return _month_scroll.scroll_vertical if _month_scroll != null else 0.0


func set_year_scroll_for_tests(value: float) -> void:
	if _month_scroll != null:
		_month_scroll.scroll_vertical = int(value)
		_year_scroll_position = value


func shift_year_for_tests(delta: int) -> void:
	_shift_year(delta)


func open_month_for_tests(month: int) -> bool:
	return _open_month(month)


func return_to_year_overview_for_tests() -> void:
	_show_year_overview(true)


func get_year_summary_for_tests() -> Dictionary:
	return DailyArchiveStatsScript.summarize_year(_view_year, _today)


func get_month_summary_for_tests(month: int) -> Dictionary:
	return DailyArchiveStatsScript.summarize_month(_view_year, month, _today)


func is_month_card_enabled_for_tests(month: int) -> bool:
	for card in _month_card_data:
		if int(card.get("month", 0)) == month:
			return bool(card.get("enabled", false))
	return false


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_month_card_data.clear()
	_day_cell_data.clear()

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = _DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_gui_input)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_archive_panel = PanelContainer.new()
	_archive_panel.name = "ArchivePanel"
	_archive_panel.custom_minimum_size = _PANEL_SIZE
	_archive_panel.size = _PANEL_SIZE
	_archive_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_archive_panel.add_theme_stylebox_override(
		"panel",
		_card_style(_PANEL_BG, Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.45), 1.0),
	)
	center.add_child(_archive_panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	_archive_panel.add_child(pad)

	var host := Control.new()
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_child(host)

	_year_page = _build_year_page()
	_year_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(_year_page)

	_month_page = _build_month_page()
	_month_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_month_page.visible = false
	host.add_child(_month_page)


func _build_year_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "YearOverview"
	page.add_theme_constant_override("separation", 14)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	page.add_child(header)

	_year_prev_button = _make_chrome_button("<")
	_year_prev_button.pressed.connect(func() -> void: _shift_year(-1))
	header.add_child(_year_prev_button)

	_year_label = _make_label("2026", 34, _TEXT)
	_year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_year_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_year_label)

	_year_next_button = _make_chrome_button(">")
	_year_next_button.pressed.connect(func() -> void: _shift_year(1))
	header.add_child(_year_next_button)

	_year_close_button = _make_chrome_button("X")
	_year_close_button.pressed.connect(close_calendar)
	header.add_child(_year_close_button)

	_year_summary_panel = PanelContainer.new()
	_year_summary_panel.name = "YearlyOverview"
	_year_summary_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_year_summary_panel.custom_minimum_size = Vector2(0, 128)
	_year_summary_panel.add_theme_stylebox_override(
		"panel",
		_card_style(_SUMMARY_BG, Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.35), 1.0),
	)
	page.add_child(_year_summary_panel)

	var summary_pad := MarginContainer.new()
	summary_pad.add_theme_constant_override("margin_left", 18)
	summary_pad.add_theme_constant_override("margin_right", 18)
	summary_pad.add_theme_constant_override("margin_top", 14)
	summary_pad.add_theme_constant_override("margin_bottom", 14)
	_year_summary_panel.add_child(summary_pad)

	var summary_col := VBoxContainer.new()
	summary_col.add_theme_constant_override("separation", 10)
	summary_pad.add_child(summary_col)
	summary_col.add_child(_make_label("YEARLY OVERVIEW", 15, _MUTED))

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 18)
	summary_col.add_child(stats_row)

	_year_stat_labels = {
		"rank": _make_summary_stat_block(stats_row, "BEST RANK"),
		"rank_day": _make_summary_stat_block(stats_row, "BEST DAY", true),
		"played": _make_summary_stat_block(stats_row, "PLAYED"),
		"score": _make_summary_stat_block(stats_row, "BEST SCORE"),
		"month": _make_summary_stat_block(stats_row, "BEST MONTH"),
	}

	_month_scroll = ScrollContainer.new()
	_month_scroll.name = "MonthCardScroll"
	_month_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_month_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_month_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_month_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	page.add_child(_month_scroll)

	_month_grid = GridContainer.new()
	_month_grid.name = "MonthCards"
	_month_grid.columns = 3
	_month_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_month_grid.add_theme_constant_override("h_separation", 12)
	_month_grid.add_theme_constant_override("v_separation", 12)
	_month_scroll.add_child(_month_grid)

	return page


func _make_summary_stat_block(parent: HBoxContainer, title: String, wide: bool = false) -> Dictionary:
	var block := VBoxContainer.new()
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.size_flags_stretch_ratio = 1.35 if wide else 1.0
	block.add_theme_constant_override("separation", 4)
	parent.add_child(block)
	var title_label := _make_label(title, 13, _MUTED)
	block.add_child(title_label)
	var value_label := _make_label("—", 24 if not wide else 18, _TEXT)
	value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	block.add_child(value_label)
	var sub_label := _make_label("", 14, _MUTED)
	sub_label.visible = false
	block.add_child(sub_label)
	return {"title": title_label, "value": value_label, "sub": sub_label}


func _build_month_page() -> Control:
	var page := VBoxContainer.new()
	page.name = "MonthCalendar"
	page.add_theme_constant_override("separation", 12)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	page.add_child(header)

	_month_back_button = _make_chrome_button("←")
	_month_back_button.tooltip_text = "Back to year overview"
	_month_back_button.pressed.connect(func() -> void: _show_year_overview(true))
	header.add_child(_month_back_button)

	_month_title_label = _make_label("AUGUST 2026", 28, _TEXT)
	_month_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_month_title_label)

	_month_prev_button = _make_chrome_button("<")
	_month_prev_button.pressed.connect(func() -> void: _shift_month(-1))
	header.add_child(_month_prev_button)

	_month_next_button = _make_chrome_button(">")
	_month_next_button.pressed.connect(func() -> void: _shift_month(1))
	header.add_child(_month_next_button)

	_month_close_button = _make_chrome_button("X")
	_month_close_button.pressed.connect(close_calendar)
	header.add_child(_month_close_button)

	var weekday_row := HBoxContainer.new()
	weekday_row.add_theme_constant_override("separation", 6)
	weekday_row.custom_minimum_size = Vector2(0, 28)
	page.add_child(weekday_row)
	for name in _WEEKDAYS:
		var label := _make_label(name, 16, _MUTED)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		weekday_row.add_child(label)

	_day_grid_host = Control.new()
	_day_grid_host.name = "DayGridHost"
	_day_grid_host.custom_minimum_size = Vector2(0, _GRID_HEIGHT)
	_day_grid_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_day_grid_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_day_grid_host)

	_day_grid = GridContainer.new()
	_day_grid.name = "DayGrid"
	_day_grid.columns = 7
	_day_grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_day_grid.add_theme_constant_override("h_separation", 6)
	_day_grid.add_theme_constant_override("v_separation", 6)
	_day_grid_host.add_child(_day_grid)

	return page


func _show_year_overview(restore_scroll: bool) -> void:
	_view_mode = ViewMode.YEAR_OVERVIEW
	if _year_page != null:
		_year_page.visible = true
	if _month_page != null:
		_month_page.visible = false
	_refresh_year_overview()
	if restore_scroll and _month_scroll != null:
		## Defer so ScrollContainer has rebuilt content before restoring offset.
		_month_scroll.set_deferred("scroll_vertical", int(_year_scroll_position))


func _show_month_calendar() -> void:
	if _month_scroll != null:
		_year_scroll_position = float(_month_scroll.scroll_vertical)
	_view_mode = ViewMode.MONTH_CALENDAR
	if _year_page != null:
		_year_page.visible = false
	if _month_page != null:
		_month_page.visible = true
	_refresh_month_calendar()


func _refresh_year_overview() -> void:
	if _year_label != null:
		_year_label.text = str(_view_year)
	var can_prev: bool = DailyChallengeGeneratorScript.can_browse_year(_view_year - 1, _today)
	var can_next: bool = DailyChallengeGeneratorScript.can_browse_year(_view_year + 1, _today)
	_set_chrome_enabled(_year_prev_button, can_prev)
	_set_chrome_enabled(_year_next_button, can_next)

	var scores: Dictionary = DailyChallengeSaveDataScript.load_scores()
	var year_summary: Dictionary = DailyArchiveStatsScript.summarize_year(_view_year, _today, scores)
	_set_year_stat(
		"rank",
		DailyArchiveStatsScript.format_rank(int(year_summary.get("best_rank", 0))),
		"",
	)
	_set_year_stat(
		"rank_day",
		DailyArchiveStatsScript.format_rank_day_line(
			year_summary.get("best_rank_date", {}),
			String(year_summary.get("best_rank_challenge_name", "")),
		),
		"",
	)
	_set_year_stat(
		"played",
		DailyArchiveStatsScript.format_played(
			int(year_summary.get("played", 0)),
			int(year_summary.get("valid", 0)),
		),
		"",
	)
	_set_year_stat(
		"score",
		DailyArchiveStatsScript.format_score(int(year_summary.get("best_daily_score", 0))),
		"",
	)
	var best_month: int = int(year_summary.get("best_month", 0))
	var best_month_text := "—"
	if best_month >= 1 and best_month <= 12:
		best_month_text = _MONTH_NAMES[best_month - 1]
	_set_year_stat("month", best_month_text, "")

	while _month_grid.get_child_count() > 0:
		var child: Node = _month_grid.get_child(0)
		_month_grid.remove_child(child)
		child.free()
	_month_card_data.clear()

	for month in range(1, 13):
		var summary: Dictionary = DailyArchiveStatsScript.summarize_month(
			_view_year,
			month,
			_today,
			scores,
		)
		var card := _make_month_card(summary)
		_month_grid.add_child(card["root"])
		_month_card_data.append(card)


func _set_year_stat(key: String, value: String, sub: String) -> void:
	var block = _year_stat_labels.get(key, null)
	if typeof(block) != TYPE_DICTIONARY:
		return
	var value_label: Label = block.get("value")
	var sub_label: Label = block.get("sub")
	if value_label != null:
		value_label.text = value
	if sub_label != null:
		sub_label.text = sub
		sub_label.visible = not sub.is_empty()


func _make_month_card(summary: Dictionary) -> Dictionary:
	var month: int = int(summary.get("month", 1))
	var enabled: bool = bool(summary.get("enabled", false))
	var is_current: bool = bool(summary.get("is_current", false))

	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = _MONTH_CARD_MIN
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = not enabled
	button.clip_contents = true

	var bg: Color = _CARD_BG if enabled else _CARD_DISABLED_BG
	var border: Color = Color(1, 1, 1, 0.10)
	var border_w := 1.0
	if is_current and enabled:
		border = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.7)
		border_w = 1.5
		bg = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.08)
	elif not enabled:
		border = Color(1, 1, 1, 0.05)

	_apply_button_interaction_styles(button, bg, border, border_w, enabled)

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	button.add_child(pad)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 5)
	pad.add_child(col)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title_row)
	var title := _make_label(_MONTH_NAMES[month - 1], 22, _TEXT if enabled else _MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	if is_current and enabled:
		var current_tag := _make_label("THIS MONTH", 12, _ACCENT)
		current_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		title_row.add_child(current_tag)

	col.add_child(_make_label("Best Rank", 13, _MUTED))
	col.add_child(_make_label(
		DailyArchiveStatsScript.format_rank(int(summary.get("best_rank", 0))),
		22,
		_TEXT if enabled else _MUTED,
	))
	col.add_child(_make_label(
		DailyArchiveStatsScript.format_rank_day_line(
			summary.get("best_rank_date", {}),
			String(summary.get("best_rank_challenge_name", "")),
		),
		14,
		_MUTED,
	))
	col.add_child(_make_label(
		"Played  %s" % DailyArchiveStatsScript.format_played(
			int(summary.get("played", 0)),
			int(summary.get("valid", 0)),
		),
		15,
		_MUTED,
	))
	col.add_child(_make_label(
		"Best Score  %s" % DailyArchiveStatsScript.format_score(
			int(summary.get("best_daily_score", 0)),
		),
		15,
		_MUTED,
	))

	if enabled:
		var pressed_month: int = month
		button.pressed.connect(func() -> void: _open_month(pressed_month))

	return {
		"root": button,
		"month": month,
		"enabled": enabled,
		"summary": summary.duplicate(true),
	}


func _refresh_month_calendar() -> void:
	if _month_title_label != null:
		_month_title_label.text = "%s %d" % [_MONTH_NAMES[_view_month - 1], _view_year]
	_set_chrome_enabled(_month_prev_button, _can_shift_month(-1))
	_set_chrome_enabled(_month_next_button, _can_shift_month(1))

	while _day_grid.get_child_count() > 0:
		var child: Node = _day_grid.get_child(0)
		_day_grid.remove_child(child)
		child.free()
	_day_cell_data.clear()

	var scores: Dictionary = DailyChallengeSaveDataScript.load_scores()
	var first_weekday: int = _monday_first_weekday(_view_year, _view_month, 1)
	var days: int = _days_in_month(_view_year, _view_month)
	var slots: Array = []
	for _pad in range(first_weekday):
		slots.append(null)
	for day in range(1, days + 1):
		slots.append({"year": _view_year, "month": _view_month, "day": day})
	while slots.size() < _WEEK_ROWS * 7:
		slots.append(null)
	if slots.size() > _WEEK_ROWS * 7:
		slots.resize(_WEEK_ROWS * 7)

	for slot in slots:
		if slot == null:
			_day_grid.add_child(_make_empty_day_cell())
			continue
		var date: Dictionary = slot
		var selectable: bool = DailyChallengeGeneratorScript.can_select_date(date, _today)
		var is_today: bool = DailyChallengeGeneratorScript.is_same_date(date, _today)
		var is_selected: bool = DailyChallengeGeneratorScript.is_same_date(date, _selected)
		var config = DailyChallengeGeneratorScript.resolve_for_date(date)
		var daily_rank: int = DailyChallengeSaveDataScript.get_daily_rank(config.challenge_id, scores)
		var daily_score: int = DailyChallengeSaveDataScript.get_daily_score(config.challenge_id, scores)
		var personal_best: int = DailyChallengeSaveDataScript.get_personal_best(
			config.challenge_id,
			scores,
		)
		if (
			daily_rank <= 0
			and is_today
			and leaderboard_service != null
			and leaderboard_service.is_online()
		):
			var player = leaderboard_service.fetch_player_entry(String(config.leaderboard_id))
			if player != null:
				daily_rank = int(player.rank)
		var is_played: bool = (
			daily_score > 0
			or personal_best > 0
			or DailyChallengeSaveDataScript.get_attempts(config.challenge_id, scores) > 0
		)
		var cell := _make_day_cell(
			date,
			config.display_name,
			daily_rank,
			daily_score,
			personal_best,
			is_today,
			is_selected,
			not selectable,
			is_played,
		)
		_day_grid.add_child(cell["root"])
		_day_cell_data.append(cell)


func _make_day_cell(
	date: Dictionary,
	challenge_name: String,
	daily_rank: int,
	daily_score: int,
	personal_best: int,
	is_today: bool,
	is_selected: bool,
	disabled: bool,
	is_played: bool,
) -> Dictionary:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = _CELL_MIN
	button.disabled = disabled
	button.clip_contents = true

	var bg: Color = _CELL_BG
	var border: Color = Color(1, 1, 1, 0.08)
	var border_w := 1.0
	if disabled:
		bg = _CELL_DISABLED_BG
		border = Color(1, 1, 1, 0.04)
	elif is_selected:
		bg = _CELL_SELECTED_BG
		border = _ACCENT
		border_w = 1.5
	elif is_today:
		bg = _CELL_TODAY_BG
		border = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.75)
	elif is_played:
		bg = _CELL_PLAYED_BG
		border = Color(1, 1, 1, 0.14)

	_apply_button_interaction_styles(button, bg, border, border_w, not disabled)

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 7)
	pad.add_theme_constant_override("margin_right", 7)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	button.add_child(pad)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	pad.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var day_label := _make_label(
		str(int(date.get("day", 1))),
		18,
		_TEXT if not disabled else _MUTED,
	)
	day_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(day_label)
	if is_today:
		top.add_child(_make_label("TODAY", 12, _ACCENT))

	var short_name := challenge_name.strip_edges()
	if short_name.length() > 16:
		short_name = short_name.substr(0, 15) + "…"
	col.add_child(_make_label(short_name, 15, _TEXT if not disabled else _MUTED))
	col.add_child(_make_label(
		"Rk %s" % ("—" if daily_rank <= 0 else str(daily_rank)),
		14,
		_MUTED,
	))
	col.add_child(_make_label(
		"Day %s" % DailyArchiveStatsScript.format_score(daily_score),
		14,
		_MUTED,
	))
	col.add_child(_make_label(
		"PB %s" % DailyArchiveStatsScript.format_score(personal_best),
		14,
		_MUTED,
	))

	if not disabled:
		var pressed_date: Dictionary = date.duplicate()
		button.pressed.connect(func() -> void: _on_day_pressed(pressed_date))

	return {
		"root": button,
		"date": date.duplicate(),
		"enabled": not disabled,
	}


func _make_empty_day_cell() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = _CELL_MIN
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _open_month(month: int) -> bool:
	if not DailyChallengeGeneratorScript.can_browse_month(_view_year, month, _today):
		return false
	_view_month = month
	_show_month_calendar()
	return true


func _on_day_pressed(date: Dictionary) -> void:
	if not DailyChallengeGeneratorScript.can_select_date(date, _today):
		return
	_selected = date.duplicate()
	date_selected.emit(date.duplicate())
	close_calendar()


func _shift_year(delta: int) -> void:
	var next_year: int = _view_year + delta
	if not DailyChallengeGeneratorScript.can_browse_year(next_year, _today):
		return
	_view_year = next_year
	_year_scroll_position = 0.0
	_refresh_year_overview()
	if _month_scroll != null:
		_month_scroll.scroll_vertical = 0


func _shift_month(delta: int) -> void:
	if not _can_shift_month(delta):
		return
	var month: int = _view_month + delta
	var year: int = _view_year
	while month < 1:
		month += 12
		year -= 1
	while month > 12:
		month -= 12
		year += 1
	_view_year = year
	_view_month = month
	_refresh_month_calendar()


func _can_shift_month(delta: int) -> bool:
	var month: int = _view_month + delta
	var year: int = _view_year
	while month < 1:
		month += 12
		year -= 1
	while month > 12:
		month -= 12
		year += 1
	return DailyChallengeGeneratorScript.can_browse_month(year, month, _today)


func _clamp_year() -> void:
	if DailyChallengeGeneratorScript.can_browse_year(_view_year, _today):
		return
	_view_year = int(DailyChallengeGeneratorScript.get_archive_latest_date(_today).get("year", 1970))


func _on_dim_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		handle_back()


func _set_chrome_enabled(button: Button, enabled: bool) -> void:
	if button == null:
		return
	button.disabled = not enabled
	button.modulate = Color(1, 1, 1, 0.35) if not enabled else Color.WHITE


func _monday_first_weekday(year: int, month: int, day: int) -> int:
	var unix: int = Time.get_unix_time_from_datetime_dict({
		"year": year,
		"month": month,
		"day": day,
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	var dict: Dictionary = Time.get_datetime_dict_from_unix_time(unix)
	return (int(dict.get("weekday", 0)) + 6) % 7


func _days_in_month(year: int, month: int) -> int:
	return DailyArchiveStatsScript.days_in_month(year, month)


func _apply_button_interaction_styles(
	button: Button,
	bg: Color,
	border: Color,
	border_w: float,
	interactive: bool,
) -> void:
	button.add_theme_stylebox_override("normal", _card_style(bg, border, border_w))
	if interactive:
		## Clear hover highlight: brighter fill + accent border.
		button.add_theme_stylebox_override("hover", _card_style(
			Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.2),
			_ACCENT,
			2.0,
		))
		button.add_theme_stylebox_override("pressed", _card_style(
			Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.28),
			_ACCENT,
			2.0,
		))
		button.add_theme_stylebox_override("focus", _card_style(
			Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.12),
			Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.75),
			1.5,
		))
	else:
		button.add_theme_stylebox_override("hover", _card_style(bg, border, border_w))
		button.add_theme_stylebox_override("pressed", _card_style(bg, border, border_w))
		button.add_theme_stylebox_override("focus", _card_style(bg, border, border_w))
	button.add_theme_stylebox_override(
		"disabled",
		_card_style(_CARD_DISABLED_BG, Color(1, 1, 1, 0.05), 1.0),
	)


func _make_chrome_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(42, 38)
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_color", _MUTED)
	button.add_theme_color_override("font_hover_color", _ACCENT)
	button.add_theme_color_override("font_disabled_color", Color(_MUTED.r, _MUTED.g, _MUTED.b, 0.35))
	_apply_button_interaction_styles(
		button,
		Color(1, 1, 1, 0.03),
		Color(1, 1, 1, 0.08),
		1.0,
		true,
	)
	return button


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _card_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(ceil(border_width)))
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style
