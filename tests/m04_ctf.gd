extends SceneTree
const CTF = preload("res://server/match/CTFSession.gd")
const Flag = preload("res://server/match/FlagState.gd")
const Rules = preload("res://domain/ctf/FlagRules.gd")
const Book = preload("res://server/match/SpellBook.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("M04_FAIL: " + label)

func match_new() -> CTF:
	var book: Book = Book.new()
	book.load_fixture()
	return CTF.new("ctf-test", ["a","b"], {"a":{"peer":2,"profile":{"username":"alice","race_id":1}},
		"b":{"peer":3,"profile":{"username":"bob","race_id":5}}}, book)

func advance(m: CTF, steps: int) -> void:
	for i: int in range(steps):
		m.step()

func _initialize() -> void:
	var m: CTF = match_new()
	var a: Dictionary = m.players["a"]
	var b: Dictionary = m.players["b"]
	var fa: Flag = m.flags[1]
	var fh: Flag = m.flags[2]
	check(m.interact("a") == "FLAG_NOT_IN_RANGE", "range")
	a["position"] = Rules.BASE_H
	check(m.interact("a") == "OK" and fh.carrier == "a", "pickup")
	check(m.interact("a") == "FLAG_NOT_IN_RANGE", "duplicate pickup")
	b["position"] = Rules.BASE_A
	check(m.interact("b") == "OK", "opposing pickup")
	a["position"] = Rules.BASE_A
	m.step()
	check(m.score[1] == 0, "own flag required")
	m._drop("b")
	check(fa.state == "DROPPED" and fa.carrier.is_empty(), "drop")
	check(m.interact("a") == "OK" and fa.state == "AT_BASE" and a["returns"] == 1, "return")
	m.step()
	check(m.score[1] == 1 and fh.state == "RESPAWNING" and fa.state == "RESPAWNING", "capture/reset")
	m.step()
	check(m.score[1] == 1, "no double capture")
	advance(m, Rules.RESET_TICKS-2)
	check(fh.state == "RESPAWNING", "reset not early")
	advance(m, 1)
	check(fh.state == "AT_BASE", "reset exactly")
	for i: int in range(2):
		a["position"] = Rules.BASE_H
		check(m.interact("a") == "OK", "next pickup")
		a["position"] = Rules.BASE_A
		m.step()
		if i == 0:
			advance(m, Rules.RESET_TICKS)
	check(m.phase == "FINISHED" and m.winner == 1 and m.score[1] == 3, "three wins")
	check(m.interact("a") == "MATCH_FINISHED" and m.action("a", 4) == "MATCH_FINISHED", "terminal commands")
	advance(m, Rules.RESULT_TICKS)
	check(m.should_close() and m.score[1] == 3, "result close immutable")
	m = match_new()
	a = m.players["a"]
	b = m.players["b"]
	fh = m.flags[2]
	a["position"] = Rules.BASE_H
	b["position"] = Vector2(-4, -8)
	m.interact("a")
	check(m.action("b",3) == "UNSUPPORTED_SPELL", "armor disabled")
	check(m.action("b",4) == "INVALID_TARGET", "target required")
	check(m.select_target("b","alice",false) == "OK", "select")
	check(m.action("b",4) == "OK" and a["hp"] == 45 and b["mana"] == 225, "instant damage/mana")
	check(m.action("b",2) == "GCD", "gcd")
	advance(m,45)
	check(m.action("b",4) == "COOLDOWN", "cooldown")
	check(m.action("b",2) == "OK" and not b["cast"].is_empty(), "cast")
	advance(m,44)
	check(a["hp"] == 45, "cast not early")
	m.step()
	check(a["hp"] == 0 and fh.state == "DROPPED" and b["kills"] == 1 and a["deaths"] == 1, "kill carrier")
	check(m.action("a",4) == "NOT_ALIVE" and m.interact("a") == "NOT_ALIVE", "dead blocked")
	b["position"] = Rules.BASE_H
	check(m.interact("b") == "OK" and fh.state == "AT_BASE", "own dropped return")
	advance(m,299)
	check(a["hp"] == 0, "respawn not early")
	m.step()
	check(a["hp"] == 100 and a["mana"] == 250 and a["position"] == a["spawn"], "respawn")
	a["position"] = Vector2(0, 8)
	b["position"] = Vector2(0, -8)
	m.select_target("a","bob",false)
	check(m.action("a",4) == "NO_LINE_OF_SIGHT", "wall LOS")
	a["position"] = Vector2(-16,16)
	b["position"] = Vector2(16,-16)
	check(m.action("a",4) == "OUT_OF_RANGE", "spell range")
	a["position"] = Vector2(-4,8)
	b["position"] = Vector2(-4,-8)
	a["mana"] = 0
	check(m.action("a",4) == "NO_MANA", "mana gate")
	a["mana"] = 250
	check(m.action("a",1) == "OK", "frost cast")
	m._move_player(a, {"axis":Vector2(1,0),"yaw":0.0})
	check(a["cast"].is_empty() and a["last_event"] == "CAST_INTERRUPTED", "movement interrupt")
	advance(m,45)
	check(m.action("a",1) == "OK", "recast")
	advance(m,45)
	check(b["hp"] == 55 and int(b["slow"]) > m.tick, "frost damage slow")
	advance(m,90)
	check(m.action("a",2) == "OK", "fireball")
	advance(m,45)
	check(b["hp"] == 0, "fireball lethal")
	m = match_new()
	a = m.players["a"]
	fh = m.flags[2]
	a["position"] = Rules.BASE_H
	m.interact("a")
	m.synchronize({"a":{"peer":0},"b":{"peer":3}},["a","b"])
	check(fh.state == "DROPPED" and a["peer"] == 0, "disconnect drop")
	advance(m,299)
	check(fh.state == "DROPPED", "return not early")
	m.step()
	check(fh.state == "AT_BASE", "auto return")
	m = match_new()
	a = m.players["a"]
	a["position"] = Rules.BASE_H
	m.interact("a")
	a["position"] = Rules.BASE_A
	m._damage("a",100,"b")
	m.step()
	check(m.score[1] == 0 and m.flags[2].state == "DROPPED", "death before capture")
	m = match_new()
	m.tick = Rules.MATCH_TICKS - 1
	m.step()
	check(m.phase == "FINISHED" and m.winner == 0 and m.reason == "TIMEOUT", "scoreless draw")
	m = match_new()
	m.score = {1:1,2:1}
	m.last_capture = 2
	m.tick = Rules.MATCH_TICKS - 1
	m.step()
	check(m.winner == 2, "tie last capture")
	m = match_new()
	a = m.players["a"]
	b = m.players["b"]
	m.select_target("a","bob",false)
	check(m.action("a",2) == "OK", "fireball starts")
	advance(m,45)
	check(b["hp"] == 40 and not b["burn"].is_empty(), "fireball burn applied")
	advance(m,90)
	check(b["hp"] == 25 and b["burn"].is_empty(), "three periodic ticks")
	m = match_new()
	a = m.players["a"]
	b = m.players["b"]
	m.select_target("a","bob",false)
	check(m.action("a",1) == "OK", "cast before invalid completion")
	b["position"] = Vector2(16,-16)
	advance(m,45)
	check(b["hp"] == 100 and a["mana"] == 250 and a["last_event"] == "CAST_FAILED", "completion revalidation")
	m = match_new()
	a = m.players["a"]
	b = m.players["b"]
	m.select_target("a","bob",false)
	m.action("a",1)
	advance(m,45)
	var before: Vector2 = b["position"]
	m._move_player(b, {"axis":Vector2(1,0),"yaw":0.0})
	check(is_equal_approx(before.distance_to(b["position"]),0.128016), "slow movement")
	print("M04_CTF_CHECKS ", checks, " failures=", failures)
	if failures == 0:
		print("M04_CTF_PASS")
	quit(0 if failures == 0 else 1)
