extends RefCounted
## Source formula primitives. A complete combat context and rule acceptance are still required.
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

# WorldObject::MagicSpellHitResult, Object.cpp:2452ff. Integer percentage
# modifiers precede the attacker's fractional spell-hit modifier.
static func magic_hit_bp(caster_level: int,target_level: int,target_player: bool,integer_mod: int,attacker_hit_pct: float) -> int:
	var diff: int = target_level-caster_level
	var base: int = 96-diff if diff<3 else 94-(diff-2)*(7 if target_player else 11)
	return clampi((base+integer_mod)*100+int(attacker_hit_pct*100.0),0,10000)

# Single shared roll for miss / mechanic-debuff-binary resist / deflect.
# Callers must establish all immunity, positivity, reflect and facing rules first.
static func magic_hit_roll(hit_bp: int,resist_bp: int,deflect_bp: int,roll: int) -> String:
	assert(roll>=0 and roll<10000)
	var threshold: int = 10000-clampi(hit_bp,0,10000)
	if roll<threshold:
		return "MISS"
	threshold+=maxi(0,resist_bp)
	if roll<threshold:
		return "RESIST"
	threshold+=maxi(0,deflect_bp)
	if roll<threshold:
		return "DEFLECT"
	return "HIT"

# Unit::CalculateSpellpowerCoefficientLevelPenalty, Unit.cpp:2296.
static func spellpower_level_penalty(level: int,spell_max_level: int) -> float:
	if spell_max_level==0 or level<spell_max_level:
		return 1.0
	return clampf((22.0+float(spell_max_level-level))/20.0,0.0,1.0)

# Unit::SpellDamageBonusDone, Unit.cpp:6518ff. No AP contribution, no
# scripted/percentage/spellmod modifiers here; coefficient supplied by audited caller.
static func spellpower_damage(raw_damage: int,advertised_benefit: int,coefficient: float,level: int,spell_max_level: int,stacks: int) -> int:
	assert(coefficient>=0.0 and stacks>=1)
	return maxi(0,raw_damage+int(float(advertised_benefit)*coefficient*spellpower_level_penalty(level,spell_max_level)*float(stacks)))

# Unit::SpellCriticalDamageBonus, Unit.cpp:7230ff, unmodified magical hit.
static func unmodified_magic_crit(damage: int) -> int:
	assert(damage>=0)
	return damage+floori(float(damage)/2.0)

# Unit.h:1002-1012 / Unit.cpp:11983,12181.
# Input is GetRatingBonusValue(CR_CRIT_TAKEN_SPELL), not raw rating.
# Only player-v-player non-fixed spell damage. No negative rating.
static func resilience_damage(damage: int,critical: bool,rating_bonus_pct: float) -> int:
	assert(damage>=0 and is_finite(rating_bonus_pct) and rating_bonus_pct>=0.0)
	var remaining: int=damage
	if critical:
		remaining-=int(float(remaining)*minf(rating_bonus_pct*2.2,33.0)/100.0)
	remaining-=int(float(remaining)*minf(rating_bonus_pct*2.0,100.0)/100.0)
	return remaining

# Unit::CalculateAverageResistReduction, Unit.cpp:1710ff.
# No resistance modifiers assumed: caller passes effective resistance after penetration.
static func average_resist(effective_resistance: float,caster_level: int,target_level: int,binary: bool) -> float:
	assert(caster_level>0 and target_level>0)
	var resistance: float = maxf(0.0,effective_resistance)
	if not binary:
		resistance+=maxf(0.0,float(target_level-caster_level)*5.0)
	var constant: float = 510.0 if target_level==83 else float(target_level)*5.0
	return resistance/(resistance+constant)

# Unit::CalcSpellResistedDamage, Unit.cpp:1639ff. Eleven outcomes 0..100%.
static func resist_probabilities(average: float) -> PackedFloat64Array:
	assert(average>=0.0 and average<=1.0)
	var p: PackedFloat64Array = PackedFloat64Array()
	p.resize(11)
	if average<=0.1:
		p[0]=1.0-7.5*average
		p[1]=5.0*average
		p[2]=2.5*average
	else:
		for i: int in range(11):
			p[i]=maxf(0.5-2.5*absf(0.1*float(i)-average),0.0)
	return p

static func resisted_damage(damage: int,average: float,roll: float,ignored_pct: int) -> int:
	assert(damage>=0 and roll>=0.0 and roll<1.0)
	var probabilities: PackedFloat64Array = resist_probabilities(average)
	var cumulative: float = 0.0
	# Last outcome is bounded at full resist for floating-point roundoff.
	var bucket: int = 10
	for i: int in range(probabilities.size()):
		cumulative+=probabilities[i]
		if roll<cumulative:
			bucket=i
			break
	return clampi(int(float(damage)*float(bucket)/10.0*float(100-mini(ignored_pct,100))/100.0),0,damage)

# Restricted direct magical damage pipeline. Caller must provide source-validated
# context, already classified spell custom attributes, and explicit RNG samples.
# This does not implement talents, scripted modifiers, absorbs or reflection.
# Resilience is a validated effective rating bonus percentage, not a raw item rating.
# Hit and crit are decided before projectile travel; resistance at impact.
static func prepare_direct_magic(context: Dictionary,rolls: Dictionary) -> Dictionary:
	var required: Array[String] = ["raw","spell_power","coefficient","level","spell_max_level","target_level",
		"hit_bp","mechanic_resist_bp","deflect_bp","binary","effective_resistance","can_crit","crit_pct","ignored_resistance_pct","resilience_pct"]
	if not context.has_all(required) or not rolls.has_all(["hit","crit"]):
		return {"status":"UNVERIFIED_CONTEXT"}
	var hit_roll: int = int(rolls["hit"])
	var crit_roll: float = float(rolls["crit"])
	if hit_roll<0 or hit_roll>=10000 or not is_finite(crit_roll) or crit_roll<0.0 or crit_roll>=1.0:
		return {"status":"INVALID_ROLL"}
	if int(context["level"])<=0 or int(context["target_level"])<=0 or float(context["coefficient"])<0.0 or int(context["raw"])<0:
		return {"status":"UNVERIFIED_CONTEXT"}
	var average: float = average_resist(float(context["effective_resistance"]),int(context["level"]),int(context["target_level"]),bool(context["binary"]))
	var binary_resist: int = int(average*10000.0) if bool(context["binary"]) else 0
	var outcome: String = magic_hit_roll(int(context["hit_bp"]),int(context["mechanic_resist_bp"])+binary_resist,int(context["deflect_bp"]),hit_roll)
	if outcome!="HIT":
		return {"status":outcome,"damage":0,"critical":false,"resisted":0}
	var amount: int = spellpower_damage(int(context["raw"]),int(context["spell_power"]),float(context["coefficient"]),
		int(context["level"]),int(context["spell_max_level"]),1)
	var resilience: float=float(context["resilience_pct"])
	if not is_finite(resilience) or resilience<0.0:
		return {"status":"UNVERIFIED_CONTEXT"}
	var crit: bool = bool(context["can_crit"]) and crit_roll<clampf((float(context["crit_pct"])-resilience)/100.0,0.0,1.0)
	if crit:
		amount=unmodified_magic_crit(amount)
	return {"status":"HIT","amount":amount,"critical":crit,"binary":bool(context["binary"])}

static func finish_direct_magic(prepared: Dictionary,effective_resistance: float,level: int,target_level: int,ignored_pct: int,resist_roll: float,resilience_pct: float) -> Dictionary:
	if not is_finite(resilience_pct) or resilience_pct<0.0:
		return {"status":"UNVERIFIED_CONTEXT"}
	if not is_finite(resist_roll) or resist_roll<0.0 or resist_roll>=1.0:
		return {"status":"INVALID_ROLL"}
	if prepared.get("status")!="HIT":
		return prepared.duplicate(true)
	if not prepared.has_all(["amount","critical","binary"]) or level<=0 or target_level<=0:
		return {"status":"UNVERIFIED_CONTEXT"}
	var amount: int = resilience_damage(int(prepared["amount"]),bool(prepared["critical"]),resilience_pct)
	var average: float = average_resist(effective_resistance,level,target_level,bool(prepared["binary"]))
	var resisted: int = resisted_damage(amount,average,resist_roll,ignored_pct)
	return {"status":"HIT","damage":amount-resisted,"critical":bool(prepared["critical"]),"resisted":resisted}

static func resolve_direct_magic(context: Dictionary,rolls: Dictionary) -> Dictionary:
	if not rolls.has_all(["hit","crit","resist"]):
		return {"status":"UNVERIFIED_CONTEXT"}
	var prepared: Dictionary = prepare_direct_magic(context,rolls)
	if prepared.get("status") not in ["HIT","MISS","RESIST","DEFLECT"]:
		return prepared
	return finish_direct_magic(prepared,float(context["effective_resistance"]),int(context["level"]),int(context["target_level"]),int(context["ignored_resistance_pct"]),float(rolls["resist"]),float(context["resilience_pct"]))
