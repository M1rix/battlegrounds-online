extends SceneTree
const Book = preload("res://server/match/SpellBook.gd")
const CTF = preload("res://server/match/CTFSession.gd")
func _initialize() -> void:
	var book: Book = Book.new()
	if book.load_real(Book.CLIENT_SHA) != OK or book.definitions.size() != 3:
		printerr("M04_REAL_CATALOG_FAIL")
		quit(1)
		return
	for id: Variant in book.definitions:
		var spell: Dictionary = book.definitions[id]
		print("M04_DBC_SPELL ", id, " cast_ticks=", spell["cast"], " gcd_ticks=", spell["gcd"],
			" range_m=", spell["range"], " mana=", spell["cost"], " mana_pct=", spell["mana_pct"], " cooldown_ticks=", spell["cooldown"])
	var match_state: CTF = CTF.new("real", ["a","b"], {"a":{"peer":2,"profile":{"username":"alice","race_id":1}}, "b":{"peer":3,"profile":{"username":"bob","race_id":5}}},book)
	match_state.select_target("a","bob",false)
	if match_state.action("a",4) != "OK" or int(match_state.players["a"]["mana"]) != 197 or int(match_state.players["b"]["hp"]) != 45:
		printerr("M04_REAL_CAST_FAIL")
		quit(1)
		return
	print("M04_REAL_CAST_PASS")
	if book.load_real("invalid") == OK:
		quit(1)
		return
	print("M04_REAL_CATALOG_PASS")
	quit(0)
