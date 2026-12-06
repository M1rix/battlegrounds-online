extends RefCounted
## Verified source definitions for a restricted rank-two preview.
const SHA: String = "fa94865e8dafb5ad3a843efa27ddf24f4bf5915d18a26a38098f1070c1b70563"
const Damage = preload("res://server/combat/DamageResolver.gd")
const Stats = preload("res://server/combat/StatCalculator.gd")
const Rules = preload("res://server/combat/SourceRules.gd")
const ArmorProc = preload("res://server/combat/FrostArmorProc.gd")
const SIGNATURES: Dictionary = {143:[[2,0],[6,3]],205:[[6,33],[2,0],[6,118]],7300:[[6,22],[6,42]],1459:[[6,29]]}
var definitions: Dictionary = {}
var metadata: Dictionary = {}

func load_pinned(base_mana: int) -> Error:
	definitions.clear()
	metadata.clear()
	var file: FileAccess = FileAccess.open("res://data/generated/server/spell_extension.json",FileAccess.READ)
	if file==null or file.get_length()>128*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("updates_applied")!=false:
		return ERR_INVALID_DATA
	var ranks: Dictionary = {}
	for row: Variant in data["ranks"]:
		ranks[int(row["spell_id"])]=row
	var next: Dictionary = {}
	var next_meta: Dictionary = {}
	for row: Variant in data["spells"]:
		var id: int = int(row["id"])
		next_meta[id]=row.duplicate(true)
		if not SIGNATURES.has(id):
			continue
		if (id!=1459 and (not ranks.has(id) or int(ranks[id]["rank"])!=2)) or int(row["level"])>10:
			return ERR_INVALID_DATA
		var chain: int = id if id==1459 else int(ranks[id]["first_spell_id"])
		var signatures: Array = []
		var effects: Array[Dictionary] = []
		var direct: float = 0.0
		var periodic: float = 0.0
		for effect: Variant in row["effects"]:
			var kind: int = int(effect["id"])
			var aura: int = int(effect["aura"])
			signatures.append([kind,aura])
			var bounds: Vector2i = Damage.effect_bounds(effect,10,int(row["base_level"]),int(row["level"]),int(row["max_level"]))
			effects.append({"kind":kind,"aura":aura,"min":bounds.x,"max":bounds.y,"misc":int(effect["misc"]),
				"trigger":int(effect["trigger"]),"period":Rules.ticks(int(effect["period"]))})
			if kind==2:
				direct=float(effect["coefficient"])
			elif kind==6 and aura==3:
				periodic=float(effect["coefficient"])
		if signatures!=SIGNATURES[id]:
			return ERR_INVALID_DATA
		next[id]={"name":str(row["name"]),"level":int(row["level"]),"rank_chain":chain,"rank":1 if id==1459 else 2,
			"cast":Rules.ticks(int(row["cast"])),"gcd":Rules.ticks(int(row["gcd"])),
			"cooldown":Rules.ticks(maxi(int(row["cooldown"]),int(row["category_cooldown"]))),
			"range":float(row["range"][2])*0.9144,"min_range":float(row["range"][0])*0.9144,
			"cost":Stats.mana_cost(base_mana,int(row["cost"]),int(row["pct"])),"effects":effects,
			"duration":Rules.ticks(int(row["duration"][0])),"school":int(row["school"]),"dispel":int(row["dispel"]),
			"speed":float(row["speed"]),"self":id==7300,"friendly":id==1459,"interrupt_flags":int(row["interrupt"]),
			"stack_diff_casters":(int(row["attributes"][3]) & 0x80)!=0,
			"damage_pushback":(int(row["attributes"][7]) & 0x40)==0 and (int(row["attributes"][3]) & 0x02000000)==0,
			"initial_aggro":(int(row["attributes"][1]) & 0x400)==0 and (int(row["attributes"][3]) & 0x20000)==0,
			"max_level":int(row["max_level"]),"direct_coefficient":direct,"periodic_coefficient":periodic,
			"direct_can_crit":id in [143,205],"direct_binary":false}
		if id==7300:
			var rule: Dictionary=ArmorProc.derive(row,data["sql"]["spell_proc"])
			if rule.is_empty():
				return ERR_INVALID_DATA
			next[id]["proc_rule"]=rule
	if next.size()!=SIGNATURES.size():
		return ERR_INVALID_DATA
	definitions=next
	metadata=next_meta
	return OK
