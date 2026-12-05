extends RefCounted
const Arena = preload("res://server/match/ArenaSession.gd")
var matches: Dictionary = {}
var _next_match: int = 1

func start(room: Dictionary, accounts: Dictionary) -> void:
	var room_id: String = str(room["id"])
	if matches.has(room_id):
		return
	var id: String = "arena-%d" % _next_match
	_next_match += 1
	matches[room_id] = Arena.new(id, room["members"], accounts)
	room["match"] = id

func synchronize(rooms: Dictionary, accounts: Dictionary) -> void:
	for room_id: Variant in matches.keys():
		if not rooms.has(room_id):
			matches.erase(room_id)
			continue
		var arena: Arena = matches[room_id]
		arena.synchronize(accounts, rooms[room_id]["members"])
		if arena.players.is_empty():
			matches.erase(room_id)

func for_account(key: String, accounts: Dictionary) -> Arena:
	if not accounts.has(key):
		return null
	return matches.get(str(accounts[key]["room"])) as Arena
