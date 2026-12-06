extends RefCounted
## Restricted, unmodified player base stats. TrinityCore StatSystem.cpp:286–333.
static func stamina_bonus(stamina: int) -> int:
	return mini(stamina, 20) + maxi(0, stamina - 20) * 10

static func intellect_bonus(intellect: int) -> int:
	return mini(intellect, 20) + maxi(0, intellect - 20) * 15

static func base_stats(base_hp: int, base_mana: int, stamina: int, intellect: int, agility: int) -> Dictionary:
	if mini(base_hp, base_mana) <= 0 or mini(stamina, mini(intellect, agility)) < 0:
		return {}
	return {"max_hp":base_hp + stamina_bonus(stamina), "max_mana":base_mana + intellect_bonus(intellect),
		"base_mana":base_mana, "armor":agility * 2}

static func mana_cost(base_mana: int, fixed: int, percentage: int) -> int:
	# int32(CalculatePct(GetCreateMana(), ManaCostPercentage)); no modifiers in this subset.
	return maxi(0, fixed + floori(float(base_mana * percentage) / 100.0))

# Restricted verified stat projection. Future item/stat layers must provide
# their audited BASE/TOTAL flat and percent contributions, not guessed defaults.
static func project_intellect(base: Dictionary,flat_intellect: int,gt: RefCounted) -> Dictionary:
	var projected: Dictionary = base.duplicate(true)
	var intellect: int = maxi(0,int(base["intellect"])+flat_intellect)
	projected["intellect"]=intellect
	projected["max_mana"]=int(base["base_mana"])+intellect_bonus(intellect)
	projected["base_spell_crit_pct"]=gt.spell_crit_pct(intellect)
	projected["base_spirit_mana_per_second"]=gt.spirit_mana_per_second(intellect,int(base["spirit"]))
	return projected

static func apply_projection(state: Dictionary,projected: Dictionary) -> void:
	# Unit::SetMaxPower clamps on decrease; increasing the cap does NOT grant mana.
	state["max_mana"]=int(projected["max_mana"])
	state["mana"]=mini(int(state["mana"]),int(state["max_mana"]))
	state["source_stats"]=projected.duplicate(true)
