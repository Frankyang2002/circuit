extends Resource
class_name PowerLineVisualStyle
## Power-line FLOW MARKER look only (colour, size, spacing).
## The dark power-line path itself is unchanged.
## Edit `res://resources/visual/power_line_visual_style.tres`.
## Quick colour switch — set `colour_preset`:
##   YELLOW = #F1DC72
##   CREAM  = #F0ECD8
##   GOLD   = #D9B95C
##   STEEL  = #C5CED2

const SCRIPT = preload("res://scripts/visual/power_line_visual_style.gd")
const RESOURCE_PATH := "res://resources/visual/power_line_visual_style.tres"

enum ColourPreset {
	YELLOW,
	CREAM,
	GOLD,
	STEEL,
}

const PRESET_YELLOW := Color("#F1DC72")
const PRESET_CREAM := Color("#F0ECD8")
const PRESET_GOLD := Color("#D9B95C")
const PRESET_STEEL := Color("#C5CED2")

@export_group("Colour Preset")
## Change this to swap the test marker colour.
@export var colour_preset: ColourPreset = ColourPreset.YELLOW:
	set(value):
		colour_preset = value
		power_line_flow_marker_colour = colour_for_preset(value)

@export_group("Flow Markers")
@export var power_line_flow_marker_colour: Color = PRESET_YELLOW
@export var power_line_flow_marker_length: float = 9.0
@export var power_line_flow_marker_thickness: float = 3.0
@export var power_line_flow_marker_spacing: float = 24.0

static var _cached: PowerLineVisualStyle = null


static func load_default() -> PowerLineVisualStyle:
	if _cached != null:
		return _cached
	if ResourceLoader.exists(RESOURCE_PATH):
		_cached = load(RESOURCE_PATH) as PowerLineVisualStyle
	if _cached == null:
		_cached = SCRIPT.new()
	return _cached


static func replace_cached_for_tests(style: PowerLineVisualStyle) -> void:
	_cached = style


static func colour_for_preset(preset: ColourPreset) -> Color:
	match preset:
		ColourPreset.CREAM:
			return PRESET_CREAM
		ColourPreset.GOLD:
			return PRESET_GOLD
		ColourPreset.STEEL:
			return PRESET_STEEL
		_:
			return PRESET_YELLOW


func flow_marker_colour() -> Color:
	return power_line_flow_marker_colour


func flow_marker_length() -> float:
	return maxf(0.5, power_line_flow_marker_length)


func flow_marker_thickness() -> float:
	return maxf(0.5, power_line_flow_marker_thickness)


func flow_marker_spacing() -> float:
	return maxf(1.0, power_line_flow_marker_spacing)
