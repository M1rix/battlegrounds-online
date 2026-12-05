extends Control
const Rules = preload("res://domain/movement/ArenaRules.gd")
var _position: Vector2 = Vector2.ZERO
var _angle: float = 0.0
var _flags: Array = []
var _initialized: bool = false

func update_map(at: Vector2, yaw: float, flags: Array) -> void:
	_position = at
	_angle = yaw
	_flags = flags.duplicate(true)
	_initialized = true
	queue_redraw()

func _point(at: Vector2, center: Vector2, scale_factor: float) -> Vector2:
	return center + at * scale_factor

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 3.0
	if radius <= 0:
		return
	draw_circle(center, radius, Color("#a88a4b"))
	draw_circle(center, radius - 3.0, Color("#1a2119"))
	var scale_factor: float = (radius - 10.0) / (Rules.LIMIT * 1.414214)
	var side: float = Rules.LIMIT * 2.0 * scale_factor
	var area: Rect2 = Rect2(center - Vector2.ONE * side / 2.0, Vector2.ONE * side)
	draw_rect(area, Color("#4f6141"))
	draw_rect(area, Color("#b7a779"), false, 1.0)
	for wall: Rect2 in Rules.WALLS:
		draw_rect(Rect2(_point(wall.position, center, scale_factor), wall.size * scale_factor), Color("#939086"))
	for flag: Variant in _flags:
		if str(flag.get("state", "")) == "RESPAWNING":
			continue
		var pos: Vector2 = _point(Vector2(float(flag["x"]), float(flag["z"])), center, scale_factor)
		var color: Color = Color("#66aaff") if int(flag["team"]) == 1 else Color("#e85e4d")
		draw_circle(pos, 4.0, Color.BLACK)
		draw_circle(pos, 3.0, color)
	if _initialized:
		var pos: Vector2 = _point(_position, center, scale_factor)
		var direction: Vector2 = Vector2(0, -1).rotated(-_angle)
		var cross: Vector2 = direction.orthogonal()
		draw_colored_polygon(PackedVector2Array([pos + direction * 6.0, pos - direction * 4.0 + cross * 3.5, pos - direction * 4.0 - cross * 3.5]), Color("#fff2ae"))
	draw_string(ThemeDB.fallback_font, center + Vector2(-4, -radius + 13), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#f3d990"))
