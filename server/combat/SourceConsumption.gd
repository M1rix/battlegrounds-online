extends RefCounted
## Closed, non-arena Mage-10 food/drink domain model.
## Uses the existing hash-verified utility report and the SQL item signatures
## enforced by utility_audit.py. No client authority or public execution seam.
const Backpack = preload("res://server/combat/ConjuredBackpack.gd")
const Rules = preload("res://server/combat/SourceRules.gd")
# item: [use spell, category, source required level, DBC aura duration ms,
# aura amount (CalcValue base + one-sided die), aura type]
const SIGNATURES: Dictionary = {
	5349:[433,11,1,18000,17,84],
	5350:[430,59,1,18000,42,85],
	2288:[431,59,5,21000,104,85],
}
# item_template spellcategorycooldown_1=1000, spellcooldown_1=0.
# SpellHistory::GetCooldownDurations prioritizes these explicit overrides.
const CATEGORY_MS: int = 1000
var _backpack: Backpack
var _definitions: Dictionary = {}

# JSON numbers arrive as floats in Godot. Array equality is type-sensitive.
static func _numeric_signature(raw: Variant,expected: Array) -> bool:
	if not raw is Array or raw.size()!=expected.size():
		return false
	for i: int in range(expected.size()):
		if typeof(raw[i]) not in [TYPE_INT,TYPE_FLOAT] or float(raw[i])!=float(expected[i]):
			return false
	return true

func configure(backpack: Backpack) -> bool:
	_definitions.clear()
	_backpack=null
	if backpack==null or backpack.items.size()!=SIGNATURES.size():
		return false
	var verified: Dictionary={}
	for id: int in SIGNATURES:
		var sig: Array=SIGNATURES[id]
		var item: Dictionary=backpack.items.get(id,{})
		var spell: Dictionary=backpack.use_spells.get(sig[0],{})
		if item.is_empty() or spell.is_empty() or int(item.get("use",0))!=int(sig[0]) or int(item.get("required_level",-1))!=int(sig[2]):
			return false
		if int(spell.get("id",0))!=int(sig[0]) or not _numeric_signature(spell.get("duration"),[sig[3],0,sig[3]]) or int(spell.get("aura_interrupt",0))!=0x40080:
			return false
		if not _numeric_signature(spell.get("attributes"),[402653440,0,0,0,0,0,0,0]) or int(spell.get("cast",-1))!=0 or int(spell.get("cost",-1))!=0 or int(spell.get("gcd",-1))!=0:
			return false
		var effects: Array=spell["effects"]
		var food: bool=int(sig[5])==84
		if effects.size()!=(1 if food else 2):
			return false
		var effect: Dictionary=effects[0] if food else effects[1]
		if int(effect["id"])!=6 or int(effect["aura"])!=(84 if food else 226) or int(effect["base"])+int(effect["dice"])!=int(sig[4]) or int(effect["dice"])!=1 or float(effect["per_level"])!=0.0 or int(effect["misc"])!=0 or not _numeric_signature(effect["target"],[1,0]):
			return false
		if not food:
			# spell_gen_arena_drink: outside arena, effect 1 amount is
			# assigned to effect 0; its periodic ramp is disabled.
			var regen: Dictionary=effects[0]
			if int(regen["id"])!=6 or int(regen["aura"])!=85 or int(regen["base"])!=-1 or int(regen["dice"])!=1 or int(regen["misc"])!=0 or int(effect["period"])!=2200:
				return false
		verified[id]={"id":int(sig[0]),"category":int(sig[1]),"level":int(sig[2]),"duration":Rules.ticks(int(sig[3])),
			"amount":int(sig[4]),"kind":"food" if food else "drink","name":str(spell["name"])}
	_definitions=verified
	_backpack=backpack
	return true

# The trusted caller supplies combat/movement/CC checks from authoritative
# state. An arena ramp is intentionally unsupported in this WSG-only model.
func consume(p: Dictionary,item_id: int,tick: int,level: int,in_combat: bool,moving: bool,controlled: bool) -> String:
	if _backpack==null:
		return "SOURCE_NOT_VERIFIED"
	if not _definitions.has(item_id) or tick<0:
		return "INVALID_ACTION"
	if level!=10:
		return "UNVERIFIED_CONTEXT"
	if int(p.get("hp",0))<=0 or int(p.get("peer",0))==0:
		return "NOT_ALIVE"
	if controlled:
		return "CONTROLLED"
	if in_combat:
		return "IN_COMBAT"
	if moving:
		return "MOVING"
	var definition: Dictionary=_definitions[item_id]
	var bag: Array=p.get("source_backpack",[])
	if not _backpack.valid(bag):
		return "UNVERIFIED_CONTEXT"
	if level<int(definition["level"]):
		return "REQUIRES_LEVEL"
	var cooldowns: Dictionary=p.get("source_item_cooldowns",{})
	var category: int=int(definition["category"])
	if int(cooldowns.get(category,0))>tick:
		return "COOLDOWN"
	# All checks precede the single authoritative inventory mutation.
	if not _backpack.take_one(bag,item_id):
		return "ITEM_NOT_OWNED"
	cooldowns[category]=tick+Rules.ticks(CATEGORY_MS)
	p["source_item_cooldowns"]=cooldowns
	var auras: Dictionary=p.get("source_consumption",{})
	# SpellInfo::IsAuraExclusiveBySpecificWith: same food/drink kind
	# replaces itself; distinct food and drink coexist.
	var aura: Dictionary=definition.duplicate(true)
	aura["end_tick"]=tick+int(definition["duration"])
	auras[definition["kind"]]=aura
	p["source_consumption"]=auras
	p["source_seated"]=true
	return "OK"

