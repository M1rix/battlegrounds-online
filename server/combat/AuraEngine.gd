extends RefCounted
## M04 compatibility effects only. Real DBC aura dispatch is a separate M05 gate.
static func apply_legacy(victim: Dictionary, source: String, spell_id: int, tick: int) -> void:
	if int(victim["hp"]) <= 0:
		return
	if spell_id == 116:
		victim["slow"] = tick + 90
	elif spell_id == 133:
		victim["burn"] = {"source":source,"next":tick+30,"remaining":3}

static func movement_scale(p: Dictionary, tick: int) -> float:
	return 0.6 if tick < int(p["slow"]) else 1.0

static func advance(p: Dictionary, tick: int) -> Dictionary:
	var burn: Dictionary = p["burn"]
	if burn.is_empty() or tick < int(burn["next"]):
		return {}
	burn["remaining"] = int(burn["remaining"]) - 1
	burn["next"] = tick + 30
	var event: Dictionary = {"source":str(burn["source"]), "amount":5}
	if int(burn["remaining"]) <= 0:
		p["burn"] = {}
	return event
