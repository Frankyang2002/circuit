extends Control
class_name DailySetupPanel

signal back_requested
signal start_requested(config)

const DailyChallengeGeneratorScript = preload("../run/daily_challenge_generator.gd")
const DailyChallengeSaveDataScript = preload("../run/daily_challenge_save_data.gd")
const DailyLeaderboardServiceScript = preload("../run/daily_leaderboard_service.gd")
const DailyArchiveCalendarScript = preload("daily_archive_calendar.gd")
const FreePlayMapPreviewScript = preload("free_play_map_preview.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const DailyColourMappingScript = preload("../run/daily_colour_mapping.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
const _ACCENT := GlobalColoursScript.TIER_FILL[3]
const _ROW_A := Color(1.0, 1.0, 1.0, 0.04)
const _ROW_B := Color(1.0, 1.0, 1.0, 0.0)
const _PLAYER_ROW_BG := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.16)
const _PLAYER_ROW_BORDER := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.55)
const _CENTER_CORRIDOR := 240.0
const _LEADERBOARD_ROWS := 10
const _RANK_WIDTH := 52.0
const _SCORE_WIDTH := 110.0
const _PREVIEW_MIN_HEIGHT := 320.0
const _TITLE_SIZE := 24
const _STATUS_SIZE := 16
const _HEADER_SIZE := 17
const _ROW_SIZE := 20
const _PLAYER_ROW_SIZE := 21
const _ROW_HEIGHT := 42.0
const _PLAYER_ROW_HEIGHT := 48.0

var challenge_config = null
var leaderboard_service = null
var _date_dict: Dictionary = {}
var _today_dict: Dictionary = {}
var _power_anchor: Control
var _back_button: Button
var _start_button: Button
var _archive_button: Button
var _archive_calendar = null
var _preview = null
var _preview_frame: PanelContainer
var _date_label: Label
var _title_label: Label
var _status_badge: Label
var _archive_note: Label
var _map_label: Label
var _daily_rank_label: Label
var _daily_score_label: Label
var _personal_best_label: Label
var _rules_box: VBoxContainer
var _leaderboard_status: Label
var _leaderboard_practice_note: Label
var _leaderboard_rows: Array = [] ## Array of {rank, name, score, panel}
var _player_rank_label: Label
var _player_name_label: Label
var _player_score_label: Label
var _player_row_panel: PanelContainer
var _leaderboard_scroll: ScrollContainer
var _starting: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	leaderboard_service = DailyLeaderboardServiceScript.create_default()
	_build_ui()
	refresh_for_today()


func get_power_anchor_global() -> Vector2:
	if _power_anchor != null:
		return _power_anchor.get_global_rect().get_center()
	return global_position + Vector2(size.x * 0.5, size.y * 0.14)


func get_power_drop_target_global() -> Vector2:
	if _start_button != null:
		return _start_button.get_global_rect().get_center()
	return get_power_anchor_global()


func is_starting() -> bool:
	return _starting


func refresh_for_today() -> void:
	_today_dict = DailyChallengeGeneratorScript.local_date_dict()
	_date_dict = {
		"year": int(_today_dict.get("year", 1970)),
		"month": int(_today_dict.get("month", 1)),
		"day": int(_today_dict.get("day", 1)),
	}
	challenge_config = DailyChallengeGeneratorScript.resolve_for_date(_date_dict)
	_starting = false
	_refresh_all()


func reload_challenge() -> void:
	## Called when entering the Daily screen — default selection is always today.
	close_archive()
	refresh_for_today()


## Normal archive selection. Rejects future dates. Returns false if rejected.
func select_challenge_date(date: Dictionary) -> bool:
	_today_dict = DailyChallengeGeneratorScript.local_date_dict()
	if not DailyChallengeGeneratorScript.can_select_date(date, _today_dict):
		return false
	_date_dict = {
		"year": int(date.get("year", 1970)),
		"month": int(date.get("month", 1)),
		"day": int(date.get("day", 1)),
	}
	challenge_config = DailyChallengeGeneratorScript.resolve_for_date(_date_dict)
	_starting = false
	_refresh_all()
	return true


## Debug helper: select any non-future date.
func debug_select_date(date: Dictionary) -> bool:
	return select_challenge_date(date)


func open_archive() -> void:
	if _archive_calendar == null:
		return
	_today_dict = DailyChallengeGeneratorScript.local_date_dict()
	_archive_calendar.leaderboard_service = leaderboard_service
	_archive_calendar.open_for(_date_dict, _today_dict)


func close_archive() -> void:
	if _archive_calendar != null and _archive_calendar.is_open():
		_archive_calendar.close_calendar()


func is_archive_open() -> bool:
	return _archive_calendar != null and _archive_calendar.is_open()


func is_selected_today() -> bool:
	if _date_dict.is_empty():
		return false
	var today: Dictionary = (
		_today_dict if not _today_dict.is_empty() else DailyChallengeGeneratorScript.local_date_dict()
	)
	return DailyChallengeGeneratorScript.is_same_date(_date_dict, today)


func is_selected_leaderboard_eligible() -> bool:
	## UI preview of eligibility; the run stores the real flag at bootstrap time.
	return is_selected_today()


func get_selected_date_dict() -> Dictionary:
	return _date_dict.duplicate()


func handle_input(event: InputEvent) -> bool:
	if is_archive_open():
		if event.is_action_pressed("ui_cancel"):
			if _archive_calendar != null and _archive_calendar.has_method("handle_back"):
				_archive_calendar.handle_back()
			else:
				close_archive()
			return true
		return true
	if event.is_action_pressed("ui_accept"):
		_on_start_pressed()
		return true
	return false


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_leaderboard_rows.clear()

	var margin := MarginContainer.new()
	margin.name = "Root"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var top := Control.new()
	top.custom_minimum_size = Vector2(0, 72)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(top)

	_power_anchor = Control.new()
	_power_anchor.name = "PowerAnchor"
	_power_anchor.custom_minimum_size = Vector2(48, 48)
	_power_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_anchor.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_power_anchor.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_power_anchor.offset_left = -24
	_power_anchor.offset_right = 24
	_power_anchor.offset_top = 16
	_power_anchor.offset_bottom = 64
	top.add_child(_power_anchor)

	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 0)
	root.add_child(columns)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.05
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 8)
	columns.add_child(left_col)

	var corridor := Control.new()
	corridor.custom_minimum_size = Vector2(_CENTER_CORRIDOR, 0)
	corridor.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	corridor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(corridor)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	columns.add_child(right_col)

	_build_leaderboard_column(left_col)
	_build_challenge_column(right_col)

	var bottom := Control.new()
	bottom.custom_minimum_size = Vector2(0, 64)
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(bottom)

	_back_button = Button.new()
	_back_button.text = "BACK\n▽"
	_back_button.flat = true
	_back_button.focus_mode = Control.FOCUS_ALL
	_back_button.add_theme_font_size_override("font_size", 20)
	_back_button.add_theme_color_override("font_color", _MUTED)
	_back_button.add_theme_color_override("font_hover_color", _ACCENT)
	_apply_button_hover_style(_back_button)
	_back_button.custom_minimum_size = Vector2(120, 58)
	_back_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_back_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_back_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_back_button.offset_left = -60
	_back_button.offset_right = 60
	_back_button.offset_top = -58
	_back_button.offset_bottom = 0
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	bottom.add_child(_back_button)

	_archive_calendar = DailyArchiveCalendarScript.new()
	_archive_calendar.name = "DailyArchiveCalendar"
	_archive_calendar.leaderboard_service = leaderboard_service
	_archive_calendar.date_selected.connect(_on_archive_date_selected)
	add_child(_archive_calendar)


func _build_leaderboard_column(left_col: VBoxContainer) -> void:
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	left_col.add_child(header_row)

	var title := _make_label("LEADERBOARD", _TITLE_SIZE, _MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(title)

	_leaderboard_status = _make_label("", _STATUS_SIZE, _MUTED)
	_leaderboard_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header_row.add_child(_leaderboard_status)

	_leaderboard_practice_note = _make_label(
		"Leaderboard unavailable for practice runs",
		13,
		_MUTED,
	)
	_leaderboard_practice_note.visible = false
	left_col.add_child(_leaderboard_practice_note)

	left_col.add_child(_make_leaderboard_header_row())

	## Pinned player row stays fixed above the scrollable board.
	var pinned := _make_leaderboard_row_controls(false, true)
	left_col.add_child(pinned["panel"])
	_player_row_panel = pinned["panel"]
	_player_rank_label = pinned["rank"]
	_player_name_label = pinned["name"]
	_player_score_label = pinned["score"]
	_set_row_texts(pinned, "—", "YOU", "—")

	_leaderboard_scroll = ScrollContainer.new()
	_leaderboard_scroll.name = "LeaderboardScroll"
	_leaderboard_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leaderboard_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_leaderboard_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_leaderboard_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	left_col.add_child(_leaderboard_scroll)

	var rows_box := VBoxContainer.new()
	rows_box.name = "LeaderboardRows"
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 3)
	_leaderboard_scroll.add_child(rows_box)

	for index in range(_LEADERBOARD_ROWS):
		var row_data := _make_leaderboard_row(index + 1, index % 2 == 0)
		rows_box.add_child(row_data["panel"])
		_leaderboard_rows.append(row_data)


func _build_challenge_column(right_col: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	right_col.add_child(header)

	var header_label := _make_label("DAILY CHALLENGE", 16, _MUTED)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_label)

	_archive_button = Button.new()
	_archive_button.text = "Archive"
	_archive_button.flat = true
	_archive_button.focus_mode = Control.FOCUS_ALL
	_archive_button.custom_minimum_size = Vector2(88, 28)
	_archive_button.add_theme_font_size_override("font_size", 18)
	_archive_button.add_theme_color_override("font_color", _MUTED)
	_archive_button.add_theme_color_override("font_hover_color", _ACCENT)
	_apply_button_hover_style(_archive_button)
	_archive_button.pressed.connect(open_archive)
	header.add_child(_archive_button)

	_date_label = _make_label("—", 17, _ACCENT)
	right_col.add_child(_date_label)
	_title_label = _make_label("GRIDLOCK", 30, _TEXT)
	right_col.add_child(_title_label)
	_status_badge = _make_label("TODAY · OFFICIAL", 15, _ACCENT)
	right_col.add_child(_status_badge)
	_archive_note = _make_label(
		"Archived runs do not submit to the official leaderboard.",
		13,
		_MUTED,
	)
	_archive_note.visible = false
	right_col.add_child(_archive_note)

	_preview_frame = PanelContainer.new()
	_preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_frame.size_flags_stretch_ratio = 3.2
	_preview_frame.custom_minimum_size = Vector2(0, _PREVIEW_MIN_HEIGHT)
	_preview_frame.add_theme_stylebox_override(
		"panel",
		_card_style(Color(1, 1, 1, 0.035), _ACCENT, 1.0),
	)
	right_col.add_child(_preview_frame)

	var preview_pad := MarginContainer.new()
	preview_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_pad.add_theme_constant_override("margin_left", 10)
	preview_pad.add_theme_constant_override("margin_right", 10)
	preview_pad.add_theme_constant_override("margin_top", 10)
	preview_pad.add_theme_constant_override("margin_bottom", 10)
	_preview_frame.add_child(preview_pad)

	_preview = FreePlayMapPreviewScript.new()
	_preview.name = "MapPreview"
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_pad.add_child(_preview)

	_map_label = _make_label("Map: —", 17, _TEXT)
	right_col.add_child(_map_label)
	_daily_rank_label = _make_label("Daily Rank: —", 16, _MUTED)
	right_col.add_child(_daily_rank_label)
	_daily_score_label = _make_label("Daily Score: —", 16, _MUTED)
	right_col.add_child(_daily_score_label)
	_personal_best_label = _make_label("Personal Best: —", 16, _MUTED)
	right_col.add_child(_personal_best_label)

	_rules_box = VBoxContainer.new()
	_rules_box.add_theme_constant_override("separation", 2)
	right_col.add_child(_rules_box)

	_start_button = Button.new()
	_start_button.text = "START   ◆"
	_start_button.flat = true
	_start_button.focus_mode = Control.FOCUS_ALL
	_start_button.custom_minimum_size = Vector2(0, 48)
	_start_button.add_theme_font_size_override("font_size", 24)
	_start_button.add_theme_color_override("font_color", _TEXT)
	_start_button.add_theme_color_override("font_hover_color", _ACCENT)
	_apply_button_hover_style(_start_button)
	_start_button.pressed.connect(_on_start_pressed)
	right_col.add_child(_start_button)


func _make_leaderboard_header_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 30)
	var rank := _make_label("#", _HEADER_SIZE, _MUTED)
	rank.custom_minimum_size = Vector2(_RANK_WIDTH, 0)
	row.add_child(rank)
	var player := _make_label("PLAYER", _HEADER_SIZE, _MUTED)
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(player)
	var score := _make_label("SCORE", _HEADER_SIZE, _MUTED)
	score.custom_minimum_size = Vector2(_SCORE_WIDTH, 0)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(score)
	return row


func _make_leaderboard_row(rank: int, shaded: bool) -> Dictionary:
	var data := _make_leaderboard_row_controls(shaded, false)
	_set_row_texts(data, str(rank), "—", "—")
	return data


func _make_leaderboard_row_controls(shaded: bool, is_player_row: bool = false) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, _PLAYER_ROW_HEIGHT if is_player_row else _ROW_HEIGHT)
	if is_player_row:
		panel.add_theme_stylebox_override(
			"panel",
			_card_style(_PLAYER_ROW_BG, _PLAYER_ROW_BORDER, 1.0),
		)
	else:
		panel.add_theme_stylebox_override(
			"panel",
			_card_style(_ROW_A if shaded else _ROW_B, Color(1, 1, 1, 0.0), 0.0),
		)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(pad)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	pad.add_child(row)

	var font_size: int = _PLAYER_ROW_SIZE if is_player_row else _ROW_SIZE
	var text_colour: Color = _TEXT
	var rank_label := _make_label("—", font_size, text_colour)
	rank_label.custom_minimum_size = Vector2(_RANK_WIDTH, 0)
	rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(rank_label)

	var name_label := _make_label("—", font_size, text_colour)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)

	var score_label := _make_label("—", font_size, text_colour)
	score_label.custom_minimum_size = Vector2(_SCORE_WIDTH, 0)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(score_label)

	return {
		"panel": panel,
		"rank": rank_label,
		"name": name_label,
		"score": score_label,
	}


func _set_row_texts(row_data: Dictionary, rank_text: String, name_text: String, score_text: String) -> void:
	var rank_label: Label = row_data.get("rank")
	var name_label: Label = row_data.get("name")
	var score_label: Label = row_data.get("score")
	if rank_label != null:
		rank_label.text = rank_text
	if name_label != null:
		name_label.text = name_text
	if score_label != null:
		score_label.text = score_text


func _refresh_all() -> void:
	if challenge_config == null:
		return
	var selected_today: bool = is_selected_today()
	if _date_label != null:
		_date_label.text = DailyChallengeGeneratorScript.format_date_label(_date_dict)
	if _title_label != null:
		_title_label.text = challenge_config.display_name
	if _status_badge != null:
		_status_badge.text = "TODAY · OFFICIAL" if selected_today else "ARCHIVED CHALLENGE"
		_status_badge.add_theme_color_override("font_color", _ACCENT if selected_today else _MUTED)
	if _archive_note != null:
		_archive_note.visible = not selected_today
	var map_config = MapCatalog.config_from_entry(MapCatalog.get_entry(challenge_config.map_id))
	var map_name := String(challenge_config.map_id)
	var entities: Array = _preview_starting_entities(challenge_config, map_config)
	var preview_map = DailyColourMappingScript.map_for_challenge(challenge_config)
	if preview_map == null and map_config != null:
		preview_map = map_config.map_definition
	if map_config != null:
		map_name = map_config.get_display_name()
		if _preview != null:
			_preview.configure(preview_map, entities)
	if _map_label != null:
		_map_label.text = "Map: %s" % map_name
	var challenge_id: StringName = challenge_config.challenge_id
	var daily_rank: int = DailyChallengeSaveDataScript.get_daily_rank(challenge_id)
	var daily_score: int = DailyChallengeSaveDataScript.get_daily_score(challenge_id)
	var personal_best: int = DailyChallengeSaveDataScript.get_personal_best(challenge_id)
	if _daily_rank_label != null:
		_daily_rank_label.text = "Daily Rank: %s" % (str(daily_rank) if daily_rank > 0 else "—")
	if _daily_score_label != null:
		_daily_score_label.text = (
			"Daily Score: %s" % (_format_score(daily_score) if daily_score > 0 else "—")
		)
	if _personal_best_label != null:
		_personal_best_label.text = (
			"Personal Best: %s" % (_format_score(personal_best) if personal_best > 0 else "—")
		)
	_refresh_rules()
	_refresh_leaderboard()
	if _start_button != null:
		_start_button.disabled = _starting
		_start_button.modulate = Color(1, 1, 1, 0.45) if _starting else Color.WHITE


func _refresh_rules() -> void:
	if _rules_box == null:
		return
	for child in _rules_box.get_children():
		child.queue_free()
	if challenge_config == null:
		return
	## Keep rules compact so the large preview stays dominant.
	var shown: int = 0
	for line in challenge_config.rule_lines:
		if shown >= 4:
			break
		_rules_box.add_child(_make_label(String(line), 16, _MUTED))
		shown += 1


func _refresh_leaderboard() -> void:
	## Always keep the structured rows; fill from provider when available.
	for index in range(_leaderboard_rows.size()):
		var row_data: Dictionary = _leaderboard_rows[index]
		_set_row_texts(row_data, str(index + 1), "—", "—")

	var leaderboard_id := ""
	if challenge_config != null:
		leaderboard_id = String(challenge_config.leaderboard_id)

	var selected_today: bool = is_selected_today()
	var online: bool = (
		selected_today
		and leaderboard_service != null
		and leaderboard_service.is_online()
	)
	if _leaderboard_practice_note != null:
		_leaderboard_practice_note.visible = not selected_today
	if _leaderboard_status != null:
		if not selected_today:
			_leaderboard_status.text = "ARCHIVED"
		elif online:
			_leaderboard_status.text = ""
		else:
			_leaderboard_status.text = "Offline"

	if online:
		var entries: Array = leaderboard_service.fetch_top_entries(leaderboard_id, _LEADERBOARD_ROWS)
		for index in range(mini(entries.size(), _leaderboard_rows.size())):
			var entry = entries[index]
			if entry == null:
				continue
			var rank_text := str(entry.rank) if int(entry.rank) > 0 else str(index + 1)
			var name_text := String(entry.display_name)
			if name_text.is_empty():
				name_text = "—"
			var score_text := _format_score(int(entry.score)) if int(entry.score) > 0 else "—"
			_set_row_texts(_leaderboard_rows[index], rank_text, name_text, score_text)

	_refresh_player_row(leaderboard_id, online, selected_today)


func _refresh_player_row(leaderboard_id: String, online: bool, selected_today: bool = true) -> void:
	var local_best: int = 0
	if challenge_config != null:
		local_best = DailyChallengeSaveDataScript.get_personal_best(challenge_config.challenge_id)

	var row := {
		"rank": _player_rank_label,
		"name": _player_name_label,
		"score": _player_score_label,
	}

	if selected_today and online and leaderboard_service != null:
		var player = leaderboard_service.fetch_player_entry(leaderboard_id)
		if player != null:
			var rank_text := str(player.rank) if int(player.rank) > 0 else "—"
			var name_text := String(player.display_name)
			if name_text.is_empty():
				name_text = "YOU"
			var score_text := _format_score(int(player.score)) if int(player.score) > 0 else "—"
			_set_row_texts(row, rank_text, name_text, score_text)
			return

	## Offline / archived: keep local personal best visible without inventing a rank.
	if local_best > 0:
		_set_row_texts(row, "—", "YOU", _format_score(local_best))
		return

	_set_row_texts(row, "—", "YOU", "—")


func _preview_starting_entities(challenge, map_config) -> Array:
	if challenge != null and not challenge.starting_entities.is_empty():
		if challenge.has_method("copy_starting_entities"):
			return challenge.copy_starting_entities()
	return _starting_entities_for_preview(
		map_config,
		int(challenge.starting_sink_tier) if challenge != null else 1,
	)


func _starting_entities_for_preview(map_config, sink_tier: int) -> Array:
	var entities: Array = []
	if map_config == null:
		return entities
	var tier: int = EnergyTier.clamp_energy_tier(sink_tier)
	for entity in map_config.starting_entities:
		if entity == null:
			continue
		var copy := StartingEntityPlacementScript.new()
		copy.entity_type = entity.entity_type
		copy.tier = (
			tier
			if entity.entity_type == StartingEntityPlacementScript.EntityType.SINK
			else entity.tier
		)
		copy.cell_x = entity.cell_x
		copy.cell_y = entity.cell_y
		copy.cell_layer = entity.cell_layer
		copy.is_universal = entity.is_universal
		copy.initial_powered_duration = entity.initial_powered_duration
		copy.initial_request_deadline = entity.initial_request_deadline
		copy.initial_demand_delay = entity.initial_demand_delay
		copy.transformer_direction = entity.transformer_direction
		copy.is_fixed_infrastructure = entity.is_fixed_infrastructure
		entities.append(copy)
	return entities


func _on_archive_date_selected(date: Dictionary) -> void:
	select_challenge_date(date)


func _on_start_pressed() -> void:
	if _starting or challenge_config == null or is_archive_open():
		return
	_starting = true
	_refresh_all()
	start_requested.emit(challenge_config.duplicate_config())


func _format_score(score: int) -> String:
	var text := str(score)
	var result := ""
	var count := 0
	for i in range(text.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			result = "," + result
		result = text[i] + result
		count += 1
	return result


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _apply_button_hover_style(button: Button) -> void:
	if button == null:
		return
	button.add_theme_stylebox_override("normal", _card_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1.0))
	button.add_theme_stylebox_override(
		"hover",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.18), _ACCENT, 1.5),
	)
	button.add_theme_stylebox_override(
		"pressed",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.26), _ACCENT, 1.5),
	)
	button.add_theme_stylebox_override(
		"focus",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.1), Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.7), 1.0),
	)


func _card_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(border_width))
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style
