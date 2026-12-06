extends RefCounted
## Strict private adapter DTO normalization (JSON numeric values are floats).
static func revision(reply: Dictionary,field: String="revision") -> int:
	var raw: Variant=reply.get(field)
	if typeof(raw) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(raw)) or float(raw)<0 or float(raw)>9007199254740991.0 or float(raw)!=floor(float(raw)):
		return -1
	return int(raw)

static func snapshot(reply: Dictionary) -> Dictionary:
	if reply.get("code")!="OK" or revision(reply)<0:
		return {}
	var raw: Variant=reply.get("bag")
	if not raw is Array or raw.size()!=16:
		return {}
	var bag: Array=[]
	for row: Variant in raw:
		if not row is Dictionary:
			return {}
		if row.is_empty():
			bag.append({})
			continue
		var id: int=revision(row,"id")
		var count: int=revision(row,"count")
		if row.size()!=2 or id not in [2288,5349,5350] or count<1 or count>20:
			return {}
		bag.append({"id":id,"count":count})
	return {"bag":bag,"revision":revision(reply)}
