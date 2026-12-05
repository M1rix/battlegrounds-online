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
