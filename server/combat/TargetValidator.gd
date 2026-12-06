extends RefCounted
## Map-specific LOS supplied as immutable obstacle data; no CTF dependencies.
var walls: Array[Rect2]
func _init(obstacles: Array[Rect2]) -> void:
	walls = obstacles.duplicate()

static func enemy(players: Dictionary, key: String, other: String) -> bool:
	return players.has(key) and players.has(other) and key != other and int(players[key]["hp"]) > 0 and int(players[other]["hp"]) > 0 and int(players[key]["peer"]) != 0 and int(players[other]["peer"]) != 0 and int(players[key]["team"]) != int(players[other]["team"])

func _line_clear(a: Vector2, b: Vector2) -> bool:
	var delta: Vector2 = b - a
	for wall: Rect2 in walls:
		var near: float = 0.0
		var far: float = 1.0
		var intersects: bool = true
		for axis: int in range(2):
			if absf(delta[axis]) < 0.000001:
				if a[axis] < wall.position[axis] or a[axis] > wall.end[axis]:
					intersects = false
					break
			else:
				var first: float = (wall.position[axis] - a[axis]) / delta[axis]
				var last: float = (wall.end[axis] - a[axis]) / delta[axis]
				near = maxf(near, minf(first, last))
				far = minf(far, maxf(first, last))
				if near > far:
					intersects = false
					break
		if intersects:
			return false
	return true

# Restricted planar test arena. Source radius comes from DBC; full map
# height, combat reach and terrain LOS remain release gates.
func area_enemies(players: Dictionary,key: String,radius: float) -> Array[String]:
	var result: Array[String] = []
	if not players.has(key) or radius<=0.0:
		return result
	var origin: Vector2 = players[key]["position"]
	var keys: Array = players.keys()
	keys.sort()
	for other: Variant in keys:
		if enemy(players,key,str(other)) and origin.distance_to(players[other]["position"])<=radius and _line_clear(origin,players[other]["position"]):
			result.append(str(other))
	return result

func validate(players: Dictionary, key: String, target: String, spell: Dictionary) -> String:
	if bool(spell.get("self",false)):
		return "OK" if key==target and players.has(key) and int(players[key]["hp"])>0 and int(players[key]["peer"])!=0 else "INVALID_TARGET"
	if bool(spell.get("friendly",false)):
		if not players.has(key) or not players.has(target) or int(players[key]["team"])!=int(players[target]["team"]) or int(players[key]["hp"])<=0 or int(players[target]["hp"])<=0 or int(players[key]["peer"])==0 or int(players[target]["peer"])==0:
			return "INVALID_TARGET"
	elif not enemy(players, key, target):
		return "INVALID_TARGET"
	var pos: Vector2 = players[key]["position"]
	var other: Vector2 = players[target]["position"]
	var distance: float = pos.distance_to(other)
	if distance > float(spell["range"]) or distance < float(spell["min_range"]):
		return "OUT_OF_RANGE"
	if not _line_clear(pos, other):
		return "NO_LINE_OF_SIGHT"
	return "OK"

