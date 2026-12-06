extends SceneTree
const Registry = preload("res://tests/support/M05ActiveRegistry.gd")
const Context = preload("res://server/combat/NakedMageContext.gd")
var checks: int = 0
var failures: int = 0

func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		printerr("M05_ACTIVE_REGISTRY_FAIL ",label)

func _initialize() -> void:
	var registry: Registry = Registry.new()
	if registry.book.load_rank_preview(registry.book.CLIENT_SHA)!=OK:
		printerr("M05_ACTIVE_REGISTRY_SOURCE_FAILED")
		quit(1)
		return
	var accounts: Dictionary = {
		"a":{"peer":2,"profile":{"username":"m05test_a","race_id":1,"class_id":8,"level":10,"known_ids":Context.STARTERS[1].duplicate()}},
		"b":{"peer":3,"profile":{"username":"m05test_b","race_id":5,"class_id":8,"level":10,"known_ids":Context.STARTERS[5].duplicate()}}}
	var room: Dictionary = {"id":"test","mode":"CTF","members":["a","b"]}
	OS.set_environment("M05_ACTIVE_TEST","0")
	OS.set_environment("M05_PERSISTED_TEST","0")
	OS.set_environment("M05_CANNIBALIZE_TEST","0")
	registry.start(room,accounts)
	check(registry.matches["test"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","explicit opt-in required")
	check(registry.matches["test"].snapshot("a")["ctf"]["preview_block_reason"]=="TEST_OPT_IN_REQUIRED","opt-in rejection diagnostic")
	OS.set_environment("M05_ACTIVE_TEST","1")
	room={"id":"active","mode":"CTF","members":["a","b"]}
	registry.start(room,accounts)
	var session = registry.matches["active"]
	var snapshot: Dictionary = session.snapshot("a")
	check(snapshot["ctf"]["ruleset"]=="SOURCE_PREVIEW","isolated active rules")
	if snapshot["ctf"]["ruleset"]!="SOURCE_PREVIEW":
		quit(1)
		return
	check(snapshot["ctf"]["test_training"],"explicit test marker")
	check(snapshot["ctf"]["test_training_base_cost_copper"]==1710,"test training exact source cost")
	check(snapshot["players"][0]["action_slots"].size()==9,"nine owned slots")
	for slot: Dictionary in snapshot["players"][0]["action_slots"].values():
		check(bool(slot["enabled"]),"owned slot enabled")
	check(accounts["a"]["profile"]["known_ids"]==Context.STARTERS[1],"starter ownership unchanged")
	check(session.action("a",7268)=="INVALID_ACTION","child direct cast rejected")
	check(session.action("a",3)=="OK","source armor action")
	# Forced movement uses server ticks even with no incoming frames.
	var origin: Vector2=session.players["b"]["position"]
	var cc = session.players["b"]["source_control"]
	check(cc.apply(registry.book.source_rules.cc_metadata[118],197,0)>0,"test Poly state")
	session.combat._confused.rng.seed=1234
	for i: int in range(40):
		session.step()
	var moved: Vector2=session.players["b"]["position"]
	check(moved.distance_to(origin)>0.01 and moved.distance_to(origin)<=2.0*0.9144+0.001,"server wander near origin without input")
	var controlled_row: Dictionary=session.snapshot("b")["players"].filter(func(row): return row["id"]=="m05test_b")[0]
	check(controlled_row["motion_scale"]==0.0 and controlled_row["forced_motion"] and controlled_row["transform_entry"]==16372,"authoritative transform and control DTO")
	cc.remove(118,1334)
	for i: int in range(10):
		session.step()
	check(session.players["b"]["position"]==moved,"no forced movement after removal")
	check(not session.combat.forced_motion(session.players["b"]) and session.combat.transform_entry(session.players["b"])==0,"transform clears")
	accounts["a"]["profile"]["username"]="normal"
	registry.start({"id":"normal","mode":"CTF","members":["a","b"]},accounts)
	check(registry.matches["normal"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","normal account locked")
	check(registry.matches["normal"].snapshot("a")["ctf"]["preview_block_reason"]=="TEST_ACCOUNT_PREFIX_REQUIRED","prefix rejection diagnostic")
	accounts["a"]["profile"]["username"]="m05test_a"
	accounts["a"]["profile"]["known_ids"].append(5143)
	registry.start({"id":"invalid","mode":"CTF","members":["a","b"]},accounts)
	check(registry.matches["invalid"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","unexpected persistent training locked")
	check(registry.matches["invalid"].snapshot("a")["ctf"]["preview_block_reason"]=="TEST_STARTER_OWNERSHIP_INVALID","ownership rejection diagnostic")
	OS.set_environment("M05_PERSISTED_TEST","1")
	accounts["a"]["profile"]["known_ids"]=Context.STARTERS[1].duplicate()
	registry.start({"id":"persisted","mode":"CTF","members":["a","b"]},accounts)
	var persisted = registry.matches["persisted"]
	var persisted_view: Dictionary=persisted.snapshot("a")
	var slots: Dictionary=persisted_view["players"][0]["action_slots"]
	check(persisted_view["ctf"]["ruleset"]=="SOURCE_PREVIEW" and persisted_view["ctf"]["test_persisted"] and not persisted_view["ctf"]["test_training"],"explicit persisted-only mode")
	check(slots.size()==3 and slots["2"]["id"]==133 and slots["3"]["id"]==168 and slots["9"]["id"]==59752,"only starter slots, no transient grants")
	check(persisted.action("a",1)=="NOT_LEARNED" and persisted.action("a",7)=="NOT_LEARNED","unowned actions rejected")
	check(persisted.action("a",3)=="OK","owned rank one armor works")
	accounts["a"]["profile"]["known_ids"].append_array([116,205])
	registry.start({"id":"trained","mode":"CTF","members":["a","b"]},accounts)
	var trained_view: Dictionary=registry.matches["trained"].snapshot("a")
	check(trained_view["players"][0]["action_slots"]["1"]["id"]==205,"highest persisted Frostbolt rank")
	accounts["a"]["profile"]["known_ids"].erase(116)
	registry.start({"id":"bad_rank","mode":"CTF","members":["a","b"]},accounts)
	check(registry.matches["bad_rank"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","missing prerequisite fails closed")
	OS.set_environment("M05_CANNIBALIZE_TEST","1")
	accounts["a"]["profile"]["known_ids"]=Context.STARTERS[1].duplicate()
	registry.start({"id":"utility","mode":"CTF","members":["a","b"]},accounts)
	var utility=registry.matches["utility"]
	check(utility.snapshot("b")["ctf"]["test_cannibalize"],"utility test explicit opt-in")
	check(utility.action("b",9)=="NO_EDIBLE_CORPSES","living enemy cannot be cannibalized")
	check(utility.action("b",20578)=="INVALID_ACTION","payload cannot be directly cast")
	utility.players["a"]["position"]=utility.players["b"]["position"]+Vector2(0,3)
	utility.combat._damage("a",999,"b",0,133,0x00020000)
	utility.players["b"]["hp"]=100
	check(utility.action("b",9)=="OK","source corpse channel start")
	check(utility.combat.executor.channel_view(utility.players["b"],0)["id"]==20578 and utility.players["b"]["cooldowns"][20577]==3600,"payload DTO and source cooldown")
	for i: int in range(60):
		utility.step()
	check(int(utility.players["b"]["hp"])>=113,"source channel heals actual combatant")
	utility.combat.movement(utility.players["b"],Vector2(1,0),61)
	check(not utility.combat.executor.channel_active(utility.players["b"]) and utility.players["b"]["cooldowns"][20577]==3600,"movement cancels but cooldown retained")
	utility.combat._damage("b",999,"a",61,133,0x00020000)
	utility.combat.step(361)
	check(utility.players["b"]["hp"]==utility.players["b"]["max_hp"] and utility.players["b"]["cooldowns"][20577]==3600,"source cooldown survives resurrection")
	check(utility.action("b",9)=="COOLDOWN","no death reset exploit")
	var cast_model=preload("res://server/combat/CastController.gd")
	cast_model.start(utility.players["b"],133,"a",90,361)
	cast_model.on_direct_damage(utility.players["b"],391,2,0)
	var cast_row: Dictionary=utility.snapshot("b")["players"].filter(func(row): return row["id"]=="m05test_b")[0]
	check(cast_row["cast_start"]==361 and cast_row["cast_end"]>451,"cast DTO preserves start across pushback")
	OS.set_environment("M05_CANNIBALIZE_TEST","0")
	OS.set_environment("M05_PERSISTED_TEST","0")
	# Exercise the actual shared server composition independently of the
	# test wrapper, without environment opt-ins or special account names.
	var source_class=preload("res://server/match/SourceCTFSession.gd")
	accounts["a"]["profile"]["username"]="ordinary_a"
	accounts["b"]["profile"]["username"]="ordinary_b"
	var source=source_class.new("source-candidate",["a","b"],accounts,registry.book)
	check(not source.combat.enabled and source.action("a",3)=="MATCH_FINISHED","unconfigured source match cannot act")
	check(source.configure_profiles(accounts),"persisted server composition without test prefix")
	check(source.snapshot("a")["players"][0]["action_slots"].size()==3 and source.action("a",7)=="NOT_LEARNED","server composition never grants test spells")
	check(not source.snapshot("a")["ctf"].has("test_training"),"no test marker in shared composition")
	check(not source.configure_profiles(accounts),"one-shot profile composition")
	var modified: Dictionary=accounts.duplicate(true)
	modified["a"]["profile"]["equipment"]=[35]
	var rejected=source_class.new("source-rejected",["a","b"],modified,registry.book)
	check(not rejected.configure_profiles(modified) and rejected.action("a",3)=="MATCH_FINISHED","unsupported equipment fails closed")
	print("M05_ACTIVE_REGISTRY_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_ACTIVE_REGISTRY_PASS")
	quit(0 if failures==0 else 1)
