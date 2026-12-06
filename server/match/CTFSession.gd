extends "res://server/match/ArenaSession.gd"
const Flag = preload("res://server/match/FlagState.gd")
const CTF = preload("res://domain/ctf/FlagRules.gd")
const Book = preload("res://server/match/SpellBook.gd")
const Combat = preload("res://server/combat/CombatEngine.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
var combat: Combat
var flags: Dictionary = {}
var score: Dictionary = {1: 0, 2: 0}
var last_capture: int = 0
var phase: String = "ACTIVE"
var winner: int = 0
var finish_tick: int = 0
var reason: String = ""
var preview_block_reason: String = ""
var book: Book

func _init(match_id: String, members: Array, accounts: Dictionary, spellbook: Book) -> void:
	super(match_id, members, accounts)
	book = spellbook
	flags = {1: Flag.new(1), 2: Flag.new(2)}
	combat = Combat.new(players, book, Rules.WALLS)
	combat.died.connect(_drop)
	for key: Variant in players:
		players[key].merge({"captures":0, "returns":0})

func synchronize(accounts: Dictionary, members: Array) -> void:
	for key: Variant in players.keys():
		var p: Dictionary = players[key]
		if not accounts.has(key) or key not in members or int(accounts[key]["peer"]) == 0:
			_drop(str(key))
			combat.on_peer_disconnected(str(key))
	super.synchronize(accounts, members)
	combat.synchronize()

func _enemy(key: String, other: String) -> bool:
	return Target.enemy(players, key, other)

func _move_player(p: Dictionary, frame: Dictionary) -> void:
	var axis: Vector2 = frame["axis"]
	if phase != "ACTIVE" or int(p["hp"]) == 0:
		return
	axis = combat.movement(p, axis, tick)
	if combat.forced_motion(p):
		return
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
		combat.executor.interrupt_utility(p,0x800)
		own.reset()
		p["returns"] = int(p["returns"]) + 1
		return "OK"
	if enemy.state in ["AT_BASE", "DROPPED"] and pos.distance_to(enemy.position) <= CTF.RADIUS:
		combat.executor.interrupt_utility(p,0x800)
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

func action(key: String, slot: int) -> String:
	return combat.action(key, slot, tick)

# Compatibility seam for deterministic M04 regression tests.
func _damage(key: String, amount: int, source: String) -> void:
	combat._damage(key, amount, source, tick)

func step() -> void:
	super.step()
	if phase != "ACTIVE":
		return
	for flag: Variant in flags.values():
		flag.expire(tick)
	combat.step(tick)
	combat.advance_forced_motion(tick)
	var keys: Array = players.keys()
	keys.sort()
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
	combat.finish()

func should_close() -> bool:
	return phase == "FINISHED" and tick >= finish_tick + CTF.RESULT_TICKS

func snapshot(key: String) -> Dictionary:
	var result: Dictionary = super.snapshot(key)
	var by_name: Dictionary = {}
	for p: Variant in players.values():
		by_name[p["name"]] = p
	for row: Variant in result["players"]:
		var p: Dictionary = by_name[row["id"]]
		row.merge({"hp":p["hp"],"mana":p["mana"],"max_hp":p["max_hp"],"max_mana":p["max_mana"],
			"respawn":p["respawn"],"cast":int(p["cast"].get("id",0)), "cast_end":int(p["cast"].get("end",0)),
			"gcd":p["gcd"],"slow":p["slow"],"kills":p["kills"],"deaths":p["deaths"],
			"captures":p["captures"],"returns":p["returns"],"event":p["last_event"]})
		if book.ruleset=="SOURCE_PREVIEW":
			row["transform_entry"]=combat.transform_entry(p)
			row["forced_motion"]=combat.forced_motion(p)
		if row["id"] in [result["self"],result["target"]]:
			# Keys remain server-owned; only own/selected-target aura DTO is sent.
			var actor_key: String = ""
			for player_key: Variant in players:
				if players[player_key]["name"]==row["id"]:
					actor_key=str(player_key)
					break
			row["auras"]=combat.aura_view(actor_key,tick)
		if row["id"] == result["self"]:
			row["motion_scale"]=combat.motion_scale(p,tick) if phase=="ACTIVE" else 0.0
			var cooldowns: Dictionary = {}
			for slot: Variant in Book.SLOT_IDS:
				cooldowns[str(slot)] = int(p["cooldowns"].get(Book.SLOT_IDS[slot], 0))
			row["cooldown_end"] = cooldowns
			row["action_slots"] = book.slot_view()
			row["channel"] = combat.executor.channel_view(p,tick)
			var cast_id: int = int(p["cast"].get("id", 0))
			row["cast_start"] = int(p["cast"].get("end", 0)) - int(book.definitions.get(cast_id, {}).get("cast", 0))
	result["ctf"] = {"ruleset":book.ruleset,"phase":phase,"winner":winner,"reason":reason,"score_a":score[1],"score_h":score[2],
		"remaining":maxi(0, CTF.MATCH_TICKS-tick),"close_tick":finish_tick+CTF.RESULT_TICKS,
		"flags":[flags[1].view(players), flags[2].view(players)]}
	if not preview_block_reason.is_empty():
		result["ctf"]["preview_block_reason"]=preview_block_reason
	return result
