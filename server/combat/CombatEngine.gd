extends RefCounted
## Independent match-local orchestration. No flags, score, network or CTF types.
signal died(key: String)
const Book = preload("res://server/match/SpellBook.gd")
const Combatant = preload("res://server/combat/Combatant.gd")
const Cast = preload("res://server/combat/CastController.gd")
const Auras = preload("res://server/combat/AuraEngine.gd")
const Executor = preload("res://server/combat/SpellExecutor.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const RESPAWN_TICKS: int = 300
var players: Dictionary
var units: Dictionary = {}
var executor: Executor
var enabled: bool = true

func _init(state: Dictionary, book: Book, obstacles: Array[Rect2]) -> void:
	players = state
	executor = Executor.new(book, Target.new(obstacles), _damage)
	for key: Variant in players:
		units[key] = Combatant.new(str(key), players[key], 100, 250)

func synchronize() -> void:
	for key: Variant in units.keys():
		if not players.has(key):
			units.erase(key)

func on_peer_disconnected(key: String) -> void:
	if players.has(key):
		Cast.cancel(players[key])

func movement(p: Dictionary, axis: Vector2, tick: int) -> Vector2:
	if not enabled or int(p["hp"]) <= 0:
		return Vector2.ZERO
	if not axis.is_zero_approx():
		Cast.cancel(p)
	return axis.limit_length(1.0) * Auras.movement_scale(p, tick)

func action(key: String, slot: int, tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.action(players, key, slot, tick)

func _damage(key: String, amount: int, source: String, tick: int) -> void:
	if not enabled or not units.has(key):
		return
	var unit: Combatant = units[key]
	if not unit.alive():
		return
	var p: Dictionary = unit.state
	p["hp"] = Damage.remaining_health(int(p["hp"]), amount)
	if unit.alive():
		return
	p["deaths"] = int(p["deaths"]) + 1
	p["respawn"] = tick + RESPAWN_TICKS
	unit.clear_effects()
	p["target"] = ""
	p["ack"] = p["received"]
	p["queue"] = []
	p["last_event"] = "DEAD"
	if players.has(source):
		players[source]["kills"] = int(players[source]["kills"]) + 1
	died.emit(key)

func step(tick: int) -> void:
	if not enabled:
		return
	var keys: Array = units.keys()
	keys.sort()
	for key: Variant in keys:
		var unit: Combatant = units[key]
		var p: Dictionary = unit.state
		if not unit.alive():
			if tick >= int(p["respawn"]) and unit.online():
				unit.respawn()
			continue
		if tick % 30 == 0:
			p["mana"] = mini(int(p["max_mana"]), int(p["mana"]) + 5)
		var event: Dictionary = Auras.advance(p, tick)
		if not event.is_empty():
			_damage(str(key), int(event["amount"]), str(event["source"]), tick)
	for key: Variant in keys:
		var unit: Combatant = units[key]
		if not unit.alive() or not unit.online():
			continue
		var cast: Dictionary = Cast.take_due(unit.state, tick)
		if not cast.is_empty():
			executor.execute(players, str(key), str(cast["target"]), int(cast["id"]), tick)
	for key: Variant in keys:
		var p: Dictionary = players[key]
		if not str(p["target"]).is_empty() and not Target.enemy(players, str(key), str(p["target"])):
			p["target"] = ""

func finish() -> void:
	enabled = false
	for unit: Variant in units.values():
		unit.clear_effects()
		unit.state["target"] = ""
