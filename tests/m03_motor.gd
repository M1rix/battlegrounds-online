extends SceneTree
const Rules = preload("res://domain/movement/ArenaRules.gd")
const Prediction = preload("res://domain/movement/Prediction.gd")
const Arena = preload("res://server/match/ArenaSession.gd")
const Registry = preload("res://server/match/MatchRegistry.gd")
var checks: int = 0
var failures: int = 0

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("M03_FAIL: " + label)

func _initialize() -> void:
	var start: Vector2 = Vector2(0, 8)
	var p: Vector2 = start
	for i: int in range(30):
		p = Rules.step(p, Vector2(1, 0), 0.0)
	_check(is_equal_approx(p.distance_to(start), 6.4008), "speed")
	_check(Rules.step(start, Vector2(1, -1), 0.0).distance_to(start) <= 0.21337, "diagonal")
	_check(is_equal_approx(Rules.step(start, Vector2(0, 1), 0).distance_to(start), 0.13716), "backward")
	_check(Rules.step(start, Vector2(0, -1), PI / 2).x < 0.0, "yaw")
	_check(Rules.step(start, Vector2(20, 0), 0) == start, "overspeed")
	_check(Rules.step(start, Vector2(NAN, 0), 0) == start, "nan")
	_check(Rules.step(start, Vector2(1, 0), INF) == start, "inf")
	p = Vector2(0, 6)
	for i: int in range(100):
		p = Rules.step(p, Vector2(0, -1), 0)
	_check(p.y >= 1.3999 and p.y < 1.614 and Rules.free_at(p), "wall")
	p = Vector2(16, 16)
	for i: int in range(100):
		p = Rules.step(p, Vector2(1, 1), 0)
	_check(Rules.free_at(p) and p.x <= 17.6001 and p.y <= 17.6001, "boundary")
	for team: int in [1, 2]:
		for i: int in range(10):
			_check(Rules.free_at(Rules.spawn(team, i)), "spawn")
	var pred: Prediction = Prediction.new()
	pred.reconcile(start, 0, 0)
	pred.issue(Vector2(1, 0), 0)
	pred.issue(Vector2(1, 0), 0)
	_check(is_equal_approx(pred.position.x, 0.42672), "prediction")
	pred.reconcile(Vector2(0.1, 8), 0, 1)
	_check(is_equal_approx(pred.position.x, 0.31336) and pred.pending.size() == 1, "replay")
	_check(pred.corrections == 1, "correction")
	pred.reconcile(Vector2(0.2, 8), 0, 0)
	_check(is_equal_approx(pred.position.x, 0.31336), "stale ack")
	var controlled: Prediction = Prediction.new()
	controlled.reconcile(start,0,0)
	var raw: Dictionary=controlled.issue(Vector2(1,0),0,0.6)
	_check(raw["axis"]==Vector2(1,0) and is_equal_approx(controlled.position.x,0.128016),"raw intent and predicted slow")
	controlled.reconcile(start,0,0,0.0)
	_check(controlled.position==start and controlled.pending.size()==1,"root replays outstanding input without movement")
	controlled.reconcile(start,0,0,1.0)
	_check(is_equal_approx(controlled.position.x,0.21336),"control removal replays raw input")
	_check(controlled.issue(Vector2(1,0),0,NAN).is_empty(),"invalid local prediction scale")
	var accounts: Dictionary = {"a": {"peer": 2,"profile":{"username":"alice","race_id":1},"room":"one"},
		"b":{"peer":3,"profile":{"username":"bob","race_id":5},"room":"one"},
		"c":{"peer":4,"profile":{"username":"carol","race_id":1},"room":"two"}}
	var arena: Arena = Arena.new("arena-1", ["a","b"], accounts)
	var origin: Vector2 = arena.players["a"]["position"]
	_check(arena.enqueue("c", 1, Vector2.ZERO, 0, 0) == "NOT_IN_MATCH", "isolation")
	_check(arena.enqueue("a", 1, Vector2(9,0), 0, 0) == "INVALID_INPUT_FRAME", "invalid axis")
	_check(arena.enqueue("a", 1, Vector2.ZERO, NAN, 0) == "INVALID_INPUT_FRAME", "invalid yaw")
	for i: int in range(12):
		_check(arena.enqueue("a", i+1, Vector2(1,0), 0, 0) == "OK", "queued")
	_check(arena.enqueue("a", 13, Vector2(1,0), 0, 0) == "INPUT_QUEUE_FULL", "bounded")
	_check(arena.enqueue("a", 12, Vector2.ZERO, 0, 0) == "INVALID_INPUT_FRAME", "replay frame")
	arena.step()
	_check(is_equal_approx(origin.distance_to(arena.players["a"]["position"]), 0.21336), "one step per tick")
	_check(arena.snapshot("a")["ack"] == 1, "ack only consumed")
	_check(arena.select_target("a", "alice", false) == "INVALID_TARGET", "self target")
	_check(arena.select_target("a", "", true) == "OK" and arena.snapshot("a")["target"] == "bob", "nearest enemy")
	accounts["a"]["peer"] = 0
	arena.synchronize(accounts, ["a","b"])
	var stopped: Vector2 = arena.players["a"]["position"]
	arena.step()
	_check(arena.players["a"]["position"] == stopped, "disconnect stop")
	accounts["a"]["peer"] = 9
	arena.synchronize(accounts, ["a","b"])
	_check(arena.snapshot("a")["ack"] == 0 and arena.players["a"]["position"] == stopped, "resume")
	_check(arena.enqueue("a", 1, Vector2.ZERO, 0, 2000) == "OK", "resume sequence")
	arena.synchronize(accounts, ["b"])
	_check(arena.players.size() == 1 and arena.snapshot("b")["target"] == "", "leave")
	var registry: Registry = Registry.new()
	var rooms: Dictionary = {"one":{"id":"one","members":["a","b"]},"two":{"id":"two","members":["c"]}}
	registry.start(rooms["one"], accounts)
	registry.start(rooms["two"], accounts)
	_check(registry.for_account("a",accounts).id != registry.for_account("c",accounts).id, "separate matches")
	rooms.erase("one")
	registry.synchronize(rooms,accounts)
	_check(registry.for_account("a",accounts) == null and registry.matches.size() == 1, "cleanup")
	print("M03_MOTOR_CHECKS ", checks, " failures=", failures)
	if failures == 0:
		print("M03_MOTOR_PASS")
	quit(0 if failures == 0 else 1)
