extends Node
## Versioned fixed RPC interface. The server implementation is loaded only in native server mode.
signal changed
signal match_changed(snapshot: Dictionary)
const PROTOCOL: int = 4
const PORT: int = 9081
const AUTHORITY: int = 1
var _transport: WebSocketMultiplayerPeer
var _host: Node
var _server: bool = false
var _active: bool = false
var _pending: Dictionary = {}
var _token: String = ""
var _snapshot: Dictionary = {}
var _match_snapshot: Dictionary = {}
var _authenticated: bool = false
var _seq: int = 0
var _last_result_seq: int = 0
var _status: String = "OFFLINE"
var _deadline: int = 0

func _ready() -> void:
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_disconnected)
	multiplayer.server_disconnected.connect(_disconnected)

func start_server(allow_fixture: bool) -> Error:
	if DBCManager.load_catalog() != OK:
		return ERR_FILE_CORRUPT
	if DBCManager.get_definition("maps", 489).is_empty() and (not allow_fixture or DBCManager.get_definition("maps", 900001).is_empty()):
		return ERR_INVALID_DATA
	var implementation: Script = load("res://server/lobby/LobbyHost.gd") as Script
	if implementation == null:
		return ERR_UNAVAILABLE
	_host = implementation.new() as Node
	add_child(_host)
	var configured: Error = _host.call("configure", DBCManager.content_version(), allow_fixture and not DBCManager.get_definition("maps", 900001).is_empty())
	if configured != OK:
		_host.queue_free()
		return configured
	_transport = _new_transport()
	var result: Error = _transport.create_server(PORT, "127.0.0.1")
	if result != OK:
		_host.queue_free()
		return result
	_server = true
	_active = true
	multiplayer.multiplayer_peer = _transport
	print("M02_SERVER_READY")
	return OK

func _new_transport() -> WebSocketMultiplayerPeer:
	var transport: WebSocketMultiplayerPeer = WebSocketMultiplayerPeer.new()
	transport.inbound_buffer_size = 65536
	transport.outbound_buffer_size = 65536
	transport.max_queued_packets = 32
	return transport

func _url() -> String:
	if OS.has_feature("web"):
		var host: String = str(JavaScriptBridge.eval("window.location.host"))
		var scheme: String = str(JavaScriptBridge.eval("window.location.protocol"))
		if scheme != "https:":
			return ""
		return "wss://" + host + "/lobby"
	return "ws://127.0.0.1:9081"

func authenticate(mode: String, username: String, password: String, race: int, content_override: String = "") -> void:
	if _server or _authenticated or not _pending.is_empty():
		return
	if DBCManager.content_version().is_empty():
		_status = "DATA_MISSING"
		changed.emit()
		return
	var url: String = _url()
	if url.is_empty():
		_status = "INSECURE_TRANSPORT"
		changed.emit()
		return
	var content: String = DBCManager.content_version() if content_override.is_empty() else content_override
	_pending = {"mode": mode, "username": username.strip_edges().to_lower(), "password": password, "race": race,
		"content": content, "token": _token if mode == "resume" else ""}
	_status = "CONNECTING"
	_deadline = Time.get_ticks_msec() + 12000
	changed.emit()
	if _active and _transport != null and _transport.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_connected()
		return
	_close_transport()
	_transport = _new_transport()
	var result: Error = _transport.create_client(url)
	if result != OK:
		_pending.clear()
		_status = "CONNECTION_FAILED"
		changed.emit()
		return
	_active = true
	multiplayer.multiplayer_peer = _transport

func reconnect() -> void:
	if not _token.is_empty():
		authenticate("resume", "", "", 1)

func disconnect_client() -> void:
	if not _server:
		_close_transport()
		_disconnected_state()

func _close_transport() -> void:
	_active = false
	if _transport != null:
		_transport.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_transport = null

func _disconnected_state() -> void:
	_authenticated = false
	_pending.clear()
	_snapshot = {}
	_match_snapshot = {}
	PlayerProfile.clear()
	_status = "DISCONNECTED"
	changed.emit()

func _disconnected() -> void:
	if _active and not _server:
		_close_transport()
		_disconnected_state()

func _process(_delta: float) -> void:
	if not _server and not _pending.is_empty() and Time.get_ticks_msec() >= _deadline:
		_close_transport()
		_pending.clear()
		_status = "AUTH_TIMEOUT"
		changed.emit()

func _connected() -> void:
	if not _active or _server or _pending.is_empty():
		return
	_status = "AUTHENTICATING"
	changed.emit()
	auth_request.rpc_id(AUTHORITY, PROTOCOL, str(_pending["content"]), str(_pending["mode"]),
		str(_pending["username"]), str(_pending["password"]), int(_pending["race"]), str(_pending["token"]))
	_pending["password"] = ""

func _peer_connected(peer: int) -> void:
	if _server:
		_host.call("peer_joined", peer)

func _peer_disconnected(peer: int) -> void:
	if _server:
		_host.call("peer_left", peer)

func kick(peer: int) -> void:
	if _server and _transport != null:
		_host.call("peer_left", peer)
		_transport.disconnect_peer(peer)

@rpc("any_peer", "call_remote", "reliable")
func auth_request(protocol: int, content: String, mode: String, username: String, password: String, race: int, token: String) -> void:
	if _server and multiplayer.is_server():
		_host.call("authenticate", multiplayer.get_remote_sender_id(), protocol, content, mode, username, password, race, token)

@rpc("authority", "call_remote", "reliable")
func auth_response(code: String, token: String, snapshot: Dictionary) -> void:
	if _server or not _active or _pending.is_empty():
		return
	_pending.clear()
	_status = code
	if code == "OK":
		_token = token
		_seq = 0
		_last_result_seq = 0
		_authenticated = true
		_apply_snapshot(snapshot)
	else:
		_authenticated = false
		if code == "INVALID_RESUME":
			_token = ""
	changed.emit()

func send_auth(peer: int, code: String, token: String, snapshot: Dictionary) -> void:
	auth_response.rpc_id(peer, code, token, snapshot)

func send(op: String, room: String = "", team: int = 0, value: int = 0, message: String = "") -> void:
	if not _authenticated or not _active:
		return
	_seq += 1
	command.rpc_id(AUTHORITY, _seq, op, room, team, value, message)
	if op == "logout":
		_token = ""

@rpc("any_peer", "call_remote", "reliable")
func command(seq: int, op: String, room: String, team: int, value: int, message: String) -> void:
	if _server and multiplayer.is_server():
		_host.call("command", multiplayer.get_remote_sender_id(), seq, op, room, team, value, message)

@rpc("authority", "call_remote", "reliable")
func command_response(seq: int, code: String) -> void:
	if _server or not _active:
		return
	_last_result_seq = seq
	_status = code
	if code == "LOGGED_OUT":
		_token = ""
		_authenticated = false
		_snapshot = {}
		_match_snapshot = {}
		PlayerProfile.clear()
	changed.emit()

func send_result(peer: int, seq: int, code: String) -> void:
	command_response.rpc_id(peer, seq, code)

@rpc("authority", "call_remote", "reliable")
func lobby_snapshot(snapshot: Dictionary) -> void:
	if not _server and _authenticated:
		_apply_snapshot(snapshot)
		changed.emit()

func send_snapshot(peer: int, snapshot: Dictionary) -> void:
	lobby_snapshot.rpc_id(peer, snapshot)

func _apply_snapshot(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	if str(_match_snapshot.get("match", "")) != str(snapshot.get("match", "")):
		_match_snapshot = {}
	PlayerProfile.replace_from_server(snapshot.get("profile", {}))

func view() -> Dictionary:
	return {"authenticated": _authenticated, "can_resume": not _token.is_empty(), "status": _status,
		"result_seq": _last_result_seq, "snapshot": _snapshot.duplicate(true)}

func submit_input(match_id: String, seq: int, axis: Vector2, yaw: float) -> void:
	if _active and _authenticated and str(_snapshot.get("match", "")) == match_id:
		input_frame.rpc_id(AUTHORITY, match_id, seq, axis.x, axis.y, yaw)

@rpc("any_peer", "call_remote", "reliable")
func input_frame(match_id: String, seq: int, x: float, z: float, yaw: float) -> void:
	if _server and multiplayer.is_server() and match_id.length() <= 32:
		_host.call("input_frame", multiplayer.get_remote_sender_id(), match_id, seq, x, z, yaw)

@rpc("authority", "call_remote", "reliable")
func match_snapshot(snapshot: Dictionary) -> void:
	if not _server and _authenticated and str(snapshot.get("match", "")) == str(_snapshot.get("match", "")):
		_match_snapshot = snapshot.duplicate(true)
		match_changed.emit(_match_snapshot.duplicate(true))

func latest_match() -> Dictionary:
	return _match_snapshot.duplicate(true)

func send_match_snapshot(peer: int, snapshot: Dictionary) -> void:
	# Coalesce by skipping snapshots before queueing on slow reliable transports.
	if _transport == null:
		return
	var socket: WebSocketPeer = _transport.get_peer(peer)
	if socket == null or socket.get_current_outbound_buffered_amount() > 16384:
		return
	match_snapshot.rpc_id(peer, snapshot)
