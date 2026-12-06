extends Node
const State = preload("res://server/lobby/LobbyState.gd")
const Registry = preload("res://server/match/MatchRegistry.gd")
const Arena = preload("res://server/match/ArenaSession.gd")
const AUTH_TIMEOUT: int = 30000
const MAX_PENDING_AUTH: int = 8
var _state: State = State.new()
var _matches: Registry = Registry.new()
var _peers: Dictionary = {}
var _adapter_token: String = ""
var _expected_content: String = ""
var _pending: Dictionary = {}
var _training: Dictionary = {}
var _crypto: Crypto = Crypto.new()
const InventoryWire=preload("res://server/persistence/InventoryWire.gd")
# Enabled only by the explicit persisted-source acceptance harness for now.
var _inventory_enabled: bool=false
var _inventory_sessions: Dictionary={}

func enable_inventory_acceptance() -> void:
	_inventory_enabled=true

func configure(content: String, fixture: bool) -> Error:
	_expected_content = content
	_adapter_token = OS.get_environment("LOBBY_ADAPTER_TOKEN")
	if _adapter_token.length() < 32 or content.length() != 64:
		return ERR_UNCONFIGURED
	if fixture:
		if content != _matches.book.FIXTURE_SHA:
			return ERR_INVALID_DATA
		_matches.book.load_fixture()
		print("M05_TEST_FIXTURE_ONLY")
	else:
		var loaded: Error = _matches.book.load_real(content)
		if loaded != OK:
			return loaded
	return OK

func peer_joined(peer: int) -> void:
	if _peers.size() >= State.MAX_SESSIONS:
		LobbySession.kick(peer)
		return
	_peers[peer] = {"deadline": Time.get_ticks_msec() + AUTH_TIMEOUT, "attempts": 0}

func peer_left(peer: int) -> void:
	_peers.erase(peer)
	if _pending.has(peer):
		var request: HTTPRequest = _pending[peer]
		_pending.erase(peer)
		request.cancel_request()
		request.queue_free()
	if _state.detach(peer, Time.get_ticks_msec()):
		_broadcast()

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if _inventory_enabled:
		_inventory_poll(now)
	var old_count: int = _state.accounts.size()
	for peer: int in _state.expire(now):
		LobbySession.kick(peer)
	if old_count != _state.accounts.size():
		_broadcast()
	for peer: Variant in _peers.keys():
		if _state.account_for(int(peer)).is_empty() and now >= int(_peers[peer]["deadline"]):
			LobbySession.kick(int(peer))

func _token() -> String:
	return _crypto.generate_random_bytes(32).hex_encode()

func authenticate(peer: int, protocol: int, content: String, mode: String, username: String, password: String, race: int, token: String) -> void:
	if not _peers.has(peer) or not _state.account_for(peer).is_empty() or _pending.has(peer):
		return
	var record: Dictionary = _peers[peer]
	record["attempts"] = int(record["attempts"]) + 1
	if int(record["attempts"]) > 5:
		LobbySession.kick(peer)
		return
	if protocol != LobbySession.PROTOCOL or content != _expected_content:
		_reject(peer, "VERSION_MISMATCH")
		return
	if mode == "resume":
		if token.length() != 64:
			_reject(peer, "INVALID_RESUME")
			return
		var new_token: String = _token()
		var result: Dictionary = _state.resume(token, peer, new_token, Time.get_ticks_msec())
		if result["code"] != "OK":
			_reject(peer, str(result["code"]))
			return
		var key: String=str(result["id"])
		if _inventory_enabled and not _state.accounts[key].has("inventory_revision"):
			_inventory_invalidate(key,"PERSISTENCE_UNAVAILABLE")
			return
		_accept(peer,key,new_token)
		return
	if mode not in ["register", "login"] or username.length() > 24 or password.to_utf8_buffer().size() > 128 or race not in [1, 5] or not token.is_empty():
		_reject(peer, "INVALID_AUTH")
		return
	if _pending.size() >= MAX_PENDING_AUTH:
		_reject(peer, "AUTH_BUSY")
		return
	var request: HTTPRequest = HTTPRequest.new()
	request.timeout = 8.0
	request.body_size_limit = 4096
	add_child(request)
	_pending[peer] = request
	request.request_completed.connect(_auth_finished.bind(peer, request), CONNECT_ONE_SHOT)
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json", "X-Adapter-Token: " + _adapter_token])
	var data: String = JSON.stringify({"mode": mode, "username": username, "password": password, "race": race})
	var error: Error = request.request("http://127.0.0.1:9082/auth", headers, HTTPClient.METHOD_POST, data)
	if error != OK:
		_pending.erase(peer)
		request.queue_free()
		_reject(peer, "PERSISTENCE_UNAVAILABLE")

func _auth_finished(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray, peer: int, request: HTTPRequest) -> void:
	_pending.erase(peer)
	request.queue_free()
	if not _peers.has(peer):
		return
	if result != HTTPRequest.RESULT_SUCCESS or status != 200:
		_reject(peer, "PERSISTENCE_UNAVAILABLE")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary or not parsed.has("code"):
		_reject(peer, "PERSISTENCE_UNAVAILABLE")
		return
	if parsed["code"] != "OK":
		_reject(peer, str(parsed["code"]))
		return
	var profile: Variant = parsed.get("profile")
	if not profile is Dictionary or not profile.has_all(["id", "username", "race_id", "class_id", "level", "rating", "honor", "gold", "revision"]):
		_reject(peer, "PERSISTENCE_UNAVAILABLE")
		return
	if _training.has(str(profile["id"])):
		_reject(peer,"TRAINING_PENDING")
		return
	if int(profile["race_id"]) not in [1,5] or int(profile["class_id"])!=8 or int(profile["level"])!=10:
		_reject(peer,"PROFILE_SCOPE_UNSUPPORTED")
		return
	# The private adapter, not the client, supplies persisted ownership.
	var known: Variant = profile.get("known_ids")
	if not known is Array or known.size()>64:
		_reject(peer,"PERSISTENCE_UNAVAILABLE")
		return
	var normalized: Array[int] = []
	for raw: Variant in known:
		if typeof(raw) not in [TYPE_FLOAT,TYPE_INT] or float(raw)!=float(int(raw)) or int(raw)<=0 or int(raw) in normalized:
			_reject(peer,"PERSISTENCE_UNAVAILABLE")
			return
		normalized.append(int(raw))
	profile["known_ids"]=normalized
	var key: String=str(profile["id"])
	if _inventory_enabled and _inventory_sessions.has(key) and (not _state.accounts.has(key) or Time.get_ticks_msec()>=int(_state.accounts[key]["deadline"]) or not bool(_inventory_sessions[key].get("ready",false)) or bool(_state.accounts[key].get("inventory_pending",false))):
		_reject(peer,"INVENTORY_BUSY")
		return
	var token: String = _token()
	var code: String = _state.attach(profile, peer, token, Time.get_ticks_msec())
	if code != "OK":
		_reject(peer, code)
		return
	if _inventory_enabled and not _state.accounts[key].has("inventory_revision"):
		_inventory_open(key)
	else:
		_accept(peer,key,token)

func _reject(peer: int, code: String) -> void:
	LobbySession.send_auth(peer, code, "", {})

func _accept(peer: int, key: String, token: String) -> void:
	_matches.synchronize(_state.rooms, _state.accounts)
	LobbySession.send_auth(peer, "OK", token, _view(key))
	_broadcast()

func command(peer: int, seq: int, op: String, room: String, team: int, value: int, message: String) -> void:
	var key: String = _state.account_for(peer)
	if key.is_empty():
		# Fail closed rather than amplify unauthenticated command spam.
		LobbySession.kick(peer)
		return
	if _inventory_enabled and not _state.accounts[key].has("inventory_revision"):
		LobbySession.kick(peer)
		return
	var now: int = Time.get_ticks_msec()
	if op == "logout":
		if bool(_state.accounts[key].get("inventory_pending",false)):
			# Consume this sequence just as ordinary rejected commands do.
			if seq==int(_state.accounts[key]["last_seq"])+1:
				_state.accounts[key]["last_seq"]=seq
				LobbySession.send_result(peer,seq,"INVENTORY_PENDING")
			else:
				LobbySession.send_result(peer,seq,"INVALID_SEQUENCE")
			return
		if seq != int(_state.accounts[key]["last_seq"]) + 1:
			LobbySession.send_result(peer, seq, "INVALID_SEQUENCE")
			return
		_state.logout(key)
		LobbySession.send_result(peer, seq, "LOGGED_OUT")
		LobbySession.kick(peer)
		_broadcast()
		return
	var code: String = _state.apply(key, seq, op, room, team, value, message, now)
	if code == "OK":
		if op=="train":
			code=_begin_training(key,peer,seq,room,value,message)
			if code=="TRAINING_PENDING":
				return
		elif op == "start":
			_matches.start(_state.rooms[_state.accounts[key]["room"]], _state.accounts)
		elif op in ["target", "action", "interact", "conjure", "consume"]:
			var arena: Arena = _matches.for_account(key, _state.accounts)
			if arena == null:
				code = "NOT_IN_MATCH"
			elif op == "target":
				code = arena.select_target(key, room, value == 1)
			elif op == "action":
				code = arena.action(key, value)
			elif op == "conjure":
				code=arena.conjure(key,value)
			elif op == "consume":
				code=arena.consume(key,value)
				if code=="OK" and _inventory_enabled:
					_inventory_flush(arena)
			else:
				code = arena.interact(key)
	LobbySession.send_result(peer, seq, code)
	if code == "OK":
		if op in ["target", "action", "interact", "conjure", "consume"]:
			pass # Match snapshot carries selection, not lobby broadcast.
		elif op == "list":
			LobbySession.send_snapshot(peer, _view(key))
		else:
			_broadcast()
	elif code == "COMMAND_RATE_LIMIT":
		var peer_state: Dictionary = _peers.get(peer, {})
		peer_state["rate_violations"] = int(peer_state.get("rate_violations", 0)) + 1
		if int(peer_state["rate_violations"]) >= 8:
			LobbySession.kick(peer)

func _begin_training(key: String,peer: int,seq: int,npc: String,spell: int,revision: String) -> String:
	if _matches.book.ruleset=="FIXTURE":
		return "SOURCE_NOT_VERIFIED"
	if _training.has(key) or not npc.is_valid_int() or not revision.is_valid_int() or int(npc)<=0 or int(revision)<=0 or spell<=0:
		return "INVALID_TRAINING"
	var entry: Dictionary=_state.accounts[key]
	if int(entry["profile"]["revision"])!=int(revision):
		return "STALE_REVISION"
	var request: HTTPRequest=HTTPRequest.new()
	request.timeout=8.0
	request.body_size_limit=8192
	add_child(request)
	var token: String=str(entry["token"])
	entry["training_pending"]=true
	_training[key]=request
	request.request_completed.connect(_training_finished.bind(key,peer,seq,token,request),CONNECT_ONE_SHOT)
	var headers: PackedStringArray=PackedStringArray(["Content-Type: application/json","X-Adapter-Token: "+_adapter_token])
	var body: String=JSON.stringify({"account_id":key,"npc_id":int(npc),"spell_id":spell,"revision":int(revision)})
	if request.request("http://127.0.0.1:9082/train",headers,HTTPClient.METHOD_POST,body)!=OK:
		_training.erase(key)
		entry.erase("training_pending")
		request.queue_free()
		return "PERSISTENCE_UNAVAILABLE"
	return "TRAINING_PENDING"

func _training_finished(result: int,status: int,_headers: PackedStringArray,body: PackedByteArray,key: String,peer: int,seq: int,token: String,request: HTTPRequest) -> void:
	_training.erase(key)
	request.queue_free()
	if not _state.accounts.has(key):
		return
	var entry: Dictionary=_state.accounts[key]
	entry.erase("training_pending")
	var parsed: Variant=JSON.parse_string(body.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS and status==200 else null
	if not parsed is Dictionary or not parsed.has("code") or (parsed["code"]=="OK" and not parsed.has_all(["copper","revision","known_ids","trainer"])):
		# Outcome unknown: invalidate the cached profile and force a fresh
		# authenticated read. Never allow an old loadout after a commit.
		var current: int=int(entry["peer"])
		_state.logout(key)
		if current!=0:
			LobbySession.kick(current)
		_broadcast()
		return
	if parsed["code"]=="OK":
		var owned: Array[int]=[]
		for value: Variant in parsed["known_ids"]:
			owned.append(int(value))
		for field: String in ["copper","revision","trainer"]:
			entry["profile"][field]=parsed[field]
		entry["profile"]["known_ids"]=owned
	if int(entry["peer"])==peer and str(entry["token"])==token:
		LobbySession.send_result(peer,seq,str(parsed["code"]))
	_broadcast()

func _broadcast() -> void:
	_matches.synchronize(_state.rooms, _state.accounts)
	for key: Variant in _state.accounts:
		var entry: Dictionary = _state.accounts[key]
		var peer: int = int(entry["peer"])
		if peer != 0 and (not _inventory_enabled or entry.has("inventory_revision")):
			LobbySession.send_snapshot(peer, _view(str(key)))

func input_frame(peer: int, match_id: String, seq: int, x: float, z: float, yaw: float) -> void:
	var key: String = _state.account_for(peer)
	if key.is_empty():
		LobbySession.kick(peer)
		return
	var arena: Arena = _matches.for_account(key, _state.accounts)
	if arena == null or arena.id != match_id:
		return
	var result: String = arena.enqueue(key, seq, Vector2(x, z), yaw, Time.get_ticks_msec())
	if result != "OK":
		var p: Dictionary = arena.players.get(key, {})
		# Bound malformed/flood traffic; no response per frame.
		if int(p.get("rejects", 0)) >= 40:
			LobbySession.kick(peer)

func _physics_process(_delta: float) -> void:
	var closed: Array[String] = []
	for room_id: Variant in _matches.matches:
		var arena: Arena = _matches.matches[room_id]
		arena.step()
		if _inventory_enabled:
			_inventory_flush(arena)
		if arena.should_close():
			closed.append(str(room_id))
			continue
		if arena.tick % 2 != 0:
			continue
		for key: Variant in arena.players:
			var peer: int = int(arena.players[key]["peer"])
			if peer != 0:
				LobbySession.send_match_snapshot(peer, arena.snapshot(str(key)))
	for room_id: String in closed:
		_state.close_room(room_id)
	if not closed.is_empty():
		_broadcast()

func _view(key: String) -> Dictionary:
	var result: Dictionary = _state.view(key)
	result["source_spellbook"] = _matches.book.catalog_view()
	return result

# Private adapter connection. One in-flight request per account. A failed or
# ambiguous mutation invalidates the cached profile instead of guessing.
func _inventory_request(key: String,body: Dictionary,callback: Callable) -> void:
	var session: Dictionary=_inventory_sessions[key]
	session["busy"]=true
	var request: HTTPRequest=HTTPRequest.new()
	request.timeout=8.0
	request.body_size_limit=8192
	add_child(request)
	body["account_id"]=key
	body["session_id"]=session["id"]
	var headers: PackedStringArray=PackedStringArray(["Content-Type: application/json","X-Adapter-Token: "+_adapter_token])
	request.request_completed.connect(_inventory_reply.bind(key,request,callback),CONNECT_ONE_SHOT)
	if request.request("http://127.0.0.1:9082/inventory",headers,HTTPClient.METHOD_POST,JSON.stringify(body))!=OK:
		request.queue_free()
		session["busy"]=false
		callback.call({})

func _inventory_reply(result: int,status: int,_headers: PackedStringArray,body: PackedByteArray,key: String,request: HTTPRequest,callback: Callable) -> void:
	request.queue_free()
	if not _inventory_sessions.has(key):
		return
	var session: Dictionary=_inventory_sessions[key]
	session["busy"]=false
	session["last_touch"]=Time.get_ticks_msec()
	var parsed: Variant=JSON.parse_string(body.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS and status==200 else null
	callback.call(parsed if parsed is Dictionary else {})

func _inventory_open(key: String) -> void:
	_inventory_sessions[key]={"id":_crypto.generate_random_bytes(16).hex_encode(),"ready":false,"busy":false,"last_touch":Time.get_ticks_msec()}
	_inventory_request(key,{"op":"open"},_inventory_opened.bind(key))

func _inventory_opened(reply: Dictionary,key: String) -> void:
	var snapshot: Dictionary=InventoryWire.snapshot(reply)
	if snapshot.is_empty():
		_inventory_sessions.erase(key)
		_inventory_invalidate(key,str(reply.get("code","PERSISTENCE_UNAVAILABLE")))
		return
	_inventory_sessions[key]["ready"]=true
	if not _state.accounts.has(key):
		return # poll closes orphan lease
	var entry: Dictionary=_state.accounts[key]
	entry["inventory_bag"]=snapshot["bag"]
	entry["inventory_revision"]=snapshot["revision"]
	if int(entry["peer"])!=0:
		_accept(int(entry["peer"]),key,str(entry["token"]))

func _inventory_invalidate(key: String,code: String) -> void:
	if not _state.accounts.has(key):
		return
	var peer: int=int(_state.accounts[key]["peer"])
	var was_ready: bool=_state.accounts[key].has("inventory_revision")
	_state.logout(key)
	if peer!=0:
		if not was_ready:
			_reject(peer,code)
		else:
			LobbySession.kick(peer)
	_broadcast()

func _inventory_poll(now: int) -> void:
	for raw_key: Variant in _inventory_sessions.keys():
		var key: String=str(raw_key)
		var session: Dictionary=_inventory_sessions[key]
		if bool(session["busy"]):
			continue
		if not _state.accounts.has(key):
			_inventory_request(key,{"op":"close"},_inventory_closed.bind(key))
		elif bool(session["ready"]) and now-int(session["last_touch"])>=15000 and not bool(_state.accounts[key].get("inventory_pending",false)):
			_inventory_request(key,{"op":"touch"},_inventory_touched.bind(key))

func _inventory_closed(_reply: Dictionary,key: String) -> void:
	_inventory_sessions.erase(key)

func _inventory_touched(reply: Dictionary,key: String) -> void:
	if reply.get("code")!="OK" or not _state.accounts.has(key):
		_inventory_invalidate(key,"PERSISTENCE_UNAVAILABLE")
		return
	if InventoryWire.revision(reply)!=int(_state.accounts[key]["inventory_revision"]):
		_inventory_invalidate(key,"STALE_REVISION")

func _inventory_flush(arena: Arena) -> void:
	for raw_key: Variant in arena.players.keys():
		var key: String=str(raw_key)
		var pending: Dictionary=arena.players[key].get("source_inventory_pending",{})
		if pending.is_empty() or bool(pending.get("submitted",false)):
			continue
		if not _state.accounts.has(key) or not _inventory_sessions.has(key):
			continue
		var entry: Dictionary=_state.accounts[key]
		entry["inventory_pending"]=true
		var session: Dictionary=_inventory_sessions[key]
		if bool(session["busy"]):
			continue
		if not bool(session["ready"]) or int(entry.get("inventory_revision",-1))!=int(pending["revision"]):
			# Defer destructive synchronization until after match iteration.
			call_deferred("_inventory_invalidate",key,"STALE_REVISION")
			continue
		pending["submitted"]=true
		var body: Dictionary={"op":"mutate","operation_id":_crypto.generate_random_bytes(16).hex_encode(),
			"revision":pending["revision"],"kind":pending["kind"],"source_id":pending["source_id"]}
		_inventory_request(key,body,_inventory_mutated.bind(key,arena,pending.duplicate(true)))

func _inventory_mutated(reply: Dictionary,key: String,arena: Arena,expected: Dictionary) -> void:
	if not _state.accounts.has(key):
		return
	var snapshot: Dictionary=InventoryWire.snapshot(reply)
	var valid: bool=not snapshot.is_empty() and reply.get("outcome")=="OK" and InventoryWire.revision(reply,"result_revision")==int(expected["revision"])+1 and int(snapshot.get("revision",-1))==int(expected["revision"])+1 and snapshot.get("bag") == expected["bag"] and InventoryWire.revision(reply,"quantity")==int(expected["quantity"])
	if not valid or not arena.has_method("commit_inventory") or not bool(arena.call("commit_inventory",key,snapshot.get("bag",[]),int(snapshot.get("revision",-1)),int(expected["quantity"]))):
		call_deferred("_inventory_invalidate",key,"PERSISTENCE_UNAVAILABLE")
		return
	var entry: Dictionary=_state.accounts[key]
	entry["inventory_bag"]=snapshot["bag"]
	entry["inventory_revision"]=snapshot["revision"]
	entry.erase("inventory_pending")
