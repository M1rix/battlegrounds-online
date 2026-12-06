extends RefCounted
## Immutable verified candidate data, not a trainer service or learned-state grant.
const SHA: String = "cd96d2b94784cc07aff322cbc89c163d906d3f752fe0843f235641693b583270"
var _races: Dictionary = {}
var _trainer: Dictionary = {}

func load_pinned() -> Error:
	_races.clear()
	_trainer.clear()
	var file: FileAccess = FileAccess.open("res://data/generated/server/acquisition.json",FileAccess.READ)
	if file==null or file.get_length()>256*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("level")!=10 or data.get("class_id")!=8 or data.get("updates_applied")!=false:
		return ERR_INVALID_DATA
	var next_trainer: Dictionary = {}
	for row: Variant in data["trainer_candidates"]:
		var id: int = int(row["id"])
		if next_trainer.has(id):
			return ERR_INVALID_DATA
		next_trainer[id]=row
	if next_trainer.size()!=12 or data["race_rows"].size()!=2:
		return ERR_INVALID_DATA
	_races=data["race_rows"].duplicate(true)
	_trainer=next_trainer
	return OK

func racial(race: int,id: int) -> Dictionary:
	if not _races.has(str(race)):
		return {}
	for row: Variant in _races[str(race)]["racial_candidates"]:
		if int(row["id"])==id:
			return row.duplicate(true)
	return {}

func trainer(id: int) -> Dictionary:
	return _trainer.get(id,{}).duplicate(true)

func starting_candidate(race: int,id: int) -> bool:
	if not _races.has(str(race)):
		return false
	for row: Variant in _races[str(race)]["starting_candidates"]:
		if int(row["id"])==id:
			return true
	return false

# Necessary conditions only. No claim that trainer/rank/script/economy
# requirements not represented in the base snapshot have passed.
func trainer_requirement_status(id: int,trainer_id: int,level: int,known: Dictionary,base_skills: Dictionary) -> String:
	if not _trainer.has(id):
		return "OUTSIDE_CATALOG"
	if known.has(id) and bool(known[id]):
		return "KNOWN"
	for row: Variant in _trainer[id]["requirements"]:
		if int(row["TrainerId"])!=trainer_id:
			continue
		if level<int(row["ReqLevel"]):
			return "REQUIRES_LEVEL"
		for field: String in ["ReqAbility1","ReqAbility2","ReqAbility3"]:
			var required: int = int(row[field])
			if required!=0 and not bool(known.get(required,false)):
				return "REQUIRES_SPELL"
		var skill: int = int(row["ReqSkillLine"])
		if skill!=0 and int(base_skills.get(skill,-1))<int(row["ReqSkillRank"]):
			return "REQUIRES_SKILL"
		return "BASE_REQUIREMENTS_MET"
	return "WRONG_TRAINER"

# Base TDB quote only. MoneyCost is copper, before NPC reputation discount.
func trainer_quote(id: int,trainer_id: int,level: int,known: Dictionary,base_skills: Dictionary) -> Dictionary:
	var status: String=trainer_requirement_status(id,trainer_id,level,known,base_skills)
	if status!="BASE_REQUIREMENTS_MET":
		return {"status":status}
	for row: Dictionary in _trainer[id]["requirements"]:
		if int(row["TrainerId"])==trainer_id:
			var price: int=int(row["MoneyCost"])
			if price<0:
				return {"status":"SOURCE_NOT_VERIFIED"}
			return {"status":status,"spell_id":id,"trainer_id":trainer_id,"base_cost_copper":price}
	return {"status":"WRONG_TRAINER"}
