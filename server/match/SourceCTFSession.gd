extends "res://server/match/CTFSession.gd"
## Shared server-only composition for the verified, naked Mage-10 subset.
## No environment variables, fixture accounts, temporary grants, wallet or
## client-selected spell IDs here. Normal registry remains SOURCE_LOCKED
## until the separate release gate has been accepted.
const Context=preload("res://server/combat/NakedMageContext.gd")
const Catalog=preload("res://server/combat/AcquisitionCatalog.gd")
const Channel=preload("res://server/combat/ChannelController.gd")
const Racial=preload("res://server/combat/RacialControl.gd")
const ConsumptionState=preload("res://server/combat/ConsumptionState.gd")
var _slots: Dictionary={}
var _configured: bool=false
var activation_error: String=""
var _catalog: Catalog=Catalog.new()
var _channel: Channel=Channel.new()
var _racial: Racial=Racial.new()

func _init(match_id: String,members: Array,accounts: Dictionary,spellbook: Book) -> void:
	super(match_id,members,accounts,spellbook)
	# No action may execute before the entire match profile is verified.
	combat.enabled=false

func _reject_context(reason: String) -> bool:
	activation_error=reason
	combat.enabled=false
	_slots.clear()
	return false

# Profiles must originate from private persistence adapter. The current
# schema has no equipment/talents/external aura writes; that is the only
# context this composition supports. Do not reuse for an equipped profile.
func configure_profiles(accounts: Dictionary,cannibalize_slot: bool=false) -> bool:
	if _configured:
		return false
	if book.ruleset!="SOURCE_PREVIEW" or players.size()!=2:
		return _reject_context("SOURCE_SCOPE_UNSUPPORTED")
	if _catalog.load_pinned()!=OK or _channel.load_pinned()!=OK or _racial.load_pinned()!=OK:
		return _reject_context("SOURCE_DATA_INVALID")
	var snapshots: Dictionary={}
	var next_slots: Dictionary={}
	for key: Variant in players:
		if not accounts.has(key) or not accounts[key] is Dictionary or not accounts[key].get("profile") is Dictionary:
			return _reject_context("SOURCE_PROFILE_MISSING")
		var p: Dictionary=accounts[key]["profile"]
		if not p.has_all(["race_id","class_id","level","known_ids"]) or not p["known_ids"] is Array:
			return _reject_context("SOURCE_PROFILE_INVALID")
		var race: int=int(p["race_id"])
		if not Context.STARTERS.has(race) or int(p["class_id"])!=8 or int(p["level"])!=10:
			return _reject_context("SOURCE_PROFILE_UNSUPPORTED")
		# Reject unexpected extension state rather than silently dropping it.
		for field: String in ["equipment","talents","external_auras"]:
			if p.has(field) and (not p[field] is Array or not p[field].is_empty()):
				return _reject_context("SOURCE_PROFILE_MODIFIERS_UNSUPPORTED")
		var known: Array=p["known_ids"].duplicate()
		snapshots[key]={"race":race,"class_id":int(p["class_id"]),"level":int(p["level"]),"known_ids":known,"base_skills":{},"equipment":[],"talents":[],"external_auras":[]}
		next_slots[key]=[205 if 205 in known else (116 if 116 in known else 0),143 if 143 in known else 133,7300 if 7300 in known else 168,
			2136 if 2136 in known else 0,122 if 122 in known else 0,118 if 118 in known else 0,
			5143 if 5143 in known else 0,1459 if 1459 in known else 0,59752 if race==1 else (20577 if cannibalize_slot else 7744)]
	if not combat.configure_naked_preview(snapshots,tick):
		return _reject_context("SOURCE_COMBAT_CONTEXT_INVALID")
	_slots=next_slots
	for key: Variant in players:
		combat.executor.initialize_backpack(players[key])
		if accounts[key].has("inventory_revision"):
			if not accounts[key].get("inventory_bag") is Array or not combat.executor.initialize_persisted_backpack(players[key],accounts[key]["inventory_bag"],int(accounts[key]["inventory_revision"])):
				return _reject_context("SOURCE_INVENTORY_INVALID")
	combat.enabled=true
	_configured=true
	activation_error=""
	return true

# Accepted ordinary spell input implies standing in this client adaptation.
func action(key: String,slot: int) -> String:
	var result: String=_dispatch_action(key,slot)
	if result=="OK":
		ConsumptionState.stand(players[key])
	return result

func _dispatch_action(key: String,slot: int) -> String:
	if phase!="ACTIVE" or not combat.enabled:
		return "MATCH_FINISHED"
	if not _slots.has(key) or not players.has(key):
		return "NOT_IN_MATCH"
	if slot<1 or slot>9:
		return "INVALID_ACTION"
	var spell_id: int = _slots[key][slot-1]
	match spell_id:
		0: return "NOT_LEARNED"
		116,133,168: return combat.action(key,slot,tick)
		205,143,7300: return combat.executor.preview_rank_action(players,key,spell_id,tick)
		2136: return combat.action(key,4,tick)
		118,122: return combat.preview_cc_action(key,spell_id,tick)
		5143: return combat.preview_missiles_action(key,tick)
		1459: return combat.preview_buff_action(key,key,tick)
		59752,7744: return combat.preview_racial_action(key,spell_id,tick)
		20577: return combat.preview_cannibalize_action(key,tick)
	return "UNSUPPORTED_SPELL"

func conjure(key: String,spell_id: int) -> String:
	if phase!="ACTIVE" or not combat.enabled:
		return "MATCH_FINISHED"
	var result: String=combat.executor.preview_conjure_action(players,key,spell_id,tick)
	if result=="OK":
		ConsumptionState.stand(players[key])
	return result

func consume(key: String,item_id: int) -> String:
	if phase!="ACTIVE" or not combat.enabled:
		return "MATCH_FINISHED"
	return combat.executor.preview_consume_action(players,key,item_id,tick)

func commit_inventory(key: String,bag: Array,revision: int,quantity: int) -> bool:
	if not players.has(key):
		return true # DB commit survives the removed match participant.
	return combat.executor.complete_inventory(players[key],bag,revision,quantity,tick)

func step() -> void:
	for p: Dictionary in players.values():
		p["source_moving"]=false
	super.step()

func _move_player(p: Dictionary,frame: Dictionary) -> void:
	var previous_yaw: float=float(p["yaw"])
	var axis: Vector2=frame["axis"]
	var moving: bool=not axis.is_zero_approx() and combat.motion_scale(p,tick)>0.0
	super._move_player(p,frame)
	if phase=="ACTIVE" and int(p["hp"])>0:
		p["source_moving"]=moving or not is_equal_approx(previous_yaw,float(p["yaw"]))
		if bool(p["source_moving"]):
			ConsumptionState.stand(p)

func snapshot(key: String) -> Dictionary:
	var result: Dictionary = super.snapshot(key)
	if not _configured or not _slots.has(key):
		return result
	for row: Dictionary in result["players"]:
		if row["id"]!=result["self"]:
			continue
		var p: Dictionary = players[key]
		var race: int = 1 if int(p["team"])==1 else 5
		var slots: Dictionary = {}
		var cooldowns: Dictionary = {}
		for i: int in range(9):
			var spell_id: int = _slots[key][i]
			if spell_id==0:
				continue
			var d: Dictionary = book.definitions.get(spell_id,{})
			var name: String = str(d.get("name",""))
			var cost: int = int(d.get("cost",0))
			var cast_ticks: int = int(d.get("cast",0))
			var cooldown: int = int(d.get("cooldown",0))
			var end: int = int(p["cooldowns"].get(spell_id,0))
			if spell_id==5143:
				var parent: Dictionary = _channel.parent_spell(int(book.source_rules.profiles[race]["base_mana"]))
				name=str(_catalog.trainer(spell_id)["name"])
				cost=int(parent["cost"])
				cooldown=int(parent["cooldown"])
			elif spell_id==20577:
				var utility: Dictionary=combat.executor.utility_definition()
				name=str(utility["name"])
				cooldown=int(utility["cooldown"])
			elif spell_id in [59752,7744]:
				name=str(_catalog.racial(race,spell_id)["name"])
				var rd: Dictionary = _racial._spells[spell_id]
				cooldown=maxi(int(rd["spell_ticks"]),int(rd["category_ticks"]))
				var active: Racial = p.get("source_racial") as Racial
				end=active.cooldown_end(spell_id) if active!=null else 0
			slots[str(i+1)]={"id":spell_id,"name":name,"enabled":combat.enabled,"cost":cost,"cast_ticks":cast_ticks,"cooldown_ticks":cooldown}
			cooldowns[str(i+1)]=end
		row["conjure_spells"]=combat.executor.conjure_view(key)
		row["backpack"]=combat.executor.backpack_view(p)
		for item: Dictionary in row["backpack"]:
			item["usable"]=phase=="ACTIVE" and combat.enabled and int(p["hp"])>0
		row["action_slots"]=slots
		row["cooldown_end"]=cooldowns
	return result
