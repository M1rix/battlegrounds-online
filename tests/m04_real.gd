extends SceneTree
const Book = preload("res://server/match/SpellBook.gd")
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
	if book.load_real("invalid") == OK:
		quit(1)
		return
	print("M04_REAL_CATALOG_PASS")
	quit(0)
