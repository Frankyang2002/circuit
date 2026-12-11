extends Node

## ---------------------------------------------------------------------------
## UI / HUD palette tokens (dark navy strategy aesthetic)
## ---------------------------------------------------------------------------
const BG_APP := Color("#0F1724")
const BG_PANEL := Color("#151E2D")
const BG_PANEL_SECONDARY := Color("#1B2534")
const BG_PANEL_RAISED := Color("#202B3A")
const BG_INVENTORY := Color("#121A28")

const BORDER := Color("#344154")
const BORDER_STRONG := Color("#46556A")
const BORDER_SUBTLE := Color(180.0 / 255.0, 195.0 / 255.0, 215.0 / 255.0, 0.10)
const BORDER_INVENTORY_TOP := Color("#2E3B4E")

const TEXT_PRIMARY := Color("#E6EBF2")
const TEXT_SECONDARY := Color("#98A6B8")
const TEXT_MUTED := Color("#68778B")

const ACCENT_GREEN := Color("#91AE68")
const ACCENT_GREEN_BRIGHT := Color("#A5C779")
const ACCENT_GREEN_DARK := Color("#465C39")
const ACCENT_GREEN_HOVER := Color(145.0 / 255.0, 174.0 / 255.0, 104.0 / 255.0, 0.10)

const ACCENT_YELLOW := Color("#E0C65A")
const ACCENT_DANGER := Color("#C96A63")

## Speed control accent — desaturated blue so it doesn't clash with olive green.
const ACCENT_SPEED := Color("#5B7FA3")
const ACCENT_SPEED_DIM := Color("#243140")

## Inventory slot surfaces.
const SLOT_BG := Color("#223041")
const SLOT_BG_HOVER := Color("#2B394A")
const SLOT_BG_SELECTED := Color("#2A3830")
const SLOT_BORDER := Color("#3B495D")
const SLOT_BORDER_HOVER := Color("#60764E")
const SLOT_BADGE_BG := Color("#111827")
const SLOT_BADGE_BORDER := Color("#435065")

## ---------------------------------------------------------------------------
## Wire visuals — uniform dark olive infrastructure (one consistent material).
## ---------------------------------------------------------------------------
const WIRE_SHEATH := Color("#263228")
const WIRE_CORE := Color("#46583D")
const WIRE_HIGHLIGHT := Color(145.0 / 255.0, 174.0 / 255.0, 104.0 / 255.0, 0.16)
const WIRE_HOVER := Color("#5C704D")
const WIRE_NODE := Color("#788A60")
const WIRE_NODE_RING := Color("#46583D")
const WIRE_FAST_CORE := Color("#71885D")
## Moving electricity dots — light muted green, small and restrained.
const WIRE_FLOW_PELLET := Color(168.0 / 255.0, 190.0 / 255.0, 120.0 / 255.0, 0.85)
## Optional static cable studs (if used) — darker / smaller than moving flow.
const WIRE_FLOW_PELLET_STATIC := Color("#71805C")
const WIRE_PREVIEW_VALID := Color("#A5C779")
const WIRE_PREVIEW_INVALID := Color("#C96A63")

const ZONE_FILL_ALPHA := 0.55
const ZONE_OUTLINE_ALPHA := 0.9
const ZONE_PREVIEW_FILL_ALPHA := 0.35
const ZONE_PREVIEW_OUTLINE_ALPHA := 0.9

## Energy tier palette — outline, fill, highlight per tier.
## Tiers 1–5 match EnergyTier colours.
## Tier 6 (Yellow) is the Universal Generator zone.
## Tier 7 (Purple) is the transformer zone.
const TIER_NAMES: Dictionary = {
	1: "Green",
	2: "Dark Blue",
	3: "Cyan",
	4: "Orange",
	5: "Red",
	6: "Yellow",
	7: "Purple",
}

const TIER_OUTLINE: Dictionary = {
	1: Color("133d00ff"),
	2: Color("003273ff"),
	3: Color("005366ff"),
	4: Color("732c00ff"),
	5: Color("960000ff"),
	6: Color("704f00ff"),
	7: Color("3d2458ff"),
}

const TIER_FILL: Dictionary = {
	1: Color("ced6c1ff"),
	2: Color("6586a8ff"),
	3: Color("9dd8e3ff"),
	4: Color("f5b56cff"),
	5: Color("e88c89ff"),
	6: Color("f2d374ff"),
	7: Color("c4b0d6ff"),
}

const TIER_HIGHLIGHT: Dictionary = {
	1: Color("#DDF2BE"),
	2: Color("#B9D0EA"),
	3: Color("#D4F3F8"),
	4: Color("#FFD2A1"),
	5: Color("#F6B0AC"),
	6: Color("#FFECA3"),
	7: Color("#E4D4F0"),
}


static func tier_outline(tier: int) -> Color:
	return TIER_OUTLINE.get(tier, TIER_OUTLINE[1])


static func tier_fill(tier: int) -> Color:
	return TIER_FILL.get(tier, TIER_FILL[1])


static func tier_highlight(tier: int) -> Color:
	return TIER_HIGHLIGHT.get(tier, TIER_HIGHLIGHT[1])


static func style_panel(bg: Color, border: Color = BORDER, border_width: float = 1.0, radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(border_width))
	style.set_corner_radius_all(radius)
	return style
