extends RefCounted
## Restricted self-channel for the verified Undead level-10 PvP preview.
## Source spell_gen_cannibalize -> 20578, AuraEffect::HandlePeriodicHealAurasTick.
## No client target/amount, released corpse objects, gear or heal absorbs.
const SHA: String="6e4b58e1c9fdfb4dfd9521bed05c4f475fae4f95d08906386df53b53dcfd3a7d"
const Clock=preload("res://server/combat/SourceManaSchedule.gd")
const Rules=preload("res://server/combat/SourceRules.gd")
const Damage=preload("res://server/combat/DamageResolver.gd")
var definition: Dictionary={}

func load_pinned() -> Error:
	definition.clear()
	var file: FileAccess=FileAccess.open("res://data/generated/server/utility_audit.json",FileAccess.READ)
	if file==null or file.get_length()>256*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray=file.get_buffer(file.get_length())
	var hash: HashingContext=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("audit_only")!=true or data.get("updates_applied")!=false:
		return ERR_INVALID_DATA
	var by_id: Dictionary={}
	for row: Dictionary in data["spells"]:
		by_id[int(row["id"])]=row
	if not by_id.has_all([20577,20578]):
		return ERR_INVALID_DATA
	var parent: Dictionary=by_id[20577]
	var child: Dictionary=by_id[20578]
	if parent["effects"].size()!=1 or int(parent["effects"][0]["id"])!=3 or int(parent["cost"])!=0 or int(parent["pct"])!=0 or int(parent["cast"])!=0:
		return ERR_INVALID_DATA
	if child["effects"].size()!=1 or int(child["cost"])!=0 or int(child["pct"])!=0 or int(child["gcd"])!=0 or int(child["cast"])!=0:
		return ERR_INVALID_DATA
	var effect: Dictionary=child["effects"][0]
	if int(effect["id"])!=6 or int(effect["aura"])!=20 or int(effect["target"][0])!=1 or (int(child["attributes"][1]) & 0x40)==0:
		return ERR_INVALID_DATA
	var bounds: Vector2i=Damage.effect_bounds(effect,10,int(child["base_level"]),int(child["level"]),int(child["max_level"]))
	if bounds.x!=bounds.y or bounds.x<=0 or int(effect["period"])<=0 or int(child["duration"][0])<=0 or int(child["channel_interrupt"])!=15374:
		return ERR_INVALID_DATA
	definition={"name":str(parent["name"]),"range_m":float(parent["range"][2])*0.9144,
		"gcd":Rules.ticks(int(parent["gcd"])),"cooldown":Rules.ticks(int(parent["cooldown"])),
		"duration_ms":int(child["duration"][0]),"period_ms":int(effect["period"]),
		"heal_pct":bounds.x,"flags":int(child["channel_interrupt"]),"cost":0,"cast":0}
	return OK

func active(p: Dictionary) -> bool:
	return not p.get("source_cannibalize",{}).is_empty()

func corpse_near(players: Dictionary,key: String) -> bool:
	if definition.is_empty() or not players.has(key):
		return false
	var p: Dictionary=players[key]
	var pos: Vector2=p["position"]
	for other: Variant in players:
		if other==key:
			continue
		var candidate: Dictionary=players[other]
		# AnyDeadUnitSpellTargetInRangeCheck; current arena only has
		# online unreleased player bodies, no terrain/combat reach.
		if int(candidate["team"])!=int(p["team"]) and int(candidate["hp"])==0 and int(candidate["peer"])!=0 and pos.distance_to(candidate["position"])<=float(definition["range_m"]):
			return true
	return false

func start(p: Dictionary,tick: int) -> bool:
	if definition.is_empty() or active(p) or tick<0 or int(p["hp"])<=0 or int(p["peer"])==0:
		return false
	var now: int=Clock.tick_ms(tick)
	p["source_cannibalize"]={"start_tick":tick,"next_ms":now+int(definition["period_ms"]),"end_ms":now+int(definition["duration_ms"])}
	return true

func cancel(p: Dictionary) -> void:
	p.erase("source_cannibalize")

func interrupt(p: Dictionary,flags: int) -> void:
	if active(p) and (int(definition["flags"]) & flags)!=0:
		cancel(p)
		p["last_event"]="CHANNEL_INTERRUPTED"

func advance(p: Dictionary,tick: int) -> int:
	if not active(p):
		return 0
	if int(p["hp"])<=0 or int(p["peer"])==0 or p["source_control"].disoriented() or int(p["source_auras"].modifiers(tick)["healing_pct"])!=0:
		cancel(p)
		return 0
	var state: Dictionary=p["source_cannibalize"]
	var now: int=Clock.tick_ms(tick)
	var total: int=0
	while int(state["next_ms"])<=mini(now,int(state["end_ms"])):
		var before: int=int(p["hp"])
		var amount: int=floori(float(p["max_hp"])*float(definition["heal_pct"])/100.0)
		p["hp"]=mini(int(p["max_hp"]),before+amount)
		total+=int(p["hp"])-before
		state["next_ms"]=int(state["next_ms"])+int(definition["period_ms"])
	if total>0:
		p["last_event"]="HEAL_20578"
	if now>=int(state["end_ms"]):
		cancel(p)
	return total

func view(p: Dictionary,tick: int) -> Dictionary:
	if not active(p):
		return {}
	var state: Dictionary=p["source_cannibalize"]
	if Clock.tick_ms(tick)>=int(state["end_ms"]):
		return {}
	return {"id":20578,"start_tick":int(state["start_tick"]),"end_tick":Rules.ticks(int(state["end_ms"])),
		"duration_ticks":Rules.ticks(int(definition["duration_ms"]))}
