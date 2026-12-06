extends RefCounted
## Restricted direct-magic integration harness. Only SOURCE_PREVIEW can use it.
## All external modifier inputs must be explicitly supplied by a trusted test;
## absence is not interpreted as zero. No live character context is certified here.
const Damage = preload("res://server/combat/DamageResolver.gd")
const Racials = preload("res://server/combat/RacialModifiers.gd")
const REQUIRED: Array[String] = ["spell_power","integer_hit_mod","hit_pct","crit_mod_pct",
	"mechanic_resist_bp","deflect_bp","effective_resistance","ignored_resistance_pct","periodic_crit_pct","pushback_reduce_pct","resilience_pct"]
var _inputs: Dictionary = {}
var _profiles: Dictionary = {}

func configure(players: Dictionary, profiles: Dictionary, inputs: Dictionary) -> bool:
	_inputs.clear()
	_profiles.clear()
	if players.is_empty() or inputs.size()!=players.size():
		return false
	var next_profiles: Dictionary = {}
	for key: Variant in players:
		if not inputs.has(key) or not inputs[key] is Dictionary or not inputs[key].has_all(REQUIRED):
			return false
		var row: Dictionary = inputs[key]
		for field: String in REQUIRED:
			if typeof(row[field]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(row[field])):
				return false
		if float(row["resilience_pct"])<0.0 or int(row["spell_power"])<0 or float(row["effective_resistance"])<0.0 or float(row["periodic_crit_pct"])<0.0 or float(row["periodic_crit_pct"])>100.0:
			return false
		if int(row["mechanic_resist_bp"])<0 or int(row["mechanic_resist_bp"])>10000 or int(row["deflect_bp"])<0 or int(row["deflect_bp"])>10000:
			return false
		if float(row["pushback_reduce_pct"])<0.0 or float(row["pushback_reduce_pct"])>100.0:
			return false
		if int(row["ignored_resistance_pct"])<0 or int(row["ignored_resistance_pct"])>100:
			return false
		var team: int = int(players[key]["team"])
		if team not in [1,2]:
			return false
		var race: int = 1 if team==1 else 5
		if not profiles.has(race) or not profiles[race].has("base_spell_crit_pct"):
			return false
		next_profiles[key]=profiles[race].duplicate(true)
	_inputs=inputs.duplicate(true)
	_profiles=next_profiles
	return true

func supported(spell_id: int,spell: Dictionary) -> bool:
	return spell_id in [116,133,2136,118,122,143,205,7268] and spell.has_all(["max_level","direct_coefficient","direct_can_crit","direct_binary"]) and (spell_id not in [133,143] or spell.has("periodic_coefficient"))

func ready_for(source: String,target: String,spell_id: int,spell: Dictionary) -> bool:
	return _inputs.has(source) and _inputs.has(target) and supported(spell_id,spell)

func prepare_direct(source: String,target: String,spell_id: int,spell: Dictionary,raw: int,rolls: Dictionary,inherited_crit: float = -1.0) -> Dictionary:
	if not ready_for(source,target,spell_id,spell):
		return {"status":"UNVERIFIED_CONTEXT"}
	var attacker: Dictionary = _inputs[source]
	var victim: Dictionary = _inputs[target]
	var context: Dictionary = {"raw":raw,"spell_power":int(attacker["spell_power"]),
		"coefficient":float(spell["direct_coefficient"]),"level":10,"spell_max_level":int(spell["max_level"]),
		"target_level":10,"hit_bp":Damage.magic_hit_bp(10,10,true,int(attacker["integer_hit_mod"]),float(attacker["hit_pct"])+float(Racials.school_hit_modifier(_profiles[target],int(spell["school"])))),
		"mechanic_resist_bp":int(victim["mechanic_resist_bp"]),"deflect_bp":int(victim["deflect_bp"]),
		"binary":bool(spell["direct_binary"]),"effective_resistance":float(victim["effective_resistance"]),
		"can_crit":bool(spell["direct_can_crit"]),"crit_pct":float(_profiles[source]["base_spell_crit_pct"])+float(attacker["crit_mod_pct"]),
		"ignored_resistance_pct":int(attacker["ignored_resistance_pct"]),"resilience_pct":float(victim["resilience_pct"])}
	if spell_id==7268 and inherited_crit>0.0:
		context["crit_pct"]=inherited_crit
	return Damage.prepare_direct_magic(context,rolls)

func finish_direct(source: String,target: String,prepared: Dictionary,rolls: Dictionary) -> Dictionary:
	if not _inputs.has(source) or not _inputs.has(target) or not rolls.has("resist"):
		return {"status":"UNVERIFIED_CONTEXT"}
	return Damage.finish_direct_magic(prepared,float(_inputs[target]["effective_resistance"]),10,10,int(_inputs[source]["ignored_resistance_pct"]),float(rolls["resist"]),float(_inputs[target]["resilience_pct"]))

func resolve(source: String,target: String,spell_id: int,spell: Dictionary,raw: int,rolls: Dictionary,inherited_crit: float = -1.0) -> Dictionary:
	return finish_direct(source,target,prepare_direct(source,target,spell_id,spell,raw,rolls,inherited_crit),rolls)

# AuraEffect::CalculateAmount snapshots caster done bonus; periodic damage
# does not reroll ordinary single-target magic hit. Explicit periodic crit
# input represents the caller's audited periodic eligibility/modifiers.
func periodic_snapshot(source: String,target: String,spell_id: int,spell: Dictionary,raw: int) -> Dictionary:
	if spell_id not in [133,143] or not ready_for(source,target,spell_id,spell):
		return {}
	var attacker: Dictionary = _inputs[source]
	return {"damage":Damage.spellpower_damage(raw,int(attacker["spell_power"]),float(spell["periodic_coefficient"]),10,int(spell["max_level"]),1),
		"crit_pct":float(attacker["periodic_crit_pct"]),"ignored_resistance_pct":int(attacker["ignored_resistance_pct"])}

func resolve_periodic(target: String,snapshot: Dictionary,rolls: Dictionary) -> Dictionary:
	if not _inputs.has(target) or not snapshot.has_all(["damage","crit_pct","ignored_resistance_pct"]) or not rolls.has_all(["crit","resist"]):
		return {"status":"UNVERIFIED_CONTEXT"}
	var crit_roll: float = float(rolls["crit"])
	var resist_roll: float = float(rolls["resist"])
	if not is_finite(crit_roll) or not is_finite(resist_roll) or crit_roll<0.0 or crit_roll>=1.0 or resist_roll<0.0 or resist_roll>=1.0:
		return {"status":"INVALID_ROLL"}
	var amount: int = int(snapshot["damage"])
	var resilience: float=float(_inputs[target]["resilience_pct"])
	var crit: bool = crit_roll<clampf((float(snapshot["crit_pct"])-resilience)/100.0,0.0,1.0)
	if crit:
		amount=Damage.unmodified_magic_crit(amount)
	amount=Damage.resilience_damage(amount,crit,resilience)
	var average: float = Damage.average_resist(float(_inputs[target]["effective_resistance"]),10,10,false)
	var resisted: int = Damage.resisted_damage(amount,average,resist_roll,int(snapshot["ignored_resistance_pct"]))
	return {"status":"HIT","damage":amount-resisted,"critical":crit,"resisted":resisted}

func pushback_reduction(target: String) -> int:
	return int(_inputs[target]["pushback_reduce_pct"]) if _inputs.has(target) else -1

func update_profile(key: String,projected: Dictionary) -> void:
	if _profiles.has(key):
		_profiles[key]=projected.duplicate(true)

# 5143 DefenseType NONE: Aura::CalcPeriodicCritChance invokes
# Unit::SpellCritChanceDone, returning 0 even with isPeriodic=true.
# Child Spell.cpp:7671 uses current caster crit if override is zero.
func channel_crit_snapshot(key: String) -> float:
	if not _inputs.has(key) or not _profiles.has(key):
		return -1.0
	return 0.0
