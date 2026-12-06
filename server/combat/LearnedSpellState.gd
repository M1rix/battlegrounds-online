extends RefCounted
## Explicit server-side test ownership snapshot. Catalog candidates are NOT
## learned spells. Never creates a purchase, persistence record or live grant.
const Catalog = preload("res://server/combat/AcquisitionCatalog.gd")
var _known: Dictionary = {}

func configure(catalog: Catalog,players: Dictionary,snapshots: Dictionary) -> bool:
	_known.clear()
	if players.is_empty() or players.size()!=snapshots.size():
		return false
	var next: Dictionary = {}
	for key: Variant in players:
		if not snapshots.has(key) or not snapshots[key] is Dictionary:
			return false
		var snapshot: Dictionary = snapshots[key]
		if not snapshot.has_all(["race","class_id","level","known_ids","base_skills"]) or not snapshot["known_ids"] is Array or not snapshot["base_skills"] is Dictionary:
			return false
		var race: int = int(snapshot["race"])
		if race not in [1,5] or int(snapshot["class_id"])!=8 or int(snapshot["level"])!=10:
			return false
		if (race==1 and int(players[key]["team"])!=1) or (race==5 and int(players[key]["team"])!=2):
			return false
		var owned: Dictionary = {}
		for value: Variant in snapshot["known_ids"]:
			if typeof(value)!=TYPE_INT or int(value)<=0 or owned.has(int(value)):
				return false
			owned[int(value)]=true
		for id: Variant in owned:
			if catalog.starting_candidate(race,int(id)):
				continue
			# Base trainer rows are necessary conditions, not authorization.
			# Validate explicitly supplied ownership without treating "known"
			# as evidence that the previous rank was present.
			var others: Dictionary = owned.duplicate()
			others.erase(id)
			var row: Dictionary = catalog.trainer(int(id))
			var matched: bool = false
			for requirement: Variant in row.get("requirements",[]):
				if catalog.trainer_requirement_status(int(id),int(requirement["TrainerId"]),10,others,snapshot["base_skills"])=="BASE_REQUIREMENTS_MET":
					matched=true
					break
			if not matched:
				return false
		next[key]=owned
	_known=next
	return true

func knows(key: String,id: int) -> bool:
	return _known.has(key) and bool(_known[key].get(id,false))
