extends SceneTree
## Former M04 prototype real-cast gate replaced by strict source-only acceptance.
const Book = preload("res://server/match/SpellBook.gd")
const CTF = preload("res://server/match/CTFSession.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("SOURCE_POLICY_FAIL "+label)

func _initialize() -> void:
	var book: Book = Book.new()
	if book.load_real(Book.CLIENT_SHA)!=OK:
		printerr("SOURCE_POLICY_LOAD_FAIL")
		quit(1)
		return
	check(book.ruleset=="SOURCE_LOCKED" and book.definitions.size()==5,"strict source ruleset")
	check(not book.definitions[116].has("damage"),"no prototype damage")
	check(book.definitions[116]["cost"]==11 and book.definitions[168]["cost"]==47,"source mana")
	var arena: CTF = CTF.new("real",["a","b"],{"a":{"peer":2,"profile":{"username":"alice","race_id":1}},"b":{"peer":3,"profile":{"username":"bob","race_id":5}}},book)
	check(arena.select_target("a","bob",false)=="OK","target")
	check(arena.players["a"]["hp"]==187 and arena.players["a"]["mana"]==456,"Human stats")
	check(arena.players["b"]["hp"]==197 and arena.players["b"]["mana"]==426,"Undead stats")
	for slot: int in range(1,5):
		check(arena.action("a",slot)=="SOURCE_NOT_VERIFIED","blocked unaudited slot %d"%slot)
	check(arena.action("a",5)=="UNSUPPORTED_SPELL","unknown action")
	check(arena.players["a"]["gcd"]==0 and arena.players["a"]["cast"].is_empty() and arena.players["a"]["cooldowns"].is_empty(),"no cooldown or cast mutation")
	arena.combat.executor.execute(arena.players,"a","b",2136,0)
	arena.combat._damage("b",999,"a",0)
	check(arena.players["b"]["hp"]==197 and arena.players["a"]["mana"]==456,"internal bypass rejected")
	for i: int in range(120):
		arena.step()
	check(arena.players["a"]["mana"]==456 and arena.players["b"]["hp"]==197,"no fallback effects")
	var snap: Dictionary = arena.snapshot("a")
	check(snap["ctf"]["ruleset"]=="SOURCE_LOCKED","snapshot ruleset")
	var slots: Dictionary = book.slot_view()
	for slot: Variant in slots:
		check(not bool(slots[slot]["enabled"]),"UI ability disabled")
	var file: FileAccess = FileAccess.open("res://data/generated/server/catalog.json",FileAccess.READ)
	var catalog: Dictionary = JSON.parse_string(file.get_as_text())
	check(not bool(catalog["items"][0]["equippable"]) and catalog["items"][0]["stats_status"]=="tdb_base_snapshot","item source not executable")
	check(book.load_real(Book.FIXTURE_SHA)!=OK and book.ruleset=="UNCONFIGURED" and book.definitions.is_empty(),"fixture rejected in real load")
	check(book.load_real("invalid")!=OK and book.definitions.is_empty(),"wrong hash rejected")
	print("SOURCE_POLICY_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("SOURCE_POLICY_PASS")
	quit(0 if failures==0 else 1)
