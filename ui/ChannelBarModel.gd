extends RefCounted
## Pure view model. Only an authoritative channel DTO can show the bar.
static func view(row: Dictionary,tick: int) -> Dictionary:
	if not row.has_all(["id","start_tick","end_tick","duration_ticks"]) or int(row["id"]) not in [5143,20578]:
		return {}
	var duration: int = int(row["duration_ticks"])
	var remaining: int = int(row["end_tick"])-tick
	if duration<=0 or remaining<=0 or tick<int(row["start_tick"]):
		return {}
	return {"max":duration,"remaining":mini(duration,remaining)}
