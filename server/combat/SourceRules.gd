extends RefCounted
## Server-only verified data for a restricted raw-effect preview, not full hit/damage parity.
const SHA: String = "f367640cad549ba81348e1776589b74c7af8d55fad894dabcd1e7f19366a32e4"
const Stats = preload("res://server/combat/StatCalculator.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const ArmorProc = preload("res://server/combat/FrostArmorProc.gd")
const SIGNATURES: Dictionary = {
	116:[[6,33],[2,0],[6,118]],133:[[2,0],[6,3]],
	168:[[6,22],[6,42]],2136:[[2,0]],6136:[[6,33],[6,138],[6,118]]
}
const Coefficients = preload("res://server/combat/CombatCoefficients.gd")
var coefficients: Coefficients
var profiles: Dictionary = {}
var spells: Dictionary = {}
var audited_catalog: Array[Dictionary] = []
var cc_metadata: Dictionary = {}
var cc_spells: Dictionary = {}
const Acquisition = preload("res://server/combat/AcquisitionCatalog.gd")
const Racials = preload("res://server/combat/RacialModifiers.gd")

func racial_preview_profiles() -> Dictionary:
	var catalog: Acquisition = Acquisition.new()
	if catalog.load_pinned()!=OK or coefficients==null:
		return {}
	var result: Dictionary = {}
	for race: Variant in profiles:
		var row: Dictionary = Racials.derive(catalog,coefficients,int(race),profiles[race])
		if row.is_empty():
			return {}
		result[race]=row
	return result

func load_pinned() -> Error:
	profiles.clear()
	spells.clear()
	audited_catalog.clear()
	cc_metadata.clear()
	cc_spells.clear()
	coefficients = null
	var file: FileAccess = FileAccess.open("res://data/generated/server/combat.json",FileAccess.READ)
	if file == null or file.get_length() > 128*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1:
		return ERR_INVALID_DATA
	var sql: Dictionary = data["sql"]
	var base: Dictionary = sql["player_classlevelstats"][0]
	var next_profiles: Dictionary = {}
	for row: Variant in sql["player_levelstats"]:
		next_profiles[int(row["race"])] = Stats.base_stats(int(base["basehp"]),int(base["basemana"]),int(row["sta"]),int(row["inte"]),int(row["agi"]))
	var next_spells: Dictionary = {}
	var next_catalog: Array[Dictionary] = []
	var next_cc: Dictionary = {}
	var next_cc_spells: Dictionary = {}
	for row: Variant in data["spells"]:
		var id: int = int(row["id"])
		if id!=6136:
			var meta: Dictionary = {"id":id,"name":str(row["name"]),"required_level":int(row["level"]),
				"cast_ms":int(row["cast"]),"cooldown_ms":maxi(int(row["cooldown"]),int(row["category_cooldown"])),
				"range_yards":float(row["range"][2]),"duration_ms":int(row["duration"][0])}
			if int(row["level"])<=10:
				meta["cost"]=Stats.mana_cost(int(base["basemana"]),int(row["cost"]),int(row["pct"]))
			next_catalog.append(meta)
		if id in [118,122]:
			var cc_signatures: Array = []
			for effect: Variant in row["effects"]:
				cc_signatures.append([int(effect["id"]),int(effect["aura"])])
			var expected: Array = [[6,5],[6,56]] if id==118 else [[2,0],[6,26]]
			if cc_signatures!=expected:
				return ERR_INVALID_DATA
			next_cc[id]={"id":id,"group":"DISORIENT" if id==118 else "CONTROLLED_ROOT",
				"duration_ms":int(row["duration"][0]),"limit_ms":10000,
				"proc_flags":int(row["proc"][0]),"interrupt_flags":int(row["aura_interrupt"]),
				"transform_entry":int(row["effects"][1]["misc"]) if id==118 else 0}
			# Pinned DBC CC rows, no invented radius or transform ID.
			var cc_effects: Array[Dictionary] = []
			var radius: float = 0.0
			var coefficient: float = 0.0
			for effect: Variant in row["effects"]:
				var bounds: Vector2i = Damage.effect_bounds(effect,10,int(row["base_level"]),int(row["level"]),int(row["max_level"]))
				cc_effects.append({"kind":int(effect["id"]),"aura":int(effect["aura"]),"min":bounds.x,"max":bounds.y,"misc":int(effect["misc"])})
				radius=maxf(radius,float(effect["radius"])*0.9144)
				if int(effect["id"])==2:
					coefficient=float(effect["coefficient"])
			next_cc_spells[id]={"name":str(row["name"]),"level":int(row["level"]),"cast":ticks(int(row["cast"])),"gcd":ticks(int(row["gcd"])),
				"cooldown":ticks(maxi(int(row["cooldown"]),int(row["category_cooldown"]))),
				"range":float(row["range"][2])*0.9144,"min_range":float(row["range"][0])*0.9144,
				"cost":Stats.mana_cost(int(base["basemana"]),int(row["cost"]),int(row["pct"])),
				"effects":cc_effects,"duration":ticks(int(row["duration"][0])),"school":int(row["school"]),"dispel":int(row["dispel"]),
				"speed":float(row["speed"]),"self":id==122,"radius":radius,"interrupt_flags":int(row["interrupt"]),
				"initial_aggro":(int(row["attributes"][1]) & 0x400)==0 and (int(row["attributes"][3]) & 0x20000)==0,
				"max_level":int(row["max_level"]),"direct_coefficient":coefficient,
				"direct_can_crit":id==122,"direct_binary":id==118,
				"damage_pushback":(int(row["attributes"][7]) & 0x40)==0 and (int(row["attributes"][3]) & 0x02000000)==0}
		if not SIGNATURES.has(id):
			continue
		var signatures: Array = []
		var effects: Array[Dictionary] = []
		var direct_coefficient: float = -1.0
		var periodic_coefficient: float = -1.0
		for effect: Variant in row["effects"]:
			var kind: int = int(effect["id"])
			var aura: int = int(effect["aura"])
			signatures.append([kind,aura])
			if kind==2:
				direct_coefficient=float(effect["coefficient"])
			elif kind==6 and aura==3:
				periodic_coefficient=float(effect["coefficient"])
			var bounds: Vector2i = Damage.effect_bounds(effect,10,int(row["base_level"]),int(row["level"]),int(row["max_level"]))
			effects.append({"kind":kind,"aura":aura,"min":bounds.x,"max":bounds.y,"misc":int(effect["misc"]),
				"trigger":int(effect["trigger"]),"period":ticks(int(effect["period"]))})
		if signatures!=SIGNATURES[id] or int(row["level"])>10:
			return ERR_INVALID_DATA
		var ranges: Array = row["range"]
		next_spells[id] = {"name":str(row["name"]),"level":int(row["level"]),"cast":ticks(int(row["cast"])),"gcd":ticks(int(row["gcd"])),
			"cooldown":ticks(maxi(int(row["cooldown"]),int(row["category_cooldown"]))),
			"range":float(ranges[2])*0.9144,"min_range":float(ranges[0])*0.9144,
			"cost":Stats.mana_cost(int(base["basemana"]),int(row["cost"]),int(row["pct"])),
			"mana_pct":int(row["pct"]),"effects":effects,"duration":ticks(int(row["duration"][0])),
			"school":int(row["school"]),"dispel":int(row["dispel"]),"speed":float(row["speed"]),
			"self":id==168,"interrupt_flags":int(row["interrupt"]),
			"stack_diff_casters":(int(row["attributes"][3]) & 0x80)!=0,
			"initial_aggro":(int(row["attributes"][1]) & 0x400)==0 and (int(row["attributes"][3]) & 0x20000)==0,
			"damage_pushback":(int(row["attributes"][7]) & 0x40)==0 and (int(row["attributes"][3]) & 0x02000000)==0}
		if id==168:
			var rule: Dictionary=ArmorProc.derive(row,sql["spell_proc"])
			if rule.is_empty():
				return ERR_INVALID_DATA
			next_spells[id]["proc_rule"]=rule
		if id in [116,133,2136]:
			# Pinned DBC signatures and SpellMgr.cpp:2670ff,2760ff,2914ff.
			# Frostbolt exception; Fireball periodic-damage aura is excluded from
			# binary classification; Fire Blast has only school damage.
			if direct_coefficient<0.0:
				return ERR_INVALID_DATA
			next_spells[id]["max_level"]=int(row["max_level"])
			next_spells[id]["direct_coefficient"]=direct_coefficient
			next_spells[id]["direct_can_crit"]=true
			next_spells[id]["direct_binary"]=false
			if id==133:
				if periodic_coefficient<0.0:
					return ERR_INVALID_DATA
				next_spells[id]["periodic_coefficient"]=periodic_coefficient
	if next_profiles.size()!=2 or next_spells.size()!=SIGNATURES.size() or next_cc.size()!=2:
		return ERR_INVALID_DATA
	var gt: Coefficients = Coefficients.new()
	var loaded: Error = gt.load_pinned()
	if loaded!=OK:
		return loaded
	for row: Variant in sql["player_levelstats"]:
		var profile: Dictionary = next_profiles[int(row["race"])]
		profile["intellect"] = int(row["inte"])
		profile["spirit"] = int(row["spi"])
		profile["base_spell_crit_pct"] = gt.spell_crit_pct(int(row["inte"]))
		profile["base_spirit_mana_per_second"] = gt.spirit_mana_per_second(int(row["inte"]),int(row["spi"]))
	coefficients=gt
	profiles=next_profiles
	spells=next_spells
	audited_catalog=next_catalog
	cc_metadata=next_cc
	cc_spells=next_cc_spells
	return OK

static func ticks(ms: int) -> int:
	return maxi(0,ceili(float(ms)*30.0/1000.0))
