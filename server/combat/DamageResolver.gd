extends RefCounted
## Raw effect calculation only, not final spell hit/damage mitigation.
## SpellEffectInfo::CalcValue, pinned TrinityCore SpellInfo.cpp:398–438.
static func effect_bounds(effect: Dictionary, level: int, base_level: int, spell_level: int, max_level: int) -> Vector2i:
	var adjusted: int = level
	if max_level > 0 and adjusted > max_level:
		adjusted = max_level
	elif adjusted < base_level:
		adjusted = base_level
	var amount: int = int(effect["base"]) + int(float(adjusted - maxi(base_level, spell_level)) * float(effect["per_level"]))
	var dice: int = int(effect["dice"])
	if dice == 0:
		return Vector2i(amount, amount)
	return Vector2i(amount + mini(1, dice), amount + maxi(1, dice))

static func roll_effect(bounds: Vector2i, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(bounds.x, bounds.y)

static func remaining_health(hp: int, amount: int) -> int:
	return maxi(0, hp - maxi(0, amount))
