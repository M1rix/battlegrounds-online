extends RefCounted
## Pure read/expiry/stand operations, independent of catalog and schedulers.
static func stand(p: Dictionary) -> void:
	# Unit::SetStandState removes NOT_SEATED auras, not cooldown history.
	if p.get("source_inventory_pending",{}).get("kind")=="consume":
		p["source_inventory_pending"]["cancelled"]=true
	p.erase("source_consumption")
	p.erase("source_seated")

static func advance(p: Dictionary,tick: int) -> void:
	var auras: Dictionary=p.get("source_consumption",{})
	for kind: Variant in auras.keys():
		if int(auras[kind]["end_tick"])<=tick:
			auras.erase(kind)
	# Expiry does not itself stand the player (Unit::SetStandState).

static func amount(p: Dictionary,kind: String,tick: int) -> int:
	if not bool(p.get("source_seated",false)):
		return 0
	var auras: Dictionary=p.get("source_consumption",{})
	var aura: Dictionary=auras.get(kind,{})
	if aura.is_empty() or int(aura["end_tick"])<=tick:
		return 0
	return int(aura["amount"])

static func view(p: Dictionary,tick: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not bool(p.get("source_seated",false)):
		return result
	var auras: Dictionary=p.get("source_consumption",{})
	for kind: Variant in auras:
		var aura: Dictionary=auras[kind]
		if int(aura["end_tick"])>tick:
			result.append({"id":int(aura["id"]),"name":str(aura["name"]),"positive":true,"end_tick":int(aura["end_tick"])})
	return result
