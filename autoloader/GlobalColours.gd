extends Node

## Wire visuals (neutral / fast / preview).
const WIRE_CORE := Color("333333ff")
const WIRE_FAST_CORE := Color("#FFD54F")
const WIRE_SHEATH := Color("000000ff")
const WIRE_FLOW_PELLET := Color("#FFD54F")
const WIRE_PREVIEW_VALID := Color("#A8D66D")
const WIRE_PREVIEW_INVALID := Color("#FF5A36")

const ZONE_FILL_ALPHA := 0.45
const ZONE_OUTLINE_ALPHA := 0.85
const ZONE_PREVIEW_FILL_ALPHA := 0.35
const ZONE_PREVIEW_OUTLINE_ALPHA := 0.9

## Energy tier palette — outline, fill, highlight per tier.
## Tiers 1–5 match EnergyTier; tier 6 (Yellow) reserved for future use.
const TIER_NAMES: Dictionary = {
	1: "Green",
	2: "Dark Blue",
	3: "Cyan",
	4: "Orange",
	5: "Red",
	6: "Yellow",
}

const TIER_OUTLINE: Dictionary = {
	1: Color("133d00ff"),
	2: Color("003273ff"),
	3: Color("005366ff"),
	4: Color("732c00ff"),
	5: Color("960000ff"),
	6: Color("704f00ff"),
}

const TIER_FILL: Dictionary = {
	1: Color("ced6c1ff"),
	2: Color("6586a8ff"),
	3: Color("9dd8e3ff"),
	4: Color("f5b56cff"),
	5: Color("e88c89ff"),
	6: Color("f2d374ff"),
}

const TIER_HIGHLIGHT: Dictionary = {
	1: Color("#DDF2BE"),
	2: Color("#B9D0EA"),
	3: Color("#D4F3F8"),
	4: Color("#FFD2A1"),
	5: Color("#F6B0AC"),
	6: Color("#FFECA3"),
}


func tier_outline(tier: int) -> Color:
	return TIER_OUTLINE.get(tier, TIER_OUTLINE[1])


func tier_fill(tier: int) -> Color:
	return TIER_FILL.get(tier, TIER_FILL[1])


func tier_highlight(tier: int) -> Color:
	return TIER_HIGHLIGHT.get(tier, TIER_HIGHLIGHT[1])
