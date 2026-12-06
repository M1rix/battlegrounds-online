extends "res://server/match/MatchRegistry.gd"
const Active = preload("res://tests/support/M05ActiveCTF.gd")

func start(room: Dictionary,accounts: Dictionary) -> void:
	if room.get("mode","PRACTICE")!="CTF":
		super.start(room,accounts)
		return
	var room_id: String = str(room["id"])
	if matches.has(room_id):
		return
	var id: String = "arena-%d" % _next_match
	var session: Active = Active.new(id,room["members"],accounts,book)
	if not session.configure_test(accounts):
		# Never fall back to raw/unverified combat.
		# Use locked source rules for any non-test room.
		var locked: Book = Book.new()
		if locked.load_real(Book.CLIENT_SHA)!=OK:
			return
		var fallback: CTF = CTF.new(id,room["members"],accounts,locked)
		fallback.preview_block_reason=session.activation_error
		matches[room_id]=fallback
		print("M05_ACTIVE_MATCH_LOCKED ",id," ",session.activation_error)
	else:
		matches[room_id]=session
		print("M05_ACTIVE_MATCH_READY ",id," persisted_only=",session.persisted_only)
	_next_match+=1
	room["match"]=id
