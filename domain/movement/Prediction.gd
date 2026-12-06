extends RefCounted
const Rules = preload("res://domain/movement/ArenaRules.gd")
const MAX_PENDING: int = 24
var position: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var pending: Array[Dictionary] = []
var sequence: int = 0
var acknowledged: int = 0
var initialized: bool = false
var corrections: int = 0
var max_error: float = 0.0

# Keep raw input for server and replay; scale is only a prediction hint.
func issue(axis: Vector2, angle: float,scale: float = 1.0) -> Dictionary:
	if not initialized or pending.size() >= MAX_PENDING or not Rules.valid_input(axis, angle) or not is_finite(scale) or scale<0.0 or scale>1.0:
		return {}
	sequence += 1
	var frame: Dictionary = {"seq": sequence, "axis": axis, "yaw": angle}
	pending.append(frame)
	position = Rules.step(position, axis.limit_length(1.0)*scale, angle)
	yaw = angle
	return frame

# Replay outstanding raw intents using the latest authoritative modifier.
# Exact historic modifier changes still converge on subsequent ACKs.
func reconcile(authoritative: Vector2, angle: float, ack: int,scale: float = 1.0) -> void:
	if ack < acknowledged or ack > sequence or not is_finite(scale) or scale<0.0 or scale>1.0:
		return
	var before: Vector2 = position
	var was_initialized: bool = initialized
	initialized = true
	acknowledged = ack
	while not pending.is_empty() and int(pending[0]["seq"]) <= ack:
		pending.pop_front()
	position = authoritative
	yaw = angle
	for frame: Dictionary in pending:
		position = Rules.step(position, (frame["axis"] as Vector2).limit_length(1.0)*scale, float(frame["yaw"]))
		yaw = float(frame["yaw"])
	if was_initialized:
		var error: float = before.distance_to(position)
		max_error = maxf(max_error, error)
		if error > 0.005:
			corrections += 1
