extends RefCounted
class_name TutorialDefinition

enum DemoType {
	WIRE_BASICS,
	SINK_PATIENCE,
	ZONES,
	GENERATOR_COLOURS,
	UNIVERSAL_GENERATOR,
	STEP_UP_TRANSFORMER,
	STEP_DOWN_TRANSFORMER,
	TRANSFORMER_NO_CHAIN,
	POWER_LINE,
	GRID_DEVELOPMENT,
	GENERATOR_FREE_ZONE,
	GENERATOR_LOAD,
	SINK_LEVEL_UP,
	POWER_TRAFFIC,
}

var id: String = ""
var title: String = ""
var description: String = ""
var demo_type: int = DemoType.WIRE_BASICS


static func make(tutorial_id: String, text: String, type: int, heading: String = "") -> TutorialDefinition:
	var def := TutorialDefinition.new()
	def.id = tutorial_id
	def.title = heading
	def.description = text
	def.demo_type = type
	return def
