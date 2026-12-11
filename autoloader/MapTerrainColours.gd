extends Node

## Dark slate board — integrated with the navy HUD palette.
## Outer/locked fill matches viewport clear colour so no grey strips appear.
const VIEWPORT_FILL_COLOUR := Color("#0F1724")
const LOCKED_GROUND_COLOUR := Color("#0F1724")
const OUTSIDE_COLOUR := Color("#0F1724")
const PLAYABLE_GROUND_COLOUR := Color("#303A49")
const PLAYABLE_GROUND_CENTRE := Color("#374352")
const PLAYABLE_BORDER_COLOUR := Color("#465365")
const RIVER_COLOUR := Color("#3A5568")
const RIVER_OUTLINE_COLOUR := Color("#243848")
## Soft grid lines — visible for placement, never competing with buildings.
const GRID_COLOUR := Color(185.0 / 255.0, 200.0 / 255.0, 215.0 / 255.0, 0.10)
## Territory overlay darkening. Tune here, not per terrain type.
const NEXT_EXPANSION_DARKEN := 0.20
const LOCKED_DARKEN := 0.50

const DEBUG_PLAYABLE_BORDER := Color(0.57, 0.68, 0.41, 0.35)
const DEBUG_RIVER_FILL := Color(0.79, 0.42, 0.39, 0.25)
const DEBUG_OUTSIDE_FILL := Color(0.5, 0.05, 0.05, 0.2)
const DEBUG_ZONE_FILL := Color(0.88, 0.78, 0.35, 0.2)
## Muted yellow diagonal stripes for generator-free zones.
const GENERATOR_FREE_TINT_COLOUR := Color(0.82, 0.74, 0.32, 0.18)
const GENERATOR_FREE_STRIPE_COLOUR := Color(0.88, 0.78, 0.28, 0.55)
const GENERATOR_FREE_STRIPE_SPACING := 16.0
const GENERATOR_FREE_STRIPE_WIDTH := 2.5
