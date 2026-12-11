extends VBoxContainer
## Pause-menu reference for current effective power-tier stats.
class_name PauseRunReference

const PacketMovementConfig = preload("../../sim/packet/packet_movement_config.gd")
const EnergyTier = preload("../../sim/energy/energy_tier.gd")
const UpgradeDisplayText = preload("../../upgrades/upgrade_display_text.gd")
const UpgradeModifiers = preload("../../upgrades/upgrade_modifiers.gd")
const TierVisuals = preload("../../visual/tier_visuals.gd")
const GameBalance = preload("../../balance/game_balance.gd")
const CampaignStarMath = preload("../../level/campaign_star_math.gd")
const CampaignStarIcons = preload("../campaign_star_icons.gd")
const UiTypeScale = preload("../ui_type_scale.gd")
const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")

const _TEXT := Color("#E6EBF2")
const _HEADER := Color("#68778B")
const _ROW_A := Color(1, 1, 1, 0.03)
const _ROW_B := Color(1, 1, 1, 0.06)
const _STAR_MET := Color("#E0C65A")
const _STAR_NEXT := Color("#E6EBF2")
const _STAR_LOCKED := Color("#68778B")
const _PAUSE_STAR_ICON_SIZE := 28.0

const _NAME_WIDTH := 140.0
const _STAT_MIN_WIDTH := 86.0

var _tier_rows: Array[Dictionary] = []
var _star_section: VBoxContainer = null
var _star_score_label: Label = null
var _star_value_labels: Array[Label] = []
var _star_icon_rows: Array[HBoxContainer] = []


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func refresh_from_simulation(sim) -> void:
	_refresh_star_thresholds(sim)
	_refresh_tier_table(sim)


func _build() -> void:
	_star_section = _build_star_section()
	add_child(_star_section)
	add_child(_section_caption("POWER TIERS"))
	add_child(_build_tier_table())
	_refresh_star_thresholds(null)
	_refresh_tier_table(null)


func _build_star_section() -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = "PauseStarThresholds"
	section.add_theme_constant_override("separation", 8)
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var caption := _section_caption("CAMPAIGN STARS")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(caption)
	_star_score_label = Label.new()
	_star_score_label.text = "Score  0"
	_star_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_star_score_label.add_theme_font_size_override("font_size", UiTypeScale.LABEL)
	_star_score_label.add_theme_color_override("font_color", _TEXT)
	_star_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_star_score_label)
	section.add_child(header)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for star in [1, 2, 3]:
		row.add_child(_star_threshold_cell(star))
	section.add_child(row)
	return section


func _star_threshold_cell(star: int) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_theme_constant_override("separation", 6)
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 2)
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	CampaignStarIcons.apply_threshold_icons(
		icons,
		star,
		false,
		_PAUSE_STAR_ICON_SIZE,
		_STAR_LOCKED,
	)
	cell.add_child(icons)
	_star_icon_rows.append(icons)
	var label := Label.new()
	label.name = "StarScore%d" % star
	label.text = "—"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", UiTypeScale.LABEL)
	label.add_theme_color_override("font_color", _STAR_LOCKED)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(label)
	_star_value_labels.append(label)
	return cell


func _section_caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", UiTypeScale.CAPTION)
	label.add_theme_color_override("font_color", _HEADER)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_tier_table() -> VBoxContainer:
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 2)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table.add_child(_tier_header_row())
	for tier in EnergyTier.all_tiers():
		table.add_child(_tier_row(tier))
	return table


func _tier_header_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_header_cell("", _NAME_WIDTH, false))
	row.add_child(_header_cell("PRODUCTION\nTIME", _STAT_MIN_WIDTH, true))
	row.add_child(_header_cell("PACKET\nSPEED", _STAT_MIN_WIDTH, true))
	row.add_child(_header_cell("INFRA\nEFFICIENCY", _STAT_MIN_WIDTH, true))
	row.add_child(_header_cell("POWER\nDURATION", _STAT_MIN_WIDTH, true))
	row.add_child(_header_cell("SCORE", _STAT_MIN_WIDTH, true))
	return row


func _tier_row(tier: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = _ROW_A if tier % 2 == 1 else _ROW_B
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	row.add_child(_tier_identity(tier))
	var prod := _value_cell("", _STAT_MIN_WIDTH)
	var speed := _value_cell("", _STAT_MIN_WIDTH)
	var infra := _value_cell("", _STAT_MIN_WIDTH)
	var duration := _value_cell("", _STAT_MIN_WIDTH)
	var score := _value_cell("", _STAT_MIN_WIDTH)
	row.add_child(prod)
	row.add_child(speed)
	row.add_child(infra)
	row.add_child(duration)
	row.add_child(score)
	_tier_rows.append({
		"tier": tier,
		"prod": prod,
		"speed": speed,
		"infra": infra,
		"duration": duration,
		"score": score,
	})
	return panel


func _tier_identity(tier: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.custom_minimum_size = Vector2(_NAME_WIDTH, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = 1.35
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = TierVisuals.packet_texture(tier)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	var name_label := Label.new()
	name_label.text = UpgradeDisplayText.get_tier_display_name(tier)
	name_label.add_theme_font_size_override("font_size", UiTypeScale.BODY)
	name_label.add_theme_color_override("font_color", GlobalColoursScript.tier_highlight(tier))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)
	return box


func _header_cell(text: String, width: float, expand: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if text != "" else HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.add_theme_font_size_override("font_size", UiTypeScale.META)
	label.add_theme_color_override("font_color", _HEADER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _value_cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", UiTypeScale.BODY)
	label.add_theme_color_override("font_color", _TEXT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _refresh_star_thresholds(sim) -> void:
	if _star_section == null:
		return
	if not _should_show_star_thresholds(sim):
		_star_section.hide()
		return
	var thresholds := _star_thresholds_from_sim(sim)
	var score: int = _current_score_from_sim(sim)
	var earned: int = CampaignStarMath.stars_for_score(
		score,
		thresholds[0],
		thresholds[1],
		thresholds[2],
	)
	_star_score_label.text = "Score  %d" % score
	for i in range(_star_value_labels.size()):
		var label: Label = _star_value_labels[i]
		var star: int = i + 1
		var threshold: int = thresholds[i]
		var met: bool = earned >= star
		var is_next: bool = (not met) and earned + 1 == star
		label.text = str(threshold) if threshold > 0 else "—"
		var colour: Color = _STAR_LOCKED
		var icon_modulate: Color = CampaignStarIcons.UNEARNED_MODULATE
		if met:
			colour = _STAR_MET
			icon_modulate = CampaignStarIcons.ACHIEVED_MODULATE
		elif is_next:
			colour = _STAR_NEXT
			icon_modulate = Color(0.82, 0.86, 0.92, 0.85)
		label.add_theme_color_override("font_color", colour)
		if i < _star_icon_rows.size():
			CampaignStarIcons.apply_threshold_icons(
				_star_icon_rows[i],
				star,
				met,
				_PAUSE_STAR_ICON_SIZE,
				icon_modulate,
			)
	_star_section.show()


func _should_show_star_thresholds(sim) -> bool:
	if _is_non_star_mode(sim):
		return false
	var thresholds := _star_thresholds_from_sim(sim)
	if thresholds.size() != 3:
		return false
	return CampaignStarMath.validate_thresholds(thresholds[0], thresholds[1], thresholds[2])


func _is_non_star_mode(sim) -> bool:
	if sim == null or not ("run_director" in sim) or sim.run_director == null:
		return false
	var director = sim.run_director
	if director.has_method("is_free_play_run") and director.is_free_play_run():
		return true
	if director.has_method("is_daily_run") and director.is_daily_run():
		return true
	return false


func _star_thresholds_from_sim(sim) -> PackedInt32Array:
	if sim == null or not ("run_director" in sim) or sim.run_director == null:
		return PackedInt32Array()
	var config = sim.run_director.config
	if config == null:
		return PackedInt32Array()
	return PackedInt32Array([
		int(config.star_1_score),
		int(config.star_2_score),
		int(config.star_3_score),
	])


func _current_score_from_sim(sim) -> int:
	if sim != null and "progression_system" in sim and sim.progression_system != null:
		return int(sim.progression_system.total_progress)
	return 0


func _refresh_tier_table(sim) -> void:
	var modifiers := _modifiers_from_sim(sim)
	var score_config := _score_config_from_sim(sim)
	for row in _tier_rows:
		var tier: int = int(row.get("tier", 1))
		var production_label: Label = row["prod"] as Label
		var speed_label: Label = row["speed"] as Label
		var infra_label: Label = row["infra"] as Label
		var duration_label: Label = row["duration"] as Label
		var score_label: Label = row["score"] as Label
		var production_duration: float = modifiers.get_production_duration(tier, 0, false)
		var packet_speed: float = modifiers.get_effective_packet_speed(tier)
		production_label.text = UpgradeDisplayText.format_seconds(production_duration)
		speed_label.text = _format_multiplier(packet_speed / PacketMovementConfig.base_speed_cells_per_second(1))
		infra_label.text = _format_multiplier(modifiers.get_infrastructure_efficiency(tier))
		duration_label.text = UpgradeDisplayText.format_seconds(
			modifiers.get_powered_duration_for_tier(tier)
		)
		var base_score: int = score_config.get_score_value_for_tier(tier)
		var score_value: float = float(base_score) * modifiers.get_packet_score_multiplier_for_tier(tier)
		score_label.text = "%.1f" % score_value


func _score_config_from_sim(_sim) -> GameBalance:
	return GameBalance.load_default()


func _modifiers_from_sim(sim) -> UpgradeModifiers:
	if sim != null and "upgrade_service" in sim and sim.upgrade_service != null:
		if sim.upgrade_service.modifiers != null:
			return sim.upgrade_service.modifiers
	var modifiers := UpgradeModifiers.new()
	modifiers.configure(_state_from_sim(sim), null, null)
	return modifiers


func _state_from_sim(sim):
	if sim != null and "upgrade_service" in sim and sim.upgrade_service != null:
		return sim.upgrade_service.state
	return null


func _format_multiplier(value: float) -> String:
	if is_equal_approx(value, snapped(value, 0.1)):
		return "%.1f×" % value
	return "%.2f×" % value
