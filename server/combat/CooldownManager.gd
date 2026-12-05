extends RefCounted
static func validate(p: Dictionary, spell_id: int, tick: int) -> String:
	if tick < int(p["gcd"]):
		return "GCD"
	if tick < int(p["cooldowns"].get(spell_id, 0)):
		return "COOLDOWN"
	return "OK"

static func start(p: Dictionary, spell: Dictionary, tick: int) -> void:
	p["gcd"] = tick + int(spell["gcd"])

static func commit(p: Dictionary, spell_id: int, spell: Dictionary, tick: int) -> void:
	p["cooldowns"][spell_id] = tick + int(spell["cooldown"])
