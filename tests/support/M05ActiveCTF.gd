extends "res://server/match/CTFSession.gd"
## Test-only composition: transient training or persisted-only ownership.
const Context = preload("res://server/combat/NakedMageContext.gd")
const Catalog = preload("res://server/combat/AcquisitionCatalog.gd")
const Channel = preload("res://server/combat/ChannelController.gd")
const Racial = preload("res://server/combat/RacialControl.gd")
const TrainerPlan = preload("res://server/combat/TrainerPlan.gd")
var _slots: Dictionary = {}
var _test_training_cost: Dictionary = {}
var persisted_only: bool = false
var cannibalize_test: bool=false
var activation_error: String = ""
var _catalog: Catalog = Catalog.new()
var _channel: Channel = Channel.new()
var _racial: Racial = Racial.new()

func _init(match_id: String,members: Array,accounts: Dictionary,spellbook: Book) -> void:
	super(match_id,members,accounts,spellbook)

func configure_test(accounts: Dictionary) -> bool:
	if OS.get_environment("M05_ACTIVE_TEST")!="1" or book.ruleset!="SOURCE_PREVIEW":
		activation_error="TEST_OPT_IN_REQUIRED"
		return false
	if players.size()!=2:
		activation_error="TEST_REQUIRES_TWO_PLAYERS"
		return false
	if _catalog.load_pinned()!=OK or _channel.load_pinned()!=OK or _racial.load_pinned()!=OK:
		activation_error="TEST_SOURCE_DATA_INVALID"
		return false
	persisted_only=OS.get_environment("M05_PERSISTED_TEST")=="1"
	cannibalize_test=OS.get_environment("M05_CANNIBALIZE_TEST")=="1"
	var snapshots: Dictionary = {}
	for key: Variant in players:
		var p: Dictionary = accounts[key]["profile"]
		var race: int = int(p["race_id"])
		if not str(p["username"]).begins_with("m05test_"):
			activation_error="TEST_ACCOUNT_PREFIX_REQUIRED"
			return false
		if not Context.STARTERS.has(race):
			activation_error="TEST_RACE_UNSUPPORTED"
			return false
		var known: Array = p.get("known_ids",[]).duplicate()
		known.sort()
		var expected: Array = Context.STARTERS[race].duplicate()
		expected.sort()
		if not persisted_only:
			if known!=expected:
				activation_error="TEST_STARTER_OWNERSHIP_INVALID"
				return false
			# Test-only exact base source budget. Never a persistent wallet.
			var quote: Dictionary=TrainerPlan.build(_catalog,16,10,known,{},TrainerPlan.TEST_ORDER,2147483647)
			if quote.get("status")!="PLAN_READY":
				activation_error="TEST_TRAINER_PLAN_INVALID"
				return false
			var plan: Dictionary=TrainerPlan.build(_catalog,16,10,known,{},TrainerPlan.TEST_ORDER,int(quote["total_copper"]))
			if plan.get("status")!="PLAN_READY":
				activation_error="TEST_TRAINER_PLAN_INVALID"
				return false
			known=plan["known_ids"]
			_test_training_cost[key]=int(plan["total_copper"])
		snapshots[key]={"race":race,"class_id":int(p["class_id"]),"level":int(p["level"]),"known_ids":known,"base_skills":{},"equipment":[],"talents":[],"external_auras":[]}
		# Choose highest owned rank, not highest catalog candidate.
		_slots[key]=[205 if 205 in known else (116 if 116 in known else 0),143 if 143 in known else 133,7300 if 7300 in known else 168,
			2136 if 2136 in known else 0,122 if 122 in known else 0,118 if 118 in known else 0,
			5143 if 5143 in known else 0,1459 if 1459 in known else 0,59752 if race==1 else (20577 if cannibalize_test else 7744)]
	if not combat.configure_naked_preview(snapshots,tick):
		activation_error="TEST_COMBAT_CONTEXT_INVALID"
		return false
	activation_error=""
	return true

func action(key: String,slot: int) -> String:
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

func snapshot(key: String) -> Dictionary:
	var result: Dictionary = super.snapshot(key)
	result["ctf"]["test_training"]=not persisted_only
	result["ctf"]["test_persisted"]=persisted_only
	result["ctf"]["test_cannibalize"]=cannibalize_test
	result["ctf"]["test_training_base_cost_copper"]=int(_test_training_cost.get(key,0))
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
		row["action_slots"]=slots
		row["cooldown_end"]=cooldowns
	return result
