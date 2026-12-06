extends RefCounted
## Two verified passive effect handlers. Other racial effects remain explicit
## open gates; this is not a complete character modifier factory.
const Acquisition = preload("res://server/combat/AcquisitionCatalog.gd")
const Coefficients = preload("res://server/combat/CombatCoefficients.gd")

static func _fixed_amount(row: Dictionary,aura: int,misc: int) -> Variant:
	if row.is_empty() or not bool(row["passive"]) or int(row["acquire_method"])!=2 or row["effects"].size()!=1:
		return null
	var effect: Dictionary = row["effects"][0]
	if int(effect["effect"])!=6 or int(effect["aura"])!=aura or int(effect["misc"])!=misc or int(effect["dice"])!=1:
		return null
	return int(effect["base"])+1

static func derive(catalog: Acquisition,gt: Coefficients,race: int,base: Dictionary) -> Dictionary:
	if not base.has_all(["spirit","intellect","base_spirit_mana_per_second"]):
		return {}
	var result: Dictionary = base.duplicate(true)
	result["school_hit_mods"]={}
	match race:
		1:
			# StatSystem::UpdateStats truncates total percent modified stat.
			var pct: Variant = _fixed_amount(catalog.racial(race,20598),137,4)
			if pct==null:
				return {}
			result["spirit"]=floori(float(base["spirit"])*(1.0+float(pct)/100.0))
		5:
			# Aura186 is attacker hit chance modifier, NOT flat resistance.
			var pct: Variant = _fixed_amount(catalog.racial(race,20579),186,32)
			if pct==null:
				return {}
			result["school_hit_mods"][32]=int(pct)
		_:
			return {}
	result["base_spirit_mana_per_second"]=gt.spirit_mana_per_second(int(result["intellect"]),int(result["spirit"]))
	return result

static func school_hit_modifier(profile: Dictionary,school: int) -> int:
	var result: int = 0
	for mask: Variant in profile.get("school_hit_mods",{}):
		if (int(mask) & school)!=0:
			result+=int(profile["school_hit_mods"][mask])
	return result
