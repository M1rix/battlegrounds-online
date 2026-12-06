extends RefCounted
## Explicit supported aura subset; no unknown aura may mutate state.
const ArmorProc = preload("res://server/combat/FrostArmorProc.gd")
var instances: Dictionary = {}

func apply(source: String, spell_id: int, spell: Dictionary, tick: int, rng: RandomNumberGenerator, periodic_context: Callable = Callable()) -> bool:
	if int(spell["duration"])<=0:
		return false
	var effects: Array[Dictionary] = []
	for effect: Variant in spell["effects"]:
		if int(effect["kind"])==2:
			continue
		var kind: int = int(effect["aura"])
		if int(effect["kind"])!=6 or kind not in [3,22,29,33,42,118,138]:
			return false
		if kind==29 and (spell_id!=1459 or int(effect["misc"])!=3):
			return false
		var raw: int = rng.randi_range(int(effect["min"]),int(effect["max"]))
		var instance: Dictionary = {"kind":kind,"amount":raw,"misc":int(effect["misc"]),"trigger":int(effect["trigger"]),
			"period":int(effect["period"]),"next":tick+int(effect["period"])}
		if kind==3 and periodic_context.is_valid():
			var snapshot: Dictionary = periodic_context.call(raw)
			if snapshot.is_empty():
				return false
			instance["periodic_snapshot"]=snapshot.duplicate(true)
		effects.append(instance)
	if effects.is_empty():
		return false
	# Restricted same-rank-chain default from Aura::CanStackWith:
	# same caster refresh/replacement; different-caster periodic auras
	# coexist, nonperiodic same-chain effects do not unless attr3 permits.
	# No claim about arbitrary SQL exclusive groups or item auras.
	var chain: int = int(spell.get("rank_chain",spell_id))
	var periodic: bool = _has_periodic_damage(effects)
	for key: Variant in instances.keys():
		var existing: Dictionary = instances[key]
		if int(existing.get("rank_chain",existing["spell"]))!=chain:
			continue
		if str(existing["source"])!=source and spell_id!=1459:
			if bool(spell.get("stack_diff_casters",false)) or (periodic and _has_periodic_damage(existing["effects"])):
				continue
		instances.erase(key)
	instances["%d:%s" % [spell_id,source]]={"spell":spell_id,"rank_chain":chain,"source":source,"end":tick+int(spell["duration"]),
		"dispel":int(spell["dispel"]),"positive":bool(spell["self"]) or bool(spell.get("friendly",false)),"effects":effects,
		"proc_rule":spell.get("proc_rule",{}).duplicate(true)}
	return true

static func _has_periodic_damage(effects: Array) -> bool:
	for effect: Dictionary in effects:
		if int(effect["kind"])==3:
			return true
	return false

func modifiers(tick: int) -> Dictionary:
	var result: Dictionary = {"armor":0,"movement_pct":0,"melee_haste_pct":0,"healing_pct":0,"intellect":0}
	for aura: Variant in instances.values():
		if int(aura["end"])<=tick:
			continue
		for effect: Variant in aura["effects"]:
			var amount: int = int(effect["amount"])
			match int(effect["kind"]):
				22:
					if int(effect["misc"]) & 1:
						result["armor"]+=amount
				29: result["intellect"]+=amount
				33: result["movement_pct"]=mini(int(result["movement_pct"]),amount)
				118: result["healing_pct"]+=amount
				138: result["melee_haste_pct"]=mini(int(result["melee_haste_pct"]),amount)
	return result

func advance(tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var keys: Array = instances.keys()
	keys.sort()
	for key: Variant in keys:
		var aura: Dictionary = instances[key]
		for effect: Variant in aura["effects"]:
			if int(effect["kind"])!=3 or int(effect["period"])<=0:
				continue
			while int(effect["next"])<=mini(tick,int(aura["end"])):
				events.append({"source":aura["source"],"amount":int(effect["amount"]),"spell":int(aura["spell"]),
					"periodic_snapshot":effect.get("periodic_snapshot",{}).duplicate(true)})
				effect["next"]=int(effect["next"])+int(effect["period"])
		if int(aura["end"])<=tick:
			instances.erase(key)
	return events

func proc_spell(event_mask: int,hit_mask: int,tick: int,spell_type_mask: int = 1,triggered: bool = false) -> int:
	for aura: Variant in instances.values():
		if int(aura.get("rank_chain",aura["spell"]))==168 and int(aura["end"])>tick:
			if not ArmorProc.matches(aura["proc_rule"],event_mask,hit_mask,spell_type_mask,triggered):
				continue
			for effect: Variant in aura["effects"]:
				if int(effect["kind"])==42:
					return int(effect["trigger"])
	return 0

func remove_by_dispel(category: int, positive: bool, tick: int) -> bool:
	# Internal removal primitive only, not a complete dispel spell resolver.
	if category<=0:
		return false
	var keys: Array = instances.keys()
	keys.sort()
	for key: Variant in keys:
		var aura: Dictionary = instances[key]
		if int(aura["end"])>tick and int(aura["dispel"])==category and bool(aura["positive"])==positive:
			instances.erase(key)
			return true
	return false

# Only primitive public DTO fields. Never expose internal mutable aura state.
func view(tick: int,names: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var keys: Array = instances.keys()
	keys.sort()
	for key: Variant in keys:
		var aura: Dictionary = instances[key]
		var id: int = int(aura["spell"])
		if int(aura["end"])<=tick or not names.has(id):
			continue
		result.append({"id":id,"name":str(names[id]),"positive":bool(aura["positive"]),"end_tick":int(aura["end"])})
	return result

# Restricted source mechanic lookup; whole aura removal follows
# Unit::RemoveAurasWithMechanic (Unit.cpp:4090ff).
func remove_immune_mechanics(racial: RefCounted,tick: int) -> void:
	for key: Variant in instances.keys():
		if int(instances[key]["end"])>tick and racial.immune_to_spell(int(instances[key]["spell"]),tick):
			instances.erase(key)
