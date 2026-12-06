extends RefCounted
## Per-room authority. One valid input consumed per fixed server tick.
const Rules = preload("res://domain/movement/ArenaRules.gd")
const QUEUE_LIMIT: int = 12
const MAX_INPUTS_PER_SECOND: int = 45
var id: String
var players: Dictionary = {}
var tick: int = 0

func _init(match_id: String, members: Array, accounts: Dictionary) -> void:
	id = match_id
	var counts: Dictionary = {1: 0, 2: 0}
	for member: Variant in members:
		var account: Dictionary = accounts[member]
		var profile: Dictionary = account["profile"]
		var team: int = 1 if int(profile["race_id"]) == 1 else 2
		var pos: Vector2 = Rules.spawn(team, int(counts[team]))
		counts[team] += 1
		players[str(member)] = {"name": str(profile["username"]), "team": team,
			"position": pos, "yaw": 0.0 if team == 1 else PI, "peer": int(account["peer"]),
			"queue": [], "received": 0, "ack": 0, "times": [], "target": "", "rejects": 0}

func synchronize(accounts: Dictionary, members: Array) -> void:
	for key: Variant in players.keys():
		if not accounts.has(key) or key not in members:
			players.erase(key)
			continue
		var p: Dictionary = players[key]
		var peer: int = int(accounts[key]["peer"])
		if peer != int(p["peer"]):
			p["peer"] = peer
			p["queue"] = []
			p["received"] = 0
			p["ack"] = 0
			p["times"] = []
			p["target"] = ""
			p["rejects"] = 0
	for key: Variant in players:
		var p: Dictionary = players[key]
		var selected: String = str(p["target"])
		if not selected.is_empty() and not _enemy(key, selected):
			p["target"] = ""

func enqueue(key: String, seq: int, axis: Vector2, yaw: float, now: int) -> String:
	if not players.has(key) or int(players[key]["peer"]) == 0:
		return "NOT_IN_MATCH"
	var p: Dictionary = players[key]
	var times: Array = p["times"]
	while not times.is_empty() and now - int(times[0]) >= 1000:
		times.pop_front()
	if times.size() >= MAX_INPUTS_PER_SECOND:
		p["rejects"] = int(p["rejects"]) + 1
		return "INPUT_RATE_LIMIT"
	times.append(now)
	if seq <= int(p["received"]) or seq > int(p["received"]) + 64 or not Rules.valid_input(axis, yaw):
		p["rejects"] = int(p["rejects"]) + 1
		return "INVALID_INPUT_FRAME"
	var queue: Array = p["queue"]
	if queue.size() >= QUEUE_LIMIT:
		p["rejects"] = int(p["rejects"]) + 1
		return "INPUT_QUEUE_FULL"
	p["received"] = seq
	queue.append({"seq": seq, "axis": axis, "yaw": yaw})
	return "OK"

func step() -> void:
	tick += 1
	for key: Variant in players:
		var p: Dictionary = players[key]
		var queue: Array = p["queue"]
		if int(p["peer"]) == 0 or queue.is_empty():
			continue
		var frame: Dictionary = queue.pop_front()
		_move_player(p, frame)
		p["ack"] = frame["seq"]

func _move_player(p: Dictionary, frame: Dictionary) -> void:
	p["position"] = Rules.step(p["position"], frame["axis"], float(frame["yaw"]))
	p["yaw"] = frame["yaw"]

func action(_key: String, slot: int) -> String:
	return "ACTION_NOT_IMPLEMENTED" if slot >= 1 and slot <= 9 else "INVALID_ACTION"

func conjure(_key: String,_spell_id: int) -> String:
	return "SOURCE_NOT_VERIFIED"

func consume(_key: String,_item_id: int) -> String:
	return "SOURCE_NOT_VERIFIED"

func interact(_key: String) -> String:
	return "NOT_CTF"

func should_close() -> bool:
	return false

func _enemy(key: String, other: String) -> bool:
	return players.has(key) and players.has(other) and key != other and int(players[other]["peer"]) != 0 and int(players[key]["team"]) != int(players[other]["team"])

func select_target(key: String, name: String, nearest: bool) -> String:
	if not players.has(key):
		return "NOT_IN_MATCH"
	var p: Dictionary = players[key]
	var selected: String = ""
	var distance: float = INF
	var position: Vector2 = p["position"]
	for other: Variant in players:
		if not _enemy(key, str(other)):
			continue
		var candidate: Dictionary = players[other]
		if not nearest:
			if candidate["name"] == name:
				selected = str(other)
				break
			continue
		var candidate_pos: Vector2 = candidate["position"]
		var d: float = position.distance_squared_to(candidate_pos)
		if d < distance or (is_equal_approx(d, distance) and str(other) < selected):
			distance = d
			selected = str(other)
	if selected.is_empty() and not nearest and not name.is_empty():
		return "INVALID_TARGET"
	p["target"] = selected
	return "OK"

func snapshot(key: String) -> Dictionary:
	var own: Dictionary = players[key]
	var rows: Array[Dictionary] = []
	for other: Variant in players:
		var p: Dictionary = players[other]
		var position: Vector2 = p["position"]
		rows.append({"id": str(p["name"]), "team": int(p["team"]), "x": position.x, "z": position.y,
			"yaw": float(p["yaw"]), "online": int(p["peer"]) != 0})
	var target: String = str(own["target"])
	return {"match": id, "tick": tick, "self": str(own["name"]), "ack": int(own["ack"]),
		"target": str(players[target]["name"]) if players.has(target) else "", "players": rows}
