extends RefCounted
## Pure planning for audited direct learning. No purchase or persistent grant.
const Catalog = preload("res://server/combat/AcquisitionCatalog.gd")
const SUPPORTED: Array[int]=[116,118,122,143,205,1459,2136,5143,7300]
const PREVIOUS: Dictionary={143:133,205:116,7300:168}
const TEST_ORDER: Array[int]=[116,143,205,1459,2136,118,5143,122,7300]

static func build(catalog: Catalog,trainer_id: int,level: int,known_ids: Array,base_skills: Dictionary,requested: Array,budget_copper: int) -> Dictionary:
	if level!=10 or budget_copper<0 or requested.size()>SUPPORTED.size():
		return {"status":"INVALID_PLAN"}
	var known: Dictionary={}
	for value: Variant in known_ids:
		if typeof(value)!=TYPE_INT or int(value)<=0 or known.has(value):
			return {"status":"INVALID_OWNERSHIP"}
		known[value]=true
	var cost: int=0
	var entries: Array[Dictionary]=[]
	for value: Variant in requested:
		if typeof(value)!=TYPE_INT or int(value) not in SUPPORTED:
			return {"status":"UNSUPPORTED_SPELL"}
		var id: int=int(value)
		if PREVIOUS.has(id) and not known.has(PREVIOUS[id]):
			return {"status":"REQUIRES_SPELL"}
		var quote: Dictionary=catalog.trainer_quote(id,trainer_id,level,known,base_skills)
		if quote.get("status")!="BASE_REQUIREMENTS_MET":
			return {"status":str(quote.get("status","SOURCE_NOT_VERIFIED"))}
		var price: int=int(quote["base_cost_copper"])
		if price>budget_copper-cost:
			return {"status":"NOT_ENOUGH_MONEY"}
		cost+=price
		known[id]=true
		entries.append(quote)
	var result_ids: Array=known.keys()
	result_ids.sort()
	return {"status":"PLAN_READY","known_ids":result_ids,"entries":entries,"total_copper":cost,"remaining_copper":budget_copper-cost}
