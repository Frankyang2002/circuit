extends RefCounted
class_name TransformerJobState

enum State {
	QUEUED,
	PROCESSING,
	READY_FOR_OUTPUT,
	CANCELLED,
}
