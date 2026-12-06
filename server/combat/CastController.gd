extends RefCounted
static func start(p: Dictionary, spell_id: int, target: String, duration: int, tick: int) -> void:
	p["cast"] = {"id":spell_id,"target":target,"end":tick+duration,"start":tick,"duration":duration,"pushbacks":0}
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

# Only validated, non-periodic hostile damage; caller resolves the source
# attributes and pushback modifier. Quantization is the project's 30Hz clock.
static func on_direct_damage(p: Dictionary,tick: int,interrupt_flags: int,reduce_pct: int) -> void:
	var pending: Dictionary = p["cast"]
	if pending.is_empty() or tick>=int(pending["end"]):
		return
	if (interrupt_flags & 0x10)!=0:
		cancel(p)
		return
	if (interrupt_flags & 0x02)==0 or int(pending["pushbacks"])>=2:
		return
	var remaining: int = int(pending["end"])-tick
	var duration: int = int(pending["duration"])
	var delay: int = pushback_ms(floori(float(remaining)*1000.0/30.0),floori(float(duration)*1000.0/30.0),int(pending["pushbacks"]),interrupt_flags,reduce_pct)
	var delay_ticks: int = mini(maxi(0,duration-remaining),ceili(float(delay)*30.0/1000.0))
	if delay_ticks>0:
		pending["end"]=int(pending["end"])+delay_ticks
		pending["pushbacks"]=int(pending["pushbacks"])+1
		p["last_event"]="CAST_DELAYED"
