extends RefCounted
const BASE_A: Vector2 = Vector2(-4, 12)
const BASE_H: Vector2 = Vector2(-4, -12)
const RADIUS: float = 1.5
const DROP_TICKS: int = 300
const RESET_TICKS: int = 690
const MATCH_TICKS: int = 45000
const RESULT_TICKS: int = 450
static func base(team: int) -> Vector2:
	return BASE_A if team == 1 else BASE_H
