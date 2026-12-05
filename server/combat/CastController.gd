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

# Spell::Delayed, Spell.cpp:7131ff. A non-channelled cast, milliseconds.
# Engine damage/interrupt orchestration is intentionally not enabled by this helper.
static func pushback_ms(remaining_ms: int,original_ms: int,already_delayed: int,interrupt_flags: int,reduce_pct: int) -> int:
	if (interrupt_flags & 2)==0 or already_delayed>=2 or reduce_pct>=100:
		return 0
	return maxi(0,mini(original_ms-remaining_ms,500-int(500.0*float(reduce_pct)/100.0)))
