extends RefCounted
## Restricted PvP CC state for source tests. This does not authorize a spell cast
## or replace movement/transform AI and validated hit/target selection.
const DR = preload("res://server/combat/DiminishingReturns.gd")
const TAKE_DAMAGE: int = 2
var diminishing: DR = DR.new()
var active: Dictionary = {}

func apply(definition: Dictionary,max_hp: int,now_ms: int) -> int:
	if not definition.has_all(["id","group","duration_ms","limit_ms","proc_flags","interrupt_flags"]) or max_hp<=0:
		return 0
	var id: int = int(definition["id"])
	var group: String = str(definition["group"])
	if id not in [118,122] or group not in ["DISORIENT","CONTROLLED_ROOT"]:
		return 0
	# Existing instance is removed before replacement; new DR application uses current level.
	var duration: int = diminishing.apply(group,int(definition["duration_ms"]),int(definition["limit_ms"]),now_ms)
	if duration<=0:
		return 0
	if active.has(id):
		remove(id,now_ms)
	var budget: int = floori(float(max_hp)*0.1) if int(definition["proc_flags"])!=0 else 0
	active[id]={"group":group,"end":now_ms+duration,"applied":now_ms,"budget":budget,
		"proc_flags":int(definition["proc_flags"]),"interrupt_flags":int(definition["interrupt_flags"]),
		"transform_entry":int(definition.get("transform_entry",0))}
	return duration

func remove(id: int,now_ms: int) -> void:
	if not active.has(id):
		return
	diminishing.remove(str(active[id]["group"]),now_ms)
	active.erase(id)

func advance(now_ms: int) -> void:
	for id: Variant in active.keys():
		var end: int = int(active[id]["end"])
		if now_ms>=end:
			remove(int(id),end)

# Call only for a damage event validated by the combat resolver. Core removes
# TAKE_DAMAGE auras even for absorbed hits, and separately handles breakable
# CC proc budgets. Nova's own initial damage is excluded from its budget.
func damage_event(amount: int,source_spell_id: int,now_ms: int,take_damage_event: bool,validated_proc: bool,proc_mask: int = 0) -> void:
	advance(now_ms)
	for id: Variant in active.keys():
		var aura: Dictionary = active[id]
		if take_damage_event and (int(aura["interrupt_flags"]) & TAKE_DAMAGE)!=0:
			remove(int(id),now_ms)
			continue
		if not validated_proc or amount<=0 or int(aura["proc_flags"])==0:
			continue
		if proc_mask!=0 and (int(aura["proc_flags"]) & proc_mask)==0:
			continue
		if source_spell_id==int(id) and now_ms==int(aura["applied"]):
			continue
		aura["budget"]=int(aura["budget"])-amount
		if int(aura["budget"])<=0:
			remove(int(id),now_ms)

func rooted() -> bool:
	return active.has(122)

func disoriented() -> bool:
	return active.has(118)

func transform_entry() -> int:
	return int(active.get(118,{}).get("transform_entry",0))

# Player::RegenerateHealth polymorph branch; caller schedules the 2s tick.
static func unmodified_polymorph_heal(max_hp: int) -> int:
	return floori(float(max_hp)/3.0)

func clear_on_death() -> void:
	# Unit::setDeathState(JUST_DIED), Unit.cpp:8698ff.
	active.clear()
	diminishing.clear()

func view(tick: int,names: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var now: int = floori(float(tick)*1000.0/30.0)
	var ids: Array = active.keys()
	ids.sort()
	for id: Variant in ids:
		var aura: Dictionary = active[id]
		if int(aura["end"])<=now or not names.has(int(id)):
			continue
		result.append({"id":int(id),"name":str(names[int(id)]),"positive":false,
			"end_tick":ceili(float(aura["end"])*30.0/1000.0)})
	return result
