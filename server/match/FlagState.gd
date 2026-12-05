extends RefCounted
const Rules = preload("res://domain/ctf/FlagRules.gd")
var owner: int
var state: String = "AT_BASE"
var carrier: String = ""
var position: Vector2
var deadline: int = 0
var generation: int = 0

func _init(team: int) -> void:
	owner = team
	position = Rules.base(team)

func transition(next: String, at: Vector2, actor: String = "", until: int = 0) -> void:
	state = next
	position = at
	carrier = actor
	deadline = until
	generation += 1

func reset() -> void:
	transition("AT_BASE", Rules.base(owner))

func expire(tick: int) -> void:
	if state in ["DROPPED", "RESPAWNING"] and tick >= deadline:
		reset()

func view(players: Dictionary) -> Dictionary:
	var at: Vector2 = position
	var name: String = ""
	if state == "CARRIED" and players.has(carrier):
		at = players[carrier]["position"]
		name = str(players[carrier]["name"])
	return {"team": owner, "state": state, "carrier": name, "x": at.x, "z": at.y, "deadline": deadline, "generation": generation}
