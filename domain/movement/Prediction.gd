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

func issue(axis: Vector2, angle: float) -> Dictionary:
	if not initialized or pending.size() >= MAX_PENDING or not Rules.valid_input(axis, angle):
		return {}
	sequence += 1
	var frame: Dictionary = {"seq": sequence, "axis": axis, "yaw": angle}
	pending.append(frame)
	position = Rules.step(position, axis, angle)
	yaw = angle
	return frame

func reconcile(authoritative: Vector2, angle: float, ack: int) -> void:
	if ack < acknowledged or ack > sequence:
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
		position = Rules.step(position, frame["axis"], float(frame["yaw"]))
		yaw = float(frame["yaw"])
	if was_initialized:
		var error: float = before.distance_to(position)
		max_error = maxf(max_error, error)
		if error > 0.005:
			corrections += 1
