extends Node

const NOGRID = -1
const NORMAL = 0
const CHOOSING = 1
const REWARD_SELECT = 2

const BASE = 0
const ABOVE = 1
const BELOW = -1

var game_state: int = NORMAL

var wire_inventory := {
	BASE: 20,
	ABOVE: 5,
	BELOW: 5,
}
