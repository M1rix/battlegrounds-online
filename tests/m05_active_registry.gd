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
	check(snapshot["players"][0]["action_slots"].size()==9,"nine owned slots")
	for slot: Dictionary in snapshot["players"][0]["action_slots"].values():
		check(bool(slot["enabled"]),"owned slot enabled")
	check(accounts["a"]["profile"]["known_ids"]==Context.STARTERS[1],"starter ownership unchanged")
	check(session.action("a",7268)=="INVALID_ACTION","child direct cast rejected")
	check(session.action("a",3)=="OK","source armor action")
	accounts["a"]["profile"]["username"]="normal"
	registry.start({"id":"normal","mode":"CTF","members":["a","b"]},accounts)
	check(registry.matches["normal"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","normal account locked")
	check(registry.matches["normal"].snapshot("a")["ctf"]["preview_block_reason"]=="TEST_ACCOUNT_PREFIX_REQUIRED","prefix rejection diagnostic")
	accounts["a"]["profile"]["username"]="m05test_a"
	accounts["a"]["profile"]["known_ids"].append(5143)
	registry.start({"id":"invalid","mode":"CTF","members":["a","b"]},accounts)
	check(registry.matches["invalid"].snapshot("a")["ctf"]["ruleset"]=="SOURCE_LOCKED","unexpected persistent training locked")
	check(registry.matches["invalid"].snapshot("a")["ctf"]["preview_block_reason"]=="TEST_STARTER_OWNERSHIP_INVALID","ownership rejection diagnostic")
	print("M05_ACTIVE_REGISTRY_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_ACTIVE_REGISTRY_PASS")
	quit(0 if failures==0 else 1)
