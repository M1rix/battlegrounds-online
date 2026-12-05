extends "res://server/match/ArenaSession.gd"
const Flag = preload("res://server/match/FlagState.gd")
const CTF = preload("res://domain/ctf/FlagRules.gd")
const Book = preload("res://server/match/SpellBook.gd")
const MAX_HP: int = 100
const MAX_MANA: int = 250
const RESPAWN_TICKS: int = 300
var flags: Dictionary = {}
var score: Dictionary = {1: 0, 2: 0}
var last_capture: int = 0
var phase: String = "ACTIVE"
var winner: int = 0
var finish_tick: int = 0
var reason: String = ""
var book: Book

func _init(match_id: String, members: Array, accounts: Dictionary, spellbook: Book) -> void:
	super(match_id, members, accounts)
	book = spellbook
	flags = {1: Flag.new(1), 2: Flag.new(2)}
	for key: Variant in players:
		var p: Dictionary = players[key]
		p.merge({"hp": MAX_HP, "mana": MAX_MANA, "gcd": 0, "cooldowns": {}, "cast": {},
			"respawn": 0, "kills": 0, "deaths": 0, "captures": 0, "returns": 0, "slow": 0,
			"burn": {}, "last_event": "", "spawn": p["position"]})

func synchronize(accounts: Dictionary, members: Array) -> void:
	for key: Variant in players.keys():
		var p: Dictionary = players[key]
		if not accounts.has(key) or key not in members or int(accounts[key]["peer"]) == 0:
			_drop(str(key))
			p["cast"] = {}
	super.synchronize(accounts, members)

func _enemy(key: String, other: String) -> bool:
	return super._enemy(key, other) and int(players[key]["hp"]) > 0 and int(players[other]["hp"]) > 0

func _move_player(p: Dictionary, frame: Dictionary) -> void:
	var axis: Vector2 = frame["axis"]
	if phase != "ACTIVE" or int(p["hp"]) == 0:
		return
	if not axis.is_zero_approx() and not p["cast"].is_empty():
		p["cast"] = {}
		p["last_event"] = "CAST_INTERRUPTED"
	if tick < int(p["slow"]):
		axis = axis.limit_length(1.0) * 0.6
	p["position"] = Rules.step(p["position"], axis, float(frame["yaw"]))
	p["yaw"] = frame["yaw"]

func interact(key: String) -> String:
	if phase != "ACTIVE":
		return "MATCH_FINISHED"
	if not players.has(key) or int(players[key]["hp"]) <= 0 or int(players[key]["peer"]) == 0:
		return "NOT_ALIVE"
	var p: Dictionary = players[key]
	var team: int = int(p["team"])
	var own: Flag = flags[team]
	var enemy: Flag = flags[3-team]
	var pos: Vector2 = p["position"]
	if own.state == "DROPPED" and pos.distance_to(own.position) <= CTF.RADIUS:
		own.reset()
		p["returns"] = int(p["returns"]) + 1
		return "OK"
	if enemy.state in ["AT_BASE", "DROPPED"] and pos.distance_to(enemy.position) <= CTF.RADIUS:
		enemy.transition("CARRIED", pos, key)
		return "OK"
	return "FLAG_NOT_IN_RANGE"

func _drop(key: String) -> void:
	if phase != "ACTIVE" or not players.has(key):
		return
	var p: Dictionary = players[key]
	var flag: Flag = flags[3-int(p["team"])]
	if flag.state != "CARRIED" or flag.carrier != key:
		return
	var pos: Vector2 = p["position"]
	if Rules.free_at(pos):
		flag.transition("DROPPED", pos, "", tick + CTF.DROP_TICKS)
	else:
		flag.reset()

func _line_clear(a: Vector2, b: Vector2) -> bool:
	var delta: Vector2 = b - a
	for wall: Rect2 in Rules.WALLS:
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

func _validate_target(key: String, target: String, spell: Dictionary) -> String:
	if not _enemy(key, target):
		return "INVALID_TARGET"
	var pos: Vector2 = players[key]["position"]
	var other: Vector2 = players[target]["position"]
	var distance: float = pos.distance_to(other)
	if distance > float(spell["range"]) or distance < float(spell["min_range"]):
		return "OUT_OF_RANGE"
	if not _line_clear(pos, other):
		return "NO_LINE_OF_SIGHT"
	return "OK"

func action(key: String, slot: int) -> String:
	if phase != "ACTIVE":
		return "MATCH_FINISHED"
	if not Book.SLOT_IDS.has(slot):
		return "UNSUPPORTED_SPELL" if slot >= 1 and slot <= 9 else "INVALID_ACTION"
	if not players.has(key) or int(players[key]["hp"]) <= 0 or int(players[key]["peer"]) == 0:
		return "NOT_ALIVE"
	var p: Dictionary = players[key]
	var spell_id: int = int(Book.SLOT_IDS[slot])
	var spell: Dictionary = book.definitions[spell_id]
	if not p["cast"].is_empty():
		return "CASTING"
	if tick < int(p["gcd"]):
		return "GCD"
	if tick < int(p["cooldowns"].get(spell_id, 0)):
		return "COOLDOWN"
	if int(p["mana"]) < int(spell["cost"]):
		return "NO_MANA"
	var target: String = str(p["target"])
	var valid: String = _validate_target(key, target, spell)
	if valid != "OK":
		return valid
	p["gcd"] = tick + int(spell["gcd"])
	if int(spell["cast"]) > 0:
		p["cast"] = {"id":spell_id,"target":target,"end":tick+int(spell["cast"])}
		p["last_event"] = "CAST_STARTED"
	else:
		_execute(key, target, spell_id)
	return "OK"

func _execute(key: String, target: String, spell_id: int) -> void:
	var p: Dictionary = players[key]
	var spell: Dictionary = book.definitions[spell_id]
	if _validate_target(key, target, spell) != "OK" or int(p["mana"]) < int(spell["cost"]):
		p["last_event"] = "CAST_FAILED"
		return
	p["mana"] = int(p["mana"]) - int(spell["cost"])
	p["cooldowns"][spell_id] = tick + int(spell["cooldown"])
	p["last_event"] = "HIT_%d" % spell_id
	_damage(target, int(spell["damage"]), key)
	var victim: Dictionary = players[target]
	if int(victim["hp"]) > 0:
		if spell_id == 116:
			victim["slow"] = tick + 90
		elif spell_id == 133:
			victim["burn"] = {"source":key,"next":tick+30,"remaining":3}

func _damage(key: String, amount: int, source: String) -> void:
	if phase != "ACTIVE" or not players.has(key):
		return
	var p: Dictionary = players[key]
	if int(p["hp"]) <= 0:
		return
	p["hp"] = maxi(0, int(p["hp"]) - amount)
	if int(p["hp"]) == 0:
		_drop(key)
		p["deaths"] = int(p["deaths"]) + 1
		p["respawn"] = tick + RESPAWN_TICKS
		p["cast"] = {}
		p["burn"] = {}
		p["slow"] = 0
		p["target"] = ""
		p["ack"] = p["received"]
		p["queue"] = []
		p["last_event"] = "DEAD"
		if players.has(source):
			players[source]["kills"] = int(players[source]["kills"]) + 1

func step() -> void:
	super.step()
	if phase != "ACTIVE":
		return
	for flag: Variant in flags.values():
		flag.expire(tick)
	# Fixed phase order: movement, timer expiry, respawn, periodic damage, casts, captures, timeout.
	var keys: Array = players.keys()
	keys.sort()
	for key: Variant in keys:
		var p: Dictionary = players[key]
		if int(p["hp"]) <= 0:
			if tick >= int(p["respawn"]) and int(p["peer"]) != 0:
				p["hp"] = MAX_HP
				p["mana"] = MAX_MANA
				p["position"] = p["spawn"]
				p["respawn"] = 0
				p["gcd"] = 0
				p["cooldowns"] = {}
				p["ack"] = p["received"]
				p["queue"] = []
				p["last_event"] = "RESPAWNED"
			continue
		if tick % 30 == 0:
			p["mana"] = mini(MAX_MANA, int(p["mana"]) + 5)
		var burn: Dictionary = p["burn"]
		if not burn.is_empty() and tick >= int(burn["next"]):
			burn["remaining"] = int(burn["remaining"]) - 1
			burn["next"] = tick + 30
			_damage(str(key), 5, str(burn["source"]))
			if int(burn["remaining"]) <= 0:
				p["burn"] = {}
	for key: Variant in keys:
		var p: Dictionary = players[key]
		var cast: Dictionary = p["cast"]
		if int(p["hp"]) > 0 and int(p["peer"]) != 0 and not cast.is_empty() and tick >= int(cast["end"]):
			p["cast"] = {}
			_execute(str(key), str(cast["target"]), int(cast["id"]))
	for key: Variant in keys:
		var p: Dictionary = players[key]
		if not str(p["target"]).is_empty() and not _enemy(str(key), str(p["target"])):
			p["target"] = ""
	for key: Variant in keys:
		if phase != "ACTIVE":
			break
		_capture(str(key))
	if phase == "ACTIVE" and tick >= CTF.MATCH_TICKS:
		var victor: int = 1 if int(score[1]) > int(score[2]) else 2
		if score[1] == score[2]:
			victor = last_capture
		_finish(victor, "TIMEOUT")

func _capture(key: String) -> void:
	var p: Dictionary = players[key]
	if int(p["hp"]) <= 0 or int(p["peer"]) == 0:
		return
	var team: int = int(p["team"])
	var own: Flag = flags[team]
	var enemy: Flag = flags[3-team]
	var pos: Vector2 = p["position"]
	if own.state != "AT_BASE" or enemy.state != "CARRIED" or enemy.carrier != key or pos.distance_to(CTF.base(team)) > CTF.RADIUS:
		return
	score[team] = int(score[team]) + 1
	p["captures"] = int(p["captures"]) + 1
	last_capture = team
	if int(score[team]) >= 3:
		_finish(team, "THREE_CAPTURES")
		return
	for flag: Variant in flags.values():
		flag.transition("RESPAWNING", CTF.base(flag.owner), "", tick + CTF.RESET_TICKS)

func _finish(team: int, why: String) -> void:
	if phase != "ACTIVE":
		return
	phase = "FINISHED"
	winner = team
	reason = why
	finish_tick = tick
	for flag: Variant in flags.values():
		flag.reset()
	for p: Variant in players.values():
		p["cast"] = {}
		p["burn"] = {}
		p["target"] = ""

func should_close() -> bool:
	return phase == "FINISHED" and tick >= finish_tick + CTF.RESULT_TICKS

func snapshot(key: String) -> Dictionary:
	var result: Dictionary = super.snapshot(key)
	var by_name: Dictionary = {}
	for p: Variant in players.values():
		by_name[p["name"]] = p
	for row: Variant in result["players"]:
		var p: Dictionary = by_name[row["id"]]
		row.merge({"hp":p["hp"],"mana":p["mana"],"max_hp":MAX_HP,"max_mana":MAX_MANA,
			"respawn":p["respawn"],"cast":int(p["cast"].get("id",0)), "cast_end":int(p["cast"].get("end",0)),
			"gcd":p["gcd"],"slow":p["slow"],"kills":p["kills"],"deaths":p["deaths"],
			"captures":p["captures"],"returns":p["returns"],"event":p["last_event"]})
		if row["id"] == result["self"]:
			var cooldowns: Dictionary = {}
			for slot: Variant in Book.SLOT_IDS:
				cooldowns[str(slot)] = int(p["cooldowns"].get(Book.SLOT_IDS[slot], 0))
			row["cooldown_end"] = cooldowns
			var cast_id: int = int(p["cast"].get("id", 0))
			row["cast_start"] = int(p["cast"].get("end", 0)) - int(book.definitions.get(cast_id, {}).get("cast", 0))
	result["ctf"] = {"phase":phase,"winner":winner,"reason":reason,"score_a":score[1],"score_h":score[2],
		"remaining":maxi(0, CTF.MATCH_TICKS-tick),"close_tick":finish_tick+CTF.RESULT_TICKS,
		"flags":[flags[1].view(players), flags[2].view(players)]}
	return result
