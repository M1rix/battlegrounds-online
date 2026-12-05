extends RefCounted
## Shared deterministic planar motor; meters/radians, fixed 30 Hz. No clock or IO.
const HZ: int = 30
const DT: float = 1.0 / HZ
const SPEED: float = 6.0
const BACK_SPEED: float = 3.6
const RADIUS: float = 0.4
const LIMIT: float = 18.0
const WALLS: Array[Rect2] = [
	Rect2(-2.0, -1.0, 4.0, 2.0),
	Rect2(-8.0, -5.0, 2.0, 6.0),
	Rect2(6.0, -1.0, 2.0, 6.0)
]

static func valid_input(axis: Vector2, yaw: float) -> bool:
	return axis.is_finite() and is_finite(yaw) and absf(axis.x) <= 1.0 and absf(axis.y) <= 1.0 and absf(yaw) <= PI + 0.001

static func spawn(team: int, index: int) -> Vector2:
	return Vector2(float(index % 5) * 2.0 - 4.0, (8.0 + floorf(float(index) / 5.0) * 2.0) * (1.0 if team == 1 else -1.0))

static func free_at(point: Vector2) -> bool:
	if not point.is_finite() or absf(point.x) > LIMIT - RADIUS or absf(point.y) > LIMIT - RADIUS:
		return false
	for wall: Rect2 in WALLS:
		if wall.grow(RADIUS).has_point(point):
			return false
	return true

static func step(position: Vector2, axis: Vector2, yaw: float) -> Vector2:
	if not valid_input(axis, yaw):
		return position
	var movement: Vector2 = axis.limit_length(1.0)
	var speed: float = BACK_SPEED if movement.y > 0.0 else SPEED
	var displacement: Vector2 = movement.rotated(-yaw) * speed * DT
	# Max step 0.2m, smaller than any inflated obstacle thickness. Axis slide.
	var candidate: Vector2 = Vector2(clampf(position.x + displacement.x, -LIMIT + RADIUS, LIMIT - RADIUS), position.y)
	if free_at(candidate):
		position = candidate
	candidate = Vector2(position.x, clampf(position.y + displacement.y, -LIMIT + RADIUS, LIMIT - RADIUS))
	if free_at(candidate):
		position = candidate
	return position
