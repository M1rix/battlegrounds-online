extends RefCounted
## Restricted source-preview scheduler. All rate modifiers must be supplied
## explicitly; normal SOURCE_LOCKED matches never instantiate this.
const Regen = preload("res://server/combat/ManaRegeneration.gd")
const Consumption = preload("res://server/combat/SourceConsumption.gd")
var _entries: Dictionary = {}
var _last_ms: int = 0
var _configured: bool = false

static func tick_ms(tick: int) -> int:
	return floori(float(tick)*1000.0/30.0)

func configure(players: Dictionary,profiles: Dictionary,inputs: Dictionary,tick: int) -> bool:
	if tick<0 or players.is_empty() or inputs.size()!=players.size():
		return false
	var next: Dictionary = {}
	for key: Variant in players:
		if not inputs.has(key) or not inputs[key] is Dictionary:
			return false
		var row: Dictionary = inputs[key]
		if not row.has_all(["world_rate","spirit_multiplier","mp5","interrupt_pct"]):
			return false
		for field: String in ["world_rate","spirit_multiplier","mp5","interrupt_pct"]:
			if typeof(row[field]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(row[field])) or float(row[field])<0.0:
				return false
		if float(row["interrupt_pct"])>100.0:
			return false
		var team: int = int(players[key]["team"])
		if team not in [1,2]:
			return false
		var race: int = 1 if team==1 else 5
		if not profiles.has(race) or not profiles[race].has("base_spirit_mana_per_second"):
			return false
		var spirit: float = float(profiles[race]["base_spirit_mana_per_second"])*float(row["spirit_multiplier"])
		var mp5_rate: float = float(row["mp5"])/5.0
		next[key]={"regen":Regen.new(),"normal":mp5_rate+spirit,
			"interrupted":mp5_rate+spirit*float(row["interrupt_pct"])/100.0,"world_rate":float(row["world_rate"]),"spirit_multiplier":float(row["spirit_multiplier"]),
			"mp5_rate":mp5_rate,"interrupt_pct":float(row["interrupt_pct"])}
	_entries=next
	_last_ms=tick_ms(tick)
	_configured=true
	return true

func advance(players: Dictionary,tick: int) -> void:
	if not _configured:
		return
	var now: int = tick_ms(tick)
	if now<=_last_ms:
		return
	var elapsed: int = now-_last_ms
	_last_ms=now
	for key: Variant in _entries.keys():
		if not players.has(key):
			_entries.erase(key)
			continue
		var p: Dictionary = players[key]
		if int(p["hp"])<=0 or int(p["peer"])==0:
			continue
		var row: Dictionary = _entries[key]
		var regen: Regen = row["regen"]
		var last_tick: int = int(p.get("last_mana_use_tick",-1))
		var last_ms: int = tick_ms(last_tick) if last_tick>=0 else -1
		var normal: float = float(row["normal"])
		var interrupted: float = float(row["interrupted"])
		if p.has("source_stats"):
			var spirit: float = float(p["source_stats"]["base_spirit_mana_per_second"])*float(row["spirit_multiplier"])
			normal=float(row["mp5_rate"])+spirit
			interrupted=float(row["mp5_rate"])+spirit*float(row["interrupt_pct"])/100.0
		# Player::UpdateManaRegen: flat MP5 applies to both cast states.
		var drink: float=float(Consumption.amount(p,"drink",tick))/5.0
		normal+=drink
		interrupted+=drink
		p["mana"]=regen.advance(int(p["mana"]),int(p["max_mana"]),elapsed,now,last_ms,10,float(row["world_rate"]),
			normal,interrupted)

func clear_fraction(key: String) -> void:
	if _entries.has(key):
		var regen: Regen = _entries[key]["regen"]
		regen.fraction=0.0
