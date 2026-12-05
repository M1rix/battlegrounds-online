extends SceneTree
const State = preload("res://server/lobby/LobbyState.gd")
var failures: int = 0
var checks: int = 0

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("M02_STATE_FAIL: " + label)

func _profile(id: String, race: int) -> Dictionary:
	return {"id": id, "username": id, "race_id": race, "class_id": 8, "level": 10, "rating": 0, "honor": 0, "gold": 0, "revision": 1}

func _initialize() -> void:
	var s: State = State.new()
	_check(s.attach(_profile("alice", 1), 2, "token-a", 100) == "OK", "attach")
	_check(s.attach(_profile("alice", 1), 9, "duplicate", 100) == "ACCOUNT_CONNECTED", "duplicate login")
	_check(s.attach(_profile("bob", 5), 3, "token-b", 100) == "OK", "attach horde")
	_check(s.attach(_profile("charlie", 1), 4, "token-c", 100) == "OK", "attach ally")
	_check(s.apply("alice", 1, "create", "", 1, 1, "", 100) == "OK", "create")
	_check(s.apply("bob", 1, "join", "bogus", 2, 0, "", 101) == "ROOM_NOT_FOUND", "unknown room")
	_check(s.apply("bob", 2, "join", "battle-1", 1, 0, "", 102) == "INVALID_TEAM", "faction")
	_check(s.apply("bob", 3, "join", "battle-1", 2, 0, "", 103) == "OK", "join")
	_check(s.apply("charlie", 1, "join", "battle-1", 1, 0, "", 104) == "TEAM_FULL", "full")
	_check(s.apply("alice", 2, "ready", "", 0, 1, "", 105) == "OK", "ready a")
	_check(s.apply("bob", 4, "ready", "", 0, 1, "", 106) == "OK", "ready b")
	_check(bool(s.view("alice")["rooms"][0]["ready"]), "ready snapshot")
	_check(s.apply("alice", 2, "leave", "", 0, 0, "", 107) == "INVALID_SEQUENCE", "replay")
	for index: int in range(3):
		_check(s.apply("alice", 3 + index, "chat", "general", 0, 0, "test", 108 + index) == "OK", "chat")
	_check(s.apply("alice", 6, "chat", "general", 0, 0, "flood", 111) == "CHAT_RATE_LIMIT", "flood")
	_check(s.apply("alice", 7, "chat", "news", 0, 0, "no", 112) == "CHANNEL_READ_ONLY", "news")
	_check(s.apply("alice", 8, "chat", "lfg", 0, 0, "bad\ntext", 113) == "INVALID_CHAT", "control")
	_check(s.detach(3, 200), "detach")
	_check(not bool(s.view("alice")["rooms"][0]["ready"]), "unready on detach")
	_check(s.resume("token-b", 5, "token-b2", 201)["code"] == "OK", "resume")
	_check(s.view("bob")["room"] == "battle-1", "reserve slot")
	_check(s.detach(5, 202), "detach again")
	_check(s.resume("token-b", 6, "bad", 203)["code"] == "INVALID_RESUME", "old token rejected")
	_check(s.resume("token-b2", 6, "token-b3", 203)["code"] == "OK", "rotate")
	_check(s.detach(6, 204), "detach for expiry")
	s.expire(30204)
	_check(not s.accounts.has("bob"), "expired")
	_check(s.view("alice")["rooms"][0]["horde"] == 0, "released seat")
	var projection: Dictionary = s.view("alice")
	projection["profile"]["gold"] = 999
	_check(s.view("alice")["profile"]["gold"] == 0, "defensive copy")
	s.logout("alice")
	_check(s.rooms.is_empty(), "empty room removed")
	var flood: State = State.new()
	flood.attach(_profile("flood", 1), 7, "token-flood", 1)
	for index: int in range(12):
		_check(flood.apply("flood", index + 1, "list", "", 0, 0, "", 1) == "OK", "command window")
	_check(flood.apply("flood", 13, "list", "", 0, 0, "", 1) == "COMMAND_RATE_LIMIT", "command flood")
	_check(flood.apply("flood", 14, "list", "", 0, 0, "", 2001) == "OK", "window reset")
	print("M02_STATE_CHECKS", checks, " failures=", failures)
	if failures == 0:
		print("M02_STATE_PASS")
	quit(0 if failures == 0 else 1)
