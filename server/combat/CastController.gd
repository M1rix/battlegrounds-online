extends RefCounted
static func start(p: Dictionary, spell_id: int, target: String, duration: int, tick: int) -> void:
	p["cast"] = {"id":spell_id,"target":target,"end":tick+duration}
	p["last_event"] = "CAST_STARTED"

static func cancel(p: Dictionary) -> void:
	if not p["cast"].is_empty():
		p["cast"] = {}
		p["last_event"] = "CAST_INTERRUPTED"

static func take_due(p: Dictionary, tick: int) -> Dictionary:
	var cast: Dictionary = p["cast"]
	if cast.is_empty() or int(cast["end"]) > tick:
		return {}
	p["cast"] = {}
	return cast
