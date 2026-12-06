extends RefCounted
## Bounded authoritative lobby model. Time is injected by the host.
const MAX_SESSIONS: int = 32
const MAX_ROOMS: int = 16
const RESERVE_MS: int = 30000
const SESSION_MS: int = 3600000
const MAX_CHAT: int = 20
var accounts: Dictionary = {}
var rooms: Dictionary = {}
var chat: Dictionary = {"general": [], "lfg": []}
var _next_room: int = 1

func account_for(peer: int) -> String:
	for key: Variant in accounts:
		var entry: Dictionary = accounts[key]
		if int(entry["peer"]) == peer:
			return str(key)
	return ""

func attach(profile: Dictionary, peer: int, token: String, now: int) -> String:
	var key: String = str(profile["id"])
	if accounts.has(key):
		var previous: Dictionary = accounts[key]
		if int(previous["peer"]) != 0:
			return "ACCOUNT_CONNECTED"
		if now >= int(previous["deadline"]):
			_release(key)
			accounts.erase(key)
	if not accounts.has(key):
		if accounts.size() >= MAX_SESSIONS:
			return "SERVER_FULL"
		accounts[key] = {"profile": profile.duplicate(true), "room": "", "ready": false,
			"chat_times": [], "command_times": []}
	var entry: Dictionary = accounts[key]
	entry["profile"] = profile.duplicate(true)
	entry["peer"] = peer
	entry["token"] = token
	entry["deadline"] = now + SESSION_MS
	entry["last_seq"] = 0
	return "OK"

func resume(old_token: String, peer: int, new_token: String, now: int) -> Dictionary:
	for key: Variant in accounts:
		var entry: Dictionary = accounts[key]
		if entry["token"] == old_token and int(entry["peer"]) == 0 and now < int(entry["deadline"]):
			entry["peer"] = peer
			entry["token"] = new_token
			entry["deadline"] = now + SESSION_MS
			entry["last_seq"] = 0
			return {"code": "OK", "id": str(key)}
	return {"code": "INVALID_RESUME"}

func detach(peer: int, now: int) -> bool:
	var key: String = account_for(peer)
	if key.is_empty():
		return false
	var entry: Dictionary = accounts[key]
	entry["peer"] = 0
	entry["ready"] = false
	entry["deadline"] = mini(int(entry["deadline"]), now + RESERVE_MS)
	return true

func expire(now: int) -> Array[int]:
	var peers: Array[int] = []
	for key: Variant in accounts.keys():
		var entry: Dictionary = accounts[key]
		if now >= int(entry["deadline"]):
			if int(entry["peer"]) != 0:
				peers.append(int(entry["peer"]))
			_release(str(key))
			accounts.erase(key)
	return peers

func logout(key: String) -> void:
	_release(key)
	accounts.erase(key)

func _release(key: String) -> void:
	if not accounts.has(key):
		return
	var entry: Dictionary = accounts[key]
	var room: String = str(entry["room"])
	entry["room"] = ""
	entry["ready"] = false
	if room.is_empty() or not rooms.has(room):
		return
	var members: Array = rooms[room]["members"]
	members.erase(key)
	if members.is_empty():
		rooms.erase(room)

func _team(entry: Dictionary) -> int:
	return 1 if int(entry["profile"]["race_id"]) == 1 else 2

func _consume(entry: Dictionary, field: String, now: int, window: int, max_count: int) -> bool:
	var times: Array = entry[field]
	while not times.is_empty() and now - int(times[0]) >= window:
		times.pop_front()
	if times.size() >= max_count:
		return false
	times.append(now)
	return true

func apply(key: String, seq: int, op: String, room_id: String, team: int, value: int, message: String, now: int) -> String:
	if not accounts.has(key):
		return "UNAUTHENTICATED"
	var entry: Dictionary = accounts[key]
	if seq != int(entry["last_seq"]) + 1:
		return "INVALID_SEQUENCE"
	entry["last_seq"] = seq
	if not _consume(entry, "command_times", now, 2000, 12):
		return "COMMAND_RATE_LIMIT"
	if room_id.length() > 32 or op.length() > 16 or message.to_utf8_buffer().size() > 256:
		return "INVALID_INPUT"
	if bool(entry.get("training_pending",false)):
		return "TRAINING_PENDING"
	if bool(entry.get("inventory_pending",false)) and op in ["train","create","join","leave","ready","start","conjure","consume"]:
		return "INVENTORY_PENDING"
	match op:
		"train":
			return "OK" if str(entry["room"]).is_empty() else "ALREADY_IN_ROOM"
		"list":
			return "OK"
		"create":
			if not str(entry["room"]).is_empty():
				return "ALREADY_IN_ROOM"
			if rooms.size() >= MAX_ROOMS:
				return "ROOM_LIMIT"
			if value not in [1, 2, 5, 10] or team != _team(entry):
				return "INVALID_TEAM_OR_CAPACITY"
			if message not in ["", "PRACTICE", "CTF"]:
				return "INVALID_MODE"
			var id: String = "battle-%d" % _next_room
			_next_room += 1
			rooms[id] = {"id": id, "capacity": value, "members": [key], "mode": "CTF" if message == "CTF" else "PRACTICE"}
			entry["room"] = id
			entry["ready"] = false
			return "OK"
		"join":
			if not str(entry["room"]).is_empty():
				return "ALREADY_IN_ROOM"
			if not rooms.has(room_id):
				return "ROOM_NOT_FOUND"
			if team != _team(entry):
				return "INVALID_TEAM"
			var room: Dictionary = rooms[room_id]
			if not str(room.get("match", "")).is_empty():
				return "MATCH_RUNNING"
			var count: int = 0
			for member: Variant in room["members"]:
				if _team(accounts[member]) == team:
					count += 1
			if count >= int(room["capacity"]):
				return "TEAM_FULL"
			room["members"].append(key)
			entry["room"] = room_id
			entry["ready"] = false
			return "OK"
		"leave":
			if str(entry["room"]).is_empty():
				return "NOT_IN_ROOM"
			_release(key)
			return "OK"
		"ready":
			if str(entry["room"]).is_empty():
				return "NOT_IN_ROOM"
			if not str(rooms[entry["room"]].get("match", "")).is_empty():
				return "MATCH_RUNNING"
			if value not in [0, 1]:
				return "INVALID_INPUT"
			entry["ready"] = value == 1
			return "OK"
		"start":
			return can_start(key)
		"target", "action", "interact", "conjure", "consume":
			return "OK" if not str(entry["room"]).is_empty() and not str(rooms[entry["room"]].get("match", "")).is_empty() else "NOT_IN_MATCH"
		"chat":
			if room_id not in ["general", "lfg"]:
				return "CHANNEL_READ_ONLY"
			var body: String = message.strip_edges()
			if body.is_empty() or body.length() > 160:
				return "INVALID_CHAT"
			for index: int in range(body.length()):
				var code: int = body.unicode_at(index)
				if code < 32 or code == 127 or (code >= 128 and code <= 159) or (code >= 8234 and code <= 8238) or (code >= 8294 and code <= 8297):
					return "INVALID_CHAT"
			if not _consume(entry, "chat_times", now, 5000, 3):
				return "CHAT_RATE_LIMIT"
			var messages: Array = chat[room_id]
			messages.append({"sender": str(entry["profile"]["username"]), "text": body})
			if messages.size() > MAX_CHAT:
				messages.pop_front()
			return "OK"
		_:
			return "UNKNOWN_COMMAND"

func view(key: String) -> Dictionary:
	var entry: Dictionary = accounts[key]
	var battles: Array[Dictionary] = []
	for id: Variant in rooms:
		var room: Dictionary = rooms[id]
		var members: Array[Dictionary] = []
		var a: int = 0
		var h: int = 0
		var all_ready: bool = true
		for member: Variant in room["members"]:
			var other: Dictionary = accounts[member]
			var team: int = _team(other)
			a += 1 if team == 1 else 0
			h += 1 if team == 2 else 0
			var online: bool = int(other["peer"]) != 0
			var ready: bool = bool(other["ready"]) and online
			all_ready = all_ready and ready
			members.append({"name": str(other["profile"]["username"]), "team": team, "ready": ready, "online": online})
		battles.append({"id": str(id), "map_id": 489, "mode": str(room.get("mode", "PRACTICE")), "capacity": int(room["capacity"]),
			"alliance": a, "horde": h, "ready": all_ready and a > 0 and h > 0, "members": members,
			"match": str(room.get("match", ""))})
	return {"profile": entry["profile"].duplicate(true), "room": str(entry["room"]), "ready": bool(entry["ready"]),
		"rooms": battles, "chat": chat.duplicate(true), "match": str(rooms.get(entry["room"], {}).get("match", ""))}

func close_room(id: String) -> void:
	if not rooms.has(id):
		return
	for member: Variant in rooms[id]["members"].duplicate():
		_release(str(member))

func can_start(key: String) -> String:
	var room_id: String = str(accounts[key]["room"])
	if room_id.is_empty() or not rooms.has(room_id):
		return "NOT_IN_ROOM"
	var room: Dictionary = rooms[room_id]
	if not str(room.get("match", "")).is_empty():
		return "MATCH_RUNNING"
	if room["members"][0] != key:
		return "NOT_ROOM_OWNER"
	var a: int = 0
	var h: int = 0
	for member: Variant in room["members"]:
		var p: Dictionary = accounts[member]
		if int(p["peer"]) == 0 or not bool(p["ready"]) or bool(p.get("inventory_pending",false)):
			return "NOT_READY"
		a += 1 if _team(p) == 1 else 0
		h += 1 if _team(p) == 2 else 0
	return "OK" if a > 0 and h > 0 else "NOT_READY"
