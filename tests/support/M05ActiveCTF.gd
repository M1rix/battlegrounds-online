extends "res://server/match/SourceCTFSession.gd"
## Isolated test-only composition. Transient trainer grants exist ONLY here.
const TrainerPlan=preload("res://server/combat/TrainerPlan.gd")
var _test_training_cost: Dictionary={}
var persisted_only: bool=false
var cannibalize_test: bool=false

func _init(match_id: String,members: Array,accounts: Dictionary,spellbook: Book) -> void:
	super(match_id,members,accounts,spellbook)

func configure_test(accounts: Dictionary) -> bool:
	if OS.get_environment("M05_ACTIVE_TEST")!="1" or book.ruleset!="SOURCE_PREVIEW":
		return _reject_context("TEST_OPT_IN_REQUIRED")
	if players.size()!=2:
		return _reject_context("TEST_REQUIRES_TWO_PLAYERS")
	if _catalog.load_pinned()!=OK:
		return _reject_context("TEST_SOURCE_DATA_INVALID")
	persisted_only=OS.get_environment("M05_PERSISTED_TEST")=="1"
	cannibalize_test=OS.get_environment("M05_CANNIBALIZE_TEST")=="1"
	# Never mutate the actual authenticated/persisted profile.
	var copied: Dictionary=accounts.duplicate(true)
	for key: Variant in players:
		var p: Dictionary=copied[key]["profile"]
		var race: int=int(p["race_id"])
		if not str(p["username"]).begins_with("m05test_"):
			return _reject_context("TEST_ACCOUNT_PREFIX_REQUIRED")
		if not Context.STARTERS.has(race):
			return _reject_context("TEST_RACE_UNSUPPORTED")
		if not persisted_only:
			copied[key].erase("inventory_revision")
			copied[key].erase("inventory_bag")
			var known: Array=p.get("known_ids",[]).duplicate()
			known.sort()
			var expected: Array=Context.STARTERS[race].duplicate()
			expected.sort()
			if known!=expected:
				return _reject_context("TEST_STARTER_OWNERSHIP_INVALID")
			var quote: Dictionary=TrainerPlan.build(_catalog,16,10,known,{},TrainerPlan.TEST_ORDER,2147483647)
			if quote.get("status")!="PLAN_READY":
				return _reject_context("TEST_TRAINER_PLAN_INVALID")
			var plan: Dictionary=TrainerPlan.build(_catalog,16,10,known,{},TrainerPlan.TEST_ORDER,int(quote["total_copper"]))
			if plan.get("status")!="PLAN_READY":
				return _reject_context("TEST_TRAINER_PLAN_INVALID")
			p["known_ids"]=plan["known_ids"]
			_test_training_cost[key]=int(plan["total_copper"])
	return configure_profiles(copied,cannibalize_test)

func snapshot(key: String) -> Dictionary:
	var result: Dictionary=super.snapshot(key)
	result["ctf"]["test_training"]=not persisted_only
	result["ctf"]["test_persisted"]=persisted_only
	result["ctf"]["test_cannibalize"]=cannibalize_test
	result["ctf"]["test_training_base_cost_copper"]=int(_test_training_cost.get(key,0))
	return result
