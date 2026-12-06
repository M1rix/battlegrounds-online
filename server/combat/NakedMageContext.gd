extends RefCounted
## Closed-scope source context, not a general equipment/talent stat system.
## Only isolated preview characters with explicit naked, unspent talent,
## no external aura state and all supported racial starter passives.
const Catalog = preload("res://server/combat/AcquisitionCatalog.gd")
const STARTERS: Dictionary = {1:[133,168,20597,20598,20599,20864,58985,59752],
	5:[133,168,5227,7744,20577,20579]}
const TRAINED: Array[int] = [116,118,122,143,205,1459,2136,5143,7300]
# Racial passive effect IDs from the pinned acquisition pack. The only
# magic-related effects are Spirit(137) and attacker school hit(186).
# Sword/mace expertise, reputation, stealth detect and water breathing
# do not contribute to the restricted standing mage-v-mage spell context.
const PASSIVES: Dictionary = {1:{20597:240,20598:137,20599:156,20864:240,58985:17},
	5:{5227:155,20579:186}}

static func build(players: Dictionary,snapshots: Dictionary) -> Dictionary:
	if players.is_empty() or snapshots.size()!=players.size():
		return {}
	var catalog: Catalog = Catalog.new()
	if catalog.load_pinned()!=OK:
		return {}
	var damage: Dictionary = {}
	var regen: Dictionary = {}
	for key: Variant in players:
		if not snapshots.has(key) or not snapshots[key] is Dictionary:
			return {}
		var s: Dictionary = snapshots[key]
		if not s.has_all(["race","class_id","level","known_ids","base_skills","equipment","talents","external_auras"]):
			return {}
		for field: String in ["equipment","talents","external_auras"]:
			if not s[field] is Array or not s[field].is_empty():
				return {}
		var race: int = int(s["race"])
		if not STARTERS.has(race) or int(s["class_id"])!=8 or int(s["level"])!=10 or int(players[key]["team"])!=(1 if race==1 else 2):
			return {}
		if not s["known_ids"] is Array or not s["base_skills"] is Dictionary:
			return {}
		for id: int in STARTERS[race]:
			if id not in s["known_ids"] or not catalog.starting_candidate(race,id):
				return {}
		for value: Variant in s["known_ids"]:
			if typeof(value)!=TYPE_INT or (int(value) not in STARTERS[race] and int(value) not in TRAINED and int(value) not in [587,5504,5505]):
				return {}
		for id: Variant in PASSIVES[race]:
			var row: Dictionary = catalog.racial(race,int(id))
			if row.is_empty() or not bool(row["passive"]) or row["effects"].size()!=1 or int(row["effects"][0]["aura"])!=int(PASSIVES[race][id]):
				return {}
		# Player.cpp:343 initializes base spell power, mana/health regen,
		# and penetration to 0. No items/talents/external auras can enter
		# this scope. StatSystem.cpp:819/912 and Object.cpp:2452ff:
		# relevant racial modifiers are projected by RacialModifiers;
		# supported combat auras add armor/intellect/control, not these
		# flat ratings, resist/deflect/absorb/reflect/pushback modifiers.
		# SpellAuras.cpp:471ff: Fireball periodic crit requires an
		# applicable periodic-crit aura; none exists in this scope.
		damage[key]={"spell_power":0,"integer_hit_mod":0,"hit_pct":0.0,
			"crit_mod_pct":0.0,"mechanic_resist_bp":0,"deflect_bp":0,
			"effective_resistance":0.0,"ignored_resistance_pct":0,
			"periodic_crit_pct":0.0,"pushback_reduce_pct":0,"resilience_pct":0.0}
		# worldserver.conf.dist Rate.Mana=1; no regen multiplier or MP5 aura.
		regen[key]={"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0}
	return {"damage":damage,"regen":regen}
