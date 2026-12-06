extends RefCounted
## Restricted source clock; not a cast authorization or damage resolver.
## Spell::DelayedChannel and Unit::DelayOwnedAuras shorten duration, not period.
const SHA: String = "740157fbec34a152a374db033ab62a702c2f59fb3c38ab502dc5d7f58d379047"
const Clock = preload("res://server/combat/SourceManaSchedule.gd")
const Stats = preload("res://server/combat/StatCalculator.gd")
const Rules = preload("res://server/combat/SourceRules.gd")
var _definition: Dictionary = {}
var _child: Dictionary = {}
var _child_spell: Dictionary = {}
var _state: Dictionary = {}
var _last_ms: int = -1

func load_pinned() -> Error:
	_definition.clear()
	_child.clear()
	_child_spell.clear()
	_state.clear()
	_last_ms=-1
	var file: FileAccess=FileAccess.open("res://data/generated/server/spell_triggers.json",FileAccess.READ)
	if file==null or file.get_length()>128*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray=file.get_buffer(file.get_length())
	var hash: HashingContext=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("updates_applied")!=false:
		return ERR_INVALID_DATA
	var rows: Dictionary={}
	for row: Variant in data["spells"]:
		rows[int(row["id"])]=row
	if not rows.has_all([5143,7268]):
		return ERR_INVALID_DATA
	var parent: Dictionary=rows[5143]
	var child: Dictionary=rows[7268]
	var effects: Array=parent["effects"]
	if effects.size()!=2 or int(effects[1]["aura"])!=23 or int(effects[1]["trigger"])!=7268 or int(effects[1]["period"])<=0 or int(parent["duration"][0])<=0:
		return ERR_INVALID_DATA
	if (int(parent["attributes"][4]) & 0x08000000)==0 or child["effects"].size()!=1 or int(child["effects"][0]["id"])!=2:
		return ERR_INVALID_DATA
	if int(effects[0]["id"])!=6 or int(effects[0]["aura"])!=4 or int(effects[0]["target"][0])!=6 or int(effects[0]["target"][1])!=0 or int(effects[1]["id"])!=6 or int(effects[1]["target"][0])!=1 or int(effects[1]["target"][1])!=0 or int(parent["cast"])!=0 or int(parent["school"])!=64:
		return ERR_INVALID_DATA
	_definition={"id":5143,"trigger":7268,"duration_ms":int(parent["duration"][0]),
		"period_ms":int(effects[1]["period"]),"flags":int(parent["channel_interrupt"]),
		"mana_pct":int(parent["pct"]),"range_yards":float(parent["range"][2]),
		"fixed_cost":int(parent["cost"]),"gcd_ms":int(parent["gcd"]),
		"cooldown_ms":maxi(int(parent["cooldown"]),int(parent["category_cooldown"])),
		"initial_aggro":(int(parent["attributes"][1]) & 0x400)==0 and (int(parent["attributes"][3]) & 0x20000)==0,
		"min_range_yards":float(parent["range"][0]),"movement_interrupt":(int(parent["interrupt"]) & 1)!=0}
	# DefenseType parent=NONE, child=MAGIC independently verified in DBC
	# field 213 (M05_CHANNEL_HIT_SOURCE); TDB custom attr 4096 = negative
	# effect 0, not binary. SpellMgr school damage can crit.
	var custom: Array = data["sql"]["spell_custom_attr"]
	if custom.size()!=1 or int(custom[0]["entry"])!=7268 or int(custom[0]["attributes"])!=4096:
		_definition.clear()
		return ERR_INVALID_DATA
	var effect: Dictionary = child["effects"][0]
	if int(child["school"])!=64 or float(child["speed"])<=0.0 or float(effect["coefficient"])<0.0 or int(effect["target"][0])!=77 or int(child["attributes"][3])!=512:
		_definition.clear()
		return ERR_INVALID_DATA
	_child=child.duplicate(true)
	_child_spell={"school":int(child["school"]),"max_level":int(child["max_level"]),
		"direct_coefficient":float(effect["coefficient"]),"direct_can_crit":true,"direct_binary":false,
		"initial_aggro":(int(child["attributes"][1]) & 0x400)==0 and (int(child["attributes"][3]) & 0x20000)==0,
		"damage_pushback":(int(child["attributes"][7]) & 0x40)==0 and (int(child["attributes"][3]) & 0x02000000)==0}
	return OK

func definition() -> Dictionary:
	return _definition.duplicate(true)

func parent_spell(base_mana: int) -> Dictionary:
	if _definition.is_empty() or base_mana<=0:
		return {}
	return {"cost":Stats.mana_cost(base_mana,int(_definition["fixed_cost"]),int(_definition["mana_pct"])),
		"gcd":Rules.ticks(int(_definition["gcd_ms"])),"cooldown":Rules.ticks(int(_definition["cooldown_ms"])),
		"range":float(_definition["range_yards"])*0.9144,"min_range":float(_definition["min_range_yards"])*0.9144}

# Spell::UpdateChanneledTargetList and Spell.h: 10% tolerance capped
# at 3 yards. Existing planar geometry excludes creature combat reach.
func retention_range_m() -> float:
	var yards: float = float(_definition.get("range_yards",0.0))
	return (yards+minf(3.0,yards*0.1))*0.9144

func target() -> String:
	return str(_state.get("target",""))

func cancel_on_movement() -> void:
	if bool(_definition.get("movement_interrupt",false)):
		cancel()

func child_spell() -> Dictionary:
	return _child_spell.duplicate(true)

func view(tick: int) -> Dictionary:
	if not active() or Clock.tick_ms(tick)>=int(_state["end_ms"]):
		return {}
	return {"id":5143,"start_tick":int(_state["start_tick"]),
		"end_tick":Rules.ticks(int(_state["end_ms"])),"duration_ticks":Rules.ticks(int(_definition["duration_ms"]))}

func child() -> Dictionary:
	return _child.duplicate(true)

func active() -> bool:
	return not _state.is_empty()

func start_after_validated_hit(target: String,tick: int,crit_pct: float) -> bool:
	if _definition.is_empty() or active() or target.is_empty() or tick<0 or not is_finite(crit_pct) or crit_pct<0.0:
		return false
	var now: int=Clock.tick_ms(tick)
	if now<_last_ms:
		return false
	_last_ms=now
	_state={"target":target,"start_tick":tick,"end_ms":now+int(_definition["duration_ms"]),
		"next_ms":now+int(_definition["period_ms"]),"delays":0,"crit_pct":crit_pct}
	return true

func cancel() -> void:
	_state.clear()

func advance(tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary]=[]
	var now: int=Clock.tick_ms(tick)
	if not active() or now<_last_ms:
		return events
	_last_ms=now
	while int(_state["next_ms"])<=mini(now,int(_state["end_ms"])):
		events.append({"target":str(_state["target"]),"id":int(_definition["trigger"]),
			"crit_pct":float(_state["crit_pct"]),"tick":ceili(float(_state["next_ms"])*30.0/1000.0)})
		_state["next_ms"]=int(_state["next_ms"])+int(_definition["period_ms"])
	if now>=int(_state["end_ms"]):
		cancel()
	return events

# Caller must have validated damage type, source flags, immunity and target.
# A caller must advance to the damage tick before applying pushback.
func direct_damage_pushback(tick: int,reduce_pct: int) -> bool:
	if not active() or reduce_pct<0 or reduce_pct>=100:
		return false
	var now: int=Clock.tick_ms(tick)
	if now!=_last_ms or now>=int(_state["end_ms"]) or (int(_definition["flags"]) & 0x4000)==0 or int(_state["delays"])>=2:
		return false
	var delay: int=int(float(_definition["duration_ms"])*0.25)
	delay-=int(float(delay)*float(reduce_pct)/100.0)
	if delay<=0:
		return false
	_state["end_ms"]=maxi(now,int(_state["end_ms"])-delay)
	_state["delays"]=int(_state["delays"])+1
	return true
